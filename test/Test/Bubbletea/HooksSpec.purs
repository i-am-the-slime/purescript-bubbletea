module Test.Bubbletea.HooksSpec (spec) where

import Prelude

import Bubbletea as Tea
import Bubbletea.Hooks (Component, get, modify, quit, render, set, useCommand, useEffect, useKey, useKeystroke, useSize, useState, useTick)

import Bubbletea.Key (KeyCode(..), ctrl, key)
import Bubbletea.Testing (Step(..))
import Bubbletea.Testing as Testing
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (delay)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)

counter :: Component
counter = do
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

ticker :: Component
ticker = do
  ticks <- useState 0
  useTick (Milliseconds 10.0) (modify ticks (_ + 1))
  render do
    n <- get ticks
    pure (Tea.view (if n >= 3 then "ticking" else "waiting"))

spec :: Spec Unit
spec = describe "Bubbletea.Hooks" do
  it "keeps state between events" do
    result <- Testing.runComponent [ Press (key Up), Press (key (Char 'k')) ] counter
    result.frame `shouldSatisfy` contains (Pattern "Count: 2")

  it "runs effects when their value changes, and once at the start" do
    result <- Testing.runComponent [ Press (key Up), Press (key (Char 'x')), Press (key Up) ] counter
    result.frame `shouldSatisfy` contains (Pattern "changed 3")

  it "follows the window size" do
    result <- Testing.runComponent [ ResizeTo { width: 120, height: 40 } ] counter
    result.frame `shouldSatisfy` contains (Pattern "120 wide")

  it "quits on a keystroke" do
    result <- Testing.runComponent [ Press (ctrl 'c') ] counter
    result.quit `shouldEqual` true

  it "runs actions that come back from commands" do
    result <- Testing.runComponent [ Wait (Milliseconds 60.0) ] weather
    result.frame `shouldSatisfy` contains (Pattern "Weather: sunny")

  it "ticks" do
    result <- Testing.runComponent [ Wait (Milliseconds 100.0) ] ticker
    result.frame `shouldSatisfy` contains (Pattern "ticking")

weather :: Component
weather = do
  forecast <- useState "unknown"
  useCommand (Tea.performAff (fetchWeather <#> set forecast))
  render do
    text <- get forecast
    pure (Tea.view ("Weather: " <> text))
  where
  fetchWeather = delay (Milliseconds 20.0) $> "sunny"
