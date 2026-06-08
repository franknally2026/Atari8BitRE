"""
ScriptedPolicy — replay a recorded action sequence from CSV.

CSV format (header required):

    tick,action
    0,"up,fire"
    1,up
    2,"left,fire"
    ...

Where `action` is a comma-separated set of any of:

    up | down | left | right | fire | start | select | option | noop

Unknown tokens are ignored (with a warning to stderr).  The
policy loops the script if the episode runs longer than the
script's tick count.
"""

from __future__ import annotations

import csv
import sys
from pathlib import Path
from typing import List

from ..action import Action, VALID_CONSOLE_BUTTONS, VALID_JOY_DIRECTIONS
from ..policy import Policy
from ..state import StateView


def parse_action(token_str: str) -> Action:
    """Parse the ``action`` cell into an Action."""
    tokens = {t.strip().lower() for t in token_str.split(",") if t.strip()}
    if not tokens or tokens == {"noop"}:
        return Action.noop()
    joy = tokens & VALID_JOY_DIRECTIONS
    fire = "fire" in tokens
    console = tokens & VALID_CONSOLE_BUTTONS
    unknown = tokens - VALID_JOY_DIRECTIONS - {"fire"} - VALID_CONSOLE_BUTTONS - {"noop"}
    if unknown:
        sys.stderr.write(
            f"scripted: ignoring unknown action tokens {sorted(unknown)}\n"
        )
    return Action(
        joy=frozenset(joy),
        fire=fire,
        console=frozenset(console),
        description=token_str,
    )


class ScriptedPolicy(Policy):
    name = "scripted"

    def __init__(self, script_path: Path) -> None:
        self.script_path = Path(script_path)
        self._actions: List[Action] = []
        with open(self.script_path, newline="") as fh:
            reader = csv.DictReader(fh)
            if "action" not in (reader.fieldnames or []):
                raise ValueError(
                    f"{script_path}: CSV must have an 'action' column"
                )
            for row in reader:
                self._actions.append(parse_action(row["action"]))
        if not self._actions:
            raise ValueError(f"{script_path}: no actions")

    def decide(self, state: StateView, history: List[StateView]) -> Action:
        # Loop the script if the episode is longer.
        return self._actions[state.frame % len(self._actions)]
