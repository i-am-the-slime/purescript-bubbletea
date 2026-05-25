-- | A resolved palette for a Bubbletea app. View code reads colors by
-- | semantic role (`primary`, `bgPanel`, `error`) instead of importing
-- | `Lipgloss.Charmtone` directly, so the whole app can be re-themed by
-- | swapping the value passed to `runWithTheme`.
module Bubbletea.Theme
  ( Theme
  , charmtonePantera
  , charmtoneObsidiana
  ) where

import Lipgloss (Color)
import Lipgloss.Charmtone as C

type Theme =
  { bgBase :: Color
  , bgChrome :: Color
  , bgPanel :: Color
  , fgBase :: Color
  , fgSubtle :: Color
  , fgMostSubtle :: Color
  , primary :: Color
  , accent :: Color
  , keyword :: Color
  , success :: Color
  , warning :: Color
  , error :: Color
  , info :: Color
  }

-- | Crush's default dark theme.
charmtonePantera :: Theme
charmtonePantera =
  { bgBase: C.pepper
  , bgChrome: C.bbq
  , bgPanel: C.charcoal
  , fgBase: C.ash
  , fgSubtle: C.smoke
  , fgMostSubtle: C.oyster
  , primary: C.charple
  , accent: C.malibu
  , keyword: C.bok
  , success: C.julep
  , warning: C.mustard
  , error: C.sriracha
  , info: C.malibu
  }

-- | A deeper, higher-contrast dark variant.
charmtoneObsidiana :: Theme
charmtoneObsidiana =
  { bgBase: C.charcoal
  , bgChrome: C.pepper
  , bgPanel: C.bbq
  , fgBase: C.butter
  , fgSubtle: C.ash
  , fgMostSubtle: C.smoke
  , primary: C.malibu
  , accent: C.charple
  , keyword: C.bok
  , success: C.julep
  , warning: C.mustard
  , error: C.coral
  , info: C.malibu
  }
