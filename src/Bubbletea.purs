-- | Terminal UIs in the Elm architecture, on Bubble Tea.
-- |
-- |     main = Tea.run { init, update, view }
-- |
-- | Your model and your messages are ordinary PureScript types. `update` gets
-- | an `Event`: one of your messages, or something the terminal did.
module Bubbletea
  ( App
  , run
  , runIO
  , Event(..)
  , Size
  , MouseEvent
  , MouseAction(..)
  , MouseButton(..)

  , Cmd
  , none
  , batch
  , sequence
  , emit
  , perform
  , performWith
  , after
  , every
  , quit
  , interrupt
  , suspend
  , clearScreen
  , requestWindowSize
  , println
  , setClipboard
  , readClipboard
  , exec

  , View
  , view
  , altScreen
  , windowTitle
  , background
  , foreground
  , MouseMode(..)
  , mouse
  , reportFocus
  , cursor
  , content

  , NativeMsg
  , NativeCmd
  , fromNative
  , toNative
  , decode

  , Program
  , Running
  , start
  , startHeadless
  , startProgram
  , startProgramHeadless
  , wait
  , ended
  , send
  , sendEvent
  , stop
  , lastFrame
  , stripAnsi
  ) where

import Prelude

import Bubbletea.Key (Key)
import Bubbletea.Key as Key
import Data.Either (Either(..), either)
import Data.Int.Bits ((.&.), (.|.))
import Data.Array (findMap)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Newtype (un)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (fst, snd)
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Effect.Exception (error)
import Go.IO (IO, launchIO_, threadDelayWith, throwIO)
import Go.IO.Chan (ReceiveChan)
import Go.IO.Context (Context)
import Go.IO.Internal (IO(..)) as Internal
import Lipgloss (Color)

-- | A whole program: where it starts, how it reacts, what it shows.
type App model msg =
  { init :: model /\ Cmd msg
  , update :: Event msg -> model -> model /\ Cmd msg
  , view :: model -> View
  }

-- | Run the program until it quits.
run :: forall model msg. App model msg -> Effect Unit
run app = launchIO_ (void (runIO app))

-- | Run the program until it quits, and get its last model. Ending with
-- | ctrl+c or `interrupt` throws.
runIO :: forall model msg. App model msg -> IO model
runIO app = start app >>= wait

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

-- | What `update` reacts to: one of your messages, or the terminal.
-- |
-- | `Native` carries Bubble Tea's own messages, like a spinner's tick or a
-- | cursor's blink. Hand every event you don't use to your components.
data Event msg
  = Message msg
  | KeyPress Key
  | KeyRelease Key
  | Mouse MouseEvent
  | Resize Size
  | Paste String
  | Clipboard String
  | Focus
  | Blur
  | Native NativeMsg

type Size = { width :: Int, height :: Int }

type MouseEvent =
  { x :: Int
  , y :: Int
  , button :: MouseButton
  , action :: MouseAction
  , ctrl :: Boolean
  , alt :: Boolean
  , shift :: Boolean
  }

data MouseAction = Click | Release | Wheel | Motion

derive instance Eq MouseAction

data MouseButton
  = NoButton
  | LeftButton
  | MiddleButton
  | RightButton
  | WheelUp
  | WheelDown
  | WheelLeft
  | WheelRight
  | BackButton
  | ForwardButton

derive instance Eq MouseButton

-- | A message from Bubble Tea, as it is.
foreign import data NativeMsg :: Type

-- | Read one of Bubble Tea's messages.
decode :: forall msg. NativeMsg -> Event msg
decode native = messageImpl (terminal unit) Message native
  where
  terminal _ = case kindImpl native of
    kind
      | kind == kindKeyPress -> KeyPress (keyOf native)
      | kind == kindKeyRelease -> KeyRelease (keyOf native)
      | kind == kindMouseClick -> Mouse (mouseOf Click native)
      | kind == kindMouseRelease -> Mouse (mouseOf Release native)
      | kind == kindMouseWheel -> Mouse (mouseOf Wheel native)
      | kind == kindMouseMotion -> Mouse (mouseOf Motion native)
      | kind == kindResize -> Resize { width: widthImpl native, height: heightImpl native }
      | kind == kindPaste -> Paste (contentImpl native)
      | kind == kindFocus -> Focus
      | kind == kindBlur -> Blur
      | kind == kindClipboard -> Clipboard (contentImpl native)
      | otherwise -> Native native

