module Signup (main, app) where

import Prelude

import Bubbletea as Tea
import Bubbletea.Hooks (Component, component, get, quit, render, runComponent, useKey, useSize)
import Bubbletea.Key (KeyCode(..))
import Data.Either (either)
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..), contains, joinWith, length)
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Glamour (Theme(..))
import Glamour as Glamour
import Huh (Form, Status(..))
import Huh as Huh
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style

data Plan = Hobby | Team | Enterprise

derive instance Eq Plan

type Account = { name :: String, email :: String, plan :: Plan, interests :: Array String, terms :: Boolean }

main :: Effect Unit
main = runComponent app

account :: Form Account
account = ado
  name <- Huh.input _ { title = "Name", placeholder = "Ada Lovelace", validate = atLeast 2 }
  email <- Huh.input _ { title = "Email", placeholder = "ada@example.com", validate = looksLikeEmail }
  plan <- Huh.page $ Huh.select _ { title = "Plan" } [ "Hobby" /\ Hobby, "Team" /\ Team, "Enterprise" /\ Enterprise ]
  interests <- Huh.multiSelect _ { title = "What will you build?" } [ "TUIs" /\ "TUIs", "CLIs" /\ "CLIs", "Servers" /\ "servers" ]
  terms <- Huh.page $ Huh.confirm _ { title = "Accept the terms?", affirmative = "I do", negative = "Nope" }
  in { name, email, plan, interests, terms }
  where
  atLeast n text = if length text < n then Just ("at least " <> show n <> " characters, please") else Nothing
  looksLikeEmail text = if contains (Pattern "@") text then Nothing else Just "that doesn't look like an email"

app :: Component Unit Void
app = component \_ -> do
  form <- Huh.useFormWith _ { theme = Huh.Charm } account
  size <- useSize
  useKey [ Esc ] quit
  render do
    status <- form.status
    fields <- form.view
    width <- _.width <$> get size
    pure $ Tea.view $ Style.render page case status of
      Filling -> L.joinVertical L.left [ Style.render title " Create your account ", "", fields ]
      Done answer -> L.joinVertical L.left [ Style.render title " Welcome aboard ", "", summary (min 70 (width - 4)) answer, Style.render hint "esc to quit" ]
      Aborted -> Style.render hint "Maybe next time."
  where
  page = Style.do
    PadX 2
    PadY 1
  title = Style.do
    Bold true
    Fg C.butter
    Bg C.charple
  hint = Style.do
    Fg C.oyster

summary :: Int -> Account -> String
summary width answer = either identity identity (Glamour.render _ { theme = Dracula, width = width } markdown)
  where
  markdown = joinWith "\n"
    [ "# Hi " <> answer.name <> "!"
    , ""
    , "You're on the **" <> planName answer.plan <> "** plan. We'll write to `" <> answer.email <> "`."
    , ""
    , "## You want to build"
    , ""
    , joinWith "\n" (map ("- " <> _) (if answer.interests == [] then [ "something nobody's thought of yet" ] else answer.interests))
    , ""
    , if answer.terms then "> Terms accepted." else "> You didn't accept the terms, so this is just a preview."
    ]
  planName = case _ of
    Hobby -> "Hobby"
    Team -> "Team"
    Enterprise -> "Enterprise"
