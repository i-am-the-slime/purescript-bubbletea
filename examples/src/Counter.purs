module Counter (main, app, Model) where

import Prelude

import Bubbletea (App, Cmd, Event(..))
import Bubbletea as Tea
import Bubbletea.Key (KeyCode(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)

type Model = { count :: Int }

data Msg = Reset

main :: Effect Unit
main = Tea.run app

app :: App Model Msg
app = { init: { count: 0 } /\ mempty, update, view }

update :: Event Msg -> Model -> Model /\ Cmd Msg
update event model = case event of
  KeyPress { code: Char 'q' } -> model /\ Tea.quit
  KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
  KeyPress { code: Up } -> model { count = model.count + 1 } /\ mempty
  KeyPress { code: Down } -> model { count = model.count - 1 } /\ mempty
  KeyPress { code: Char 'r' } -> model /\ Tea.emit Reset
  Message Reset -> { count: 0 } /\ mempty
  _ -> model /\ mempty

view :: Model -> Tea.View
view model = Tea.view ("Counter: " <> show model.count <> "\n\n  ↑/↓ count · r reset · q quit\n")
