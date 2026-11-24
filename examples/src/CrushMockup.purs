module CrushMockup (main, app) where

import Prelude

import Bubbletea as Tea
import Bubbletea.Hooks (Component, component, get, modify, quit, render, runComponent, useKey, useSize, useState, useTheme)
import Bubbletea.Key (KeyCode(..))
import Bubbletea.Theme (Theme)
import Data.Array as Array
import Data.String (Pattern(..), split) as String
import Data.String.Common (joinWith) as String
import Effect (Effect)
import Lipgloss (Color)
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Painted (Painted, Painter, blankRow, padToWidth, paint, unpaint)
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style

main :: Effect Unit
main = runComponent app

app :: Component Unit Void
app = component \_ -> do
  theme <- useTheme
  size <- useSize
  modal <- useState false
  selected <- useState 0

  useKey [ Char 'q', Esc ] quit
  useKey [ Char 'm' ] (modify modal not)
  useKey [ Enter ] (modify modal (const false))
  useKey [ Up, Char 'k' ] (modify selected \i -> max 0 (i - 1))
  useKey [ Down, Char 'j' ] (modify selected \i -> min (modelCount - 1) (i + 1))

  render ado
    s <- get size
    m <- get modal
    i <- get selected
    in Tea.view (screen theme s m i) # Tea.altScreen # Tea.background C.pepper # Tea.foreground C.ash

--------------------------------------------------------------------------------
-- Top-level layout
--------------------------------------------------------------------------------

screen :: Theme -> { width :: Int, height :: Int } -> Boolean -> Int -> String
screen theme size modal selected
  | modal = L.placeOverlay { x: max 0 ((size.width - L.stringWidth dialog) / 2), y: max 0 ((size.height - L.stringHeight dialog) / 2) } dialog (mainView theme size)
      where
      dialog = card theme selected
  | otherwise = mainView theme size

mainView :: Theme -> { width :: Int, height :: Int } -> String
mainView theme size = L.joinVertical L.left
  [ header theme size
  , body theme size
  , statusBar theme size
  ]

--------------------------------------------------------------------------------
-- Header
--------------------------------------------------------------------------------

header :: Theme -> { width :: Int, height :: Int } -> String
header theme size = Style.render s
  $ unpaint
  $ chrome.bold theme.primary " CRUSH "
      <> chrome.plain C.charcoal "╱╱╱╱╱"
      <> chrome.plain theme.fgSubtle "  ~/Developer/markgraf"
      <> blankRow theme.bgLeastVisible (max 0 (size.width - widthBefore - widthAfter))
      <> chrome.dim theme.fgMostSubtle "m modals · q quit "
  where
  s = Style.do
    Width size.width
    Bg theme.bgLeastVisible
  chrome = paint theme.bgLeastVisible
  widthBefore = 7 + 5 + 22
  widthAfter = 19

--------------------------------------------------------------------------------
-- Body = sidebar + chat
--------------------------------------------------------------------------------

body :: Theme -> { width :: Int, height :: Int } -> String
body theme size = L.joinHorizontal L.top
  [ sidebar theme h
  , chat theme (size.width - sidebarWidth) h
  ]
  where
  h = max 5 (size.height - 4)

sidebarWidth :: Int
sidebarWidth = 32

sidebar :: Theme -> Int -> String
sidebar theme h = Style.render s
  $ String.joinWith "\n" (rows <> Array.replicate fillerCount blank)
  where
  rows =
      [ blank
      , row $ chrome.bold theme.fgBase "Refactor sidebar layout"
      , row $ chrome.plain C.squid "2 hours ago"
      , blank
      , row $ chrome.bold theme.fgMostSubtle "Model"
      , row $ modelLine chrome theme
      , blank
      , row $ chrome.bold theme.fgMostSubtle "LSPs"
      , row $ statusRow chrome theme.success "●" "gopls"
      , row $ statusRow chrome theme.success "●" "typescript"
      , row $ statusRow chrome theme.warning "●" "purescript"
      , blank
      , row $ chrome.bold theme.fgMostSubtle "MCPs"
      , row $ statusRow chrome theme.success "●" "linear"
      , row $ statusRow chrome theme.error   "●" "github"
      , blank
      , row $ chrome.bold theme.fgMostSubtle "Skills"
      , row $ statusRow chrome theme.success "●" "markgraf"
      , row $ statusRow chrome theme.success "●" "elk-port"
      , row $ chrome.plain theme.fgMostSubtle "  …and 4 more"
      ]
  fillerCount = max 0 (h - Array.length rows)
  s = Style.do
    Border L.normalBorder Style.right
    BorderFg C.charcoal
    BorderBg theme.bgLeastVisible
  contentW = sidebarWidth - 1 -- border takes one cell
  row p = unpaint (gutter 2 <> padToWidth (contentW - 3) p <> gutter 1)
  gutter n = blankRow theme.bgLeastVisible n
  chrome = paint theme.bgLeastVisible
  blank = unpaint (blankRow theme.bgLeastVisible contentW)

modelLine :: Painter -> Theme -> Painted
modelLine chrome theme =
  chrome.plain theme.keyword "◇ "
    <> chrome.plain theme.fgSubtle "claude-opus-4-7 "
    <> chrome.plain theme.fgMostSubtle "42K·12%"

statusRow :: Painter -> Color -> String -> String -> Painted
statusRow chrome dot icon name =
  chrome.plain dot icon
    <> chrome.plain C.smoke (" " <> name)

--------------------------------------------------------------------------------
-- Chat / main pane
--------------------------------------------------------------------------------

