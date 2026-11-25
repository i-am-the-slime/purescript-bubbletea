module Test.Main where

import Prelude

import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Headless
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)
import Go.IO (toAff)
import Test.Spec (describe, it)
import Test.Spec.Assertions (shouldSatisfy)
import Test.Spec.Reporter.Console (consoleReporter)
import Test.Spec.Runner (defaultConfig, runSpec')
import Ticker.Proto.Ticker.V1.Ticker (Fill, Quote, Subscribe, Trade, ticker)
import TickerDashboard (dashboard)
import Yoga.Connect.Server (Host(..), Port(..), createServer, listen, serve)
import Yoga.OmIO.Strom (Strom)
import Yoga.OmIO.Strom as Strom

main :: Effect Unit
main = launchAff_ do
  runSpec' defaultConfig [ consoleReporter ] do
    describe "the ticker dashboard" do
      it "shows a row per symbol, with its price, average, sparkline and session range" do
        address <- startTicker [ acme 101.0, globex 48.5, acme 103.0, acme 102.0 ]
        frame <- frameAfter (Milliseconds 300.0) address
        frame `shouldSatisfy` contains (Pattern "ACME      102.00   ▲  100.00   ▁█▄")
        frame `shouldSatisfy` contains (Pattern "101.00 – 103.00")
        frame `shouldSatisfy` contains (Pattern "GLOBEX    48.50    ▼  50.00    ▄")
        frame `shouldSatisfy` contains (Pattern ("live from " <> address))

      it "says why it's reconnecting while the ticker is away" do
        frame <- frameAfter (Milliseconds 200.0) "http://127.0.0.1:1"
        frame `shouldSatisfy` contains (Pattern "reconnecting, unavailable")
  where
  acme price = { symbol: "ACME", price, average: 100.0 }
  globex price = { symbol: "GLOBEX", price, average: 50.0 }

frameAfter :: Milliseconds -> String -> Aff String
frameAfter wait address = Headless.runComponent [ Wait wait ] (dashboard address) # toAff <#> _.frame

-- | A ticker on a port of its own that sends the quotes, then keeps the call open.
startTicker :: Array Quote -> Aff String
startTicker quotes = toAff do
  server <- createServer # liftEffect
  serve ticker { watch, trade } server # liftEffect
  bound <- listen { host: Host "127.0.0.1", port: Port 0 } server
  pure ("http://127.0.0.1:" <> show (portNumber bound.port))
  where
  watch :: Subscribe -> Strom Unit () Quote
  watch _ = Strom.fromArray quotes <> quiet
  trade :: Strom Unit () Trade -> Strom Unit () Fill
  trade _ = Strom.empty
  quiet = Strom.every (Milliseconds 60000.0) # Strom.filterMap (const Nothing)
  portNumber (Port number) = number
