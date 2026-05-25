# Ergonomics plan

Ranked by visible impact on user code today.

## 1. Drop `unsafePerformEffect L.newStyle`

**Where:** `purescript-lipgloss/src/Lipgloss.purs` + `ffi/Lipgloss.go`.

`lipgloss.NewStyle()` in Go returns `lipgloss.Style{}` — a pure value, no
side effect. Current `newStyle :: Effect Style` forces every caller to
write `style = unsafePerformEffect L.newStyle` at the top of the module.

- Retype `newStyle :: Style`.
- FFI: change `exports["newStyle"] = func() Any { … }` to
  `exports["newStyle"] = lipgloss.NewStyle()`.
- Sweep call sites (small — only examples and any internal builders).

Expected diff: one line removed from every example that styles anything.

## 2. Painted-text helper with inherited bg

**Where:** new module `purescript-lipgloss/src/Lipgloss/Painted.purs`.

The "white bleeds through" trap means every span has to pass both fg and
bg. A `Painted` type carries an ambient background; spans only specify
foreground.

```purescript
newtype Painted = Painted { bg :: Color, text :: String }

paint :: Color -> Painter
paint bg =
  { plain : \fg s -> Painted { bg, text: render (fg' fg <> bg' bg) s }
  , bold  : \fg s -> Painted { bg, text: render (bold true <> fg' fg <> bg' bg) s }
  , dim   : \fg s -> Painted { bg, text: render (faint true <> fg' fg <> bg' bg) s }
  , raw   : \s    -> Painted { bg, text: s }
  }

instance Semigroup Painted where
  append (Painted a) (Painted b) = Painted { bg: a.bg, text: a.text <> b.text }
```

Usage:
```purescript
chrome = paint C.bbq
header = chrome.bold C.charple " CRUSH "
      <> chrome.plain C.smoke "  ~/Developer/markgraf"
      <> chrome.dim C.oyster " m modals · q quit "
```

Open question: how blank rows compose. Likely add `Painted.blankRow ::
Int -> Painted` that emits a width-`n` bg-painted space.

## 3. `useTheme`

**Where:** `purescript-bubbletea/src/Bubbletea/Hooks.purs` +
new module `purescript-bubbletea/src/Bubbletea/Theme.purs`.

Single hook returning the resolved palette so view code doesn't import
`Lipgloss.Charmtone` directly and theme swaps are a one-line change at
the root.

```purescript
type Theme =
  { bgBase :: Color, bgChrome :: Color, bgPanel :: Color
  , fgBase :: Color, fgSubtle :: Color, fgMostSubtle :: Color
  , primary :: Color, accent :: Color, keyword :: Color
  , success :: Color, warning :: Color, error :: Color, info :: Color
  }

charmtonePantera :: Theme  -- ports crush's quickStyle defaults
charmtoneObsidiana :: Theme

useTheme :: Component Theme
```

Mechanism: a single "theme slot" at index 0 set by `runComponentWith`'s
ProgramOptions. Default = Pantera. Swap via `runWithTheme theme app`.

## 4. Layout DSL over join/place

**Where:** new module `purescript-lipgloss/src/Lipgloss/Layout.purs`.

Replaces the manual `widthBefore + widthAfter` arithmetic in
crush-mockup's header and the `span bg bg " "` blank-row trick.

```purescript
data Layout
  = Text Painted
  | Row Position (Array Layout)
  | Col Position (Array Layout)
  | Fixed Int Layout
  | Flex Int Layout
  | Pad Int Int Int Int Layout
  | Border BorderStyle Color Layout

renderLayout :: { width :: Int, height :: Int } -> Layout -> String
```

The renderer walks the tree, sums fixed widths, distributes leftover
across `Flex` children proportionally, and inserts bg-painted spacers.
No user-side `max 0 (size.width - 90)`.

## 5. Border defaults

**Where:** `purescript-lipgloss/src/Lipgloss.purs`.

Today: `border L.roundedBorder { top: true, right: true, bottom: true, left: true }`.

Add:
```purescript
borderAll :: BorderStyle -> Style -> Style
borderAll b = border b { top: true, right: true, bottom: true, left: true }

borderSides :: BorderStyle -> { top :: Boolean, … } -> Style -> Style
borderSides = border  -- alias; the explicit name signals intent
```

Sweep call sites; keep `border` for the rare "all-false-except-one" cases.

## 6. `useChild` for bubbles components

**Where:** `purescript-bubbletea/src/Bubbletea/Hooks.purs` + a new
`Bubbles.Hookable` typeclass living in `purescript-bubbles`.

The headline ergonomics win. Today raw TEA forces:

```purescript
Right (TextInputMsg im) -> do
  let new /\ cmd = TextInput.update im model.input
  model { input = new } /\ map TextInputMsg cmd
Left sys -> do
  let new /\ cmd = TextInput.handleSystem sys model.input
  model { input = new } /\ map TextInputMsg cmd
```

Target:
```purescript
input <- useChild $ TextInput.spec
  { placeholder: "Pikachu", autofocus: true }

pure $ defaultView (TextInput.view input.handle)
```

Mechanism:
- `Bubbles.Hookable` declares `type Msg c`, `update`, `handleSystem`, `view`.
- `useChild` allocates two slots: child state + an opaque sub-id used to
  tag/untag the wrapped `HookMsg`.
- Wraps child Cmds: `map (UserHook <<< ChildMsg subId)`.
- In `matchSystem`: dispatch `ChildMsg` to the right child by id; also
  forward unhandled `SystemMsg` to every child's `handleSystem`.
- Returns `{ handle :: c, set :: c -> Cmd HookMsg }` so users can poke
  state directly when they need to.

Open questions:
- Per-child cmd init: pull from a `Hookable.init :: c -> Cmd (Msg c)`?
- Heterogeneous children in one slot vector: `unsafeCoerce`-erased and
  re-typed at dispatch via the typeclass dictionary stored alongside.

## 7. `useEffect` / `useEffectOnce`

**Where:** `purescript-bubbletea/src/Bubbletea/Hooks.purs`.

`useCmd` exists but is init-only. Add dep-tracked variants:

```purescript
useEffectOnce :: Cmd HookMsg -> Component Unit
-- Already covered by useCmd. Keep as alias for readability.

useEffect :: forall a. Eq a => a -> (a -> Cmd HookMsg) -> Component Unit
-- Re-fires the cmd whenever `a` changes between renders.
```

Mechanism:
- Slot stores the previous dep value.
- On render, if `Eq` says it changed, emit the cmd via `initCmds`.
- Edge case: first render always fires (no prior).

Use case from crush-mockup: a `useEffect modal openModalCmd` could fire
a one-shot animation when the modal opens.

---

## Suggested order

1. Drop `unsafePerformEffect` (15 min, mechanical, zero risk).
2. `borderAll` (10 min, mechanical).
3. `Painted` (1–2h, new module, design choices around `Semigroup` width
   semantics).
4. `useTheme` (1h after Painted lands; gives examples a single import).
5. `useEffect` (30 min, isolated to Hooks).
6. `Layout` DSL (half day; biggest design surface, do it after Painted
   so Text nodes carry a Painted).
7. `useChild` (1 day; cross-package — needs `Bubbles.Hookable`
   threaded through every existing bubble).

Validate each by rewriting `examples/crush-mockup` and counting lines
deleted.
