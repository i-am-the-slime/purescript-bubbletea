module Bubbletea.Hooks
  ( Component
  , Setter
  , Modifier
  , HookMsg
  , useState
  , useStateM
  , useKey
  , useCmd
  , useChild
  , useEffect
  , useEffectOnce
  , useResize
  , useTheme
  , usePrevious
  , useTick
  , useFocusRing
  , useAsync
  , RemoteData(..)
  , ChildHandle
  , runComponent
  , runComponentWith
  , runWithTheme
  ) where

import Prelude

import Bubbletea (Cmd, NewProgramArgs, SystemMsg(..), ViewSpec, defaultOptions, newProgram, runProgram)
import Bubbletea as Tea
import Bubbletea.Hookable (class Hookable, hookHandleSystem, hookUpdate)
import Bubbletea.Key (Binding, Key, fromKeys)
import Bubbletea.Theme (Theme, charmtonePantera)
import Bubbletea.Key as Key
import Control.Monad.State (State, get, modify_, runState)
import Data.Array (findMap, mapWithIndex, snoc, (!!))
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested (type (/\), (/\))
import Data.Time.Duration (Milliseconds)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Unsafe (unsafePerformEffect)
import Unsafe.Coerce (unsafeCoerce)

-- Each slot stores a state cell, type-erased. Hooks must be invoked in the
-- same order every render — the slot index comes from call order, React-style.
foreign import data AnyVal :: Type

toAny :: forall a. a -> AnyVal
toAny = unsafeCoerce

fromAny :: forall a. AnyVal -> a
fromAny = unsafeCoerce

-- | The message type flowing through the underlying TEA loop. Users build
-- | values via `Setter` (returned from `useState`) or `useCmd`.
data HookMsg
  = SetSlot Int AnyVal
  | ModifySlot Int (AnyVal -> AnyVal)
  | UserHook (Cmd HookMsg)
  | ChildMsg Int AnyVal

-- | Render context — slots, the call-order index, and key bindings collected
-- | during this render.
type Ctx =
  { slots :: Array AnyVal
  , index :: Int
  , bindings :: Array { binding :: Binding, cmd :: Cmd HookMsg }
  , initCmds :: Array (Cmd HookMsg)
  , effectCmds :: Array (Cmd HookMsg)
  , resizeHandlers :: Array ({ width :: Int, height :: Int } -> Cmd HookMsg)
  , theme :: Theme
  , children :: Array
      { idx :: Int
      , dispatch :: AnyVal -> AnyVal -> AnyVal /\ Cmd HookMsg
      , forwardSystem :: SystemMsg -> AnyVal -> AnyVal /\ Cmd HookMsg
      }
  }

emptyCtx :: Ctx
emptyCtx =
  { slots: []
  , index: 0
  , bindings: []
  , initCmds: []
  , effectCmds: []
  , resizeHandlers: []
  , theme: charmtonePantera
  , children: []
  }

-- | A component is a deterministic computation that produces a `ViewSpec`
-- | from the current slot vector.
newtype Component a = Component (State Ctx a)

derive newtype instance Functor Component
derive newtype instance Apply Component
derive newtype instance Applicative Component
derive newtype instance Bind Component
derive newtype instance Monad Component

-- | The callback returned alongside the current value from `useState`. Call
-- | it to enqueue a state update — the next render sees the new value.
type Setter a = a -> Cmd HookMsg

-- | The functional sibling of `Setter`. Dispatches a slot update that reads
-- | the *current* slot value at handling time and applies `f` to it. Required
-- | whenever the setter is called from a closure that outlives the render in
-- | which it was constructed — most importantly the cmd registered by
-- | `useTick`, which is captured once on first render. `set (value + 1)`
-- | would always send `1`; `modify (\n -> n + 1)` is closure-stale-safe.
type Modifier a = (a -> a) -> Cmd HookMsg

