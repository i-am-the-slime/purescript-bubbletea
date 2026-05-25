-- | A resolved palette for a Bubbletea app. View code reads colors by
-- | semantic role (`primary`, `bgLeastVisible`, `error`) instead of
-- | importing `Lipgloss.Charmtone` directly, so the whole app can be
-- | re-themed by swapping the value passed to `runWithTheme`.
-- |
-- | Field names and structure mirror crush's `quickStyleOpts` faithfully
-- | so ports between the two read the same.
module Bubbletea.Theme
  ( Theme
  , charmtonePantera
  , hypercrushObsidiana
  ) where

import Lipgloss (Color)
import Lipgloss.Charmtone as C

type Theme =
  { primary :: Color
  , secondary :: Color
  , accent :: Color
  , keyword :: Color

  , fgBase :: Color
  , fgMoreSubtle :: Color
  , fgSubtle :: Color
  , fgMostSubtle :: Color

  , onPrimary :: Color

  , bgBase :: Color
  , bgLeastVisible :: Color
  , bgLessVisible :: Color
  , bgMostVisible :: Color

  , separator :: Color

  , destructive :: Color
  , error :: Color
  , warningSubtle :: Color
  , warning :: Color
  , busy :: Color

  , info :: Color
  , infoMoreSubtle :: Color
  , infoMostSubtle :: Color

  , success :: Color
  , successMoreSubtle :: Color
  , successMostSubtle :: Color
  }

-- | The default theme from crush — Charmtone Pantera. Faithful port of
-- | `CharmtonePantera()` in `crush/internal/ui/styles/themes.go`.
charmtonePantera :: Theme
charmtonePantera =
  { primary: C.charple
  , secondary: C.dolly
  , accent: C.bok
  , keyword: C.blush

  , fgBase: C.ash
  , fgMoreSubtle: C.squid
  , fgSubtle: C.smoke
  , fgMostSubtle: C.oyster

  , onPrimary: C.butter

  , bgBase: C.pepper
  , bgLeastVisible: C.bbq
  , bgLessVisible: C.charcoal
  , bgMostVisible: C.iron

  , separator: C.charcoal

  , destructive: C.coral
  , error: C.sriracha
  , warningSubtle: C.zest
  , warning: C.mustard
  , busy: C.citron

  , info: C.malibu
  , infoMoreSubtle: C.sardine
  , infoMostSubtle: C.damson

  , success: C.julep
  , successMoreSubtle: C.bok
  , successMostSubtle: C.guac
  }

-- | Hypercrush Obsidiana — same palette as Pantera with `keyword` left
-- | unset (defaults to the secondary tone).
hypercrushObsidiana :: Theme
hypercrushObsidiana = charmtonePantera { keyword = C.dolly }
