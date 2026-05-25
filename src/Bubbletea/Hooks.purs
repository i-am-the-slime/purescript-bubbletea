module Bubbletea.Hooks
  ( Component
  , Setter
  , HookMsg
  , useState
  , useKey
  , useCmd
  , useResize
  , runComponent
  , runComponentWith
  ) where

import Prelude

import Bubbletea (Cmd, NewProgramArgs, SystemMsg(..), ViewSpec, defaultOptions, newProgram, runProgram)
import Bubbletea as Tea
import Bubbletea.Key (Binding, Key, fromKeys)
import Bubbletea.Key as Key
import Control.Monad.State (State, get, modify_, runState)
import Data.Array (findMap, mapWithIndex, snoc, (!!))
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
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
  | UserHook (Cmd HookMsg)

-- | Render context — slots, the call-order index, and key bindings collected
-- | during this render.
type Ctx =
  { slots :: Array AnyVal
  , index :: Int
  , bindings :: Array { binding :: Binding, cmd :: Cmd HookMsg }
  , initCmds :: Array (Cmd HookMsg)
  , resizeHandlers :: Array ({ width :: Int, height :: Int } -> Cmd HookMsg)
  }

emptyCtx :: Ctx
emptyCtx = { slots: [], index: 0, bindings: [], initCmds: [], resizeHandlers: [] }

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

useState :: forall a. a -> Component (a /\ Setter a)
useState initial = Component do
  ctx <- get
  let i = ctx.index
  let value /\ slots' = case ctx.slots !! i of
        Just stored -> fromAny stored /\ ctx.slots
        Nothing -> initial /\ snoc ctx.slots (toAny initial)
  modify_ _ { slots = slots', index = i + 1 }
  pure (value /\ \v -> (pure (SetSlot i (toAny v)) :: Cmd HookMsg))

-- | Wire a list of keys to a Cmd. Recollected on every render — closures
-- | can safely reference state values captured during the render.
useKey :: Array Key -> Cmd HookMsg -> Component Unit
useKey ks cmd = Component do
  modify_ \c -> c { bindings = snoc c.bindings { binding: fromKeys ks, cmd } }

-- | Fire a Cmd once, after the first render.
useCmd :: Cmd HookMsg -> Component Unit
useCmd cmd = Component do
  modify_ \c -> c { initCmds = snoc c.initCmds cmd }

-- | Subscribe to terminal resize events. The handler runs every time the
-- | terminal changes size and the Cmd it returns is dispatched to the loop —
-- | typically `setSize newSize` from a `useState` cell.
useResize :: ({ width :: Int, height :: Int } -> Cmd HookMsg) -> Component Unit
useResize handler = Component do
  modify_ \c -> c { resizeHandlers = snoc c.resizeHandlers handler }

-- | Run a hook-based component with default program options.
runComponent :: Component ViewSpec -> Effect Unit
runComponent = runComponentWith defaultOptions

runComponentWith :: Tea.ProgramOptions -> Component ViewSpec -> Effect Unit
runComponentWith options component = do
  program <- newProgram (buildArgs options component)
  _ <- runProgram program
  pure unit

-- | Model = the slot vector. The component body is replayed on every
-- | render and on every event (to recollect key bindings against the fresh
-- | state).
type Model = Array AnyVal

renderComponent :: Component ViewSpec -> Model -> ViewSpec /\ Ctx
renderComponent (Component st) slots = runState st (emptyCtx { slots = slots })

buildArgs
  :: Tea.ProgramOptions
  -> Component ViewSpec
  -> NewProgramArgs Model HookMsg
buildArgs options component = do
  let _ /\ initCtx = renderComponent component []
  { init: initCtx.slots /\ Tea.batch initCtx.initCmds
  , update: updateModel
  , view: \slots ->
      let v /\ _ = renderComponent component slots
      in v
  , options
  }
  where
  updateModel :: Model -> Either SystemMsg HookMsg -> Model /\ Cmd HookMsg
  updateModel slots = case _ of
    Right (SetSlot i v) -> writeSlot i v slots /\ Tea.none
    Right (UserHook cmd) -> slots /\ cmd
    Left sys ->
      let _ /\ ctx = renderComponent component slots
      in slots /\ matchSystem sys ctx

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
