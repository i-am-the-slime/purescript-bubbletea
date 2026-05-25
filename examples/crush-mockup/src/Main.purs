module Main where

import Prelude

import Bubbletea (defaultView)
import Bubbletea as Tea
import Bubbletea.Hooks (Component, runComponentWith, useKey, useResize, useState)
import Bubbletea.Key (Key(..))
import Data.Maybe (Maybe(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Unsafe (unsafePerformEffect)
import Lipgloss (Color, Style)
import Lipgloss as L
import Lipgloss.Charmtone as C

style :: Style
style = unsafePerformEffect L.newStyle

main :: Effect Unit
main = runComponentWith Tea.defaultOptions { withoutCatchPanics = true } app

app :: Component Tea.ViewSpec
app = do
  size /\ setSize <- useState { width: 120, height: 30 }
  modal /\ setModal <- useState false

  useResize setSize
  useKey [ Char 'q', Esc ]           Tea.quit
  useKey [ Char 'm' ]                (setModal (not modal))
  useKey [ Enter ]                   (setModal false)

  pure $ (defaultView (render size modal))
    { altScreen = true
    , backgroundColor = Just "#201F26" -- Pepper, so alt-screen baseline is dark
    , foregroundColor = Just "#DFDBDD" -- Ash
    }

--------------------------------------------------------------------------------
-- Render helpers — every span sets BOTH fg and bg so a light terminal theme
-- cannot bleed through.
--------------------------------------------------------------------------------

span :: Color -> Color -> String -> String
span fgC bgC = L.render (L.foreground fgC (L.background bgC style))

bold :: Color -> Color -> String -> String
bold fgC bgC = L.render (L.foreground fgC (L.background bgC (L.bold true style)))

-- Background colors used in this mockup.
bgChrome :: Color
bgChrome = C.bbq   -- header / sidebar / status bar

bgPane :: Color
bgPane = C.pepper  -- main chat area

--------------------------------------------------------------------------------
-- Top-level layout
--------------------------------------------------------------------------------

render :: { width :: Int, height :: Int } -> Boolean -> String
render size modal
  | modal = modalView size
  | otherwise = mainView size

mainView :: { width :: Int, height :: Int } -> String
mainView size = L.joinVertical L.left [ header size, body size, statusBar size ]

--------------------------------------------------------------------------------
-- Header
--------------------------------------------------------------------------------

header :: { width :: Int, height :: Int } -> String
header size = L.render
  (L.width size.width (L.background bgChrome style))
  (logo <> diag <> dir <> pad <> hint)
  where
  logo = bold C.charple   bgChrome " CRUSH "
  diag = span C.charcoal  bgChrome "╱╱╱╱╱"
  dir  = span C.smoke     bgChrome "  ~/Developer/markgraf"
  hint = span C.oyster    bgChrome "m modals · q quit "
  pad  = L.render (L.width (max 0 (size.width - widthBefore - widthAfter)) (L.background bgChrome style)) ""
  widthBefore = 7 + 5 + 22
  widthAfter  = 19

--------------------------------------------------------------------------------
-- Body = sidebar + chat
--------------------------------------------------------------------------------

body :: { width :: Int, height :: Int } -> String
body size = L.joinHorizontal L.top [ sidebar h, chat (size.width - sidebarWidth) h ]
  where
  h = max 5 (size.height - 4)

sidebarWidth :: Int
sidebarWidth = 32

sidebar :: Int -> String
sidebar h = L.render
  ( L.width sidebarWidth
      $ L.height h
      $ L.background bgChrome
      $ L.foreground C.smoke
      $ L.paddingTop 1
      $ L.paddingLeft 2
      $ L.paddingRight 1
      $ L.borderForeground C.charcoal
      $ L.borderBackground bgChrome
      $ L.borderStyle L.normalBorder
      $ L.border L.normalBorder { top: false, right: true, bottom: false, left: false }
      $ style
  )
  ( L.joinVertical L.left
      [ bold C.ash    bgChrome "Refactor sidebar layout"
      , span C.squid  bgChrome "2 hours ago"
      , blank
      , bold C.oyster bgChrome "Model"
      , modelLine
      , blank
      , bold C.oyster bgChrome "LSPs"
      , statusRow C.julep    "●" "gopls"
      , statusRow C.julep    "●" "typescript"
      , statusRow C.mustard  "●" "purescript"
      , blank
      , bold C.oyster bgChrome "MCPs"
      , statusRow C.julep    "●" "linear"
      , statusRow C.sriracha "●" "github"
      , blank
      , bold C.oyster bgChrome "Skills"
      , statusRow C.julep    "●" "markgraf"
      , statusRow C.julep    "●" "elk-port"
      , span C.oyster bgChrome "  …and 4 more"
      ]
  )
  where
  blank = span bgChrome bgChrome " "

modelLine :: String
modelLine =
  span C.bok    bgChrome "◇ "
  <> span C.smoke  bgChrome "claude-opus-4-7  "
  <> span C.oyster bgChrome "(42K · 12%)"

statusRow :: Color -> String -> String -> String
statusRow dot icon name =
  span dot     bgChrome icon
  <> span C.smoke bgChrome (" " <> name)

--------------------------------------------------------------------------------
-- Chat / main pane
--------------------------------------------------------------------------------

chat :: Int -> Int -> String
chat w h = L.render
  ( L.width w
      $ L.height h
      $ L.background bgPane
      $ L.foreground C.ash
      $ L.paddingTop 1
      $ L.paddingLeft 2
      $ L.paddingRight 2
      $ style
  )
  ( L.joinVertical L.left
      [ userMsg "Recreate the crush look in PureScript with our hooks layer."
      , blank
      , assistantHeader
      , blank
      , span C.ash bgPane "I cloned charmbracelet/crush, lifted the full charmtone palette,"
      , span C.ash bgPane "and wired it through a sidebar + main + modal layout."
      , blank
      , toolCall "Read"  "internal/ui/styles/themes.go"
      , toolCall "Write" "src/Lipgloss/Charmtone.purs"
      , toolCall "Write" "examples/crush-mockup/src/Main.purs"
      , blank
      , editorBox w
      ]
  )
  where
  blank = span bgPane bgPane " "

userMsg :: String -> String
userMsg s =
  bold C.charple bgPane "▌ "
  <> span C.ash  bgPane s

assistantHeader :: String
assistantHeader =
  span C.bok    bgPane "◇ "
  <> bold C.smoke  bgPane "claude-opus-4-7 "
  <> span C.oyster bgPane "· thought for 3s"

toolCall :: String -> String -> String
toolCall verb arg =
  span C.julep  bgPane "✓ "
  <> bold C.malibu bgPane verb
  <> span C.squid  bgPane (" " <> arg)

editorBox :: Int -> String
editorBox w = L.render
  ( L.width (w - 6)
      $ L.background C.bbq
      $ L.foreground C.ash
      $ L.padding 0 1 0 1
      $ L.borderForeground C.charple
      $ L.borderBackground bgPane
      $ L.borderStyle L.roundedBorder
      $ L.border L.roundedBorder { top: true, right: true, bottom: true, left: true }
      $ style
  )
  ("::: ask anything (m for models)")

--------------------------------------------------------------------------------
-- Status bar
--------------------------------------------------------------------------------

statusBar :: { width :: Int, height :: Int } -> String
statusBar size = L.render
  (L.width size.width (L.background bgChrome style))
  ( bold C.butter  C.charple " READY "
      <> span C.smoke  bgChrome "  main "
      <> span C.oyster bgChrome "· clean  "
      <> span C.julep  bgChrome "● connected  "
      <> padCell
      <> span C.oyster bgChrome "↑/↓ scroll · enter send · m models · q quit "
  )
  where
  padCell = L.render (L.width (max 0 (size.width - 90)) (L.background bgChrome style)) ""

--------------------------------------------------------------------------------
-- Fullscreen "Models" modal
--------------------------------------------------------------------------------

modalView :: { width :: Int, height :: Int } -> String
modalView size = L.render
  (L.width size.width (L.height size.height (L.background bgPane style)))
  (L.place size.width size.height L.center L.center card)
  where
  card = L.render
    ( L.width 60
        $ L.background C.bbq
        $ L.foreground C.ash
        $ L.padding 1 3 1 3
        $ L.borderForeground C.dolly
        $ L.borderBackground bgPane
        $ L.borderStyle L.roundedBorder
        $ L.border L.roundedBorder { top: true, right: true, bottom: true, left: true }
        $ style
    )
    ( L.joinVertical L.left
        [ bold C.dolly    C.bbq "Models"
        , span C.charcoal C.bbq "──────────────────────────────────────────────────────"
        , blank
        , modelRow true  "claude-opus-4-7"    "anthropic · 200K"
        , modelRow false "claude-sonnet-4-6"  "anthropic · 200K"
        , modelRow false "gpt-5"              "openai    · 256K"
        , modelRow false "gemini-3-pro"       "google    · 1M  "
        , modelRow false "grok-4-fast"        "xai       ·  64K"
        , blank
        , span C.oyster C.bbq "  enter close · esc quit"
        ]
    )
  blank = span C.bbq C.bbq " "

modelRow :: Boolean -> String -> String -> String
modelRow selected name provider
  | selected =
      span C.bok    C.bbq "◆ "
        <> bold C.butter C.bbq name
        <> span C.smoke  C.bbq ("  " <> provider)
  | otherwise =
      span C.oyster C.bbq "◇ "
        <> span C.smoke  C.bbq name
        <> span C.oyster C.bbq ("  " <> provider)
