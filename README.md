# purescript-bubbletea

Terminal UIs in PureScript, on [Bubble Tea](https://github.com/charmbracelet/bubbletea). Compile with
[googoo](https://github.com/i-am-the-slime/iris-go-backend) and you get a single native binary.

```purescript
module Counter (main, app, Model) where

import Prelude

import Bubbletea (App, Cmd, Event(..))
import Bubbletea as Tea
import Bubbletea.Key (KeyCode(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)

type Model = { count :: Int }

data Msg = Reset

main :: Effect Unit
main = Tea.run app

app :: App Model Msg
app = { init: { count: 0 } /\ mempty, update, view }

update :: Event Msg -> Model -> Model /\ Cmd Msg
update event model = case event of
  KeyPress { code: Char 'q' } -> model /\ Tea.quit
  KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
  KeyPress { code: Up } -> model { count = model.count + 1 } /\ mempty
  KeyPress { code: Down } -> model { count = model.count - 1 } /\ mempty
  KeyPress { code: Char 'r' } -> model /\ Tea.emit Reset
  Message Reset -> { count: 0 } /\ mempty
  _ -> model /\ mempty

view :: Model -> Tea.View
view model = Tea.view ("Counter: " <> show model.count <> "\n\n  ↑/↓ count · r reset · q quit\n")
```

## Getting it

Take the [Go package set](https://github.com/rowtype-yoga/purescript-go-package-sets) and add
Bubble Tea and [Lip Gloss](https://github.com/i-am-the-slime/purescript-lipgloss) from GitHub:

```yaml
package:
  name: counter
  dependencies:
    - bubbletea
    - effect
    - prelude
    - tuples
  run:
    main: Counter
workspace:
  packageSet:
    url: https://raw.githubusercontent.com/rowtype-yoga/purescript-go-package-sets/go-0.1.18-20261126/packages.json
  extraPackages:
    bubbletea:
      git: https://github.com/i-am-the-slime/purescript-bubbletea.git
      ref: v0.2.0
    lipgloss:
      git: https://github.com/i-am-the-slime/purescript-lipgloss.git
      ref: v0.1.0
```

Put the counter in `src/Counter.purs` and off you go:

```bash
googoo run --go
```

`googoo go` builds the binary without running it and tells you where it put it. You need googoo
0.1.18-go.3 or newer and Go 1.27.

Your model and your messages are plain PureScript types, and so is everything in Go: the model
becomes a Go struct, the commands a `Cmd[Msg]`.

## Events

`update` gets an `Event`: one of your `Message`s, or something the terminal did.

| Event | |
| --- | --- |
| `Message msg` | a message from one of your commands |
| `KeyPress key`, `KeyRelease key` | a key; releases only where the terminal reports them |
| `Mouse event` | clicks, wheel and motion, once you ask for them with `Tea.mouse` |
| `Resize { width, height }` | the terminal's size, at the start and whenever it changes |
| `Paste text`, `Clipboard text` | a paste, or the answer to `readClipboard` |
| `Focus`, `Blur` | the terminal window, once you ask with `Tea.reportFocus` |
| `Native msg` | Bubble Tea's own messages, like a spinner's tick: hand them to your components |

## Keys are data

A key is a record, so you match on the fields you care about:

```purescript
KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
KeyPress { code: Up } -> ...
KeyPress { keystroke: "shift+tab" } -> ...
```

`code` is a `KeyCode` (`Char 'a'`, `Enter`, `Tab`, `Esc`, `Space`, `Backspace`, `Up`, `PgDown`,
`F 5`, …), `text` is what the key types, and `keystroke` is how Bubble Tea spells it. There are
`ctrl`, `alt`, `shift`, `meta`, `super` and `hyper` flags, and `repeat` while a key is held down.

`Bubbletea.Key` also builds keys (`key Enter`, `char 'q'`, `ctrl 'c'`, `shift Tab`) and
`Binding`s, keystrokes with help text for `Bubbles.Help`.

## Commands

A `Cmd msg` is something for Bubble Tea to do, which may answer with a message. Combine them
with `<>`; `mempty` does nothing.

| Command | |
| --- | --- |
| `emit msg` | send yourself a message |
| `perform io` | run a [go-io](https://github.com/i-am-the-slime/purescript-go/tree/main/packages/go-io) `IO` action on a goroutine of its own and send its result |
| `performWith \context -> io` | the same, with a `Context` that's done once the program ends |
| `after (Milliseconds 500.0) msg` | send the message later |
| `every (Milliseconds 1000.0) msg` | send it on the next full second (ask again to keep going) |
| `batch [ … ]`, `sequence [ … ]` | all at once, or one after the other |
| `quit`, `interrupt`, `suspend` | stop, stop like ctrl+c, or hand the terminal back like ctrl+z |
| `exec "vim" [ "notes.md" ] EditorClosed` | hand the terminal to another program until it exits |
| `println "done"` | print above the program; it stays after the program ends |
| `clearScreen`, `requestWindowSize`, `setClipboard text`, `readClipboard` | the terminal |

Bubble Tea runs every command on a goroutine of its own. When the program ends, `after`, `every`
and anything that waits with `performWith`'s context stop right away, so quitting leaves nothing
behind:

```purescript
Tea.performWith \context -> threadDelayWith context task.takes $> TaskDone i
```

Catch errors in `perform` yourself: one that escapes ends the program.

## Views

```purescript
view model = Tea.view (screen model) # Tea.altScreen # Tea.background C.pepper # Tea.foreground C.ash
```

`altScreen` takes over the whole terminal until the program ends. There's also `windowTitle`,
`mouse CellMotion`, `reportFocus` and `cursor { x, y }`. Style the text with
[purescript-lipgloss](https://github.com/i-am-the-slime/purescript-lipgloss).

## Hooks

No model, no messages, no `update`. A component keeps its own state:

```purescript
counter :: Component Unit Void
counter = component \_ -> do
  count <- useState 0

  useKey [ Esc, Char 'q' ] quit
  useKey [ Up, Char 'k' ] (modify count (_ + 1))
  useKey [ Down, Char 'j' ] (modify count (_ - 1))
  useKey [ Char 'r' ] (set count 0)

  render do
    n <- get count
    pure (Tea.view ("Counter: " <> show n))

main :: Effect Unit
main = runComponent counter
```

The hooks run once, when the component starts, and `render` runs for every frame. So there are no
rules about calling hooks in the same order, and a handler always sees the latest state, even one
that runs from a timer an hour later.

| Hook | |
| --- | --- |
| `useState initial` | a piece of state: `get`, `set`, `modify` |
| `useKey [ Up, Char 'k' ] action` | keys pressed without ctrl or alt |
| `useKeystroke [ "ctrl+c" ] action` | keystrokes as Bubble Tea spells them |
| `useEvent \event -> …` | every event |
| `useSize`, `useResize` | the terminal's size |
| `useTick (Milliseconds 100.0) action` | again and again |
| `useCommand cmd` | a command when the component starts |
| `useEffect (get selected) \i -> …` | whenever the value changes, and once at the start |
| `useAsync io` | `Loading`, then `Failure` or `Success` |
| `useFocusRing n` | which of n things has the focus |
| `useModel initial update` | keep an Elm-style component in state and hand it every event |
| `useTheme` | the colors from `runWithTheme` |

Handlers and `render` are `Action`s: `get`, `set`, `modify`, `quit`, `command cmd` and
`liftIO`. A command's messages are actions too, and they run when they come back:

```purescript
useCommand (Tea.perform (fetchWeather <#> set weather))
```

Bubble Tea runs handlers and frames on one goroutine, one at a time, and commands on others, so a
`State` is an `IORef` and an action that comes back from a command runs with the others, never
beside them.

## Props and messages

A component can take props from its parent and tell it things. Its messages are any type you like:

```purescript
data CounterMessage = Changed Int | Done

counter :: Component { start :: Int } CounterMessage
counter = component \{ props, emit } -> do
  count <- useState =<< liftAction (props <#> _.start)
  useKey [ Up ] (modify count (_ + 1) *> (get count >>= emit <<< Changed))
  useKey [ Enter ] (emit Done)
  render (get count <#> \n -> Tea.view ("Count: " <> show n))
```

The parent mounts it while it sets up, handles what it emits, and shows what it renders:

```purescript
shown <- mount counter { start: 3 } case _ of
  Changed n -> set lastSeen n
  Done -> quit
render (shown <#> \child -> Tea.view (Tea.content child))
```

`props` always reads what the parent passes now. `mountWith counter (get start <#> { start: _ })`
passes props from the parent's state, and `mountEach todoItem (get todos <#> map { todo: _ })
\i message -> …` mounts one child per element, by position, as Todo's rows do. Children keep their
own state. A component without props or messages is a `Component Unit Void`, and that's what
`runComponent` runs; it also takes the bare hooks of one.

## Components

The [bubbles](https://github.com/i-am-the-slime/purescript-bubbles) work both ways. In `update`, hand them the events you don't
handle yourself:

```purescript
_ -> do
  let input /\ cmd = TextInput.update event model.input
  model { input = input } /\ cmd
```

With hooks, it's one line:

```purescript
input <- TextInput.useTextInput _ { placeholder = "What needs doing?" }
```

## Testing without a terminal

`Bubbletea.Testing` runs a program headless, presses the keys you script, and gives you the last
frame (without colors), the model, and whether it quit. It's `IO`; `toAff` runs it in a spec:

```purescript
it "counts and quits" do
  result <- Testing.run [ Type "kkk", Press (key Down), Type "q" ] Counter.app # toAff
  result.model.count `shouldEqual` 2
  result.frame `shouldSatisfy` contains (Pattern "Counter: 2")
  result.quit `shouldEqual` true
```

The steps are `Press key`, `Type "text"`, `ResizeTo { width, height }`, `PasteText "text"` and
`Wait (Milliseconds 100.0)`. `runComponent` does the same for hooks.

## Examples

```bash
cd examples
googoo run --go -p bubbletea-examples --main Counter     # also: HooksCounter, Todo, Deploy, Signup,
                                                         #       CrushMockup, MarkgrafStatic
googoo run --go -p bubbletea-examples --main Test.Main   # drives every example headless
```

- **Todo**: hooks, a text field, Lip Gloss, and a `todoItem` component per row. `a` adds, `x` ticks off, `d` deletes.
- **Deploy**: the Elm way, with a spinner, `performWith` and a [Harmonica](https://github.com/i-am-the-slime/purescript-harmonica) spring on the progress bar.
- **Signup**: a [Huh](https://github.com/i-am-the-slime/purescript-huh) form inside a component, and a [Glamour](https://github.com/i-am-the-slime/purescript-glamour) welcome.
- **CrushMockup**, **MarkgrafStatic**: full-screen layouts with Lip Gloss.
- **[ticker-dashboard](examples/ticker-dashboard)**: live stock quotes over gRPC from
  [yoga-connect](https://github.com/rowtype-yoga/purescript-yoga-connect), a row component per
  symbol with `mountEach`, sparklines, and reconnecting when the ticker goes away.

## Changes from the old bindings

- `update` is `Event msg -> model -> model /\ Cmd msg` instead of `model -> Either SystemMsg msg -> …`.
- Keys are records with a `KeyCode`; `Key.binding { runes, texts }` became `Key.binding [ "q", "ctrl+c" ] { key, desc }`.
- `newProgram`/`runProgram` became `run` (and `runIO` for the last model). `ViewSpec` and
  `defaultView` became `View` with `view`, `altScreen`, `background`, …
- `Cmd` has `<>` and `mempty`; `none` is still there. `execEffect`/`execAff`/`tick` are now
  `perform` (of an `IO` action) and `after`, and take plain messages. There's no `Aff`: commands are
  go-io `IO` on goroutines.
- Hooks run once and keep state in `State`s. `useState` returns a `State` instead of a value and a
  setter, so `useStateM`, `Setter`, `Modifier`, `usePrevious` and `useChild` are gone; `useCmd` is
  `useCommand`, `runComponentWith` is gone, and components come with their own hooks.
- Bubble Tea v2.1 from `charm.land`.

## Go only

There are no `.js` files: this package only works with googoo's Go backend. The specs:

```bash
googoo run --go -p bubbletea --main Test.Main
```
