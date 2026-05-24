module Main where

import Prelude

import Bubbletea as Tea
import Data.Either (Either(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)

type Model = { count :: Int }

data Msg = Reset

update :: Model -> Either Tea.SystemMsg Msg -> Model /\ Tea.Cmd Msg
update model = case _ of
  Right Reset ->
    { count: 0 } /\ Tea.none

  Left (Tea.KeyPress key)
    | key.code == Tea.keyEnter || key.text == "q" ->
        model /\ Tea.quit
    | key.code == Tea.keyUp ->
        model { count = model.count + 1 } /\ Tea.none
    | key.code == Tea.keyDown ->
        model { count = model.count - 1 } /\ Tea.none
    | key.text == "r" ->
        model /\ pure Reset

  _ ->
    model /\ Tea.none

view :: Model -> Tea.ViewSpec
view model = (Tea.defaultView content) { altScreen = false }
  where
  content =
    "Counter: " <> show model.count <> "\n\n" <>
    "  ↑ / ↓  adjust\n" <>
    "  r      reset\n" <>
    "  enter, q  quit\n"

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
