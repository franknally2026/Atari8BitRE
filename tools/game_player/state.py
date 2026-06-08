"""
StateView — per-tick snapshot of game state.

The base StateView is generic across games: zero-page bytes
($00-$FF) plus an optional object-table window ($0500-$05FF on
Atari 8-bit, conventional in many cart-based games).

Game-specific subclasses add semantic properties (score, lives,
level, player_lane, etc.) by parsing the raw bytes.  Subclasses
should be pure-functional — no I/O, no side effects.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import List, Optional


@dataclass
class StateView:
    """Snapshot of one moment in the emulator's life.

    Attributes
    ----------
    frame : int
        Monotonic counter — number of `sample()` calls so far.
        Not an emulator frame counter; just an episode-internal
        index so the timeline CSV has consistent ordering.
    zp : bytes
        Zero-page memory ($00-$FF), exactly 256 bytes.
    obj : bytes
        Object-table window ($0500-$05FF), exactly 256 bytes.
        Many cart games use this region for active-object state.
    screenshot_path : Path, optional
        If a screenshot was captured at this tick, its absolute path.
    """

    frame: int
    zp: bytes
    obj: bytes
    screenshot_path: Optional[Path] = None

    def __post_init__(self) -> None:
        if len(self.zp) != 256:
            raise ValueError(f"zp must be 256 bytes, got {len(self.zp)}")
        if len(self.obj) != 256:
            raise ValueError(f"obj must be 256 bytes, got {len(self.obj)}")

    # ---- raw byte / word access --------------------------------------

    def zp_byte(self, addr: int) -> int:
        """Read a byte from zero page.  Addr in $00-$FF range."""
        if not 0 <= addr <= 0xFF:
            raise ValueError(f"zp addr {addr:#04X} outside $00-$FF")
        return self.zp[addr]

    def zp_word(self, addr: int) -> int:
        """Read a little-endian 16-bit word from zero page."""
        if not 0 <= addr <= 0xFE:
            raise ValueError(f"zp word addr {addr:#04X} would overflow")
        return self.zp[addr] | (self.zp[addr + 1] << 8)

    def obj_byte(self, addr: int) -> int:
        """Read a byte from the $0500-$05FF object-table window."""
        if not 0x0500 <= addr <= 0x05FF:
            raise ValueError(f"obj addr {addr:#06X} outside $0500-$05FF")
        return self.obj[addr - 0x0500]

    def zp_slice(self, addr: int, length: int) -> bytes:
        """Return a bytes slice from zero page."""
        if addr < 0 or addr + length > 0x100:
            raise ValueError(f"zp slice {addr:#04X}..+{length} out of range")
        return self.zp[addr:addr + length]

    def obj_slice(self, addr: int, length: int) -> bytes:
        if addr < 0x0500 or addr + length > 0x0600:
            raise ValueError(f"obj slice {addr:#06X}..+{length} out of range")
        off = addr - 0x0500
        return self.obj[off:off + length]

    # ---- generic "did anything change?" helper -----------------------

    def diff_zp(self, other: "StateView") -> List[int]:
        """Return the addresses ($00-$FF) where zp differs."""
        return [a for a in range(0x100) if self.zp[a] != other.zp[a]]

    def diff_obj(self, other: "StateView") -> List[int]:
        return [
            0x0500 + a
            for a in range(0x100)
            if self.obj[a] != other.obj[a]
        ]
