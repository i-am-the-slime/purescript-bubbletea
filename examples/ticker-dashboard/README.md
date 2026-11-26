# Ticker dashboard

Live quotes in your terminal, from the
[ticker example of yoga-connect](https://github.com/rowtype-yoga/purescript-yoga-connect/tree/main/examples/ticker).
Three libraries in one program, all PureScript, all compiled to one Go binary by googoo:

- **yoga-connect** streams the quotes over gRPC
- **Bubble Tea** runs the UI, with typed components
- **Bubbles** spins the spinner, **Lip Gloss** draws the table

```
   Ticker
  ╭────────────────────────────────────────────────────────────────────────╮
  │ SYMBOL    PRICE       AVERAGE  LAST 20               SESSION           │
  │ ACME      120.71   ▼  120.95   ▂▃▃▁▂▃▄▃▅█▆▅▆▄▅▄▄▃▂▂  120.40 – 121.80   │
  │ GLOBEX    47.14    ▼  47.35    ▇█▆▅▄▇▆▅▆▄▅▃▁▂▁▃▃▄▃▁  47.07 – 47.91     │
  │ INITECH   9.34     ▼  9.53     █▆▆▆▇▆▅▃▂▁▂▁          9.34 – 9.87       │
  │ UMBRELLA  300.19   ▼  301.09   ▅▇▄█▅▂▃▁              300.19 – 301.87   │
  ╰────────────────────────────────────────────────────────────────────────╯
  ⣽  live from http://127.0.0.1:50051 · q quits
```

Rising rows are green, falling ones red. Stop the ticker and the dashboard says
`reconnecting, unavailable`; start it again and the quotes come back on their own.

## Running it

You need googoo 0.1.18-go.5 or newer (`brew install spago i-am-the-slime/tap/googoo`) and Go 1.27.
Start the ticker, in a checkout of purescript-yoga-connect:

```
cd examples/ticker
googoo run --go -p ticker --main Ticker.Server
```

then the dashboard, from here:

```
googoo run --go -p ticker-dashboard
```

## How it's put together

The whole thing is [src/TickerDashboard.purs](src/TickerDashboard.purs). The dashboard is a
component with three bits of state, a hook that feeds it ticks, and a child per symbol:

```purescript
dashboard address = component \_ -> do
  boards <- useState (Map.empty :: Map String Board)
  feed <- useState Connecting
  spinner <- Spinner.useSpinner _ { frames = Spinner.dot, style = L.newStyle # L.foreground C.dolly }
  useTicker address case _ of
    Quoted quote -> set feed Live *> modify boards (Map.alter (record quote) quote.symbol)
    Lost why -> set feed (Reconnecting why)
  useKey [ Char 'q', Esc ] quit
  rows <- mountEach quoteRow (get boards <#> Map.values >>> Array.fromFoldable) \_ -> absurd
```

Each row is a `Component Board Void`: it gets its symbol's board as props, never says anything
back, and keeps the session's low and high in its own state, so they survive the sparkline's
window and a reconnect:

```purescript
quoteRow = component \{ props } -> do
  range <- useState Nothing
  useEffect (props <#> latestPrice) \price -> modify range (widen price)
  render ado
    board <- props
    seen <- get range
    in Tea.view (row board seen)
```

`useTicker` watches the ticker on a goroutine of its own and hands each quote to Bubble Tea through
a channel. The client comes from the ticker's service type, in [src/Ticker.purs](src/Ticker.purs), the
part of it the dashboard calls:

```purescript
type Ticker = Service "ticker.v1.Ticker"
  { watch :: ServerStream Subscribe Quote (notFound :: String)
  }

type Quote = Message { symbol :: 1 := String, price :: 2 := Number, average :: 3 := Number }
```

Quitting cancels the call:

```purescript
watchInto address ticks context = do
  connection <- connect address # liftEffect
  watched <- runOmIO unit do
    (client @Ticker connection).watch { symbols: [] }
      # Strom.forEachWithin context (\quote -> send ticks (Quoted quote) # OmIO.liftIO)
  send ticks (Lost (either describeFailure (const "the ticker hung up") watched))
  stillHere <- threadDelayWith context (Milliseconds 1000.0)
  if stillHere then watchInto address ticks context else pure (pure unit)
```

## Specs

The specs serve a ticker of their own with a few made-up quotes, run the dashboard without a
terminal and look at what it drew:

```
googoo run --go -p ticker-dashboard-test
```
