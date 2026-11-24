module Test.Bubbletea.HooksSpec (spec) where

import Prelude

import Bubbletea as Tea
import Bubbletea.Hooks (Component, component, get, liftAction, modify, mount, mountEach, mountWith, quit, render, set, useCommand, useEffect, useKey, useKeystroke, useSize, useState, useTick)
import Bubbletea.Key (KeyCode(..), ctrl, key)
import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Testing
import Data.Array (deleteAt, length)
import Data.Maybe (fromMaybe)
import Data.String (Pattern(..), contains, joinWith)
import Data.Time.Duration (Milliseconds(..))
import Data.Variant (Variant, inj, match)
import Go.IO (threadDelay, toAff)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Type.Proxy (Proxy(..))

counter :: Component Unit Void
counter = component \_ -> do
  count <- useState 0
  changes <- useState 0
  size <- useSize
  useKey [ Up, Char 'k' ] (modify count (_ + 1))
  useKey [ Char 'r' ] (set count 0)
  useKey [ Char 'q' ] quit
  useKeystroke [ "ctrl+c" ] quit
  useEffect (get count) \_ -> modify changes (_ + 1)
  render do
    n <- get count
    c <- get changes
    s <- get size
    pure (Tea.view ("Count: " <> show n <> ", changed " <> show c <> ", " <> show s.width <> " wide"))

ticker :: Component Unit Void
ticker = component \_ -> do
  ticks <- useState 0
  useTick (Milliseconds 10.0) (modify ticks (_ + 1))
  render (get ticks <#> \n -> Tea.view (if n >= 3 then "ticking" else "waiting"))

weather :: Component Unit Void
weather = component \_ -> do
  forecast <- useState "unknown"
  useCommand (Tea.perform (fetchWeather <#> set forecast))
  render (get forecast <#> \text -> Tea.view ("Weather: " <> text))
  where
  fetchWeather = threadDelay (Milliseconds 20.0) $> "sunny"

data StepperMessage = Changed Int | Done

-- | Counts up from its props on Up, and tells its parent.
stepper :: Component { start :: Int } StepperMessage
stepper = component \{ props, emit } -> do
  count <- useState =<< liftAction (props <#> _.start)
  useKey [ Up ] (modify count (_ + 1) *> (get count >>= emit <<< Changed))
  useKey [ Enter ] (emit Done)
  render (get count <#> \n -> Tea.view ("Count: " <> show n))

parent :: Component Unit Void
parent = component \_ -> do
  lastSeen <- useState 0
  finished <- useState false
  child <- mount stepper { start: 3 } case _ of
    Changed n -> set lastSeen n
    Done -> set finished true
  render ado
    shown <- child
    seen <- get lastSeen
    done <- get finished
    in Tea.view (Tea.content shown <> ", parent saw " <> show seen <> if done then ", done" else "")

-- | Shows the latest props its parent passes.
label :: Component { text :: String } Void
label = component \{ props } -> render (props <#> \p -> Tea.view ("label: " <> p.text))

relabelling :: Component Unit Void
relabelling = component \_ -> do
  text <- useState "first"
  useKey [ Char 'n' ] (set text "second")
  shown <- mountWith label (get text <#> { text: _ }) absurd
  render shown

-- | Each row has its own count; delete removes a row by position.
data RowMessage = Remove

row :: Component { name :: String } RowMessage
row = component \{ props, emit } -> do
  presses <- useState 0
  useKey [ Up ] (modify presses (_ + 1))
  useKey [ Char 'd' ] do
    p <- props
    when (p.name == "b") (emit Remove)
  render ado
    p <- props
    n <- get presses
    in Tea.view (p.name <> "=" <> show n)

rows :: Component Unit Void
rows = component \_ -> do
  names <- useState [ "a", "b", "c" ]
  useKey [ Char '+' ] (modify names (_ <> [ "z" ]))
  shown <- mountEach row (get names <#> map { name: _ }) \i Remove -> modify names \ns -> fromMaybe ns (deleteAt i ns)
  render ado
    views <- shown
    ns <- get names
    in Tea.view (joinWith " " (map Tea.content views) <> " (" <> show (length ns) <> ")")

-- | Messages can be any type, a Variant too.
type Tally = Variant (add :: Int, reset :: Unit)

tallier :: Component Unit Tally
tallier = component \{ emit } -> do
  useKey [ Up ] (emit (inj (Proxy :: _ "add") 5))
  useKey [ Char 'r' ] (emit (inj (Proxy :: _ "reset") unit))
  render (pure (Tea.view "tallier"))

tallied :: Component Unit Void
tallied = component \_ -> do
  total <- useState 0
  _ <- mount tallier unit $ match
    { add: \n -> modify total (_ + n)
    , reset: \_ -> set total 0
    }
  render (get total <#> \n -> Tea.view ("total " <> show n))

spec :: Spec Unit
spec = describe "Bubbletea.Hooks" do
  it "keeps state between events" do
    result <- Testing.runComponent [ Press (key Up), Press (key (Char 'k')) ] counter # toAff
    result.frame `shouldSatisfy` contains (Pattern "Count: 2")

  it "runs effects when their value changes, and once at the start" do
    result <- Testing.runComponent [ Press (key Up), Press (key (Char 'x')), Press (key Up) ] counter # toAff
    result.frame `shouldSatisfy` contains (Pattern "changed 3")

  it "follows the window size" do
    result <- Testing.runComponent [ ResizeTo { width: 120, height: 40 } ] counter # toAff
    result.frame `shouldSatisfy` contains (Pattern "120 wide")

  it "quits on a keystroke" do
    result <- Testing.runComponent [ Press (ctrl 'c') ] counter # toAff
    result.quit `shouldEqual` true

  it "runs actions that come back from commands" do
    result <- Testing.runComponent [ Wait (Milliseconds 60.0) ] weather # toAff
    result.frame `shouldSatisfy` contains (Pattern "Weather: sunny")

  it "ticks" do
    result <- Testing.runComponent [ Wait (Milliseconds 100.0) ] ticker # toAff
    result.frame `shouldSatisfy` contains (Pattern "ticking")

  describe "children" do
    it "start from their props and tell their parent" do
      result <- Testing.runComponent [ Press (key Up), Press (key Up) ] parent # toAff
      result.frame `shouldSatisfy` contains (Pattern "Count: 5, parent saw 5")

    it "send messages of any data type" do
      result <- Testing.runComponent [ Press (key Enter) ] parent # toAff
      result.frame `shouldSatisfy` contains (Pattern "Count: 3, parent saw 0, done")

    it "read the latest props" do
      before <- Testing.runComponent [] relabelling # toAff
      before.frame `shouldSatisfy` contains (Pattern "label: first")
      after <- Testing.runComponent [ Type "n" ] relabelling # toAff
      after.frame `shouldSatisfy` contains (Pattern "label: second")

    it "come and go with an array of props, each with its own state" do
      result <- Testing.runComponent [ Press (key Up), Type "+", Press (key Up), Type "d" ] rows # toAff
      result.frame `shouldSatisfy` contains (Pattern "a=2 c=2 z=2 (3)")

    it "send Variants too" do
      result <- Testing.runComponent [ Press (key Up), Press (key Up), Type "r", Press (key Up) ] tallied # toAff
      result.frame `shouldSatisfy` contains (Pattern "total 5")
