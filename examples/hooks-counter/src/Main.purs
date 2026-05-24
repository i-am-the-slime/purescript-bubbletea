module Main where

import Prelude

import Bubbletea (defaultView)
import Bubbletea as Tea
import Bubbletea.Hooks (Component, runComponent, useKey, useState)
import Bubbletea.Key (Key(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)

counter :: Component Tea.ViewSpec
counter = do
  count /\ setCount <- useState 0

  useKey [ Enter, Esc, Char 'q' ] Tea.quit
  useKey [ Up, Char 'k' ]         (setCount (count + 1))
  useKey [ Down, Char 'j' ]       (setCount (count - 1))
  useKey [ Char 'r' ]             (setCount 0)

  pure $ defaultView $
    "Counter: " <> show count <> "\n\n" <>
    "  ↑/k     increment\n" <>
    "  ↓/j     decrement\n" <>
    "  r       reset\n" <>
    "  q/enter quit\n"

main :: Effect Unit
main = runComponent counter