foreign import kindImpl :: NativeMsg -> Int
foreign import kindKeyPress :: Int
foreign import kindKeyRelease :: Int
foreign import kindMouseClick :: Int
foreign import kindMouseRelease :: Int
foreign import kindMouseWheel :: Int
foreign import kindMouseMotion :: Int
foreign import kindResize :: Int
foreign import kindPaste :: Int
foreign import kindFocus :: Int
foreign import kindBlur :: Int
foreign import kindClipboard :: Int
foreign import messageImpl :: forall msg r. r -> (msg -> r) -> NativeMsg -> r
foreign import widthImpl :: NativeMsg -> Int
foreign import heightImpl :: NativeMsg -> Int
foreign import contentImpl :: NativeMsg -> String

-- | Bubble Tea's own message for an event, to hand to a Go component.
-- | `Message`s have none.
toNative :: forall msg. Event msg -> NativeMsg
toNative = case _ of
  KeyPress pressed -> keyPressNative (Key.toRune pressed.code) pressed.text (keyModifiers pressed) pressed.repeat
  KeyRelease released -> keyReleaseNative (Key.toRune released.code) released.text (keyModifiers released)
  Mouse event -> mouseNative (actionCode event.action) event.x event.y (buttonCode event.button) (mouseModifiers event)
  Resize size -> resizeNative size.width size.height
  Paste text -> pasteNative text
  Clipboard text -> clipboardNative text
  Focus -> focusNative
  Blur -> blurNative
  Message _ -> noNative
  Native native -> native
  where
  actionCode = case _ of
    Click -> kindMouseClick
    Release -> kindMouseRelease
    Wheel -> kindMouseWheel
    Motion -> kindMouseMotion

foreign import keyPressNative :: Int -> String -> Int -> Boolean -> NativeMsg
foreign import keyReleaseNative :: Int -> String -> Int -> NativeMsg
foreign import mouseNative :: Int -> Int -> Int -> Int -> Int -> NativeMsg
foreign import resizeNative :: Int -> Int -> NativeMsg
foreign import pasteNative :: String -> NativeMsg
foreign import clipboardNative :: String -> NativeMsg
foreign import focusNative :: NativeMsg
foreign import blurNative :: NativeMsg
foreign import noNative :: NativeMsg

keyOf :: NativeMsg -> Key
keyOf native = do
  let modifiers = keyModifiersImpl native
  let code = Key.fromRune (keyCodeImpl native)
  { code
  , text: keyTextImpl native
  , keystroke: keystrokeImpl native
  , ctrl: has modCtrl modifiers
  , alt: has modAlt modifiers
  , shift: has modShift modifiers
  , meta: has modMeta modifiers
  , super: has modSuper modifiers
  , hyper: has modHyper modifiers
  , repeat: keyRepeatImpl native
  }

foreign import keyCodeImpl :: NativeMsg -> Int
foreign import keyTextImpl :: NativeMsg -> String
foreign import keystrokeImpl :: NativeMsg -> String
foreign import keyModifiersImpl :: NativeMsg -> Int
foreign import keyRepeatImpl :: NativeMsg -> Boolean
foreign import modShift :: Int
foreign import modAlt :: Int
foreign import modCtrl :: Int
foreign import modMeta :: Int
foreign import modHyper :: Int
foreign import modSuper :: Int

keyModifiers :: Key -> Int
keyModifiers pressed =
  flag pressed.ctrl modCtrl
    .|. flag pressed.alt modAlt
    .|. flag pressed.shift modShift
    .|. flag pressed.meta modMeta
    .|. flag pressed.super modSuper
    .|. flag pressed.hyper modHyper

mouseOf :: MouseAction -> NativeMsg -> MouseEvent
mouseOf action native = do
  let modifiers = mouseModifiersImpl native
  { x: mouseXImpl native
  , y: mouseYImpl native
  , button: buttonOf (mouseButtonImpl native)
  , action
  , ctrl: has modCtrl modifiers
  , alt: has modAlt modifiers
  , shift: has modShift modifiers
  }

