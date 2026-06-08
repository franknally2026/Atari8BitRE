"""
Policy — abstract base class for game-play strategies.

A policy is a pure decision function: at each tick, given the
current state and history, return the next Action to perform.

Policies own:

- their *name* (used in log lines + CLI selection)
- an *optional* boot sequence (e.g. press START for 1 tick)
- per-episode hooks for setup / teardown

Policies do not own:

- the GameSession or emulator IPC (the runner does)
- the timeline (the logger does)
- their wall-clock pacing (the runner does)

This separation lets the same policy run in watch mode (slow,
visible) or warp mode (fast, headless) with no policy code
changes.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
from typing import Iterable, List, Optional, TYPE_CHECKING

from .action import Action

if TYPE_CHECKING:
    from .state import StateView


class Policy(ABC):
    """One-method abstract base: subclasses override `decide`."""

    name: str = "base"

    # ---- per-episode hooks (default no-ops) ---------------------------

    def on_session_start(self) -> None:
        """Called once before any actions are issued.  Reset any
        per-episode internal state here."""
        pass

    def on_session_end(self, summary: dict) -> None:
        """Called once after the run completes.  `summary` is the
        same dict the runner wrote out — useful for logging final
        statistics from the policy's perspective."""
        pass

    # ---- boot / startup sequence ------------------------------------

    def initial_inputs(self) -> Iterable[Action]:
        """Yield Actions to perform before the main decide loop
        starts.  Default: nothing — the cart starts in attract mode
        and the runner will just begin sampling.  Override to press
        START / SELECT / OPTION as needed."""
        return ()

    # ---- the core decision ------------------------------------------

    @abstractmethod
    def decide(
        self,
        state: "StateView",
        history: List["StateView"],
    ) -> Action:
        """Return the action to perform for the next tick.

        Parameters
        ----------
        state : StateView
            The state just sampled.
        history : list of StateView
            All previous samples this episode (oldest first).  May be
            empty on the very first call.  Policies that only need the
            most recent N samples should slice as needed.
        """
        ...
