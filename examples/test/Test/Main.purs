module Test.Main where

import Prelude

import Bubbletea.Key (KeyCode(..), key)
import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Test
import Counter as Counter
import CrushMockup as CrushMockup
import Data.Identity (Identity(..))
import Data.Newtype (un)
import Data.String (Pattern(..), contains)
import Effect (Effect)
import Effect.Aff (launchAff_)
import Effect.Class (liftEffect)
import HooksCounter as HooksCounter
import MarkgrafStatic as MarkgrafStatic
import Test.Exit (exit)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Test.Spec.Reporter.Console (consoleReporter)
import Test.Spec.Runner (defaultConfig, evalSpecT)
import Test.Spec.Summary (successful)

main :: Effect Unit
main = launchAff_ do
  results <- un Identity (evalSpecT (defaultConfig { exit = false }) [ consoleReporter ] specs)
  unless (successful results) (exit 1 # liftEffect)

specs :: Spec Unit
specs = describe "examples" do
  it "Counter counts and quits" do
    result <- Test.run [ Type "kkk", Press (key Down), Type "q" ] Counter.app
    result.model.count `shouldEqual` 2
    result.frame `shouldSatisfy` contains (Pattern "Counter: 2")
    result.quit `shouldEqual` true

  it "Counter resets through a message" do
    result <- Test.run [ Type "kkr" ] Counter.app
    result.model.count `shouldEqual` 0

  it "HooksCounter counts and quits" do
    result <- Test.runComponent [ Press (key Up), Type "kk", Press (key Down), Type "q" ] HooksCounter.counter
    result.frame `shouldSatisfy` contains (Pattern "Counter: 2")
    result.quit `shouldEqual` true

  it "CrushMockup opens the models dialog and moves the selection" do
    result <- Test.runComponent [ ResizeTo { width: 120, height: 32 }, Type "m", Type "jj" ] CrushMockup.app
    result.frame `shouldSatisfy` contains (Pattern "Models")
    result.frame `shouldSatisfy` contains (Pattern "◆ gpt-5")
    result.quit `shouldEqual` false

  it "CrushMockup closes the dialog on enter and quits on q" do
    result <- Test.runComponent [ ResizeTo { width: 120, height: 32 }, Type "m", Press (key Enter), Type "q" ] CrushMockup.app
    result.frame `shouldSatisfy` (not <<< contains (Pattern "↑/↓ navigate"))
    result.quit `shouldEqual` true

  it "MarkgrafStatic draws the diagram in the middle of the screen" do
    result <- Test.runComponent [ ResizeTo { width: 100, height: 20 } ] MarkgrafStatic.app
    result.frame `shouldSatisfy` contains (Pattern "Client")
    result.frame `shouldSatisfy` contains (Pattern "Database")
    result.frame `shouldSatisfy` contains (Pattern "GET /user/42")