foreign import mouseXImpl :: NativeMsg -> Int
foreign import mouseYImpl :: NativeMsg -> Int
foreign import mouseButtonImpl :: NativeMsg -> Int
foreign import mouseModifiersImpl :: NativeMsg -> Int

mouseModifiers :: MouseEvent -> Int
mouseModifiers event = flag event.ctrl modCtrl .|. flag event.alt modAlt .|. flag event.shift modShift

buttons :: Array (MouseButton /\ Int)
buttons =
  [ LeftButton /\ mouseLeft
  , MiddleButton /\ mouseMiddle
  , RightButton /\ mouseRight
  , WheelUp /\ mouseWheelUp
  , WheelDown /\ mouseWheelDown
  , WheelLeft /\ mouseWheelLeft
  , WheelRight /\ mouseWheelRight
  , BackButton /\ mouseBackward
  , ForwardButton /\ mouseForward
  ]

foreign import mouseLeft :: Int
foreign import mouseMiddle :: Int
foreign import mouseRight :: Int
foreign import mouseWheelUp :: Int
foreign import mouseWheelDown :: Int
foreign import mouseWheelLeft :: Int
foreign import mouseWheelRight :: Int
foreign import mouseBackward :: Int
foreign import mouseForward :: Int

buttonOf :: Int -> MouseButton
buttonOf code = fromMaybe NoButton (findMap (\(button /\ known) -> if known == code then Just button else Nothing) buttons)

buttonCode :: MouseButton -> Int
buttonCode button = fromMaybe mouseNone (findMap (\(known /\ code) -> if known == button then Just code else Nothing) buttons)

foreign import mouseNone :: Int

has :: Int -> Int -> Boolean
has bit modifiers = modifiers .&. bit /= 0

flag :: Boolean -> Int -> Int
flag on bit = if on then bit else 0

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

-- | Something for Bubble Tea to do, which may answer with a message. Combine
-- | them with `<>`; `mempty` does nothing.
foreign import data Cmd :: Type -> Type

instance Functor Cmd where
  map = mapCmd

foreign import mapCmd :: forall a b. (a -> b) -> Cmd a -> Cmd b

instance Semigroup (Cmd msg) where
  append a b = batch [ a, b ]

instance Monoid (Cmd msg) where
  mempty = none

-- | Does nothing.
foreign import none :: forall msg. Cmd msg

-- | All at once.
batch :: forall msg. Array (Cmd msg) -> Cmd msg
batch = batchImpl

foreign import batchImpl :: forall msg. Array (Cmd msg) -> Cmd msg

-- | One after the other.
sequence :: forall msg. Array (Cmd msg) -> Cmd msg
sequence = sequenceImpl

foreign import sequenceImpl :: forall msg. Array (Cmd msg) -> Cmd msg

-- | Send yourself a message.
foreign import emit :: forall msg. msg -> Cmd msg

-- | Run an `IO` action on a goroutine of its own and send its result. Catch
-- | its errors yourself: one that escapes ends the program.
-- |
-- |     Tea.perform (threadDelay (Milliseconds 500.0) $> Loaded)
perform :: forall msg. IO msg -> Cmd msg
perform action = performWith \_ -> action

-- | `perform`, with a context that is done once the program ends, so that
-- | waits like `threadDelayWith` stop when the user quits. A message that
-- | comes after the end goes nowhere.
foreign import performWith :: forall msg. (Context -> IO msg) -> Cmd msg

-- | Send the message after a while, unless the program ends first.
after :: forall msg. Milliseconds -> msg -> Cmd msg
after duration msg = performWith \context -> threadDelayWith context duration $> msg

-- | Send the message at the next full interval of the clock, like every
-- | second on the second. Ask again to keep it going.
every :: forall msg. Milliseconds -> msg -> Cmd msg
every interval msg = performWith \context -> untilNext >>= threadDelayWith context <#> const msg
  where
  untilNext = Internal.IO (millisecondsToNextImpl (un Milliseconds interval)) <#> Milliseconds

