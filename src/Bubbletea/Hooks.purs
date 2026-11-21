-- | Components with hooks: no model, no messages, no `update`.
-- |
-- |     counter :: Component
-- |     counter = do
-- |       count <- useState 0
-- |       useKey [ Up ] (modify count (_ + 1))
-- |       useKey [ Char 'q' ] quit
-- |       render do
-- |         n <- get count
-- |         pure (Tea.view ("Count: " <> show n))
-- |
-- | The hooks run once, when the component starts. `render` runs for every
-- | frame. Handlers run when their event comes and always see the latest
-- | state.
module Bubbletea.Hooks
  ( Component
  , Hooks
  , Action
  , State
  , render
  , useState
  , get
  , set
  , modify
  , useKey
  , useKeystroke
  , useEvent
  , useResize
  , useSize
  , useTick
  , useCommand
  , useEffect
  , useAsync
  , RemoteData(..)
  , useFocusRing
  , FocusRing
  , useModel
  , useTheme
  , quit
  , command
  , runComponent
  , runWithTheme
  , program
  ) where

import Prelude

import Bubbletea (Cmd, Event(..), Program, Size, View)
import Bubbletea as Tea
import Bubbletea.Key (KeyCode)
import Bubbletea.Key as Key
import Bubbletea.Theme (Theme, charmtonePantera)
import Data.Array (any, elem, snoc)
import Data.Either (Either(..))
import Data.Foldable (for_)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_, makeAff, nonCanceler)
import Effect.Class (class MonadEffect, liftEffect)
import Effect.Exception (error)
import Effect.Ref (Ref)
import Effect.Ref as Ref

-- | Hooks that end in what to show.
type Component = Hooks (Action View)

-- | Setting up a component: runs once, when it starts.
newtype Hooks a = Hooks (Env -> Effect a)

-- | What happens on an event or a frame: read and change state, quit, run
-- | commands.
data Action a = Action (Env -> Effect a)

type Env =
  { outbox :: Ref (Array (Cmd (Action Unit)))
  , listeners :: Ref (Array (Event (Action Unit) -> Action Unit))
  , watchers :: Ref (Array (Action Unit))
  , theme :: Theme
  }

instance Functor Hooks where
  map f (Hooks run) = Hooks \env -> map f (run env)

instance Apply Hooks where
  apply = ap

instance Applicative Hooks where
  pure a = Hooks \_ -> pure a

instance Bind Hooks where
  bind (Hooks run) f = Hooks \env -> do
    a <- run env
    runHooks env (f a)

instance Monad Hooks

instance MonadEffect Hooks where
  liftEffect effect = Hooks \_ -> effect

instance Functor Action where
  map f (Action run) = Action \env -> map f (run env)

instance Apply Action where
  apply = ap

instance Applicative Action where
  pure a = Action \_ -> pure a

instance Bind Action where
  bind (Action run) f = Action \env -> do
    a <- run env
    runAction env (f a)

instance Monad Action

instance MonadEffect Action where
  liftEffect effect = Action \_ -> effect

instance Semigroup a => Semigroup (Action a) where
  append a b = append <$> a <*> b

instance Monoid a => Monoid (Action a) where
  mempty = pure mempty

runHooks :: forall a. Env -> Hooks a -> Effect a
runHooks env (Hooks run) = run env

runAction :: forall a. Env -> Action a -> Effect a
runAction env (Action run) = run env

-- | What to show, every frame. The last of a component's hooks.
render :: Action View -> Component
render = pure

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

-- | A piece of state.
newtype State a = State (Ref a)

useState :: forall a. a -> Hooks (State a)
useState initial = State <$> liftEffect (Ref.new initial)

get :: forall a. State a -> Action a
get (State ref) = Ref.read ref # liftEffect

set :: forall a. State a -> a -> Action Unit
set (State ref) value = Ref.write value ref # liftEffect

modify :: forall a. State a -> (a -> a) -> Action Unit
modify (State ref) f = Ref.modify_ f ref # liftEffect

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

-- | Run the action when one of the keys is pressed without `ctrl` or `alt`.
-- |
-- |     useKey [ Up, Char 'k' ] (modify count (_ + 1))
useKey :: Array KeyCode -> Action Unit -> Hooks Unit
useKey codes action = useEvent case _ of
  KeyPress pressed | any (\code -> Key.is code pressed) codes -> action
  _ -> pure unit

-- | Run the action on keystrokes as Bubble Tea spells them.
-- |
-- |     useKeystroke [ "ctrl+c" ] quit
useKeystroke :: Array String -> Action Unit -> Hooks Unit
useKeystroke keystrokes action = useEvent case _ of
  KeyPress pressed | pressed.keystroke `elem` keystrokes -> action
  _ -> pure unit

