module Test.Main where

import Prelude

import Data.Identity (Identity(..))
import Data.Newtype (un)
import Effect (Effect)
import Effect.Aff (launchAff_)
import Effect.Class (liftEffect)
import Test.Bubbletea.KeySpec as KeySpec
import Test.Bubbletea.AppSpec as AppSpec
import Test.Bubbletea.HooksSpec as HooksSpec
import Test.Exit (exit)
import Test.Spec (Spec)
import Test.Spec.Reporter.Console (consoleReporter)
import Test.Spec.Runner (defaultConfig, evalSpecT)
import Test.Spec.Summary (successful)

main :: Effect Unit
main = launchAff_ do
  results <- un Identity (evalSpecT (defaultConfig { exit = false }) [ consoleReporter ] specs)
  unless (successful results) (exit 1 # liftEffect)

specs :: Spec Unit
specs = do
  KeySpec.spec
  AppSpec.spec
  HooksSpec.spec