foreign import millisecondsToNextImpl :: Number -> Effect Number

foreign import quit :: forall msg. Cmd msg

-- | Like ctrl+c: quit, and `run` fails.
foreign import interrupt :: forall msg. Cmd msg

-- | Like ctrl+z: hand the terminal back until the user resumes the program.
foreign import suspend :: forall msg. Cmd msg

foreign import clearScreen :: forall msg. Cmd msg

-- | Ask for a `Resize` with the terminal's size.
foreign import requestWindowSize :: forall msg. Cmd msg

-- | Ask for a `Clipboard` event with the clipboard's text.
foreign import readClipboard :: forall msg. Cmd msg

-- | Print a line above the program, where it stays after the program ends.
println :: forall msg. String -> Cmd msg
println line = fromNative (printlnImpl line)

foreign import printlnImpl :: String -> NativeCmd

setClipboard :: forall msg. String -> Cmd msg
setClipboard text = fromNative (setClipboardImpl text)

foreign import setClipboardImpl :: String -> NativeCmd

-- | Hand the terminal to another program, like `$EDITOR`, and get a message
-- | once it exits: `Nothing`, or what went wrong.
-- |
-- |     Tea.exec "vim" [ "notes.md" ] EditorClosed
exec :: forall msg. String -> Array String -> (Maybe String -> msg) -> Cmd msg
exec program arguments finished = execImpl program arguments (Just >>> finished) (finished Nothing)

foreign import execImpl :: forall msg. String -> Array String -> (String -> msg) -> msg -> Cmd msg

-- | Bubble Tea's own command, for Go components.
foreign import data NativeCmd :: Type

-- | A Go component's command. Its messages arrive as `Native` events.
fromNative :: forall msg. NativeCmd -> Cmd msg
fromNative = fromNativeImpl []

foreign import fromNativeImpl :: forall msg. Array msg -> NativeCmd -> Cmd msg

-- The empty array only fixes `msg` for Go, which can't infer it from the result.

--------------------------------------------------------------------------------
-- Views
--------------------------------------------------------------------------------

-- | A frame: the text on screen and how the terminal should show it.
-- |
-- |     Tea.view "hello" # Tea.altScreen # Tea.windowTitle "hello"
foreign import data View :: Type

view :: String -> View
view = viewImpl

foreign import viewImpl :: String -> View

-- | Take over the whole terminal; it comes back when the program ends.
foreign import altScreen :: View -> View

windowTitle :: String -> View -> View
windowTitle = windowTitleImpl

foreign import windowTitleImpl :: String -> View -> View

-- | The terminal's background color while the program runs.
background :: Color -> View -> View
background = backgroundImpl

foreign import backgroundImpl :: Color -> View -> View

-- | The terminal's text color while the program runs.
foreground :: Color -> View -> View
foreground = foregroundImpl

foreign import foregroundImpl :: Color -> View -> View

-- | `CellMotion` reports clicks, the wheel and drags; `AllMotion` every move.
data MouseMode = CellMotion | AllMotion

-- | Get `Mouse` events.
mouse :: MouseMode -> View -> View
mouse mode = mouseModeImpl case mode of
  CellMotion -> 1
  AllMotion -> 2

foreign import mouseModeImpl :: Int -> View -> View

-- | Get `Focus` and `Blur` events.
foreign import reportFocus :: View -> View

-- | Show the cursor at a column and row.
cursor :: { x :: Int, y :: Int } -> View -> View
cursor { x, y } = cursorImpl x y

foreign import cursorImpl :: Int -> Int -> View -> View

-- | The text of a frame.
content :: View -> String
content = viewContentImpl

foreign import viewContentImpl :: View -> String

--------------------------------------------------------------------------------
-- Programs, for when `run` isn't enough
--------------------------------------------------------------------------------

-- | A program that keeps its state itself, the way `Bubbletea.Hooks` does.
-- | Bubble Tea runs `update` and `view` on its own goroutine, one at a time;
-- | commands run on others.
type Program msg =
  { init :: Cmd msg
  , update :: Event msg -> IO (Cmd msg)
  , view :: IO View
  }

-- | A program that's running, and the model it ends with.
newtype Running model = Running (NativeRunning (Snapshot model))

