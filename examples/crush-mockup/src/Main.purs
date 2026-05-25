module Main where

import Prelude

import Bubbletea (defaultView)
import Bubbletea as Tea
import Bubbletea.Hooks (Component, runComponentWith, useKey, useResize, useState)
import Bubbletea.Key (Key(..))
import Data.Tuple.Nested ((/\))
import Effect (Effect)
import Effect.Unsafe (unsafePerformEffect)
import Lipgloss as L
import Lipgloss.Charmtone as C

-- | lipgloss styles are immutable values; constructing one needs no real
-- | effect. Build a single empty style once and reuse it.
style :: L.Style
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

  pure $ (defaultView (render size modal)) { altScreen = true }

--------------------------------------------------------------------------------
-- Render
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
header size = headerStyle (logo <> diag <> dir <> pad <> hint)
  where
  headerStyle = L.render (L.width size.width (L.background C.pepper style))
  logo  = L.render (L.foreground C.charple (L.bold true style)) " CRUSH "
  diag  = L.render (L.foreground C.charcoal style) "╱╱╱╱╱"
  dir   = L.render (L.foreground C.smoke (L.paddingLeft 2 style)) "~/Developer/markgraf"
  pad   = L.render (L.width (max 0 (size.width - 60)) style) ""
  hint  = L.render (L.foreground C.oyster style) "m modals · q quit "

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
sidebar h = panel
  where
  panel = L.render
    ( L.width sidebarWidth
        $ L.height h
        $ L.background C.bbq
        $ L.paddingTop 1
        $ L.paddingLeft 2
        $ L.borderForeground C.charcoal
        $ L.borderStyle L.normalBorder
        $ L.border L.normalBorder { top: false, right: true, bottom: false, left: false }
        $ style
    )
    inner
  inner = L.joinVertical L.left
    [ sessionTitle "Refactor sidebar layout"
    , dim "2 hours ago"
    , ""
    , label "Model"
    , modelLine
    , ""
    , label "LSPs"
    , statusRow C.julep    "●" "gopls"
    , statusRow C.julep    "●" "typescript"
    , statusRow C.mustard  "●" "purescript"
    , ""
    , label "MCPs"
    , statusRow C.julep    "●" "linear"
    , statusRow C.sriracha "●" "github"
    , ""
    , label "Skills"
    , statusRow C.julep    "●" "markgraf"
    , statusRow C.julep    "●" "elk-port"
    , dim    "  …and 4 more"
    ]

sessionTitle :: String -> String
sessionTitle = L.render (L.foreground C.ash (L.bold true style))

dim :: String -> String
dim = L.render (L.foreground C.squid style)

label :: String -> String
label = L.render (L.foreground C.oyster (L.bold true style))

modelLine :: String
modelLine =
  L.render (L.foreground C.bok style) "◇ "
  <> L.render (L.foreground C.smoke style) "claude-opus-4-7  "
  <> L.render (L.foreground C.oyster style) "(42K · 12%)"

statusRow :: L.Color -> String -> String -> String
statusRow dot icon name =
  L.render (L.foreground dot style) icon
  <> " "
  <> L.render (L.foreground C.smoke style) name

--------------------------------------------------------------------------------
-- Chat / main pane
--------------------------------------------------------------------------------

chat :: Int -> Int -> String
chat w h = L.render
  ( L.width w
      $ L.height h
      $ L.background C.pepper
      $ L.paddingTop 1
      $ L.paddingLeft 2
      $ L.paddingRight 2
      $ style
  )
  inner
  where
  inner = L.joinVertical L.left
    [ userMsg "Recreate the crush look in PureScript with our hooks layer."
    , ""
    , assistantHeader
    , ""
    , L.render (L.foreground C.ash style)
        "I cloned charmbracelet/crush, lifted the full charmtone palette,"
    , L.render (L.foreground C.ash style)
        "and wired it through a sidebar + main + modal layout."
    , ""
    , toolCall "Read" "internal/ui/styles/themes.go"
    , toolCall "Write" "src/Lipgloss/Charmtone.purs"
    , toolCall "Write" "examples/crush-mockup/src/Main.purs"
    , ""
    , editorBox w
    ]

userMsg :: String -> String
userMsg s =
  L.render (L.foreground C.charple (L.bold true style)) "▌ "
  <> L.render (L.foreground C.ash style) s

assistantHeader :: String
assistantHeader =
  L.render (L.foreground C.bok style) "◇ "
  <> L.render (L.foreground C.smoke (L.bold true style)) "claude-opus-4-7 "
  <> L.render (L.foreground C.oyster style) "· thought for 3s"

toolCall :: String -> String -> String
toolCall verb arg =
  L.render (L.foreground C.julep style) "✓ "
  <> L.render (L.foreground C.malibu (L.bold true style)) verb
  <> " "
  <> L.render (L.foreground C.squid style) arg

editorBox :: Int -> String
editorBox w = L.render
  ( L.width (w - 6)
      $ L.background C.bbq
      $ L.foreground C.ash
      $ L.padding 0 1 0 1
      $ L.borderForeground C.charple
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
  (L.width size.width (L.background C.bbq style))
  ( pill C.charple C.butter " READY "
      <> seg C.smoke   "  main "
      <> seg C.oyster  "· clean  "
      <> seg C.julep   "● connected  "
      <> rightPad
      <> seg C.oyster  "↑/↓ scroll · enter send · m models · q quit "
  )
  where
  pill bg fg s = L.render (L.background bg (L.foreground fg (L.bold true style))) s
  seg fg s = L.render (L.foreground fg style) s
  rightPad = L.render (L.width (max 0 (size.width - 90)) style) ""

--------------------------------------------------------------------------------
-- Fullscreen "Models" modal
--------------------------------------------------------------------------------

modalView :: { width :: Int, height :: Int } -> String
modalView size = L.place size.width size.height L.center L.center inner
  where
  inner = L.render
    ( L.width 60
        $ L.background C.bbq
        $ L.foreground C.ash
        $ L.padding 1 3 1 3
        $ L.borderForeground C.dolly
        $ L.borderStyle L.roundedBorder
        $ L.border L.roundedBorder { top: true, right: true, bottom: true, left: true }
        $ style
    )
    ( L.joinVertical L.left
        [ L.render (L.foreground C.dolly (L.bold true style)) "Models"
        , L.render (L.foreground C.charcoal style) "──────────"
        , ""
        , modelRow true  "claude-opus-4-7"    "anthropic · 200K"
        , modelRow false "claude-sonnet-4-6"  "anthropic · 200K"
        , modelRow false "gpt-5"              "openai    · 256K"
        , modelRow false "gemini-3-pro"       "google    · 1M  "
        , modelRow false "grok-4-fast"        "xai       ·  64K"
        , ""
        , L.render (L.foreground C.oyster style) "  enter close · esc quit"
        ]
    )

modelRow :: Boolean -> String -> String -> String
modelRow selected name provider
  | selected =
      L.render (L.foreground C.bok style) "◆ "
        <> L.render (L.foreground C.butter (L.bold true style)) name
        <> "  "
        <> L.render (L.foreground C.smoke style) provider
  | otherwise =
      L.render (L.foreground C.oyster style) "◇ "
        <> L.render (L.foreground C.smoke style) name
        <> "  "
        <> L.render (L.foreground C.oyster style) provider