useState :: forall a. a -> Component (a /\ Setter a)
useState initial = Component do
  ctx <- get
  let i = ctx.index
  let value /\ slots' = case ctx.slots !! i of
        Just stored -> fromAny stored /\ ctx.slots
        Nothing -> initial /\ snoc ctx.slots (toAny initial)
  modify_ _ { slots = slots', index = i + 1 }
  pure (value /\ \v -> (pure (SetSlot i (toAny v)) :: Cmd HookMsg))

-- | Like `useState`, but also returns a `modify` that applies a function to
-- | the current slot value when handled. Use this when the setter lives
-- | inside a long-lived cmd (`useTick`, `useEffectOnce`, async callbacks).
useStateM :: forall a. a -> Component { value :: a, set :: Setter a, modify :: Modifier a }
useStateM initial = Component do
  ctx <- get
  let i = ctx.index
  let value /\ slots' = case ctx.slots !! i of
        Just stored -> fromAny stored /\ ctx.slots
        Nothing -> initial /\ snoc ctx.slots (toAny initial)
  modify_ _ { slots = slots', index = i + 1 }
  pure
    { value
    , set: \v -> pure (SetSlot i (toAny v))
    , modify: \f -> pure (ModifySlot i (\a -> toAny (f (fromAny a))))
    }

-- | Wire a list of keys to a Cmd. Recollected on every render — closures
-- | can safely reference state values captured during the render.
useKey :: Array Key -> Cmd HookMsg -> Component Unit
useKey ks cmd = Component do
  modify_ \c -> c { bindings = snoc c.bindings { binding: fromKeys ks, cmd } }

-- | Fire a Cmd once, after the first render.
useCmd :: Cmd HookMsg -> Component Unit
useCmd cmd = Component do
  modify_ \c -> c { initCmds = snoc c.initCmds cmd }

-- | Alias for `useCmd` — reads better at call sites that care about the
-- | "fires once on mount" intent.
useEffectOnce :: Cmd HookMsg -> Component Unit
useEffectOnce = useCmd

-- | Re-fire `mkCmd dep` whenever `dep` changes between renders. The slot
-- | stores the previous dep so equality decides whether to dispatch.
-- | First render always fires (no prior to compare against).
useEffect :: forall a. Eq a => a -> (a -> Cmd HookMsg) -> Component Unit
useEffect dep mkCmd = Component do
  ctx <- get
  let i = ctx.index
  let unchanged = case ctx.slots !! i of
        Just stored -> fromAny stored == dep
        Nothing -> false
  let slots' = case ctx.slots !! i of
        Just _ -> writeAt i (toAny dep) ctx.slots
        Nothing -> snoc ctx.slots (toAny dep)
  let effectCmds' = if unchanged then ctx.effectCmds else snoc ctx.effectCmds (mkCmd dep)
  modify_ _ { slots = slots', index = i + 1, effectCmds = effectCmds' }
  where
  writeAt i v = mapWithIndex \j x -> if j == i then v else x

-- | Handle returned from `useChild`: read the current child state, or push
-- | an updated one back into the slot via `set`.
type ChildHandle c =
  { handle :: c
  , set :: c -> Cmd HookMsg
  }

-- | Mount a bubble component. The first render runs `mkChild` (typically
-- | `TextInput.new {...}`) to allocate the underlying state; subsequent
-- | renders read it back from the slot. Child Cmds and `SystemMsg`s are
-- | routed through the bubble's `Hookable` instance automatically.
useChild
  :: forall c m
   . Hookable c m
  => Effect c
  -> Component (ChildHandle c)
useChild mkChild = Component do
  ctx <- get
  let i = ctx.index
  let child = case ctx.slots !! i of
        Just stored -> fromAny stored
        Nothing -> unsafePerformEffect mkChild
  let slots' = case ctx.slots !! i of
        Just _ -> ctx.slots
        Nothing -> snoc ctx.slots (toAny child)
  let dispatcher =
        { idx: i
        , dispatch: \msgAny stateAny ->
            let c /\ cmd = hookUpdate (fromAny msgAny :: m) (fromAny stateAny :: c)
            in toAny c /\ wrapChildCmd i cmd
        , forwardSystem: \sys stateAny ->
            let c /\ cmd = hookHandleSystem sys (fromAny stateAny :: c)
            in toAny c /\ wrapChildCmd i cmd
        }
  modify_ _
    { slots = slots'
    , index = i + 1
    , children = snoc ctx.children dispatcher
    }
  pure { handle: child, set: \c -> pure (SetSlot i (toAny c)) }

-- A child's outgoing Cmd, retagged so the runtime can route it back.
wrapChildCmd :: forall m. Int -> Cmd m -> Cmd HookMsg
wrapChildCmd i = map (\m -> ChildMsg i (toAny m))

-- | Subscribe to terminal resize events. The handler runs every time the
-- | terminal changes size and the Cmd it returns is dispatched to the loop —
-- | typically `setSize newSize` from a `useState` cell.
useResize :: ({ width :: Int, height :: Int } -> Cmd HookMsg) -> Component Unit
useResize handler = Component do
  modify_ \c -> c { resizeHandlers = snoc c.resizeHandlers handler }

-- | Read the ambient theme. Defaults to `charmtonePantera`; swap at the root
-- | via `runWithTheme`.
useTheme :: Component Theme
useTheme = Component (_.theme <$> get)

-- | The value from the previous render. `Nothing` on the first render.
-- | Use for change-detection without mirroring state into a second cell.
usePrevious :: forall a. a -> Component (Maybe a)
usePrevious current = Component do
  ctx <- get
  let i = ctx.index
  let prev = (fromAny :: AnyVal -> a) <$> (ctx.slots !! i)
  let slots' = case ctx.slots !! i of
        Just _ -> mapWithIndex (\j x -> if j == i then toAny current else x) ctx.slots
        Nothing -> snoc ctx.slots (toAny current)
  modify_ _ { slots = slots', index = i + 1 }
  pure prev

-- | Dispatch a Cmd on a periodic interval. Fires until the program exits.
useTick :: Milliseconds -> Cmd HookMsg -> Component Unit
useTick interval cmd = useCmd (Tea.every interval (pure (UserHook cmd)))

-- | A rotating focus index across `count` slots. Wrap-around on next/prev.
useFocusRing
  :: Int
  -> Component
       { focused :: Int
       , next :: Cmd HookMsg
       , prev :: Cmd HookMsg
       , set :: Int -> Cmd HookMsg
       }
useFocusRing count = do
  focused /\ setFocused <- useState 0
  pure
    { focused
    , next: setFocused (mod (focused + 1) count)
    , prev: setFocused (mod (focused - 1 + count) count)
    , set: setFocused
    }

-- | Result of an async load: starts `Loading`, settles to `Failure e` or
-- | `Success a`. `NotAsked` is provided for stores that pre-init.
data RemoteData e a
  = NotAsked
  | Loading
  | Failure e
  | Success a

-- | Fire an `Aff` once on mount. The hook re-renders with `Loading`,
-- | then with `Failure` or `Success` when the Aff settles.
useAsync :: forall e a. Aff (Either e a) -> Component (RemoteData e a)
useAsync aff = do
  state /\ setState <- useState (Loading :: RemoteData e a)
  useCmd $ Tea.execAff do
    result <- aff
    pure $ UserHook case result of
      Left e -> setState (Failure e)
      Right a -> setState (Success a)
  pure state

-- | Run a hook-based component with default program options.
runComponent :: Component ViewSpec -> Effect Unit
runComponent = runComponentWith defaultOptions

runComponentWith :: Tea.ProgramOptions -> Component ViewSpec -> Effect Unit
runComponentWith options = runWith options charmtonePantera

-- | Run with an explicit theme injected into every render's `useTheme`.
runWithTheme :: Theme -> Component ViewSpec -> Effect Unit
runWithTheme = runWith defaultOptions

runWith :: Tea.ProgramOptions -> Theme -> Component ViewSpec -> Effect Unit
runWith options theme component = do
  program <- newProgram (buildArgs options theme component)
  _ <- runProgram program
  pure unit

-- | Model = the slot vector. The component body is replayed on every
-- | render and on every event (to recollect key bindings against the fresh
-- | state).
type Model = Array AnyVal

renderComponent :: Theme -> Component ViewSpec -> Model -> ViewSpec /\ Ctx
renderComponent theme (Component st) slots = runState st (emptyCtx { slots = slots, theme = theme })

buildArgs
  :: Tea.ProgramOptions
  -> Theme
  -> Component ViewSpec
  -> NewProgramArgs Model HookMsg
buildArgs options theme component = do
  let _ /\ initCtx = renderComponent theme component []
  { init: initCtx.slots /\ Tea.batch (initCtx.initCmds <> initCtx.effectCmds)
  , update: updateModel
  , view: \slots ->
      let v /\ _ = renderComponent theme component slots
      in v
  , options
  }
  where
  updateModel :: Model -> Either SystemMsg HookMsg -> Model /\ Cmd HookMsg
  updateModel slots = case _ of
    Right (SetSlot i v) ->
      let slots1 = writeSlot i v slots
          _ /\ ctx = renderComponent theme component slots1
      in ctx.slots /\ Tea.batch ctx.effectCmds
    Right (ModifySlot i f) ->
      let slots1 = case slots !! i of
            Just stored -> writeSlot i (f stored) slots
            Nothing -> slots
          _ /\ ctx = renderComponent theme component slots1
      in ctx.slots /\ Tea.batch ctx.effectCmds
    Right (UserHook cmd) -> slots /\ cmd
    Right (ChildMsg i raw) ->
      let _ /\ ctx = renderComponent theme component slots
      in case findMap (\d -> if d.idx == i then Just d else Nothing) ctx.children of
        Nothing -> slots /\ Tea.none
        Just d ->
          case slots !! i of
            Nothing -> slots /\ Tea.none
            Just stateAny ->
              let newState /\ cmd = d.dispatch raw stateAny
              in writeSlot i newState slots /\ cmd
    Left sys ->
      let _ /\ ctx = renderComponent theme component slots
          childResults = ctx.children # map \d -> case slots !! d.idx of
            Nothing -> { idx: d.idx, state: Nothing, cmd: Tea.none }
            Just stateAny ->
              let s /\ c = d.forwardSystem sys stateAny
              in { idx: d.idx, state: Just s, cmd: c }
          slotsAfter = foldlChildren childResults slots
          childCmds = map _.cmd childResults
      in slotsAfter /\ Tea.batch (childCmds <> snoc ctx.effectCmds (matchSystem sys ctx))

  foldlChildren
    :: Array { idx :: Int, state :: Maybe AnyVal, cmd :: Cmd HookMsg }
    -> Model
    -> Model
  foldlChildren rs m0 = mapWithIndex
    (\j v -> case findMap (\r -> if r.idx == j then r.state else Nothing) rs of
        Just newV -> newV
        Nothing -> v)
    m0

  matchSystem :: SystemMsg -> Ctx -> Cmd HookMsg
  matchSystem sys ctx = case sys of
    KeyPress key -> case findMap (matchBinding key) ctx.bindings of
      Just cmd -> cmd
      Nothing -> Tea.none
    Resize size -> Tea.batch (map (\h -> h size) ctx.resizeHandlers)
    _ -> Tea.none

  matchBinding key kb
    | Key.matches kb.binding key = Just kb.cmd
    | otherwise = Nothing

  writeSlot :: Int -> AnyVal -> Model -> Model
  writeSlot i v = mapWithIndex \j x -> if j == i then v else x