-- | React to every event from the terminal.
useEvent :: (Event (Action Unit) -> Action Unit) -> Hooks Unit
useEvent listener = Hooks \env -> Ref.modify_ (flip snoc listener) env.listeners

useResize :: (Size -> Action Unit) -> Hooks Unit
useResize handler = useEvent case _ of
  Resize size -> handler size
  _ -> pure unit

-- | The terminal's size, kept up to date.
useSize :: Hooks (State Size)
useSize = do
  size <- useState { width: 80, height: 24 }
  useResize (set size)
  pure size

-- | Run the action again and again, a while apart.
useTick :: Milliseconds -> Action Unit -> Hooks Unit
useTick interval action = useCommand (tick unit)
  where
  tick _ = Tea.after interval (action *> later tick)
  later next = Action \env -> runAction env (command (next unit))

-- | Run a command when the component starts.
useCommand :: Cmd (Action Unit) -> Hooks Unit
useCommand cmd = Hooks \env -> runAction env (command cmd)

-- | Run the action whenever the value changes, and once at the start.
-- |
-- |     useEffect (get selected) \i -> command (Tea.println ("selected " <> show i))
useEffect :: forall a. Eq a => Action a -> (a -> Action Unit) -> Hooks Unit
useEffect current action = do
  previous <- liftEffect (Ref.new Nothing)
  Hooks \env -> do
    let watcher = check previous
    Ref.modify_ (flip snoc watcher) env.watchers
    runAction env watcher
  where
  check previous = do
    value <- current
    before <- Ref.read previous # liftEffect
    when (before /= Just value) do
      Ref.write (Just value) previous # liftEffect
      action value

-- | Where an `Aff` has got to.
data RemoteData e a
  = Loading
  | Failure e
  | Success a

derive instance (Eq e, Eq a) => Eq (RemoteData e a)

-- | Run the `Aff` when the component starts and follow it.
useAsync :: forall e a. Aff (Either e a) -> Hooks (State (RemoteData e a))
useAsync aff = do
  state <- useState Loading
  useCommand (Tea.performAff (settle state <$> aff))
  pure state
  where
  settle state = case _ of
    Left failure -> set state (Failure failure)
    Right success -> set state (Success success)

type FocusRing =
  { focused :: State Int
  , next :: Action Unit
  , previous :: Action Unit
  }

-- | Which of `count` things has the focus. `next` and `previous` wrap around.
useFocusRing :: Int -> Hooks FocusRing
useFocusRing count = do
  focused <- useState 0
  pure
    { focused
    , next: modify focused \i -> (i + 1) `mod` count
    , previous: modify focused \i -> (i - 1 + count) `mod` count
    }

-- | Keep a component with an Elm-style `update` in state, and hand it every
-- | event. This is how the bubbles become hooks.
useModel :: forall c. c -> (Event (Action Unit) -> c -> c /\ Cmd (Action Unit)) -> Hooks (State c)
useModel initial update = do
  state <- useState initial
  useEvent \event -> do
    current <- get state
    let next /\ cmd = update event current
    set state next
    command cmd
  pure state

-- | The theme, from `runWithTheme`.
useTheme :: Hooks Theme
useTheme = Hooks \env -> pure env.theme

--------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------

quit :: Action Unit
quit = command Tea.quit

-- | Run a command. Its messages are actions, which run when they come back.
command :: Cmd (Action Unit) -> Action Unit
command cmd = Action \env -> Ref.modify_ (flip snoc cmd) env.outbox

--------------------------------------------------------------------------------
-- Running
--------------------------------------------------------------------------------

runComponent :: Component -> Effect Unit
runComponent = runWithTheme charmtonePantera

runWithTheme :: Theme -> Component -> Effect Unit
runWithTheme theme component = launchAff_ do
  started <- program theme component # liftEffect
  makeAff \done -> do
    _ <- Tea.start started { ended: done (Right unit), failed: error >>> Left >>> done }
    pure nonCanceler

-- | Start the component's hooks, for `Bubbletea.start` or `Bubbletea.Testing`.
program :: Theme -> Component -> Effect (Program (Action Unit))
program theme component = do
  env <- newEnv
  frame <- runHooks env component
  init <- drain env
  pure
    { init
    , update: \event -> do
        react env event
        drain env
    , view: runAction env frame
    }
  where
  newEnv = do
    outbox <- Ref.new []
    listeners <- Ref.new []
    watchers <- Ref.new []
    pure { outbox, listeners, watchers, theme }

  react env event = do
    case event of
      Message action -> runAction env action
      _ -> Ref.read env.listeners >>= traverseWith env event
    Ref.read env.watchers >>= \watchers -> for_ watchers (runAction env)

  traverseWith env event listeners = for_ listeners \listener -> runAction env (listener event)

  drain env = do
    cmds <- Ref.read env.outbox
    Ref.write [] env.outbox
    pure (Tea.batch cmds)
