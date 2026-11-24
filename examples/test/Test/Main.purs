module Test.Main where

import Prelude

import Bubbletea.Key (KeyCode(..), key)
import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Headless
import Test.Testing as Testing
import Counter as Counter
import CrushMockup as CrushMockup
import Deploy (Status(..))
import Deploy as Deploy
import Data.Identity (Identity(..))
import Data.Array (all)
import Data.Maybe (Maybe(..))
import Data.Newtype (un)
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (sequence)
import Effect (Effect)
import Effect.Aff (launchAff_)
import Effect.Class (liftEffect)
import Go.IO (IO, threadDelay, toAff)
import Test.Goroutines (goroutines)
import HooksCounter as HooksCounter
import MarkgrafStatic as MarkgrafStatic
import Test.Exit (exit)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Test.Spec.Reporter.Console (consoleReporter)
import Test.Spec.Runner (defaultConfig, evalSpecT)
import Signup as Signup
import Test.Spec.Summary (successful)
import Todo as Todo

main :: Effect Unit
main = launchAff_ do
  results <- un Identity (evalSpecT (defaultConfig { exit = false, timeout = Just (Milliseconds 10000.0) }) [ consoleReporter ] specs)
  unless (successful results) (exit 1 # liftEffect)

specs :: Spec Unit
specs = describe "examples" do
  it "counts and quits" do
    result <- Testing.run [ Press (key Up), Press (key Up), Press (key Up), Press (key Down), Type "q" ] Counter.app
    result.model.count `shouldEqual` 2
    result.frame `shouldSatisfy` contains (Pattern "Counter: 2")
    result.quit `shouldEqual` true

  it "Counter resets through a message" do
    result <- Testing.run [ Press (key Up), Type "r" ] Counter.app
    result.model.count `shouldEqual` 0

  it "HooksCounter counts and quits" do
    result <- Testing.runComponent [ Press (key Up), Type "kk", Press (key Down), Type "q" ] HooksCounter.counter
    result.frame `shouldSatisfy` contains (Pattern "Counter: 2")
    result.quit `shouldEqual` true

  it "CrushMockup opens the models dialog and moves the selection" do
    result <- Testing.runComponent [ ResizeTo { width: 120, height: 32 }, Type "m", Type "jj" ] CrushMockup.app
    result.frame `shouldSatisfy` contains (Pattern "Models")
    result.frame `shouldSatisfy` contains (Pattern "◆ gpt-5")
    result.quit `shouldEqual` false

  it "CrushMockup closes the dialog on enter and quits on q" do
    result <- Testing.runComponent [ ResizeTo { width: 120, height: 32 }, Type "m", Press (key Enter), Type "q" ] CrushMockup.app
    result.frame `shouldSatisfy` (not <<< contains (Pattern "↑/↓ navigate"))
    result.quit `shouldEqual` true

  it "MarkgrafStatic draws the diagram in the middle of the screen" do
    result <- Testing.runComponent [ ResizeTo { width: 100, height: 20 } ] MarkgrafStatic.app
    result.frame `shouldSatisfy` contains (Pattern "Client")
    result.frame `shouldSatisfy` contains (Pattern "Database")
    result.frame `shouldSatisfy` contains (Pattern "GET /user/42")

  it "Todo adds an item without the keys leaking into the list" do
    result <- Testing.runComponent [ Type "a", Type "Buy quinces", Press (key Enter) ] Todo.app
    result.frame `shouldSatisfy` contains (Pattern "[ ] Buy quinces")
    result.frame `shouldSatisfy` contains (Pattern "1 of 4 done")
    result.quit `shouldEqual` false

  it "Todo toggles, deletes and clears" do
    result <- Testing.runComponent [ Type "jx", Type "j", Type "d", Type "c" ] Todo.app
    result.frame `shouldSatisfy` (not <<< contains (Pattern "Write the README"))
    result.frame `shouldSatisfy` (not <<< contains (Pattern "Ship it"))
    result.frame `shouldSatisfy` contains (Pattern "Nothing to do")

  it "Todo cancels adding with esc and quits with q" do
    result <- Testing.runComponent [ Type "a", Type "nope", Press (key Esc), Type "q" ] Todo.app
    result.frame `shouldSatisfy` (not <<< contains (Pattern "nope"))
    result.quit `shouldEqual` true

  it "Deploy runs its tasks one after another and fills the bar" do
    result <- Testing.run [ Wait (Milliseconds 3200.0) ] Deploy.app
    result.model.tasks `shouldSatisfy` all (\task -> task.status == Finished)
    result.frame `shouldSatisfy` contains (Pattern "100%")
    result.frame `shouldSatisfy` contains (Pattern "Deployed.")

  it "Deploy shows progress while it works" do
    result <- Testing.run [ Wait (Milliseconds 900.0) ] Deploy.app
    result.frame `shouldSatisfy` contains (Pattern "✓ Compile PureScript to Go")
    result.frame `shouldSatisfy` (not <<< contains (Pattern "Deployed."))

  it "Signup asks page by page and welcomes you in Markdown" do
    result <- Testing.runComponent
      [ Type "Ada", Press (key Enter), Type "ada@example.com", Press (key Enter)
      , Press (key Down), Press (key Enter)
      , Press (key Space), Press (key Down), Press (key Space), Press (key Enter)
      , Type "y"
      ]
      Signup.app
    result.frame `shouldSatisfy` contains (Pattern "Hi Ada!")
    result.frame `shouldSatisfy` contains (Pattern "Team")
    result.frame `shouldSatisfy` contains (Pattern "CLIs")
    result.frame `shouldSatisfy` contains (Pattern "Terms accepted")

  it "Todo's rows toggle themselves only while selected" do
    result <- Testing.runComponent [ Type "x", Type "j", Type "jx" ] Todo.app
    result.frame `shouldSatisfy` contains (Pattern "[ ] Port the bindings to Iris")
    result.frame `shouldSatisfy` contains (Pattern "[ ] Write the README")
    result.frame `shouldSatisfy` contains (Pattern "[x] Ship it")

  it "every example quits on its key, mid-work, and leaves no goroutines behind once Bubbles' own Go ticks have fired" do
    outcomes <- toAff do
      before <- goroutines
      quits <- sequence
        [ quitting (Headless.run [ Type "q" ] Counter.app)
        , quitting (Headless.runComponent [ Type "q" ] HooksCounter.counter)
        , quitting (Headless.run [ Wait (Milliseconds 100.0), Type "q" ] Deploy.app)
        , quitting (Headless.runComponent [ Type "q" ] Todo.app)
        , quitting (Headless.runComponent [ Type "q" ] CrushMockup.app)
        , quitting (Headless.runComponent [ Type "q" ] MarkgrafStatic.app)
        , quitting (Headless.runComponent [ Press (key Esc) ] Signup.app)
        ]
      threadDelay (Milliseconds 1000.0)
      after <- goroutines
      pure { quits, leftOver: after - before }
    outcomes.quits `shouldEqual` [ true, true, true, true, true, true, true ]
    outcomes.leftOver `shouldSatisfy` (_ <= 0)

  it "Signup checks the email before moving on" do
    result <- Testing.runComponent [ Type "Ada", Press (key Enter), Type "nope", Press (key Enter) ] Signup.app
    result.frame `shouldSatisfy` contains (Pattern "that doesn't look like an email")

quitting :: forall model. IO (Headless.Result model) -> IO Boolean
quitting run = run <#> _.quit
