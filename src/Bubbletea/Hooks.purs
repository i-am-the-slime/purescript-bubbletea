-- | Components with hooks: no model, no messages, no `update`.
-- |
-- |     counter :: Component Unit Void
-- |     counter = component \_ -> do
-- |       count <- useState 0
-- |       useKey [ Up ] (modify count (_ + 1))
-- |       useKey [ Char 'q' ] quit
-- |       render (get count <#> \n -> Tea.view ("Count: " <> show n))
-- |
-- | The hooks run once, when the component starts. `render` runs for every
-- | frame. Handlers run when their event comes and always see the latest
-- | state.
-- |
-- | A component takes props from its parent and tells it things with `emit`.
-- | Its messages are any type you like, usually a `data` sum:
-- |
-- |     data CounterMessage = Changed Int | Done
-- |
-- |     counter :: Component { start :: Int } CounterMessage
-- |     counter = component \{ props, emit } -> do
-- |       count <- useState =<< liftAction (props <#> _.start)
-- |       useKey [ Up ] (modify count (_ + 1) *> (get count >>= emit <<< Changed))
-- |       useKey [ Enter ] (emit Done)
-- |       render (get count <#> \n -> Tea.view ("Count: " <> show n))
-- |
-- |     -- in the parent
-- |     counterView <- mount counter { start: 3 } case _ of
-- |       Changed n -> set lastSeen n
-- |       Done -> quit
-- |
-- | Bubble Tea runs every handler and every frame on its own goroutine, one
-- | at a time, so state is plain `IORef`s. Commands run on other goroutines
-- | and come back as actions, which run on Bubble Tea's again.
module Bubbletea.Hooks
  ( Component
  , Self
  , component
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
  , mount
  , mountWith
  , mountEach
  , quit
  , command
  , class LiftIO
  , liftIO
  , liftAction
  , class Root
  , rootComponent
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
import Data.Array (any, drop, elem, index, length, mapWithIndex, take)
import Data.Either (Either(..))
import Data.Foldable (for_, traverse_)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds)
import Data.Traversable (for, traverse)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Class (class MonadEffect, liftEffect)
import Go.IO (launchIO_)
import Go.IO.IORef (IORef, modifyIORef, newIORef, readIORef, writeIORef)
import Go.IO.Internal (IO(..))

-- | A piece of UI with its own state: it gets `props` from its parent, tells
-- | it things with `emit`, and ends in what to show.
newtype Component props message = Component (Self props message -> Hooks (Action View))

-- | What a component gets from its parent: the latest props, and a way to
-- | send it a message.
type Self props message =
  { props :: Action props
  , emit :: message -> Action Unit
  }

component :: forall props message. (Self props message -> Hooks (Action View)) -> Component props message
component = Component

-- | Setting up a component: runs once, when it starts.
newtype Hooks a = Hooks (Env -> IO a)

-- | What happens on an event or a frame: read and change state, quit, run
-- | commands. (`data`, not `newtype`: Iris turns a newtype that its own
-- | argument mentions into a Go alias cycle, which Go can't compile.)
data Action a = Action (Env -> IO a)

-- | Where a component's hooks put their listeners. A child has a scope of its
-- | own, which its parent's scope hands every event to.
type Env =
  { outbox :: Outbox (Cmd (Action Unit))
  , scope :: Scope
  , theme :: Theme
  }

type Scope =
  { listeners :: Registry (Event (Action Unit) -> Action Unit)
  , watchers :: Registry (Action Unit)
  }

instance Functor Hooks where
  map f (Hooks run) = Hooks \env -> map f (run env)

instance Apply Hooks where
  apply = ap

instance Applicative Hooks where
  pure a = Hooks \_ -> pure a

instance Bind Hooks where
  bind (Hooks run) f = Hooks \env -> run env >>= f >>> runHooks env

instance Monad Hooks

-- | `liftEffect` takes a turn on the event loop; prefer `liftIO`.
instance MonadEffect Hooks where
  liftEffect effect = Hooks \_ -> liftEffect effect

instance Functor Action where
  map f (Action run) = Action \env -> map f (run env)

instance Apply Action where
  apply = ap

instance Applicative Action where
  pure a = Action \_ -> pure a

instance Bind Action where
  bind (Action run) f = Action \env -> run env >>= f >>> runAction env

instance Monad Action

-- | `liftEffect` takes a turn on the event loop; prefer `liftIO`.
instance MonadEffect Action where
  liftEffect effect = Action \_ -> liftEffect effect

instance Semigroup a => Semigroup (Action a) where
  append a b = append <$> a <*> b

instance Monoid a => Monoid (Action a) where
  mempty = pure mempty

-- | Run an `IO` action right here, on Bubble Tea's goroutine, while setting
-- | up or in an action. Keep it short: the UI waits for it. For anything
-- | slow, `command (Tea.perform …)`.
class LiftIO m where
  liftIO :: forall a. IO a -> m a

instance LiftIO Hooks where
  liftIO io = Hooks \_ -> io

instance LiftIO Action where
  liftIO io = Action \_ -> io

-- | Read state, or props, while setting up.
-- |
-- |     start <- liftAction (props <#> _.start)
liftAction :: forall a. Action a -> Hooks a
liftAction action = Hooks \env -> runAction env action

runHooks :: forall a. Env -> Hooks a -> IO a
runHooks env (Hooks run) = run env

runAction :: forall a. Env -> Action a -> IO a
runAction env (Action run) = run env

-- | What to show, every frame. The last of a component's hooks.
render :: Action View -> Hooks (Action View)
render = pure

--------------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------------

-- | A piece of state.
newtype State a = State (IORef a)

useState :: forall a. a -> Hooks (State a)
useState initial = Hooks \_ -> newIORef initial <#> State

get :: forall a. State a -> Action a
get (State ref) = liftIO (readIORef ref)

set :: forall a. State a -> a -> Action Unit
set (State ref) value = liftIO (writeIORef ref value)

modify :: forall a. State a -> (a -> a) -> Action Unit
modify (State ref) f = liftIO (modifyIORef ref f)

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
useEvent listener = Hooks \env -> register env.scope.listeners listener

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

-- | Run the action again and again, a while apart, until the program ends.
useTick :: Milliseconds -> Action Unit -> Hooks Unit
useTick interval action = useCommand (tick unit)
  where
  tick _ = Tea.after interval (action *> later tick)
  later next = Action \env -> runAction env (command (next unit))

-- | Run a command when the component starts.
useCommand :: Cmd (Action Unit) -> Hooks Unit
useCommand cmd = liftAction (command cmd)

-- | Run the action whenever the value changes, and once at the start.
-- |
-- |     useEffect (get selected) \i -> command (Tea.println ("selected " <> show i))
useEffect :: forall a. Eq a => Action a -> (a -> Action Unit) -> Hooks Unit
useEffect current action = do
  previous <- useState Nothing
  watch (check previous)
  liftAction (check previous)
  where
  check previous = do
    value <- current
    before <- get previous
    when (before /= Just value) do
      set previous (Just value)
      action value

watch :: Action Unit -> Hooks Unit
watch watcher = Hooks \env -> register env.scope.watchers watcher

-- | Where an `IO` action has got to.
data RemoteData e a
  = Loading
  | Failure e
  | Success a

derive instance (Eq e, Eq a) => Eq (RemoteData e a)

-- | Run the action on a goroutine of its own when the component starts, and
-- | follow it.
useAsync :: forall e a. IO (Either e a) -> Hooks (State (RemoteData e a))
useAsync io = do
  state <- useState Loading
  useCommand (Tea.perform (io <#> settle state))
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
-- Children
--------------------------------------------------------------------------------

-- | Start a child component with these props, and handle what it emits. You
-- | get what it shows, for your own `render`. It keeps its own state.
mount :: forall props message. Component props message -> props -> (message -> Action Unit) -> Hooks (Action View)
mount child props = mountWith child (pure props)

-- | `mount`, with props the child reads afresh whenever it looks, such as
-- | from your state.
-- |
-- |     mountWith counter (get start <#> { start: _ }) handle
mountWith :: forall props message. Component props message -> Action props -> (message -> Action Unit) -> Hooks (Action View)
mountWith child props handle = Hooks \env -> do
  initial <- runAction env props
  started <- start env child initial (props <#> Just) handle
  register env.scope.listeners (dispatchTo started)
  register env.scope.watchers (watchersOf started)
  pure started.view

-- | One child for each of the props, by position: the first child always
-- | gets the first props. Children come and go as the array grows and
-- | shrinks; the handler learns which one spoke.
-- |
-- |     items <- mountEach todoItem (get todos <#> map { todo: _ }) \i -> case _ of
-- |       Toggle -> modify todos (toggle i)
-- |       Delete -> modify todos (deleteAt i)
mountEach
  :: forall props message
   . Component props message
  -> Action (Array props)
  -> (Int -> message -> Action Unit)
  -> Hooks (Action (Array View))
mountEach child allProps handle = Hooks \env -> do
  children <- newIORef []
  reconcile env children
  register env.scope.listeners \event -> eachChild children (dispatchTo <@> event)
  register env.scope.watchers (liftIO (reconcile env children) *> eachChild children watchersOf)
  pure (liftIO (readIORef children) >>= traverse _.view)
  where
  eachChild children f = liftIO (readIORef children) >>= traverse_ f

  reconcile env children = do
    wanted <- runAction env allProps
    current <- readIORef children
    added <- for (newcomers (length current) wanted) \(i /\ props) -> start env child props (propsAt i) (handle i)
    writeIORef children (take (length wanted) current <> added)

  newcomers already wanted = drop already (mapWithIndex (/\) wanted)

  propsAt i = allProps <#> flip index i

-- | A running child: what it shows, and how its parent reaches its hooks.
type Child = { view :: Action View, scope :: Scope }

-- | Start the child in a scope of its own. When its props are gone, as past
-- | the end of a shrinking `mountEach`, it keeps the last it saw.
start
  :: forall props message
   . Env
  -> Component props message
  -> props
  -> Action (Maybe props)
  -> (message -> Action Unit)
  -> IO Child
start env (Component setup) initial source handle = do
  scope <- newScope
  latest <- newIORef initial
  view <- runHooks (env { scope = scope }) (setup { props: freshest latest, emit: handle })
  pure { view, scope }
  where
  freshest latest = source >>= case _ of
    Just props -> liftIO (writeIORef latest props) $> props
    Nothing -> liftIO (readIORef latest)

newScope :: IO Scope
newScope = do
  listeners <- newRegistry
  watchers <- newRegistry
  pure { listeners, watchers }

dispatchTo :: Child -> Event (Action Unit) -> Action Unit
dispatchTo child event = Action \env -> dispatch (env { scope = child.scope }) event

watchersOf :: Child -> Action Unit
watchersOf child = Action \env -> runWatchers (env { scope = child.scope })

dispatch :: Env -> Event (Action Unit) -> IO Unit
dispatch env event = registered env.scope.listeners >>= traverse_ \listener -> runAction env (listener event)

runWatchers :: Env -> IO Unit
runWatchers env = registered env.scope.watchers >>= traverse_ (runAction env)

-- | What a scope's hooks registered, in order.
foreign import data Registry :: Type -> Type

newRegistry :: forall a. IO (Registry a)
newRegistry = IO newRegistryImpl

foreign import newRegistryImpl :: forall a. Effect (Registry a)

register :: forall a. Registry a -> a -> IO Unit
register registry item = IO (registerImpl registry item)

foreign import registerImpl :: forall a. Registry a -> a -> Effect Unit

registered :: forall a. Registry a -> IO (Array a)
registered registry = IO (registeredImpl registry)

foreign import registeredImpl :: forall a. Registry a -> Effect (Array a)

--------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------

quit :: Action Unit
quit = command Tea.quit

-- | Run a command. Its messages are actions, which run when they come back.
command :: Cmd (Action Unit) -> Action Unit
command cmd = Action \env -> push env.outbox cmd

-- | The commands actions run, until the program drains them.
foreign import data Outbox :: Type -> Type

newOutbox :: forall a. IO (Outbox a)
newOutbox = IO newOutboxImpl

foreign import newOutboxImpl :: forall a. Effect (Outbox a)

push :: forall a. Outbox a -> a -> IO Unit
push outbox item = IO (pushImpl outbox item)

foreign import pushImpl :: forall a. Outbox a -> a -> Effect Unit

drainOutbox :: forall a. Outbox a -> IO (Array a)
drainOutbox outbox = IO (drainImpl outbox)

foreign import drainImpl :: forall a. Outbox a -> Effect (Array a)

--------------------------------------------------------------------------------
-- Running
--------------------------------------------------------------------------------

-- | What runs as a whole program: a component without props or messages, or
-- | just the hooks of one.
class Root root where
  rootComponent :: root -> Component Unit Void

instance Root (Component Unit Void) where
  rootComponent = identity

instance Root (Hooks (Action View)) where
  rootComponent hooks = component \_ -> hooks

runComponent :: forall root. Root root => root -> Effect Unit
runComponent = runWithTheme charmtonePantera

runWithTheme :: forall root. Root root => Theme -> root -> Effect Unit
runWithTheme theme root = launchIO_ do
  started <- program theme root
  Tea.startProgram started >>= Tea.wait

-- | Start the component's hooks, for `Bubbletea.startProgram` or
-- | `Bubbletea.Testing`.
program :: forall root. Root root => Theme -> root -> IO (Program (Action Unit))
program theme root = do
  env <- newEnv
  frame <- runHooks env (setup (rootComponent root))
  init <- drain env
  pure
    { init
    , update: \event -> react env event *> drain env
    , view: runAction env frame
    }
  where
  setup (Component hooks) = hooks { props: pure unit, emit: absurd }

  newEnv = do
    outbox <- newOutbox
    scope <- newScope
    pure { outbox, scope, theme }

  react env = case _ of
    Message action -> runAction env action *> runWatchers env
    event -> dispatch env event *> runWatchers env

  drain env = drainOutbox env.outbox <#> Tea.batch
