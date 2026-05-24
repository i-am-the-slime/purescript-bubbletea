module Bubbletea
  ( Program
  , Cmd
  , Init
  , Update
  , View
  , Step
  , ViewSpec
  , defaultView
  , Cursor
  , CursorShape(..)
  , MouseMode(..)
  , SystemMsg(..)
  , KeyMsg
  , Rune(..)
  , Mods
  , noMods
  , MouseEvent
  , MouseAction(..)
  , MouseButton(..)
  , ProgramOptions
  , NewProgramArgs
  , defaultOptions
  , newProgram
  , runProgram
  , send
  , none
  , batch
  , sequence
  , quit
  , interrupt
  , suspend
  , clearScreen
  , execEffect
  , execAsync
  , execAff
  , tick
  , every
  , println
  , printf
  , execProcess
  , requestWindowSize
  , requestCursorPosition
  , setClipboard
  , readClipboard
  , setPrimaryClipboard
  , readPrimaryClipboard
  , keyEnter
  , keyTab
  , keyBackspace
  , keyEsc
  , keySpace
  , keyDelete
  , keyUp
  , keyDown
  , keyLeft
  , keyRight
  , keyHome
  , keyEnd
  , keyPgUp
  , keyPgDown
  , keyInsert
  , keyF
  ) where

import Prelude

import Data.Either (Either)
import Data.Function.Uncurried (Fn1, Fn2, Fn3, runFn1, runFn2, runFn3)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds)
import Data.Tuple.Nested (type (/\))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)
import Effect.Uncurried (EffectFn1, EffectFn2, runEffectFn1, runEffectFn2)

foreign import data Program :: Type -> Type

foreign import data Cmd :: Type -> Type

foreign import mapCmdImpl :: forall a b. Fn2 (a -> b) (Cmd a) (Cmd b)
foreign import applyCmdImpl :: forall a b. Fn2 (Cmd (a -> b)) (Cmd a) (Cmd b)
foreign import pureCmdImpl :: forall a. Fn1 a (Cmd a)

instance Functor Cmd where
  map = runFn2 mapCmdImpl

instance Apply Cmd where
  apply = runFn2 applyCmdImpl

instance Applicative Cmd where
  pure = runFn1 pureCmdImpl

type Init model msg = model /\ Cmd msg
type Step model msg = model /\ Cmd msg
type Update model msg = model -> Either SystemMsg msg -> Step model msg
type View model = model -> ViewSpec

-- | Mirrors bubbletea v2 `tea.View`. The content + per-frame display state.
-- | Everything except `content` defaults sensibly via `defaultView`.
type ViewSpec =
  { content :: String
  , altScreen :: Boolean
  , windowTitle :: Maybe String
  , cursor :: Maybe Cursor
  , backgroundColor :: Maybe String
  , foregroundColor :: Maybe String
  , mouseMode :: MouseMode
  , reportFocus :: Boolean
  , disableBracketedPaste :: Boolean
  , disableKeyEnhancements :: Boolean
  , keyReleases :: Boolean
  , uniformKeyLayout :: Boolean
  }

defaultView :: String -> ViewSpec
defaultView content =
  { content
  , altScreen: false
  , windowTitle: Nothing
  , cursor: Nothing
  , backgroundColor: Nothing
  , foregroundColor: Nothing
  , mouseMode: MouseModeNone
  , reportFocus: false
  , disableBracketedPaste: false
  , disableKeyEnhancements: false
  , keyReleases: false
  , uniformKeyLayout: false
  }

type Cursor =
  { x :: Int
  , y :: Int
  , shape :: CursorShape
  , blink :: Boolean
  , color :: Maybe String
  }

data CursorShape = CursorBlock | CursorUnderline | CursorBar

data MouseMode = MouseModeNone | MouseModeCellMotion | MouseModeAllMotion

