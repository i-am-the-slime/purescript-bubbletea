module HooksCounter (main, counter) where

import Prelude

import Bubbletea as Tea
import Bubbletea.Hooks (Component, get, modify, quit, render, runComponent, set, useKey, useState)
import Bubbletea.Key (KeyCode(..))
import Effect (Effect)

main :: Effect Unit
main = runComponent counter

counter :: Component
counter = do
  count <- useState 0

  useKey [ Esc, Char 'q' ] quit
  useKey [ Up, Char 'k' ] (modify count (_ + 1))
  useKey [ Down, Char 'j' ] (modify count (_ - 1))
  useKey [ Char 'r' ] (set count 0)

  render do
    n <- get count
    pure $ Tea.view $
      "Counter: " <> show n <> "\n\n"
        <> "  ↑/k  increment\n"
        <> "  ↓/j  decrement\n"
        <> "  r    reset\n"
        <> "  q    quit\n"
