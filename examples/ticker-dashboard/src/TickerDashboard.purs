-- | Live quotes from yoga-connect's ticker: a row per symbol with its price, its moving average,
-- | a sparkline of the latest prices and the session's range. It reconnects when the ticker
-- | comes back.
module TickerDashboard (main, dashboard) where

import Prelude

import Bubbles.Spinner as Spinner
import Bubbletea as Tea
import Bubbletea.Hooks (Action, Component, Hooks, command, component, get, liftIO, modify, mountEach, quit, render, runComponent, set, useCommand, useEffect, useKey, useState)
import Bubbletea.Key (KeyCode(..))
import Data.Array as Array
import Data.Either (either)
import Data.Foldable (maximum, minimum)
import Data.Int (floor)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Number.Format (fixed, toStringWith)
import Data.String (joinWith)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple.Nested (type (/\), (/\))
import Data.Variant (Variant)
import Data.Variant as Variant
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Exception (Error, message)
import Go.IO (IO, threadDelayWith)
import Go.IO.Chan (Chan, newBufferedChan, receive, send)
import Go.IO.Context (Context)
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style
import Ticker (Ticker)
import Yoga.Connect.Om (ConnectError(..), client, codeName, connect)
import Yoga.Go.HTTP.OmIO (runOmIO)
import Yoga.Go.HTTP.OmIO as OmIO
import Yoga.OmIO.Strom as Strom

main :: Effect Unit
main = runComponent (dashboard "http://127.0.0.1:50051")

dashboard :: String -> Component Unit Void
dashboard address = component \_ -> do
  boards <- useState (Map.empty :: Map String Board)
  feed <- useState Connecting
  spinner <- Spinner.useSpinner _ { frames = Spinner.dot, style = L.newStyle # L.foreground C.dolly }
  useTicker address case _ of
    Quoted quote -> set feed Live *> modify boards (Map.alter (record quote) quote.symbol)
    Lost why -> set feed (Reconnecting why)
  useKey [ Char 'q', Esc ] quit
  rows <- mountEach quoteRow (get boards <#> Map.values >>> Array.fromFoldable) \_ -> absurd
  render ado
    shown <- rows
    status <- get feed
    spinning <- get spinner
    in Tea.view (screen address status (Spinner.view spinning) (shown <#> Tea.content))

data Feed = Connecting | Live | Reconnecting String

type Quote = { symbol :: String, price :: Number, average :: Number }

data Tick = Quoted Quote | Lost String

type Board = { symbol :: String, prices :: Array Number, average :: Number }

record :: Quote -> Maybe Board -> Maybe Board
record { symbol, price, average } board = Just { symbol, average, prices: Array.takeEnd 20 (earlier `Array.snoc` price) }
  where
  earlier = maybe [] _.prices board

-- | One symbol's row. It keeps the session's low and high, which outlive the sparkline.
quoteRow :: Component Board Void
quoteRow = component \{ props } -> do
  range <- useState Nothing
  useEffect (props <#> latestPrice) \price -> modify range (widen price)
  render ado
    board <- props
    seen <- get range
    in Tea.view (row board seen)
  where
  widen price = Just <<< maybe (price /\ price) \(low /\ high) -> min low price /\ max high price

-- | Watches every symbol on a goroutine of its own and hands each tick to the action, on Bubble
-- | Tea's. When the ticker goes away it tries again every second; quitting cancels the call.
useTicker :: String -> (Tick -> Action Unit) -> Hooks Unit
useTicker address handle = do
  ticks <- newBufferedChan 64 # liftIO
  useCommand (Tea.performWith (watchInto address ticks))
  useCommand (handleNext ticks)
  where
  handleNext ticks = Tea.perform (receive ticks <#> maybe (pure unit) \tick -> handle tick *> command (handleNext ticks))

watchInto :: String -> Chan Tick -> Context -> IO (Action Unit)
watchInto address ticks context = do
  connection <- connect address # liftEffect
  watched <- runOmIO unit do
    (client @Ticker connection).watch { symbols: [] }
      # Strom.forEachWithin context (\quote -> send ticks (Quoted quote) # OmIO.liftIO)
  send ticks (Lost (either describeFailure (const "the ticker hung up") watched))
  stillHere <- threadDelayWith context (Milliseconds 1000.0)
  if stillHere then watchInto address ticks context else pure (pure unit)

describeFailure :: Variant (exception :: Error, notFound :: String, connectError :: ConnectError) -> String
describeFailure = Variant.match
  { connectError: \(ConnectError { code }) -> codeName code
  , notFound: identity
  , exception: message
  }

screen :: String -> Feed -> String -> Array String -> String
screen address feed spinning rows = Style.render page (L.joinVertical L.left [ Style.render title " Ticker ", table, status ])
  where
  table = Style.render frame (L.joinVertical L.left (Array.cons heading rows))
  heading = columns [ "SYMBOL", "PRICE", "", "AVERAGE", "LAST 20", "SESSION" ] # Style.render faint
  status = case feed of
    Connecting -> spinning <> " connecting to " <> address
    Live -> spinning <> " live from " <> address <> Style.render faint " · q quits"
    Reconnecting why -> spinning <> Style.render alarm (" reconnecting, " <> why)
  page = PadX 2 <> PadY 1
  title = Bold true <> Fg C.butter <> Bg C.charple
  frame = Border L.roundedBorder Style.all <> BorderFg C.charple <> PadX 1

row :: Board -> Maybe (Number /\ Number) -> String
row board seen = columns [ board.symbol, money price, arrow, money board.average, sparkline board.prices, session ]
  # Style.render (Fg trend)
  where
  price = latestPrice board
  rising = price >= board.average
  trend = if rising then C.guac else C.coral
  arrow = if rising then "▲" else "▼"
  session = seen # maybe "" \(low /\ high) -> money low <> " – " <> money high

-- | The cells of a row, each as wide as its column.
columns :: Array String -> String
columns cells = L.joinHorizontal L.top (Array.zipWith cell [ 10, 9, 3, 9, 22, 17 ] cells)
  where
  cell width text = Style.render (Width width) text

sparkline :: Array Number -> String
sparkline prices = prices <#> bar # joinWith ""
  where
  low = minimum prices # fromMaybe 0.0
  high = maximum prices # fromMaybe 0.0
  bar price
    | high == low = "▄"
    | otherwise = Array.index bars (floor ((price - low) / (high - low) * 7.0)) # fromMaybe "█"
  bars = [ "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" ]

latestPrice :: Board -> Number
latestPrice board = Array.last board.prices # fromMaybe board.average

money :: Number -> String
money amount = toStringWith (fixed 2) amount

faint :: Sx
faint = Fg C.squid

alarm :: Sx
alarm = Fg C.coral