data SystemMsg
  = KeyPress KeyMsg
  | KeyRelease KeyMsg
  | Resize { width :: Int, height :: Int }
  | Mouse MouseEvent
  | Focus
  | Blur
  | Paste String
  | CursorPosition { row :: Int, col :: Int }
  | BackgroundColor String
  | ForegroundColor String
  | InterruptReceived

-- | A bubbletea key code. Most printable keys have `Rune` equal to their
-- | Unicode codepoint (e.g. `Rune 97` is 'a'). Special keys (arrows, function
-- | keys) use codepoints above `unicode.MaxRune` and won't round-trip through
-- | UTF-8 — compare them via the exported constants (`keyUp`, `keyEnter`, …).
newtype Rune = Rune Int

derive newtype instance Eq Rune
derive newtype instance Ord Rune
derive newtype instance Show Rune

type KeyMsg =
  { code :: Rune
  , text :: String
  , mod :: Mods
  , baseCode :: Rune
  , shiftedCode :: Rune
  , isRepeat :: Boolean
  }

type Mods =
  { shift :: Boolean
  , alt :: Boolean
  , ctrl :: Boolean
  , meta :: Boolean
  , hyper :: Boolean
  , super :: Boolean
  , capsLock :: Boolean
  , numLock :: Boolean
  , scrollLock :: Boolean
  }

noMods :: Mods
noMods =
  { shift: false, alt: false, ctrl: false, meta: false, hyper: false
  , super: false, capsLock: false, numLock: false, scrollLock: false
  }

type MouseEvent =
  { x :: Int
  , y :: Int
  , button :: MouseButton
  , action :: MouseAction
  , mod :: Mods
  }

data MouseAction = MousePress | MouseRelease | MouseMotion | MouseWheel

data MouseButton
  = MouseLeft
  | MouseMiddle
  | MouseRight
  | MouseBackward
  | MouseForward
  | MouseWheelUp
  | MouseWheelDown
  | MouseWheelLeft
  | MouseWheelRight
  | MouseNone

-- | Program-wide options. Per-frame display config (altScreen, mouse, colors)
-- | lives on `ViewSpec` instead.
type ProgramOptions =
  { fps :: Int
  , withoutSignalHandler :: Boolean
  , withoutCatchPanics :: Boolean
  , withoutRenderer :: Boolean
  }

defaultOptions :: ProgramOptions
defaultOptions =
  { fps: 60
  , withoutSignalHandler: false
  , withoutCatchPanics: false
  , withoutRenderer: false
  }

type NewProgramArgs model msg =
  { init :: Init model msg
  , update :: Update model msg
  , view :: View model
  , options :: ProgramOptions
  }

foreign import newProgramImpl
  :: forall model msg. EffectFn1 (NewProgramArgs model msg) (Program msg)

newProgram :: forall model msg. NewProgramArgs model msg -> Effect (Program msg)
newProgram = runEffectFn1 newProgramImpl

foreign import runProgramImpl :: forall msg. EffectFn1 (Program msg) (Either String Unit)

runProgram :: forall msg. Program msg -> Effect (Either String Unit)
runProgram = runEffectFn1 runProgramImpl

foreign import sendImpl :: forall msg. EffectFn2 (Program msg) msg Unit

send :: forall msg. Program msg -> msg -> Effect Unit
send = runEffectFn2 sendImpl

foreign import none :: forall msg. Cmd msg

foreign import batchImpl :: forall msg. Fn1 (Array (Cmd msg)) (Cmd msg)

batch :: forall msg. Array (Cmd msg) -> Cmd msg
batch = runFn1 batchImpl

foreign import sequenceImpl :: forall msg. Fn1 (Array (Cmd msg)) (Cmd msg)

sequence :: forall msg. Array (Cmd msg) -> Cmd msg
sequence = runFn1 sequenceImpl

foreign import quit :: forall msg. Cmd msg
foreign import interrupt :: forall msg. Cmd msg
foreign import suspend :: forall msg. Cmd msg
foreign import clearScreen :: forall msg. Cmd msg
foreign import requestWindowSize :: forall msg. Cmd msg
foreign import requestCursorPosition :: forall msg. Cmd msg
foreign import readClipboard :: forall msg. Cmd msg
foreign import readPrimaryClipboard :: forall msg. Cmd msg

