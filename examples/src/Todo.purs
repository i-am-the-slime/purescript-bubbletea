module Todo (main, app) where

import Prelude

import Bubbles.TextInput (TextInput)
import Bubbles.TextInput as TextInput
import Bubbletea as Tea
import Bubbletea.Hooks (Action, Component, State, command, get, modify, quit, render, runComponent, set, useKey, useState)
import Bubbletea.Key (KeyCode(..))
import Data.Array (deleteAt, filter, length, mapWithIndex, modifyAt, null, snoc)
import Data.Maybe (fromMaybe)
import Data.String (trim)
import Data.String.Common (joinWith)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style

type Todo = { text :: String, done :: Boolean }

data Mode = Browsing | Adding

derive instance Eq Mode

main :: Effect Unit
main = runComponent app

app :: Component
app = do
  todos <- useState [ { text: "Port the bindings to Iris", done: true }, { text: "Write the README", done: false }, { text: "Ship it", done: false } ]
  cursor <- useState 0
  mode <- useState Browsing
  input <- TextInput.useTextInput _ { placeholder = "What needs doing?", width = 40 }

  let browsing action = get mode >>= \m -> when (m == Browsing) action
  let adding action = get mode >>= \m -> when (m == Adding) action

  useKey [ Char 'q' ] (browsing quit)
  useKey [ Up, Char 'k' ] (browsing (modify cursor \i -> max 0 (i - 1)))
  useKey [ Down, Char 'j' ] (browsing (get todos >>= \ts -> modify cursor \i -> min (length ts - 1) (i + 1)))
  useKey [ Space, Char 'x' ] (browsing (get cursor >>= \i -> modify todos (toggle i)))
  useKey [ Char 'd' ] (browsing (removeAt todos cursor))
  useKey [ Char 'c' ] (browsing (modify todos (filter (not <<< _.done)) *> set cursor 0))
  useKey [ Char 'a' ] (browsing (set mode Adding *> focusInput input))
  useKey [ Enter ] (adding (addTodo todos input *> set mode Browsing))
  useKey [ Esc ] (adding (modify input (TextInput.reset >>> TextInput.blur) *> set mode Browsing))

  render ado
    ts <- get todos
    i <- get cursor
    m <- get mode
    field <- get input
    in Tea.view (screen ts i m field)

focusInput :: State TextInput -> Action Unit
focusInput input = do
  field <- get input
  let focused /\ blink = TextInput.focus field
  set input focused
  command blink

addTodo :: State (Array Todo) -> State TextInput -> Action Unit
addTodo todos input = do
  field <- get input
  let text = trim (TextInput.value field)
  unless (text == "") (modify todos (flip snoc { text, done: false }))
  set input (TextInput.blur (TextInput.reset field))

removeAt :: State (Array Todo) -> State Int -> Action Unit
removeAt todos cursor = do
  i <- get cursor
  modify todos \ts -> fromMaybe ts (deleteAt i ts)
  ts <- get todos
  set cursor (max 0 (min i (length ts - 1)))

toggle :: Int -> Array Todo -> Array Todo
toggle i ts = fromMaybe ts (modifyAt i (\t -> t { done = not t.done }) ts)

screen :: Array Todo -> Int -> Mode -> TextInput -> String
screen todos cursor mode input = Style.render page $ L.joinVertical L.left
  [ Style.render title " Todo "
  , ""
  , items
  , ""
  , footer
  ]
  where
  items
    | null todos = Style.render hint "Nothing to do. Press a to add something."
    | otherwise = joinWith "\n" (mapWithIndex row todos)
  row i todo = pointer i <> Style.render (look todo) (box todo <> " " <> todo.text)
  pointer i = if i == cursor && mode == Browsing then Style.render accent "› " else "  "
  box todo = if todo.done then "[x]" else "[ ]"
  look todo = if todo.done then finished else open
  footer = case mode of
    Adding -> TextInput.view input <> "\n" <> Style.render hint "enter add · esc cancel"
    Browsing -> Style.render hint (show (length (filter _.done todos)) <> " of " <> show (length todos) <> " done · a add · x toggle · d delete · c clear done · q quit")
  page = Style.do
    PadX 2
    PadY 1
  title = Style.do
    Bold true
    Fg C.butter
    Bg C.charple
  accent = Style.do
    Fg C.dolly
    Bold true
  hint = Style.do
    Fg C.oyster
  finished = Style.do
    Fg C.squid
    Strikethrough true
  open = Style.do
    Fg C.ash
