module Test.Bubbletea.AppSpec (spec) where

import Prelude

import Bubbletea (App, Cmd, Event(..))
import Bubbletea as Tea
import Bubbletea.Key (KeyCode(..), ctrl, key)
import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Testing
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple.Nested (type (/\), (/\))
import Go.IO (threadDelay, toAff)
import Test.Goroutines (goroutines)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)

type Model = { count :: Int, size :: { width :: Int, height :: Int }, log :: Array String }

data Msg = Bump Int | Note String

counter :: App Model Msg
counter =
  { init: { count: 0, size: { width: 0, height: 0 }, log: [] } /\ Tea.emit (Note "started")
  , update
  , view: \model -> Tea.view ("Count: " <> show model.count <> " in " <> show model.size.width <> "x" <> show model.size.height)
  }
  where
  update :: Event Msg -> Model -> Model /\ Cmd Msg
  update event model = case event of
    KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
    KeyPress { code: Char 'q' } -> model /\ Tea.quit
    KeyPress { code: Up } -> model { count = model.count + 1 } /\ mempty
    KeyPress { code: Char 'l' } -> model /\ Tea.after (Milliseconds 20.0) (Bump 10)
    KeyPress { code: Char 'w' } -> model /\ Tea.after (Milliseconds 60000.0) (Bump 100)
    KeyPress { code: Char 's' } -> model /\ Tea.perform (threadDelay (Milliseconds 20.0) $> Bump 7)
    KeyPress { code: Char 'm' } -> model /\ map Bump (Tea.emit 2 <> Tea.perform (pure 3))
    Message (Bump n) -> model { count = model.count + n } /\ mempty
    Message (Note text) -> model { log = model.log <> [ text ] } /\ mempty
    Resize size -> model { size = size } /\ mempty
    _ -> model /\ mempty

spec :: Spec Unit
spec = describe "Bubbletea" do
  it "runs update for each key and shows the last frame" do
    result <- Testing.run [ Press (key Up), Press (key Up), Press (key Up) ] counter # toAff
    result.model.count `shouldEqual` 3
    result.frame `shouldSatisfy` contains (Pattern "Count: 3")

  it "matches keys with modifiers by their record fields" do
    result <- Testing.run [ Press (key Up), Press (ctrl 'c'), Press (key Up) ] counter # toAff
    result.quit `shouldEqual` true
    result.model.count `shouldEqual` 1

  it "sends the init command's message first" do
    result <- Testing.run [] counter # toAff
    result.model.log `shouldEqual` [ "started" ]

  it "tells update the window size" do
    result <- Testing.run [ ResizeTo { width: 100, height: 40 } ] counter # toAff
    result.model.size `shouldEqual` { width: 100, height: 40 }

  it "delivers messages from timers" do
    result <- Testing.run [ Press (key (Char 'l')), Wait (Milliseconds 60.0) ] counter # toAff
    result.model.count `shouldEqual` 10

  it "maps and batches commands" do
    result <- Testing.run [ Press (key (Char 'm')) ] counter # toAff
    result.model.count `shouldEqual` 5

  it "runs IO commands on goroutines of their own" do
    result <- Testing.run [ Press (key (Char 's')), Wait (Milliseconds 60.0) ] counter # toAff
    result.model.count `shouldEqual` 7

  it "stops waiting timers when the program quits" do
    leftOver <- toAff do
      before <- goroutines
      _ <- Testing.run [ Press (key (Char 'w')), Press (key (Char 'w')), Press (key (Char 'q')) ] counter
      threadDelay (Milliseconds 50.0)
      goroutines <#> (_ - before)
    leftOver `shouldSatisfy` (_ <= 0)

  it "stops when asked from outside" do
    result <- Testing.run [ Press (key (Char 'w')) ] counter # toAff
    result.quit `shouldEqual` false
    result.model.count `shouldEqual` 0

  it "reports that the program kept running when nobody quit it" do
    result <- Testing.run [ Press (key Up) ] counter # toAff
    result.quit `shouldEqual` false
