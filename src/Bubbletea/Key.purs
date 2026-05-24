module Bubbletea.Key
  ( Binding
  , binding
  , withHelp
  , disabled
  , enable
  , disable
  , keys
  , help
  , matches
  , matchesAny
  , Help
  , Key(..)
  , asKey
  , fromKeys
  ) where

import Prelude

import Bubbletea (KeyMsg, Rune(..), keyBackspace, keyDelete, keyDown, keyEnd, keyEnter, keyEsc, keyF, keyHome, keyInsert, keyLeft, keyPgDown, keyPgUp, keyRight, keySpace, keyTab, keyUp)
import Data.Array (any, elem, filter, mapMaybe)
import Data.Enum (toEnum)
import Data.Maybe (Maybe(..))
import Data.String.CodeUnits (singleton)

-- | A keypress binding: the set of triggers (Rune codepoints or printable
-- | `text`) that activate it, plus optional help text. Mirrors `key.Binding`
-- | from charmbracelet/bubbles but immutable — build new bindings via
-- | `withHelp` / `disable`.
newtype Binding = Binding
  { runes :: Array Rune
  , texts :: Array String
  , help :: Maybe Help
  , disabled :: Boolean
  }

type Help = { key :: String, desc :: String }

binding :: { runes :: Array Rune, texts :: Array String } -> Binding
binding { runes, texts } = Binding
  { runes, texts, help: Nothing, disabled: false }

withHelp :: String -> String -> Binding -> Binding
withHelp k d (Binding b) = Binding b { help = Just { key: k, desc: d } }

disabled :: Binding -> Boolean
disabled (Binding b) = b.disabled

disable :: Binding -> Binding
disable (Binding b) = Binding b { disabled = true }

enable :: Binding -> Binding
enable (Binding b) = Binding b { disabled = false }

keys :: Binding -> Array Rune
keys (Binding b) = b.runes

help :: Binding -> Maybe Help
help (Binding b) = b.help

matches :: Binding -> KeyMsg -> Boolean
matches (Binding b) k
  | b.disabled = false
  | otherwise = k.code `elem` b.runes || k.text `elem` b.texts

matchesAny :: Array Binding -> KeyMsg -> Boolean
matchesAny bs k = any (flip matches k) bs

-- | A semantic key. Most code can pattern-match on this instead of comparing
-- | raw `Rune` codepoints. Use `asKey` to classify a `KeyMsg.code`; build a
-- | `Binding` from a list of these via `fromKeys`.
data Key
  = Char Char
  | Enter | Tab | Esc | Space | Backspace | Delete
  | Up | Down | Left | Right
  | Home | End | PgUp | PgDown | Insert
  | F Int
  | Other Rune

derive instance Eq Key

-- | Classify a raw `Rune` (the `code` field of a `KeyMsg`) into a `Key`.
asKey :: Rune -> Key
asKey r@(Rune n)
  | r == keyEnter = Enter
  | r == keyTab = Tab
  | r == keyEsc = Esc
  | r == keySpace = Space
  | r == keyBackspace = Backspace
  | r == keyDelete = Delete
  | r == keyUp = Up
  | r == keyDown = Down
  | r == keyLeft = Left
  | r == keyRight = Right
  | r == keyHome = Home
  | r == keyEnd = End
  | r == keyPgUp = PgUp
  | r == keyPgDown = PgDown
  | r == keyInsert = Insert
  | otherwise = case fIndex of
      Just i -> F i
      Nothing -> case toEnum n of
        Just c | n >= 0x20 && n < 0x110000 -> Char c
        _ -> Other r
  where
  fIndex = case filter (\i -> keyF i == r) (1 `range` 12) of
    [i] -> Just i
    _ -> Nothing
  range a b = mapMaybe (\i -> if i >= a && i <= b then Just i else Nothing) [1,2,3,4,5,6,7,8,9,10,11,12]

-- | Build a binding from a list of semantic keys.
fromKeys :: Array Key -> Binding
fromKeys ks = Binding
  { runes: mapMaybe keyRune ks
  , texts: mapMaybe keyText ks
  , help: Nothing
  , disabled: false
  }
  where
  keyRune = case _ of
    Enter -> Just keyEnter
    Tab -> Just keyTab
    Esc -> Just keyEsc
    Space -> Just keySpace
    Backspace -> Just keyBackspace
    Delete -> Just keyDelete
    Up -> Just keyUp
    Down -> Just keyDown
    Left -> Just keyLeft
    Right -> Just keyRight
    Home -> Just keyHome
    End -> Just keyEnd
    PgUp -> Just keyPgUp
    PgDown -> Just keyPgDown
    Insert -> Just keyInsert
    F n -> Just (keyF n)
    Other r -> Just r
    Char _ -> Nothing
  keyText = case _ of
    Char c -> Just (singleton c)
    _ -> Nothing
