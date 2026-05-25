-- | The contract a bubble must satisfy to be wired in via `useChild`.
-- |
-- | An instance carries: how to step the component for one of its own
-- | messages (`hookUpdate`), how to forward an unrelated `SystemMsg`
-- | (`hookHandleSystem`), and how to render (`hookView`).
-- |
-- | The functional dependency `c -> m` lets `useChild` infer the message
-- | type from the component type, so callers don't have to annotate it.
module Bubbletea.Hookable
  ( class Hookable
  , hookUpdate
  , hookHandleSystem
  , hookView
  ) where

import Bubbletea (Cmd, SystemMsg)
import Data.Tuple.Nested (type (/\))

class Hookable c m | c -> m where
  hookUpdate :: m -> c -> c /\ Cmd m
  hookHandleSystem :: SystemMsg -> c -> c /\ Cmd m
  hookView :: c -> String
