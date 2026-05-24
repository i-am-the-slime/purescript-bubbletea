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
  ) where

import Prelude

import Bubbletea (KeyMsg, Rune)
import Data.Array (any, elem)
import Data.Maybe (Maybe(..))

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
