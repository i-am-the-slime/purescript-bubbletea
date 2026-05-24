module Main where

import Prelude

import Bubbletea as Tea
import Bubbletea.Key (Binding)
import Bubbletea.Key as Key
import Data.Either (Either(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)

type Model = { count :: Int }

data Msg = Reset

quitKey :: Binding
quitKey = Key.binding { runes: [ Tea.keyEnter, Tea.keyEsc ], texts: [ "q" ] }
  # Key.withHelp "q/enter" "quit"

upKey :: Binding
upKey = Key.binding { runes: [ Tea.keyUp ], texts: [ "k" ] }
  # Key.withHelp "↑/k" "increment"

downKey :: Binding
downKey = Key.binding { runes: [ Tea.keyDown ], texts: [ "j" ] }
  # Key.withHelp "↓/j" "decrement"

resetKey :: Binding
resetKey = Key.binding { runes: [], texts: [ "r" ] }
  # Key.withHelp "r" "reset"

update :: Model -> Either Tea.SystemMsg Msg -> Model /\ Tea.Cmd Msg
update model = case _ of
  Right Reset ->
    { count: 0 } /\ Tea.none

  Left (Tea.KeyPress key)
    | Key.matches quitKey key  -> model /\ Tea.quit
    | Key.matches upKey key    -> model { count = model.count + 1 } /\ Tea.none
    | Key.matches downKey key  -> model { count = model.count - 1 } /\ Tea.none
    | Key.matches resetKey key -> model /\ pure Reset

  _ ->
    model /\ Tea.none

view :: Model -> Tea.ViewSpec
view model = Tea.defaultView content
  where
  content =
    "Counter: " <> show model.count <> "\n\n" <>
    "  ↑/k     increment\n" <>
    "  ↓/j     decrement\n" <>
    "  r       reset\n" <>
    "  q/enter quit\n"

main :: Effect Unit
main = do
  program <- Tea.newProgram
    { init: { count: 0 } /\ Tea.none
    , update
    , view
    , options: Tea.defaultOptions
    }
  _ <- Tea.runProgram program
  pure unit
