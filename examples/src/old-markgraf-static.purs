module Main where

import Prelude

import Bubbletea (defaultView)
import Bubbletea as Tea
import Bubbletea.Hooks (Component, runComponentWith, useKey, useResize, useState)
import Bubbletea.Key (Key(..))
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.String.Common (joinWith) as String
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Lipgloss (Columns(..), Horizontal(..), Rows(..), Text(..), Vertical(..))
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style

main :: Effect Unit
main = runComponentWith Tea.defaultOptions { withoutCatchPanics = true } app

app :: Component Tea.ViewSpec
app = do
  size /\ setSize <- useState { width: 120, height: 30 }
  useResize setSize
  useKey [ Char 'q', Esc ] Tea.quit
  pure $ (defaultView (frame size))
    { altScreen = true
    , backgroundColor = Just "#1A1A1F"
    , foregroundColor = Just "#DFDBDD"
    }

--------------------------------------------------------------------------------
-- The frame
--------------------------------------------------------------------------------

frame :: { width :: Int, height :: Int } -> String
frame size = L.place (L.Width size.width) (L.Height size.height)
  (Horizontal L.center) (Vertical L.center) (Text diagram)
  where
  diagram = L.joinVertical (Horizontal L.left) $ Rows
    [ title
    , " "
    , L.joinHorizontal (Vertical L.center) $ Columns
        [ node "Client"
        , labeledEdge "GET /user/42" "arrives at the API"
        , node "API"
        , labeledEdge "falls through to" "the source of truth"
        , node "Database"
        ]
    , " "
    , subtitle
    ]

--------------------------------------------------------------------------------
-- Title / subtitle
--------------------------------------------------------------------------------

title :: String
title = Style.render s (Text "DB joins the story")
  where
  s = Style.do
    Fg C.dolly
    Bold true

subtitle :: String
subtitle = Style.render s (Text "frame 1 of 1")
  where
  s = Style.do
    Fg C.squid
    Italic true

--------------------------------------------------------------------------------
-- Nodes — rounded box, content sets the size.
--------------------------------------------------------------------------------

node :: String -> String
node label = Style.render s (Text label)
  where
  s = Style.do
    Border L.roundedBorder Style.all
    BorderFg C.charple
    Fg C.ash
    PadX 2

--------------------------------------------------------------------------------
-- Edges: a vertical stack with two centered labels, an arrow line, and two
-- blank rows so the arrow lines up with the node centers (a 3-line node
-- with 2-cell PadX has its middle at row 1 of 3 → we add 2 blank rows below
-- so the edge column's middle row is the arrow).
--------------------------------------------------------------------------------

labeledEdge :: String -> String -> String
labeledEdge label1 label2 = L.joinVertical (Horizontal L.center) $ Rows
  [ lab label1
  , lab label2
  , arrow
  , pad
  , pad
  ]
  where
  w = max minLen (max (L.stringWidth label1) (L.stringWidth label2)) + 2
  minLen = 14
  arrow = String.joinWith "" (Array.replicate (w - 1) "─") <> "▶"
  lab s = Style.render labS (Text s)
  labS = Style.do
    Fg C.smoke
  pad = Style.render padS (Text "")
  padS = Style.do
    Width w
