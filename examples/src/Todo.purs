module Todo (main, app, todoItem, TodoItemMessage(..)) where

import Prelude

import Bubbles.TextInput (TextInput)
import Bubbles.TextInput as TextInput
import Bubbletea as Tea
import Bubbletea.Hooks (Action, Component, State, command, component, get, modify, mountEach, quit, render, runComponent, set, useKey, useState)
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

app :: Component Unit Void
app = component \_ -> do
  todos <- useState [ { text: "Port the bindings to Iris", done: true }, { text: "Write the README", done: false }, { text: "Ship it", done: false } ]
  cursor <- useState 0
  mode <- useState Browsing
  input <- TextInput.useTextInput _ { placeholder = "What needs doing?", width = 40 }

  let browsing action = get mode >>= \m -> when (m == Browsing) action
  let adding action = get mode >>= \m -> when (m == Adding) action

  useKey [ Char 'q' ] (browsing quit)
  useKey [ Up, Char 'k' ] (browsing (modify cursor \i -> max 0 (i - 1)))
  useKey [ Down, Char 'j' ] (browsing (get todos >>= \ts -> modify cursor \i -> min (length ts - 1) (i + 1)))
  useKey [ Char 'c' ] (browsing (modify todos (filter (not <<< _.done)) *> set cursor 0))
  useKey [ Char 'a' ] (browsing (set mode Adding *> focusInput input))
  useKey [ Enter ] (adding (addTodo todos input *> set mode Browsing))
  useKey [ Esc ] (adding (modify input (TextInput.reset >>> TextInput.blur) *> set mode Browsing))

  rows <- mountEach todoItem (items <$> get todos <*> get cursor <*> get mode) \i -> case _ of
    Toggle -> modify todos (toggle i)
    Delete -> removeAt i todos cursor

  render ado
    ts <- get todos
    shown <- rows
    m <- get mode
    field <- get input
    in Tea.view (screen ts (map Tea.content shown) m field)
  where
  items todos cursor mode = todos # mapWithIndex \i todo -> { todo, selected: i == cursor && mode == Browsing }

data TodoItemMessage = Toggle | Delete

-- | One row of the list. While it's selected, it toggles and deletes itself.
todoItem :: Component { todo :: Todo, selected :: Boolean } TodoItemMessage
todoItem = component \{ props, emit } -> do
  let whenSelected action = props >>= \p -> when p.selected action
  useKey [ Space, Char 'x' ] (whenSelected (emit Toggle))
  useKey [ Char 'd' ] (whenSelected (emit Delete))
  render (props <#> row >>> Tea.view)
  where
  row { todo, selected } = pointer selected <> Style.render (look todo) (box todo <> " " <> todo.text)
  pointer selected = if selected then Style.render accent "› " else "  "
  box todo = if todo.done then "[x]" else "[ ]"
  look todo = if todo.done then finished else open
  accent = Style.do
    Fg C.dolly
    Bold true
  finished = Style.do
    Fg C.squid
    Strikethrough true
  open = Style.do
    Fg C.ash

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

removeAt :: Int -> State (Array Todo) -> State Int -> Action Unit
removeAt i todos cursor = do
  modify todos \ts -> fromMaybe ts (deleteAt i ts)
  ts <- get todos
  modify cursor \c -> max 0 (min c (length ts - 1))

toggle :: Int -> Array Todo -> Array Todo
toggle i ts = fromMaybe ts (modifyAt i (\t -> t { done = not t.done }) ts)

screen :: Array Todo -> Array String -> Mode -> TextInput -> String
screen todos rows mode input = Style.render page $ L.joinVertical L.left
  [ Style.render title " Todo "
  , ""
  , items
  , ""
  , footer
  ]
  where
  items
    | null todos = Style.render hint "Nothing to do. Press a to add something."
    | otherwise = joinWith "\n" rows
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
  hint = Style.do
    Fg C.oyster
