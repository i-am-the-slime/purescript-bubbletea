-- | `Bubbletea.Testing` for specs, which run in `Aff`.
module Test.Testing (run, runComponent) where

import Bubbletea (App)
import Bubbletea.Hooks (class Root)
import Bubbletea.Testing (Result, Step)
import Bubbletea.Testing as Testing
import Data.Function ((#))
import Data.Unit (Unit)
import Effect.Aff (Aff)
import Go.IO (toAff)

run :: forall model msg. Array Step -> App model msg -> Aff (Result model)
run steps app = Testing.run steps app # toAff

runComponent :: forall root. Root root => Array Step -> root -> Aff (Result Unit)
runComponent steps root = Testing.runComponent steps root # toAff
