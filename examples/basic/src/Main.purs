module Main where

import Prelude

import Effect (Effect)
import Effect.Console (log)
import Data.Maybe (Maybe(..))
import Bubbletea as Tea

-- | Application state
type Model = { counter :: Int }

-- | Check if a message should quit the program
foreign import isQuitKey :: Tea.Message -> Boolean

-- | Initialize the application
init :: Model -> Maybe (Tea.Command Tea.Message)
init _ = Nothing

-- | Update the application state
update :: Model -> Tea.Message -> Tea.UpdateResult Model
update model msg = 
  if isQuitKey msg
  then 
    { model: model, cmd: Just Tea.quit }
  else
    let newModel = model { counter = model.counter + 1 }
    in 
    if model.counter >= 9
    then { model: newModel, cmd: Just Tea.quit }
    else { model: newModel, cmd: Nothing }

-- | Render the application
view :: Model -> String
view model = 
  "Counter: " <> show model.counter <> "\n" <>
  "Press any key to increment\n" <>
  "Will quit automatically after 10 presses\n" <>
  "Press Ctrl+C or 'q' to quit immediately"

-- | Main entry point
main :: Effect Unit
main = do
  let initialModel = { counter: 0 }
  
  program <- Tea.newProgram initialModel init update view
  result <- Tea.runProgram program
  
  case result of
    Nothing -> log "Program exited successfully"
    Just err -> log $ "Program failed with error: " <> err