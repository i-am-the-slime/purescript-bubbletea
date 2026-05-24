module Bubbletea
  ( Program
  , Cmd
  , Init
  , Update
  , View
  , Step
  , SystemMsg(..)
  , KeyMsg
  , Key(..)
  , Mods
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
  , pureMsg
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

instance Functor Cmd where
  map = runFn2 mapCmdImpl

type Init model msg = model /\ Cmd msg

type Step model msg = { model :: model, cmd :: Cmd msg }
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

type KeyMsg = { key :: Key, mods :: Mods, runes :: String, paste :: Boolean }

data Key
  = KeyChar Char
  | KeyEnter
  | KeyEsc
  | KeyTab
  | KeyShiftTab
  | KeyBackspace
  | KeyDelete
  | KeyUp
  | KeyDown
  | KeyLeft
  | KeyRight
  | KeyHome
  | KeyEnd
  | KeyPgUp
  | KeyPgDown
  | KeySpace
  | KeyF Int
  | KeyOther String

type Mods = { ctrl :: Boolean, alt :: Boolean, shift :: Boolean, meta :: Boolean }

type MouseEvent =
  { x :: Int
  , y :: Int
  , button :: MouseButton
  , action :: MouseAction
  , mods :: Mods
  }

data MouseAction = MousePress | MouseRelease | MouseMotion | MouseWheel

data MouseButton
  = MouseLeft
  | MouseMiddle
  | MouseRight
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

foreign import pureMsgImpl :: forall msg. Fn1 msg (Cmd msg)

pureMsg :: forall msg. msg -> Cmd msg
pureMsg = runFn1 pureMsgImpl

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
