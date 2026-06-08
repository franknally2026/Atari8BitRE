"""
TimelineLogger — writes per-tick state + action into a CSV and
records screenshots, plus a final summary markdown.

Game-specific subclasses can override `extra_columns` to add
semantic fields (score, lives, etc.) parsed from StateView.
"""

from __future__ import annotations

import csv
from pathlib import Path
from typing import Iterable, List, Optional, Tuple, TYPE_CHECKING

if TYPE_CHECKING:
    from .action import Action
    from .state import StateView


class TimelineLogger:
    """Writes a CSV of every (tick, action, state) and dumps a
    summary markdown at episode end.

    Subclasses can override:

    - ``extra_columns(state)`` → list of (column_name, value) pairs
      derived from a StateView.  Default: a handful of zero-page
      bytes commonly used by Atari games.
    """

    DEFAULT_ZP_COLS: Tuple[int, ...] = (
        0x23, 0x2D, 0x32, 0x4D, 0x4E, 0x51,
        0x52, 0x53, 0x54, 0x5A, 0x5F, 0x60,
        0x77, 0xAA, 0xAB, 0xAC,
    )

    def __init__(self, csv_path: Path, snapshot_dir: Path) -> None:
        self.csv_path = Path(csv_path)
        self.snapshot_dir = Path(snapshot_dir)
        self.snapshot_dir.mkdir(parents=True, exist_ok=True)
        self._rows: List[dict] = []
        self._fieldnames: Optional[List[str]] = None

    # ---- subclass extension points ----------------------------------

    def extra_columns(self, state: "StateView") -> List[Tuple[str, str]]:
        """Return list of (column_name, value_string) pairs to
        include in the CSV row.  Default: every byte in
        DEFAULT_ZP_COLS plus 11 object-slot type bytes."""
        cols: List[Tuple[str, str]] = []
        for addr in self.DEFAULT_ZP_COLS:
            cols.append((f"zp_{addr:02X}", f"0x{state.zp_byte(addr):02X}"))
        # First 11 type bytes from the object array (Atari cart
        # convention: $0500..$050A).
        for slot in range(11):
            cols.append((
                f"slot{slot}_type",
                f"0x{state.obj_byte(0x0500 + slot):02X}",
            ))
        return cols

    # ---- writing ----------------------------------------------------

    def record(self, state: "StateView", action: "Action") -> None:
        row = {"frame": state.frame, "action": action.short()}
        for k, v in self.extra_columns(state):
            row[k] = v
        if state.screenshot_path is not None:
            row["screenshot"] = state.screenshot_path.name
        self._rows.append(row)
        # Lock in field names on the first row.
        if self._fieldnames is None:
            self._fieldnames = list(row.keys())

    def flush(self) -> None:
        if not self._rows:
            return
        # Make sure every later row has the same columns as the
        # first; pad missing keys with empty string for stability.
        assert self._fieldnames is not None
        with open(self.csv_path, "w", newline="") as fh:
            writer = csv.DictWriter(
                fh, fieldnames=self._fieldnames, extrasaction="ignore",
            )
            writer.writeheader()
            for row in self._rows:
                full = {k: row.get(k, "") for k in self._fieldnames}
                writer.writerow(full)

    @property
    def rows(self) -> List[dict]:
        return list(self._rows)


class EpisodeSummary:
    """Free-form key-value summary written as markdown at the end."""

    def __init__(self) -> None:
        self.sections: List[Tuple[str, List[str]]] = []

    def add_section(self, title: str, lines: Iterable[str]) -> None:
        self.sections.append((title, list(lines)))

    def write(self, path: Path) -> None:
        out: List[str] = []
        for title, lines in self.sections:
            out.append(f"## {title}")
            out.append("")
            out.extend(lines)
            out.append("")
        path.write_text("\n".join(out) + "\n")