-- | Bubble Tea's program, with the state Go keeps for it.
foreign import data NativeRunning :: Type -> Type

-- | The model as Go keeps it. Wrapped in a data type, it crosses into Go as
-- | the struct Iris makes for it: a bare record would be converted to a map
-- | and back on every update.
data Snapshot model = Snapshot model

-- | Start the program in the terminal, on a goroutine of its own.
start :: forall model msg. App model msg -> IO (Running model)
start = startAppWith noTerminal

-- | Start the program without a terminal: it reads no input and draws
-- | nothing, as if in a window of the given size. Drive it with `sendEvent`.
startHeadless :: forall model msg. Size -> App model msg -> IO (Running model)
startHeadless = startAppWith

startAppWith :: forall model msg. Size -> App model msg -> IO (Running model)
startAppWith size app =
  Internal.IO (startAppImpl size.width size.height fst snd (snapshot app.init) update view) <#> Running
  where
  update native (Snapshot model) = snapshot (app.update (decode native) model)
  view (Snapshot model) = app.view model
  snapshot (model /\ cmd) = Snapshot model /\ cmd

foreign import startAppImpl
  :: forall model msg
   . Int
  -> Int
  -> (Snapshot model /\ Cmd msg -> Snapshot model)
  -> (Snapshot model /\ Cmd msg -> Cmd msg)
  -> Snapshot model /\ Cmd msg
  -> (NativeMsg -> Snapshot model -> Snapshot model /\ Cmd msg)
  -> (Snapshot model -> View)
  -> Effect (NativeRunning (Snapshot model))

startProgram :: forall msg. Program msg -> IO (Running Unit)
startProgram = startProgramHeadless noTerminal

startProgramHeadless :: forall msg. Size -> Program msg -> IO (Running Unit)
startProgramHeadless size program =
  Internal.IO (startProgramImpl size.width size.height (Snapshot unit) program.init update program.view) <#> Running
  where
  update native = program.update (decode native)

foreign import startProgramImpl
  :: forall msg
   . Int
  -> Int
  -> Snapshot Unit
  -> Cmd msg
  -> (NativeMsg -> IO (Cmd msg))
  -> IO View
  -> Effect (NativeRunning (Snapshot Unit))

noTerminal :: Size
noTerminal = { width: 0, height: 0 }

-- | Wait for the program to end and get its last model. Ending with ctrl+c
-- | or `interrupt` throws.
wait :: forall model. Running model -> IO model
wait (Running running) = Internal.IO (waitImpl Left finished running) >>= either (error >>> throwIO) pure
  where
  finished (Snapshot model) = Right model

foreign import waitImpl :: forall s r. (String -> r) -> (s -> r) -> NativeRunning s -> Effect r

-- | Closed once the program has ended, to wait on with `Go.IO.Select`.
ended :: forall model. Running model -> ReceiveChan Unit
ended (Running running) = endedImpl running

foreign import endedImpl :: forall s. NativeRunning s -> ReceiveChan Unit

-- | Send a running program one of its messages, once it takes it.
send :: forall model msg. Running model -> msg -> IO Unit
send (Running running) msg = Internal.IO (sendImpl running msg)

foreign import sendImpl :: forall s msg. NativeRunning s -> msg -> Effect Unit

-- | Send a running program a key press, a resize, or any other event.
sendEvent :: forall model msg. Running model -> Event msg -> IO Unit
sendEvent (Running running) event = Internal.IO (sendNativeImpl running (toNative event))

foreign import sendNativeImpl :: forall s. NativeRunning s -> NativeMsg -> Effect Unit

-- | Ask a running program to quit.
stop :: forall model. Running model -> IO Unit
stop (Running running) = Internal.IO (stopImpl running)

foreign import stopImpl :: forall s. NativeRunning s -> Effect Unit

-- | The last frame the program showed.
lastFrame :: forall model. Running model -> IO String
lastFrame (Running running) = Internal.IO (lastFrameImpl running)

foreign import lastFrameImpl :: forall s. NativeRunning s -> Effect String

-- | Text without its colors and styles.
foreign import stripAnsi :: String -> String
