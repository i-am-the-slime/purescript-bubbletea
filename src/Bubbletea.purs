module Bubbletea
  ( Program
  , Cmd
  , Init
  , Update
  , View
  , Step
  , SystemMsg(..)
  , KeyMsg
  , Rune(..)
  , Mods
  , noMods
  , MouseEvent
  , MouseAction(..)
  , MouseButton(..)
  , ProgramOptions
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
  , clearScrollArea
  , enterAltScreen
  , exitAltScreen
  , showCursor
  , hideCursor
  , enableMouseCellMotion
  , enableMouseAllMotion
  , disableMouse
  , enableBracketedPaste
  , disableBracketedPaste
  , enableReportFocus
  , disableReportFocus
  , setWindowTitle
  , windowSize
  , printLine
  , execEffect
  , tick
  , every
  -- Named key constants (bubbletea v2 KeyCode values)
  , keyEnter
  , keyTab
  , keyShiftTab
  , keyBackspace
  , keyDelete
  , keyEsc
  , keySpace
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
import Data.Function.Uncurried (Fn1, Fn2, runFn1, runFn2)
import Data.Time.Duration (Milliseconds)
import Data.Tuple.Nested (type (/\))
import Effect (Effect)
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

type View model = model -> String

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

-- | A single Unicode codepoint. Newtype over String for cheap FFI.
newtype Rune = Rune String

derive newtype instance Eq Rune
derive newtype instance Ord Rune
derive newtype instance Show Rune

-- | Mirrors bubbletea v2 `Key`. `code` is the canonical key (Enter, 'a', etc.);
-- | `text` is the printable input it produced (often equal to code for letters,
-- | empty for control keys); `baseCode`/`shiftedCode` reveal physical-layout
-- | info on terminals that report it. `isRepeat` is true for held-key repeats.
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

type ProgramOptions =
  { altScreen :: Boolean
  , mouseCellMotion :: Boolean
  , mouseAllMotion :: Boolean
  , bracketedPaste :: Boolean
  , reportFocus :: Boolean
  , withoutSignalHandler :: Boolean
  , withoutCatchPanics :: Boolean
  , fps :: Int
  }

defaultOptions :: ProgramOptions
defaultOptions =
  { altScreen: false
  , mouseCellMotion: false
  , mouseAllMotion: false
  , bracketedPaste: true
  , reportFocus: false
  , withoutSignalHandler: false
  , withoutCatchPanics: false
  , fps: 60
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
foreign import clearScrollArea :: forall msg. Cmd msg
foreign import enterAltScreen :: forall msg. Cmd msg
foreign import exitAltScreen :: forall msg. Cmd msg
foreign import showCursor :: forall msg. Cmd msg
foreign import hideCursor :: forall msg. Cmd msg
foreign import enableMouseCellMotion :: forall msg. Cmd msg
foreign import enableMouseAllMotion :: forall msg. Cmd msg
foreign import disableMouse :: forall msg. Cmd msg
foreign import enableBracketedPaste :: forall msg. Cmd msg
foreign import disableBracketedPaste :: forall msg. Cmd msg
foreign import enableReportFocus :: forall msg. Cmd msg
foreign import disableReportFocus :: forall msg. Cmd msg

foreign import setWindowTitleImpl :: forall msg. Fn1 String (Cmd msg)

setWindowTitle :: forall msg. String -> Cmd msg
setWindowTitle = runFn1 setWindowTitleImpl

foreign import windowSize :: forall msg. Cmd msg

foreign import printLineImpl :: forall msg. Fn1 String (Cmd msg)

printLine :: forall msg. String -> Cmd msg
printLine = runFn1 printLineImpl

foreign import execEffectImpl :: forall msg. Fn1 (Effect msg) (Cmd msg)

execEffect :: forall msg. Effect msg -> Cmd msg
execEffect = runFn1 execEffectImpl

foreign import tickImpl :: forall msg. Fn2 Milliseconds (Effect msg) (Cmd msg)

tick :: forall msg. Milliseconds -> Effect msg -> Cmd msg
tick = runFn2 tickImpl

foreign import everyImpl :: forall msg. Fn2 Milliseconds (Effect msg) (Cmd msg)

every :: forall msg. Milliseconds -> Effect msg -> Cmd msg
every = runFn2 everyImpl

--------------------------------------------------------------------------------
-- Named key constants. Mirror `tea.KeyXxx` rune values from bubbletea v2.
--------------------------------------------------------------------------------

foreign import keyEnter :: Rune
foreign import keyTab :: Rune
foreign import keyShiftTab :: Rune
foreign import keyBackspace :: Rune
foreign import keyDelete :: Rune
foreign import keyEsc :: Rune
foreign import keySpace :: Rune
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
