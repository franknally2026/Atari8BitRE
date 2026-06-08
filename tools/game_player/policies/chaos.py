"""
ChaosPolicy — uniformly random actions.

Useful for:

- stress-testing the framework (every code path gets exercised)
- broad state-space coverage (catch byte patterns that a fixed
  pattern misses)
- a baseline against which knowledge-based policies can be
  benchmarked

The randomness is seeded so runs are reproducible.  The seed
defaults to a stable value; pass an integer to vary it.
"""

from __future__ import annotations

import random
from typing import List, Optional

from ..action import Action, VALID_JOY_DIRECTIONS
from ..policy import Policy
from ..state import StateView


class ChaosPolicy(Policy):
    name = "chaos"

    def __init__(self, seed: Optional[int] = 0xC401C0DE) -> None:
        self._rng = random.Random(seed)

    def initial_inputs(self):
        # Most carts need START to leave the title.  Always try it
        # once at the top of an episode — harmless if the cart
        # ignores it.
        yield Action.console_press("start")

    def decide(self, state: StateView, history: List[StateView]) -> Action:
        # Each direction independently 25% likely; trigger 50%.
        joy = frozenset(
            d for d in VALID_JOY_DIRECTIONS
            if self._rng.random() < 0.25
        )
        # Remove direct opposites (up+down or left+right) so the
        # action is at least vaguely sensible.
        if "up" in joy and "down" in joy:
            joy = joy - {self._rng.choice(["up", "down"])}
        if "left" in joy and "right" in joy:
            joy = joy - {self._rng.choice(["left", "right"])}
        fire = self._rng.random() < 0.5
        return Action(joy=joy, fire=fire, description="chaos")
