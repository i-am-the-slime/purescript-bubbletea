module Test.Goroutines (goroutines) where

import Prelude

import Effect (Effect)
import Go.IO.Internal (IO(..))

-- | How many goroutines the program has right now.
goroutines :: IO Int
goroutines = IO goroutinesImpl

foreign import goroutinesImpl :: Effect Int
