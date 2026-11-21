module Test.Bubbletea.KeySpec (spec) where

import Prelude

import Bubbletea (Event(..), decode, toNative)
import Bubbletea.Key (KeyCode(..), ctrl, key, shift)
import Bubbletea.Key as Key
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "Bubbletea.Key" do
  it "reads back a key it sent to Bubble Tea" do
    roundTrip (key (Char 'q')) `shouldEqual` "q"
    roundTrip (key Enter) `shouldEqual` "enter"
    roundTrip (ctrl 'c') `shouldEqual` "ctrl+c"
    roundTrip (shift Tab) `shouldEqual` "shift+tab"
    roundTrip (key (F 5)) `shouldEqual` "f5"

  it "knows the special keys by their codes" do
    Key.fromRune (Key.toRune Up) `shouldEqual` Up
    Key.fromRune (Key.toRune PgDown) `shouldEqual` PgDown
    Key.fromRune (Key.toRune Space) `shouldEqual` Space
    Key.fromRune 97 `shouldEqual` Char 'a'

  it "tells a plain key from one with ctrl" do
    Key.is (Char 'c') (key (Char 'c')) `shouldEqual` true
    Key.is (Char 'c') (ctrl 'c') `shouldEqual` false

  it "matches bindings by keystroke" do
    let quit = Key.binding [ "q", "ctrl+c" ] { key: "q", desc: "quit" }
    Key.matches quit (ctrl 'c') `shouldEqual` true
    Key.matches quit (key (Char 'x')) `shouldEqual` false
  where
  roundTrip pressed = case decode (toNative (KeyPress pressed :: Event Unit)) :: Event Unit of
    KeyPress back -> back.keystroke
    _ -> "not a key press"
