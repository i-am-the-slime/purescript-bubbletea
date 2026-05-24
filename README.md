# purescript-bubbletea

PureScript bindings to [Charm's Bubbletea v2](https://github.com/charmbracelet/bubbletea), compiled to Go via the [psgo backend](https://github.com/i-am-the-slime/purescript-go). Build Elm-architecture TUIs that run natively.

Companion repos:
- [purescript-lipgloss](../purescript-lipgloss) — styles, layouts, borders
- [purescript-bubbles](../purescript-bubbles) — reusable components (TextInput, Viewport, Table, FilePicker, Textarea, Progress, Paginator, Stopwatch, Timer, Help, List, Spinner)

## Two ways to write a TUI

### Hooks (recommended for new code)

```purescript
import Bubbletea.Hooks (Component, runComponent, useKey, useState)
import Bubbletea.Key (Key(..))

counter :: Component Tea.ViewSpec
counter = do
  count /\ setCount <- useState 0

  useKey [ Enter, Esc, Char 'q' ] Tea.quit
  useKey [ Up,   Char 'k' ]       (setCount (count + 1))
  useKey [ Down, Char 'j' ]       (setCount (count - 1))
  useKey [ Char 'r' ]             (setCount 0)

  pure $ Tea.defaultView ("Counter: " <> show count <> "\n")

main = runComponent counter
```

No explicit `Model`, `Msg`, or `update` function. State lives in slots indexed
by call order (React-style: call hooks unconditionally and in the same order
every render). The full surface is `useState`, `useKey`, `useCmd`, and
`runComponent` / `runComponentWith`.

### Raw TEA (when you need full control)

```
model -> (Either SystemMsg msg) -> model /\ Cmd msg
```

- `SystemMsg` is built-in input: `KeyPress`, `MouseEvent`, `Resize`, `Paste`, etc.
- `msg` is your own message ADT.
- `Cmd msg` is an async side-effect that eventually emits a `msg`.
- The view is a pure `model -> ViewSpec`.

## Quick start

```purescript
module Main where

import Prelude
import Bubbletea as Tea
import Bubbletea.Key as Key
import Data.Either (Either(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)

type Model = { count :: Int }

data Msg = Tick

update :: Model -> Either Tea.SystemMsg Msg -> Model /\ Tea.Cmd Msg
update model = case _ of
  Right Tick -> model { count = model.count + 1 } /\ Tea.none
  Left (Tea.KeyPress key)
    | Key.matches quit key -> model /\ Tea.quit
    | Key.matches up key   -> model { count = model.count + 1 } /\ Tea.none
  _ -> model /\ Tea.none
  where
  quit = Key.binding { runes: [ Tea.keyEsc ], texts: [ "ctrl+c", "q" ] }
  up   = Key.binding { runes: [ Tea.keyUp ],  texts: [ "k" ] }

view :: Model -> Tea.ViewSpec
view model = Tea.defaultView ("Count: " <> show model.count <> "\n(k to bump, q to quit)\n")

main :: Effect Unit
main = do
  program <- Tea.newProgram
    { init: { count: 0 } /\ Tea.none
    , update
    , view
    , options: Tea.defaultOptions
    }
  _ <- Tea.runProgram program
  pure unit
```

See `examples/counter/` for the raw-TEA version and `examples/hooks-counter/`
for the hooks version of the same program.

## Commands cheat-sheet

| Cmd | Purpose |
| --- | --- |
| `Tea.quit` / `Tea.interrupt` / `Tea.suspend` | end / pause the program |
| `Tea.clearScreen` | wipe scrollback |
| `Tea.tick d eff` / `Tea.every d eff` | one-shot / repeating timers |
| `Tea.execEffect eff` / `Tea.execAff aff` | run side-effects, emit a msg |
| `Tea.println s` / `Tea.printf t args` | print above the alt-screen |
| `Tea.execProcess { command, args } k` | shell out (`$EDITOR`, etc.); resume with `k` |
| `Tea.setClipboard s` / `Tea.readClipboard` | clipboard I/O |
| `Tea.requestWindowSize` / `Tea.requestCursorPosition` | terminal queries |

## Building an example

Each example carries its own `spago.yaml` plus a Go module that links the PS-generated code with the FFI loader:

```bash
cd examples/counter
spago build                                          # PureScript -> Go via psgo
go get project.localhost/purescript-native/output    # one-time
go build -o counter project.localhost/purescript-native/output/Main
./counter
```

Example directory layout (mirrored across `purescript-bubbles/examples/*`):

```
examples/counter/
├── spago.yaml              # PS package + psgo backend
├── src/Main.purs
├── go.mod                  # top-level Go module (replaces wired to local FFI repos)
├── output/                 # psgo output (PS modules as Go packages)
│   └── go.mod
└── purescript-native/
    ├── ffi_loader.go       # blank-imports every PS dep's FFI package
    └── go.mod
```

## Integrating bubbles components

The `Bubbles.*` modules each expose `handleSystem :: SystemMsg -> Component -> Component /\ Cmd Msg`. Forward any `SystemMsg` you don't intercept yourself:

```purescript
update model = case _ of
  Right (TextInputMsg im) -> do
    let new /\ cmd = TextInput.update im model.input
    model { input = new } /\ map TextInputMsg cmd
  Left sys -> case sys of
    Tea.KeyPress key | Key.matches quit key -> model /\ Tea.quit
    _ -> do
      let new /\ cmd = TextInput.handleSystem sys model.input
      model { input = new } /\ map TextInputMsg cmd
```

The component's `Msg` is opaque — wrap it in your own variant (`TextInputMsg TextInput.Msg`) and `map MyMsg` over any `Cmd` it returns. Cmds emitted from `init` (like `TextInput.blink`) must also be mapped through your wrapper.

## Status

Bubbletea v2 (v2.0.0-beta.5), lipgloss v2 (v2.0.0-beta.1), bubbles v2 (v2.0.0-beta.1).

This is pre-release. The API will break.
