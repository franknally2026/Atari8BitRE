"""
Action — what a policy decides to do at one tick.

An Action is value-typed: it carries the *desired* input state
for one tick.  The GameSession diffs it against the previously-
applied Action to emit minimal press/release commands to the
emulator (no spurious presses for already-held directions, no
spurious releases for already-released ones).

This means a policy that returns the same Action every tick
sends zero commands per tick after the initial press — the
emulator just keeps holding the previous state.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import FrozenSet


VALID_JOY_DIRECTIONS = frozenset({"up", "down", "left", "right"})
VALID_CONSOLE_BUTTONS = frozenset({"start", "select", "option"})


@dataclass(frozen=True)
class Action:
    """A one-tick input directive.

    Attributes
    ----------
    joy : frozenset of {"up","down","left","right"}
        Directions to hold this tick.  Opposing directions (e.g. up
        AND down) are allowed by the type but generally meaningless
        on Atari controllers; the emulator will accept them.
    fire : bool
        Whether the joystick trigger is held this tick.
    console : frozenset of {"start","select","option"}
        Console switches held this tick.  Most games treat these as
        edges, so holding one across many ticks is fine — typical use
        is to set it for 1-3 ticks then drop it.
    description : str
        Human-readable label for logs.  Optional.
    """

    joy: FrozenSet[str] = frozenset()
    fire: bool = False
    console: FrozenSet[str] = frozenset()
    description: str = ""

    def __post_init__(self) -> None:
        bad_joy = self.joy - VALID_JOY_DIRECTIONS
        if bad_joy:
            raise ValueError(f"invalid joy directions: {bad_joy}")
        bad_console = self.console - VALID_CONSOLE_BUTTONS
        if bad_console:
            raise ValueError(f"invalid console buttons: {bad_console}")

    # ---- common factories --------------------------------------------

    @classmethod
    def noop(cls) -> "Action":
        """Release everything."""
        return cls(description="noop")

    @classmethod
    def joy_only(cls, *dirs: str, fire: bool = False) -> "Action":
        return cls(joy=frozenset(dirs), fire=fire,
                   description="+".join(dirs) + (" fire" if fire else ""))

    @classmethod
    def console_press(cls, button: str) -> "Action":
        return cls(console=frozenset({button}),
                   description=f"console {button}")

    def short(self) -> str:
        """Compact one-token render for logs."""
        if self.description:
            return self.description
        parts = list(sorted(self.joy))
        if self.fire:
            parts.append("fire")
        if self.console:
            parts.extend(f"+{c}" for c in sorted(self.console))
        return ",".join(parts) if parts else "noop"