chat :: Theme -> Int -> Int -> String
chat theme w h = Style.render s
  $ String.joinWith "\n"
      (topRows <> Array.replicate fillerCount blank <> editorBoxRows theme w)
  where
  topRows =
      [ blank
      , row $ userMsg pane theme "Recreate the crush look in PureScript with our hooks layer."
      , blank
      , row $ assistantHeader pane theme
      , blank
      , row $ pane.plain theme.fgBase "I cloned charmbracelet/crush, lifted the full charmtone palette,"
      , row $ pane.plain theme.fgBase "and wired it through a sidebar + main + modal layout."
      , blank
      , row $ toolCall pane theme "Read"  "internal/ui/styles/themes.go"
      , row $ toolCall pane theme "Write" "src/Lipgloss/Charmtone.purs"
      , row $ toolCall pane theme "Write" "examples/crush-mockup/src/Main.purs"
      , blank
      ]
  editorRowsCount = 3
  fillerCount = max 0 (h - Array.length topRows - editorRowsCount)
  s = Style.do
    Fg theme.fgBase
  row p = unpaint (gutter 2 <> padToWidth (w - 4) p <> gutter 2)
  gutter n = blankRow theme.bgBase n
  pane = paint theme.bgBase
  blank = unpaint (blankRow theme.bgBase w)

editorBoxRows :: Theme -> Int -> Array String
editorBoxRows theme w =
  map padLine (String.split (String.Pattern "\n") (editorBox theme w))
  where
  padLine line = line <> unpaint (blankRow theme.bgBase (max 0 (w - L.stringWidth line)))

userMsg :: Painter -> Theme -> String -> Painted
userMsg pane theme s =
  pane.bold theme.primary "▌ "
    <> pane.plain theme.fgBase s

assistantHeader :: Painter -> Theme -> Painted
assistantHeader pane theme =
  pane.plain theme.keyword "◇ "
    <> pane.bold theme.fgSubtle "claude-opus-4-7 "
    <> pane.plain theme.fgMostSubtle "· thought for 3s"

toolCall :: Painter -> Theme -> String -> String -> Painted
toolCall pane theme verb arg =
  pane.plain theme.success "✓ "
    <> pane.bold theme.accent verb
    <> pane.plain C.squid (" " <> arg)

editorBox :: Theme -> Int -> String
editorBox theme w = Style.render s "::: ask anything (m for models)"
  where
  s = Style.do
    Width w
    Bg theme.bgLeastVisible
    Fg theme.fgBase
    PadX 1
    Border L.roundedBorder Style.all
    BorderFg theme.primary
    BorderBg theme.bgBase

--------------------------------------------------------------------------------
-- Status bar
--------------------------------------------------------------------------------

statusBar :: Theme -> { width :: Int, height :: Int } -> String
statusBar theme size = Style.render s
  $ unpaint
  $ chrome.bold C.butter " READY "
      <> chrome.plain theme.fgSubtle "  main "
      <> chrome.plain theme.fgMostSubtle "· clean  "
      <> chrome.plain theme.success "● connected  "
      <> blankRow theme.bgLeastVisible (max 0 (size.width - 90))
      <> chrome.plain theme.fgMostSubtle "↑/↓ scroll · enter send · m models · q quit "
  where
  s = Style.do
    Width size.width
    Bg theme.bgLeastVisible
  chrome = paint theme.bgLeastVisible

--------------------------------------------------------------------------------
-- Fullscreen "Models" modal
--------------------------------------------------------------------------------

models :: Array { name :: String, provider :: String }
models =
  [ { name: "claude-opus-4-7",   provider: "anthropic · 200K" }
  , { name: "claude-sonnet-4-6", provider: "anthropic · 200K" }
  , { name: "gpt-5",             provider: "openai    · 256K" }
  , { name: "gemini-3-pro",      provider: "google    · 1M  " }
  , { name: "grok-4-fast",       provider: "xai       ·  64K" }
  ]

modelCount :: Int
modelCount = Array.length models

card :: Theme -> Int -> String
card theme selected = Style.render s
  $ L.joinVertical L.left
      ( [ blank
        , row $ chrome.bold C.dolly "Models"
        , row $ chrome.plain C.charcoal (repeatStr "─" (contentW - 6))
        , blank
        ]
        <> Array.mapWithIndex
             (\i m -> row $ modelRow chrome theme (i == selected) m.name m.provider)
             models
        <>
        [ blank
        , row $ chrome.plain theme.fgMostSubtle "  ↑/↓ navigate · enter close · esc quit"
        , blank
        ]
      )
  where
  s = Style.do
    Width cardWidth
    Bg theme.bgLeastVisible
    Fg theme.fgBase
    Border L.roundedBorder Style.all
    BorderFg C.dolly
    BorderBg theme.bgBase
  cardWidth = 60
  contentW = cardWidth - 2 -- border takes one cell each side
  -- 3-left, 3-right gutter baked in.
  row p = unpaint (gutter <> padToWidth (contentW - 6) p <> gutter)
  gutter = blankRow theme.bgLeastVisible 3
  chrome = paint theme.bgLeastVisible
  blank = unpaint (blankRow theme.bgLeastVisible contentW)

repeatStr :: String -> Int -> String
repeatStr _ 0 = ""
repeatStr s n = s <> repeatStr s (n - 1)

modelRow :: Painter -> Theme -> Boolean -> String -> String -> Painted
modelRow chrome theme selected name provider
  | selected =
      chrome.plain theme.keyword "◆ "
        <> chrome.bold C.butter name
        <> chrome.plain theme.fgSubtle ("  " <> provider)
  | otherwise =
      chrome.plain theme.fgMostSubtle "◇ "
        <> chrome.plain theme.fgSubtle name
        <> chrome.plain theme.fgMostSubtle ("  " <> provider)