foreign import setClipboardImpl :: forall msg. Fn1 String (Cmd msg)

setClipboard :: forall msg. String -> Cmd msg
setClipboard = runFn1 setClipboardImpl

foreign import setPrimaryClipboardImpl :: forall msg. Fn1 String (Cmd msg)

setPrimaryClipboard :: forall msg. String -> Cmd msg
setPrimaryClipboard = runFn1 setPrimaryClipboardImpl

foreign import execEffectImpl :: forall msg. Fn1 (Effect msg) (Cmd msg)

execEffect :: forall msg. Effect msg -> Cmd msg
execEffect = runFn1 execEffectImpl

foreign import execAsyncImpl
  :: forall msg. Fn1 ((msg -> Effect Unit) -> Effect Unit) (Cmd msg)

-- | Build a `Cmd` from a callback-style async operation. The supplied function
-- | receives a `resolve` continuation and is run on a Bubble Tea worker
-- | goroutine — it must call `resolve` exactly once when the result is ready.
execAsync :: forall msg. ((msg -> Effect Unit) -> Effect Unit) -> Cmd msg
execAsync = runFn1 execAsyncImpl

-- | Build a `Cmd` from an `Aff` action. Errors crash the worker goroutine;
-- | handle them in the `Aff` itself if you want them surfaced as messages.
execAff :: forall msg. Aff msg -> Cmd msg
execAff aff = execAsync \resolve ->
  launchAff_ do
    msg <- aff
    resolve msg # liftEffect

foreign import tickImpl :: forall msg. Fn2 Milliseconds (Effect msg) (Cmd msg)

tick :: forall msg. Milliseconds -> Effect msg -> Cmd msg
tick = runFn2 tickImpl

foreign import everyImpl :: forall msg. Fn2 Milliseconds (Effect msg) (Cmd msg)

every :: forall msg. Milliseconds -> Effect msg -> Cmd msg
every = runFn2 everyImpl

foreign import printlnImpl :: forall msg. Fn1 String (Cmd msg)

-- | Print a line above the alt-screen viewport (scrolled history). Useful for
-- | logging without breaking the live view.
println :: forall msg. String -> Cmd msg
println = runFn1 printlnImpl

foreign import printfImpl :: forall msg. Fn2 String (Array String) (Cmd msg)

-- | `printf template args` — Go-style format string interpolated with the
-- | given string arguments, then printed above the viewport.
printf :: forall msg. String -> Array String -> Cmd msg
printf = runFn2 printfImpl

foreign import execProcessImpl
  :: forall msg
   . Fn3 String (Array String) (Maybe String -> Effect msg) (Cmd msg)

-- | Suspend Bubble Tea, shell out to the given command (e.g. `$EDITOR`),
-- | then resume. The callback receives `Nothing` on success or `Just err` on
-- | failure, and the resulting `msg` is dispatched once the child exits.
execProcess
  :: forall msg
   . { command :: String, args :: Array String }
  -> (Maybe String -> Effect msg)
  -> Cmd msg
execProcess { command, args } k = runFn3 execProcessImpl command args k

foreign import keyEnter :: Rune
foreign import keyTab :: Rune
foreign import keyBackspace :: Rune
foreign import keyEsc :: Rune
foreign import keySpace :: Rune
foreign import keyDelete :: Rune
foreign import keyUp :: Rune
foreign import keyDown :: Rune
foreign import keyLeft :: Rune
foreign import keyRight :: Rune
foreign import keyHome :: Rune
foreign import keyEnd :: Rune
foreign import keyPgUp :: Rune
foreign import keyPgDown :: Rune
foreign import keyInsert :: Rune

foreign import keyFImpl :: Fn1 Int Rune

keyF :: Int -> Rune
keyF = runFn1 keyFImpl
