#!/usr/bin/env python3
"""
Capture River Raid runtime state across attract-mode evolution.

For each frame milestone, dump:
  * Zero-page $00-$FF
  * Object array $0500-$05FF
  * Score-row playfield $0250-$0290
  * OS shadow vector area $0200-$022F
  * The custom display list at $3F00-$3FB7
  * P/M shape buffer at $0800-$08FF (player 0)

And take a screenshot.  Save everything to runtime_snapshots/.

This is the ground-truth dataset for annotating riverraid_doc.s.
"""

import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "tools"))
from testmode_client import TestModeSession, hex_dump


HERE = os.path.dirname(os.path.abspath(__file__))
SNAP = os.path.join(HERE, "runtime_snapshots")
os.makedirs(SNAP, exist_ok=True)

# Frames at which to snapshot.  Cover boot, early attract, mid attract,
# late attract; each frame here is one NTSC video frame (~16.7 ms).
MILESTONES = [
    ("boot60",      60),     # 1 s after start
    ("attract120",  60),     # +1 s
    ("attract240",  120),    # +2 s
    ("attract480",  240),    # +4 s
]


def snapshot(t, label):
    out = []
    out.append(f"=== River Raid runtime snapshot: {label} ===\n")
    out.append("Zero page $00-$FF:\n")
    out.append(hex_dump(t.mem_read(0x0000, 256), base=0x0000))
    out.append("\n\nOS shadow vectors / page-2 area $0200-$022F:\n")
    out.append(hex_dump(t.mem_read(0x0200, 0x30), base=0x0200))
    out.append("\n\nScore-row playfield $0250-$028F:\n")
    out.append(hex_dump(t.mem_read(0x0250, 0x40), base=0x0250))
    out.append("\n\nObject array $0500-$05FF (11 slots × 9 fields):\n")
    out.append(hex_dump(t.mem_read(0x0500, 256), base=0x0500))
    out.append("\n\nPlayer 0 P/M buffer $0800-$08FF:\n")
    out.append(hex_dump(t.mem_read(0x0800, 256), base=0x0800))
    out.append("\n\nDisplay list $3F00-$3FB7:\n")
    out.append(hex_dump(t.mem_read(0x3F00, 0xB8), base=0x3F00))
    out.append("\n")
    with open(os.path.join(SNAP, f"{label}.txt"), "w") as f:
        f.write("\n".join(out))
    print(f"  wrote {label}.txt")
    # Screenshot in BMP format (per CLAUDE memory: never .png — they crash
    # the API when later loaded back).
    t.screenshot(os.path.join(SNAP, f"{label}.bmp"))
    print(f"  wrote {label}.bmp")


def main():
    args = ["--cartmapper", "1", "--cart", os.path.join(HERE, "River Raid.bin")]
    with TestModeSession(args=args, recv_timeout=15.0) as t:
        for label, advance in MILESTONES:
            t.wait_frames(advance)
            print(f"snapshot {label}")
            snapshot(t, label)
    print("done.")


if __name__ == "__main__":
    main()
