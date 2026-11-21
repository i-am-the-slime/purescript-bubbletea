-- | Keys as data. A key press arrives as a `Key` record: match on the fields
-- | you care about and ignore the rest.
-- |
-- |     case event of
-- |       KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
-- |       KeyPress { code: Up } -> model { count = model.count + 1 } /\ mempty
-- |       KeyPress { keystroke: "shift+tab" } -> previous model
-- |
-- | `Binding`s pair keystrokes with help text, for `Bubbles.Help`.
module Bubbletea.Key
  ( Key
  , KeyCode(..)
  , key
  , char
  , ctrl
  , alt
  , shift
  , is
  , Binding
  , binding
  , matches
  , keys
  , help
  , toRune
  , fromRune
  , keystrokeOf
  ) where

import Prelude

import Data.Array (find, findMap)
import Data.Char (fromCharCode, toCharCode)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.String.CodeUnits (singleton)
import Data.Tuple.Nested (type (/\), (/\))

-- | A key press or release.
-- |
-- | - `code` is the key, `text` what it types (empty for keys like `Enter`).
-- | - `keystroke` is how Bubble Tea spells it: `"a"`, `"ctrl+c"`, `"shift+tab"`.
-- | - `repeat` is true while the key is held down (where the terminal says so).
type Key =
  { code :: KeyCode
  , text :: String
  , keystroke :: String
  , ctrl :: Boolean
  , alt :: Boolean
  , shift :: Boolean
  , meta :: Boolean
  , super :: Boolean
  , hyper :: Boolean
  , repeat :: Boolean
  }

data KeyCode
  = Char Char
  | Enter
  | Tab
  | Esc
  | Space
  | Backspace
  | Delete
  | Up
  | Down
  | Left
  | Right
  | Home
  | End
  | PgUp
  | PgDown
  | Insert
  | F Int
  | Other Int

derive instance Eq KeyCode
derive instance Ord KeyCode

instance Show KeyCode where
  show = case _ of
    Char c -> "(Char " <> show c <> ")"
    F n -> "(F " <> show n <> ")"
    Other n -> "(Other " <> show n <> ")"
    code -> keystrokeOf code

-- | A plain key, as if pressed without modifiers.
-- |
-- |     Tea.Test.Press (key Enter)
key :: KeyCode -> Key
key code =
  { code
  , text: textOf code
  , keystroke: keystrokeOf code
  , ctrl: false
  , alt: false
  , shift: false
  , meta: false
  , super: false
  , hyper: false
  , repeat: false
  }
  where
  textOf = case _ of
    Char c -> singleton c
    Space -> " "
    _ -> ""

-- | The key that types this character.
char :: Char -> Key
char = key <<< Char

-- | `ctrl` held down with a character: `ctrl 'c'`.
ctrl :: Char -> Key
ctrl c = (key (Char c)) { text = "", keystroke = "ctrl+" <> singleton c, ctrl = true }

-- | `alt` held down with a key.
alt :: KeyCode -> Key
alt code = (key code) { text = "", keystroke = "alt+" <> keystrokeOf code, alt = true }

-- | `shift` held down with a key, like `shift Tab`.
shift :: KeyCode -> Key
shift code = (key code) { keystroke = "shift+" <> keystrokeOf code, shift = true }

-- | Whether the key is this code, pressed without `ctrl` or `alt`.
is :: KeyCode -> Key -> Boolean
is code pressed = pressed.code == code && not pressed.ctrl && not pressed.alt

-- | Keystrokes with help text: what `Bubbles.Help` shows.
-- |
-- |     quit = binding [ "q", "ctrl+c" ] { key: "q", desc: "quit" }
newtype Binding = Binding { keys :: Array String, help :: { key :: String, desc :: String } }

binding :: Array String -> { key :: String, desc :: String } -> Binding
binding keystrokes helpText = Binding { keys: keystrokes, help: helpText }

matches :: Binding -> Key -> Boolean
matches (Binding { keys: keystrokes }) pressed = find (_ == pressed.keystroke) keystrokes /= Nothing

keys :: Binding -> Array String
keys (Binding b) = b.keys

help :: Binding -> { key :: String, desc :: String }
help (Binding b) = b.help

-- | Bubble Tea's code for a key.
toRune :: KeyCode -> Int
toRune = case _ of
  Char c -> toCharCode c
  Other n -> n
  code -> fromMaybe 0 (findMap (\(known /\ rune) -> if known == code then Just rune else Nothing) specialKeys)

-- | The key for Bubble Tea's code.
fromRune :: Int -> KeyCode
fromRune rune = case findMap (\(code /\ known) -> if known == rune then Just code else Nothing) specialKeys of
  Just code -> code
  Nothing | rune >= 0x21 && rune < 0x10000 -> maybe (Other rune) Char (fromCharCode rune)
  Nothing -> Other rune

-- | How Bubble Tea spells a key without modifiers.
keystrokeOf :: KeyCode -> String
keystrokeOf = case _ of
  Char c -> singleton c
  Enter -> "enter"
  Tab -> "tab"
  Esc -> "esc"
  Space -> "space"
  Backspace -> "backspace"
  Delete -> "delete"
  Up -> "up"
  Down -> "down"
  Left -> "left"
  Right -> "right"
  Home -> "home"
  End -> "end"
  PgUp -> "pgup"
  PgDown -> "pgdown"
  Insert -> "insert"
  F n -> "f" <> show n
  Other n -> show n

specialKeys :: Array (KeyCode /\ Int)
specialKeys =
  [ Enter /\ keyEnter
  , Tab /\ keyTab
  , Esc /\ keyEsc
  , Space /\ keySpace
  , Backspace /\ keyBackspace
  , Delete /\ keyDelete
  , Up /\ keyUp
  , Down /\ keyDown
  , Left /\ keyLeft
  , Right /\ keyRight
  , Home /\ keyHome
  , End /\ keyEnd
  , PgUp /\ keyPgUp
  , PgDown /\ keyPgDown
  , Insert /\ keyInsert
  ]
    <> map (\n -> F n /\ (keyF1 + n - 1)) [ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 ]

foreign import keyEnter :: Int
foreign import keyTab :: Int
foreign import keyEsc :: Int
foreign import keySpace :: Int
foreign import keyBackspace :: Int
foreign import keyDelete :: Int
foreign import keyUp :: Int
foreign import keyDown :: Int
foreign import keyLeft :: Int
foreign import keyRight :: Int
foreign import keyHome :: Int
foreign import keyEnd :: Int
foreign import keyPgUp :: Int
foreign import keyPgDown :: Int
foreign import keyInsert :: Int
foreign import keyF1 :: Int
