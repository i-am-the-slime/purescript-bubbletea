module Deploy (main, app, Model, Status(..)) where

import Prelude

import Bubbles.Spinner (Spinner)
import Bubbles.Spinner as Spinner
import Bubbletea (App, Cmd, Event(..))
import Bubbletea as Tea
import Bubbletea.Key (KeyCode(..))
import Data.Array (all, filter, findIndex, index, length, modifyAt, replicate)
import Data.Int (floor, toNumber)
import Data.Maybe (Maybe(..), fromMaybe, maybe)
import Data.Number (abs)
import Data.String (joinWith)
import Data.String.CodeUnits (fromCharArray)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple.Nested (type (/\), (/\))
import Effect (Effect)
import Go.IO (threadDelayWith)
import Harmonica (Motion, Spring)
import Harmonica as Harmonica
import Lipgloss as L
import Lipgloss.Charmtone as C
import Lipgloss.Sx (Sx(..))
import Lipgloss.Sx as Style

data Status = Waiting | Running | Finished

derive instance Eq Status

instance Show Status where
  show = case _ of
    Waiting -> "Waiting"
    Running -> "Running"
    Finished -> "Finished"

type Task = { name :: String, takes :: Milliseconds, status :: Status }

type Model =
  { tasks :: Array Task
  , spinner :: Spinner
  , bar :: Motion
  }

data Msg = TaskDone Int | Frame

main :: Effect Unit
main = Tea.run app

app :: App Model Msg
app = { init, update, view }
  where
  init = do
    let first /\ work = start 0 model
    first /\ (work <> Spinner.tick model.spinner <> Tea.emit Frame)
  model =
    { tasks:
        [ { name: "Compile PureScript to Go", takes: Milliseconds 700.0, status: Waiting }
        , { name: "Link the binary", takes: Milliseconds 500.0, status: Waiting }
        , { name: "Upload to the edge", takes: Milliseconds 900.0, status: Waiting }
        , { name: "Warm the caches", takes: Milliseconds 400.0, status: Waiting }
        ]
    , spinner: Spinner.new _ { frames = Spinner.dot, style = L.newStyle # L.foreground C.dolly }
    , bar: { position: 0.0, velocity: 0.0 }
    }

-- | Run a task on a goroutine of its own: it says when it's done, and stops
-- | if you quit first.
start :: Int -> Model -> Model /\ Cmd Msg
start i model = case index model.tasks i of
  Just task -> withStatus Running i model /\ Tea.performWith (work task)
  Nothing -> model /\ mempty
  where
  work task context = threadDelayWith context task.takes $> TaskDone i

withStatus :: Status -> Int -> Model -> Model
withStatus status i model = model { tasks = fromMaybe model.tasks (modifyAt i (_ { status = status }) model.tasks) }

update :: Event Msg -> Model -> Model /\ Cmd Msg
update event model = case event of
  KeyPress { code: Char 'q' } -> model /\ Tea.quit
  KeyPress { code: Char 'c', ctrl: true } -> model /\ Tea.quit
  Message (TaskDone i) -> next (withStatus Finished i model)
  Message Frame -> animate
  _ -> do
    let spinner /\ cmd = Spinner.update event model.spinner
    model { spinner = spinner } /\ cmd
  where
  next finished = do
    let started /\ work = maybe (finished /\ mempty) (\i -> start i finished) (findIndex (\t -> t.status == Waiting) finished.tasks)
    started /\ (work <> Tea.emit Frame)
  animate = do
    let target = progress model
    let bar = Harmonica.step spring target model.bar
    let settled = abs (bar.position - target) < 0.001 && abs bar.velocity < 0.001
    model { bar = bar } /\ (if settled then mempty else Tea.after (Milliseconds 16.0) Frame)

spring :: Spring
spring = Harmonica.spring { fps: 60, frequency: 7.0, damping: 0.6 }

progress :: Model -> Number
progress model = toNumber (length (filter (\t -> t.status == Finished) model.tasks)) / toNumber (length model.tasks)

view :: Model -> Tea.View
view model = Tea.view $ Style.render page $ L.joinVertical L.left
  [ Style.render title "Deploying"
  , ""
  , joinWith "\n" (map task model.tasks)
  , ""
  , bar model.bar.position
  , ""
  , Style.render hint (if all (\t -> t.status == Finished) model.tasks then "Deployed. q to quit." else "q to give up")
  ]
  where
  task t = case t.status of
    Finished -> Style.render done "✓ " <> t.name
    Running -> Spinner.view model.spinner <> " " <> t.name
    Waiting -> Style.render hint ("· " <> t.name)
  bar position = do
    let filled = max 0 (min width (floor (position * toNumber width)))
    Style.render full (cells filled '█') <> Style.render empty (cells (width - filled) '░')
      <> " " <> show (max 0 (min 100 (floor (position * 100.0)))) <> "%"
  width = 40
  cells n c = fromCharArray (replicate n c)
  page = Style.do
    PadX 2
    PadY 1
  title = Style.do
    Bold true
    Fg C.butter
    Bg C.charple
    PadX 1
  done = Style.do
    Fg C.guac
  full = Style.do
    Fg C.dolly
  empty = Style.do
    Fg C.charcoal
  hint = Style.do
    Fg C.oyster
