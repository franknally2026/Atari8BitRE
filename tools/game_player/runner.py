"""
Runner — wires Policy + GameSession + Logger into one main loop.

Owns the loop's pacing decisions and end-of-episode summary.
Knows nothing about game-specific state; delegates everything to
the supplied Policy + Logger.
"""

from __future__ import annotations

import signal
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import List, Optional

from .action import Action
from .logger import EpisodeSummary, TimelineLogger
from .policy import Policy
from .session import GameSession
from .state import StateView


@dataclass
class RunConfig:
    """Per-run configuration.

    All fields have sensible defaults so the CLI can construct one
    with just a cart path and a policy."""

    cart_path: Path
    policy: Policy
    snapshot_dir: Path
    csv_path: Path
    summary_path: Path

    # Cadence
    sample_every: int = 30           # GTIA frames between samples
    warmup_frames: int = 60          # frames to wait after boot before sampling
    budget_frames: int = 6000        # max frames per episode

    # Speed
    warp: bool = True                # turbo mode (cheap CPU; still vsync-capped)
    watch: bool = False              # if True, force warp=False + slower pacing

    # Screenshots
    screenshot_every_samples: int = 20

    # Wall-clock safety net
    wall_clock_budget_seconds: float = 600.0


def run_episode(config: RunConfig, logger: TimelineLogger) -> dict:
    """Run one play episode end-to-end.

    Returns a summary dict the policy and CLI can both inspect.
    """
    if config.watch:
        config.warp = False

    start_wall = time.monotonic()

    def time_left() -> float:
        return config.wall_clock_budget_seconds - (time.monotonic() - start_wall)

    history: List[StateView] = []

    config.policy.on_session_start()

    with GameSession(
        cart_path=config.cart_path,
        warp=config.warp,
    ) as session:
        # Boot warm-up.
        session.advance(config.warmup_frames)

        # Policy's startup sequence.  Each initial Action holds for
        # SAMPLE_EVERY frames so console-key presses last long enough
        # to register.
        for boot_action in config.policy.initial_inputs():
            session.apply_action(boot_action)
            session.advance(config.sample_every)
        # Drop any held boot inputs.
        session.apply_action(Action.noop())
        session.advance(config.sample_every)

        # Main loop.
        sample_idx = 0
        emulator_frame = config.warmup_frames + config.sample_every * (
            len(list(config.policy.initial_inputs())) + 1
        )

        while emulator_frame < config.budget_frames:
            if time_left() < 5.0:
                sys.stderr.write(
                    f"  ⚠ wall-clock budget about to run out at frame "
                    f"{emulator_frame}; stopping.\n"
                )
                break

            screenshot_path: Optional[Path] = None
            if sample_idx % config.screenshot_every_samples == 0:
                screenshot_path = (
                    config.snapshot_dir
                    / f"{config.policy.name}_{emulator_frame:05d}.bmp"
                )

            state = session.sample(screenshot_path=screenshot_path)
            action = config.policy.decide(state, history)
            history.append(state)
            logger.record(state, action)

            session.apply_action(action)
            session.advance(config.sample_every)

            emulator_frame += config.sample_every
            sample_idx += 1

    elapsed = time.monotonic() - start_wall

    summary = {
        "frames_run": emulator_frame,
        "samples": len(history),
        "wall_clock_seconds": round(elapsed, 2),
        "warp": config.warp,
        "watch": config.watch,
        "policy_name": config.policy.name,
        "cart": str(config.cart_path),
    }
    config.policy.on_session_end(summary)
    return summary


def verify_emulator_gone() -> None:
    """Belt-and-braces: ensure no AltirraSDL leaks past episode end."""
    res = subprocess.run(
        ["pgrep", "-af", "build/.*/AltirraSDL$"],
        capture_output=True, text=True,
    )
    if res.returncode == 0 and res.stdout.strip():
        sys.stderr.write(
            f"⚠ AltirraSDL still running after episode:\n{res.stdout}\n"
            "Killing.\n"
        )
        subprocess.run(
            ["pkill", "-f", "build/.*/AltirraSDL$"],
            check=False,
        )
