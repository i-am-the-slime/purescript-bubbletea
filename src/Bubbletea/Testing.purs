-- | Run a program without a terminal: script the keys, then look at the last
-- | frame and the model.
-- |
-- |     result <- Test.run [ Type "kk", Press (key Enter) ] app # toAff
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

import Bubbletea (App, Event, Program, Running)
import Bubbletea as Tea
import Bubbletea.Hooks (class Root)
import Bubbletea.Hooks as Hooks
import Bubbletea.Key (Key)
import Bubbletea.Key as Key
import Bubbletea.Theme (charmtonePantera)
import Data.Foldable (for_)
import Data.String.CodeUnits (toCharArray)
import Data.Time.Duration (Milliseconds(..))
import Go.IO (IO, threadDelay)
import Go.IO.Chan (Polled(..), tryReceive)

-- | What the user does.
data Step
  = Press Key
  | Type String
  | ResizeTo Tea.Size
  | PasteText String
  | Wait Milliseconds

-- | The last frame, without colors, and whether the program quit by itself.
type Result model = { model :: model, frame :: String, quit :: Boolean }

-- | Run the program in an 80×24 window, step by step, then stop it if it
-- | hasn't quit, and wait for it to end.
run :: forall model msg. Array Step -> App model msg -> IO (Result model)
run steps app = Tea.startHeadless window app >>= drive steps

-- | Run a component without props or messages, or just its hooks.
runComponent :: forall root. Root root => Array Step -> root -> IO (Result Unit)
runComponent steps root = Hooks.program charmtonePantera root >>= runProgram steps

runProgram :: forall msg. Array Step -> Program msg -> IO (Result Unit)
runProgram steps program = Tea.startProgramHeadless window program >>= drive steps

window :: Tea.Size
window = { width: 80, height: 24 }

drive :: forall model. Array Step -> Running model -> IO (Result model)
drive steps running = do
  threadDelay settle
  for_ steps perform
  threadDelay settle
  quitByItself <- tryReceive (Tea.ended running) <#> (_ == Closed)
  frame <- Tea.lastFrame running
  unless quitByItself (Tea.stop running)
  model <- Tea.wait running
  pure { model, frame: Tea.stripAnsi frame, quit: quitByItself }
  where
  perform = case _ of
    Press pressed -> send (Tea.KeyPress pressed)
    Type text -> for_ (toCharArray text) \c -> send (Tea.KeyPress (Key.char c))
    ResizeTo size -> send (Tea.Resize size)
    PasteText text -> send (Tea.Paste text)
    Wait duration -> threadDelay duration
  send event = Tea.sendEvent running (event :: Event Unit) *> threadDelay settle

-- | How long a step waits for the program to catch up.
settle :: Milliseconds
settle = Milliseconds 30.0
