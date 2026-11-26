-- | The part of yoga-connect's ticker the dashboard uses: watching quotes. The service is a type,
-- | so the client and its messages' encoding come from it, with nothing generated.
module Ticker where

import Yoga.Connect.Om (type (:=), Message, ServerStream, Service)

type Ticker = Service "ticker.v1.Ticker"
  { watch :: ServerStream Subscribe Quote (notFound :: String)
  }

-- | The symbols to watch, all of them if none.
type Subscribe = Message { symbols :: 1 := Array String }

-- | A symbol's latest price, and its moving average.
type Quote = Message { symbol :: 1 := String, price :: 2 := Number, average :: 3 := Number }
