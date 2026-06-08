"""
GameSession — high-level wrapper around TestModeSession.

Owns:
- the Altirra child process lifecycle (via TestModeSession)
- speed mode (warp vs real-time)
- the input-state diff machinery so policies don't need to track
  press/release manually
- sampling memory + screenshots into StateView instances

Does not own:
- which actions to take (the Policy decides)
- pacing / scheduling of decisions (the Runner decides)
- timeline persistence (the Logger writes)
"""

from __future__ import annotations

import os
import sys
import time
from pathlib import Path
from typing import Optional

# tools/ is the parent of game_player/; testmode_client lives there
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from testmode_client import TestModeSession  # noqa: E402

from .action import Action
from .state import StateView


class GameSession:
    """Driver for one play episode.

    Parameters
    ----------
    cart_path : Path
        Absolute path to the .bin or .car cart image.
    cartmapper : int, optional
        --cartmapper value for AltirraSDL.  Defaults to 1
        (standard 8 KB right cart).
    warp : bool
        If True, ask the emulator for turbo mode (no pacer waits).
        Note: today this only reduces CPU; wall-clock speed of
        wait_frames is still display-rate-capped (~60 Hz).  See
        PLAY_AGENT_PLAN.md for the test-mode limitation.
    recv_timeout : float
        Per-command socket timeout in seconds.
    """

    def __init__(
        self,
        cart_path: Path,
        *,
        cartmapper: int = 1,
        warp: bool = True,
        recv_timeout: float = 15.0,
    ) -> None:
        self.cart_path = Path(cart_path).resolve()
        if not self.cart_path.is_file():
            raise FileNotFoundError(self.cart_path)
        self.cartmapper = cartmapper
        self.warp = warp
        self.recv_timeout = recv_timeout

        self._session: Optional[TestModeSession] = None
        self._frame_counter: int = 0
        self._last_action: Action = Action.noop()

    # ---- lifecycle ---------------------------------------------------

    def __enter__(self) -> "GameSession":
        self.start()
        return self

    def __exit__(self, exc_type, exc_val, exc_tb) -> None:
        self.stop()

    def start(self) -> None:
        args = ["--cartmapper", str(self.cartmapper), "--cart", str(self.cart_path)]
        self._session = TestModeSession(args=args, recv_timeout=self.recv_timeout)
        self._session.start()
        # NOTE: `set_speed turbo` currently FREEZES the simulator in
        # test-mode (probably because GTIA's frame-skip path is the
        # one that drives sim advance for wait_frames, and turbo
        # routes through a different path that the test-mode hooks
        # don't pump).  Until that test-mode interaction is fixed
        # we always run at the emulator's natural speed.  See the
        # "known limitation" note in PLAY_AGENT_PLAN.md.
        if self.warp:
            # Don't actually call set_speed yet — log the intent so
            # later diagnostics can see we asked for turbo.
            pass  # self._session.send("set_speed turbo")

    def stop(self) -> None:
        if self._session is not None:
            # Drop any held inputs so we don't leave junk in the
            # emulator's last frame.
            try:
                self._session.send("input joy 0 release_all")
            except Exception:
                pass
            self._session.shutdown()
            self._session = None

    # ---- speed control ----------------------------------------------

    def set_speed(self, warp: bool) -> None:
        """Toggle turbo mode mid-session.  Currently a no-op (only
        records intent) because `set_speed turbo` freezes the sim
        in test-mode — see start() for the workaround note."""
        self.warp = warp
        # self._session.send(f"set_speed {'turbo' if warp else 'normal'}")

    # ---- input application ------------------------------------------

    def apply_action(self, action: Action) -> None:
        """Diff `action` against the previously applied Action and
        emit only the press/release deltas to the emulator."""
        assert self._session is not None
        prev = self._last_action

        # Joystick directions: press newly-held, release newly-released.
        # Easiest approach: send release_all, then re-press all
        # currently-held directions.  Only do this if the joy state
        # actually changed.
        joy_changed = (action.joy != prev.joy) or (action.fire != prev.fire)
        if joy_changed:
            self._session.send("input joy 0 release_all")
            for d in sorted(action.joy):
                self._session.send(f"input joy 0 {d}")
            if action.fire:
                self._session.send("input joy 0 fire")

        # Console switches are typically edge-triggered, so we send
        # one-shot down/up on transitions.
        for btn in sorted(action.console - prev.console):
            self._session.send(f"input console {btn}")
        for btn in sorted(prev.console - action.console):
            self._session.send(f"input console {btn} up")

        self._last_action = action

    # ---- sampling ---------------------------------------------------

    def sample(self, screenshot_path: Optional[Path] = None) -> StateView:
        """Capture a StateView (zp + obj window, optional screenshot)."""
        assert self._session is not None
        zp = bytes(self._session.mem_read(0x0000, 0x100))
        obj = bytes(self._session.mem_read(0x0500, 0x100))
        if screenshot_path is not None:
            self._session.screenshot(str(screenshot_path))
        state = StateView(
            frame=self._frame_counter,
            zp=zp,
            obj=obj,
            screenshot_path=screenshot_path,
        )
        self._frame_counter += 1
        return state

    # ---- waiting ----------------------------------------------------

    def advance(self, frames: int) -> None:
        """Let the emulator run for `frames` GTIA frames.  In warp
        mode this is still capped at ~60 Hz wall-clock today (see
        the limitation note in PLAY_AGENT_PLAN.md)."""
        assert self._session is not None
        self._session.wait_frames(frames)

    def realtime_sleep(self, seconds: float) -> None:
        """Sleep `seconds` of real wall-clock time without sending
        wait_frames.  Useful in watch mode if you'd rather pace by
        wall clock than emulator frames."""
        time.sleep(seconds)
