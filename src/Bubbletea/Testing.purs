-- | Run a program without a terminal: script the keys, then look at the last
-- | frame and the model.
-- |
-- |     result <- Test.run [ Type "kk", Press (key Enter) ] app
-- |     result.frame `shouldContain` "Count: 2"
module Bubbletea.Testing
  ( Step(..)
  , Result
  , run
  , runComponent
  , runProgram
  , settle
  ) where

import Prelude

import Bubbletea (App, Event, Program, Size, startHeadless)
import Bubbletea as Tea
import Bubbletea.Hooks (Component)
import Bubbletea.Hooks as Hooks
import Bubbletea.Key (Key)
import Bubbletea.Key as Key
import Bubbletea.Theme (charmtonePantera)
import Data.Either (Either(..))
import Data.Foldable (for_)
import Data.Maybe (isJust)
import Data.String.CodeUnits (toCharArray)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (fst, snd)
import Data.Tuple.Nested ((/\))
import Effect.Aff (Aff, delay, throwError)
import Effect.Aff.AVar as AVar
import Effect.AVar as EffectAVar
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Effect.Ref as Ref

-- | What the user does.
data Step
  = Press Key
  | Type String
  | ResizeTo Size
  | PasteText String
  | Wait Milliseconds

-- | The last frame, without colors, and whether the program quit by itself.
type Result model = { model :: model, frame :: String, quit :: Boolean }

-- | Run the program in an 80×24 window, step by step.
run :: forall model msg. Array Step -> App model msg -> Aff (Result model)
run steps app = do
  current <- Ref.new (fst app.init) # liftEffect
  outcome <- runProgram steps (programOf current)
  model <- Ref.read current # liftEffect
  pure { model, frame: outcome.frame, quit: outcome.quit }
  where
  programOf current =
    { init: snd app.init
    , update: \event -> do
        model <- Ref.read current
        let next /\ cmd = app.update event model
        Ref.write next current
        pure cmd
    , view: app.view <$> Ref.read current
    }

runComponent :: Array Step -> Component -> Aff (Result Unit)
runComponent steps component = do
  started <- Hooks.program charmtonePantera component # liftEffect
  runProgram steps started

runProgram :: forall msg. Array Step -> Program msg -> Aff (Result Unit)
runProgram steps program = do
  stopped <- AVar.empty
  running <- startHeadless { width: 80, height: 24 } program
    { ended: void (EffectAVar.tryPut (Right unit) stopped)
    , failed: \reason -> void (EffectAVar.tryPut (Left reason) stopped)
    } # liftEffect
  delay settle
  for_ steps (perform running)
  delay settle
  quitByItself <- isJust <$> AVar.tryRead stopped
  frame <- Tea.lastFrame running # liftEffect
  unless quitByItself (Tea.stop running # liftEffect)
  AVar.take stopped >>= case _ of
    Left reason -> throwError (error reason)
    Right _ -> pure { model: unit, frame: Tea.stripAnsi frame, quit: quitByItself }
  where
  perform running = case _ of
    Press pressed -> send running (Tea.KeyPress pressed)
    Type text -> for_ (toCharArray text) \c -> send running (Tea.KeyPress (Key.char c))
    ResizeTo size -> send running (Tea.Resize size)
    PasteText text -> send running (Tea.Paste text)
    Wait duration -> delay duration
  send running event = do
    Tea.sendEvent running (event :: Event Unit) # liftEffect
    delay settle

-- | How long a step waits for the program to catch up.
settle :: Milliseconds
settle = Milliseconds 30.0
