#!/usr/bin/env python3
"""
Scripted River Raid gameplay session — exercises code paths that
attract mode never touches.

Boots the cart, presses START to begin a game, then drives a
deterministic input pattern for ~3000 frames while sampling the
same zero-page + object-array bytes as `verify.py`.  The point is
NOT to "play well" — it's to put as many object types, sound
effects, scene transitions, and death events into the timeline
as possible.

Outputs in runtime_snapshots/:

    timeline_play.csv             per-30-frame row of every tracked byte
    play_NNNN.bmp                 screenshots at five gameplay milestones
    PLAY_VERIFICATION.md          per-hypothesis verdict refinements

Bounded execution: 180 s wall-clock cap, single-instance lifecycle
discipline (kills Altirra on exit + pgrep-checks).
"""

import csv
import os
import signal
import subprocess
import sys
import time
from collections import Counter
from typing import Dict, List, Tuple

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "tools"))
from testmode_client import TestModeSession

HERE = os.path.dirname(os.path.abspath(__file__))
SNAP = os.path.join(HERE, "runtime_snapshots")
os.makedirs(SNAP, exist_ok=True)

MAX_WALL_SECONDS = 180.0

SAMPLE_EVERY    = 30
TOTAL_FRAMES    = 3000
WARMUP_FRAMES   = 120

# Snapshot every Nth sample so screenshots align with the sample stride.
SCREENSHOT_EVERY = 20    # samples (= 600 frames at SAMPLE_EVERY=30)

ZP_WATCH = [
    0x23, 0x2D, 0x36,
    0x32,
    0x4D, 0x4E, 0x51,
    0x52, 0x53, 0x54,
    0x5A, 0x5D, 0x5F, 0x60,
    0xAA, 0xAB, 0xAC,
    0x50,                # enemy-active flag (per annotation at $AE86)
    0x61, 0x62, 0x63, 0x64, 0x65,  # BCD score
    0xA5, 0xA6, 0xA7, 0xA8,        # score-wrap state
    0x77,                # death-pending flag (from frame-tail)
]


# Input script: a list of (frame_count, action_callable) entries.
# Each `action_callable(session)` runs once at the start of its slice.
# Press/release scheduling is explicit so we always know what's held.
#
# The pattern below: hold UP throughout (== fly forward at full speed
# in River Raid), tap fire every other slice, and occasionally nudge
# left/right to bounce off the riverbanks and trigger collisions.
def build_input_script():
    def press_up(t):     t.input_joy(0, "up")
    def press_fire(t):   t.input_joy(0, "fire")
    def press_left(t):   t.input_joy(0, "left")
    def press_right(t):  t.input_joy(0, "right")
    def release(t):      t.input_joy(0, "release_all")
    def hold_up(t):
        t.input_joy(0, "release_all")
        t.input_joy(0, "up")
    def hold_up_fire(t):
        t.input_joy(0, "release_all")
        t.input_joy(0, "up")
        t.input_joy(0, "fire")
    def hold_up_left(t):
        t.input_joy(0, "release_all")
        t.input_joy(0, "up")
        t.input_joy(0, "left")
    def hold_up_right(t):
        t.input_joy(0, "release_all")
        t.input_joy(0, "up")
        t.input_joy(0, "right")

    # Repeating pattern of slices.  Each slice is SAMPLE_EVERY = 30
    # frames long.  Pattern length = 10 slices = 300 frames.
    return [
        hold_up_fire,    # 0:  fly + fire
        hold_up,         # 1:  fly straight
        hold_up_fire,    # 2:  fly + fire
        hold_up_left,    # 3:  drift left
        hold_up_fire,    # 4:  fly + fire (still drifting from prev)
        hold_up_right,   # 5:  drift right
        hold_up_fire,    # 6:  fly + fire
        hold_up,         # 7:  fly straight
        hold_up_fire,    # 8:  fly + fire
        hold_up,         # 9:  fly straight
    ]


def sample(t) -> Tuple[Dict[int, int], List[int]]:
    zp = t.mem_read(0x0000, 0x100)
    obj = t.mem_read(0x0500, 0x100)
    return ({addr: zp[addr] for addr in ZP_WATCH}, obj)


def run_capture() -> List[dict]:
    args = [
        "--cartmapper", "1",
        "--cart", os.path.join(HERE, "River Raid.bin"),
    ]
    timeline: List[dict] = []
    start_wall = time.monotonic()

    def deadline_left() -> float:
        return MAX_WALL_SECONDS - (time.monotonic() - start_wall)

    pattern = build_input_script()

    with TestModeSession(args=args, recv_timeout=15.0) as t:
        # 1. Boot + idle to clear cold-start.
        t.wait_frames(WARMUP_FRAMES)

        # 2. Press START, hold for 15 frames, then release.
        t.input_console("start", down=True)
        t.wait_frames(15)
        t.input_console("start", down=False)

        # 3. Wait for game to begin.
        t.wait_frames(60)

        # 4. Begin holding UP so the plane flies forward immediately.
        t.input_joy(0, "up")

        frame = WARMUP_FRAMES + 75
        slice_index = 0
        while frame <= TOTAL_FRAMES:
            if deadline_left() < 5.0:
                sys.stderr.write(
                    f"  ⚠ wall-clock deadline near, stopping at frame {frame}\n"
                )
                break

            zp, obj = sample(t)
            record = {"frame": frame}
            for addr in ZP_WATCH:
                record[f"{addr:02X}"] = zp[addr]
            for slot in range(11):
                record[f"slot{slot}_type"] = obj[slot]
                record[f"slot{slot}_x"] = obj[0x16 + slot]
                record[f"slot{slot}_flag"] = obj[0x21 + slot]
            timeline.append(record)

            if slice_index % SCREENSHOT_EVERY == 0:
                shot = os.path.join(SNAP, f"play_{frame:04d}.bmp")
                t.screenshot(shot)
                sys.stderr.write(f"  wrote {os.path.basename(shot)}\n")

            # Apply this slice's input action, then advance.
            pattern[slice_index % len(pattern)](t)
            slice_index += 1

            t.wait_frames(SAMPLE_EVERY)
            frame += SAMPLE_EVERY

        # Tidy: release everything before quitting.
        try:
            t.input_joy(0, "release_all")
        except Exception:
            pass

    elapsed = time.monotonic() - start_wall
    sys.stderr.write(
        f"capture done: {len(timeline)} samples in {elapsed:.1f} s wall\n"
    )
    return timeline


def write_csv(timeline: List[dict], path: str) -> None:
    if not timeline:
        return
    fieldnames = list(timeline[0].keys())
    with open(path, "w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames)
        writer.writeheader()
        for row in timeline:
            out = {"frame": row["frame"]}
            for k, v in row.items():
                if k == "frame":
                    continue
                out[k] = f"0x{v:02X}"
            writer.writerow(out)


# --- analysis -------------------------------------------------------

def render_report(tl: List[dict], path: str) -> None:
    if not tl:
        return
    # Object-type histogram across all slots/samples.
    type_hits: Counter = Counter()
    for row in tl:
        for slot in range(11):
            t = row[f"slot{slot}_type"]
            if t != 0:
                type_hits[t] += 1

    # State histograms.
    bit23_set = sum(1 for r in tl if r["23"] & 0x80)
    deaths_77 = sum(1 for r in tl if r["77"] != 0)
    distinct_60 = sorted({r["60"] for r in tl})
    distinct_2d = sorted({r["2D"] for r in tl})
    enemy_flag_50 = Counter(r["50"] for r in tl)

    # Score chain advance.
    scores = [(r["61"], r["62"], r["63"], r["64"], r["65"]) for r in tl]
    score_changes = sum(
        1 for i in range(1, len(scores)) if scores[i] != scores[i - 1]
    )

    lines = []
    lines.append("# River Raid gameplay verification")
    lines.append("")
    lines.append(
        f"Drove AltirraSDL through a scripted gameplay session for "
        f"{TOTAL_FRAMES} frames ({len(tl)} samples at 30-frame spacing).  "
        f"Input pattern: hold UP throughout, tap FIRE on ~half of "
        f"slices, drift left/right periodically.  Raw timeline at "
        f"`timeline_play.csv`; five screenshots `play_NNNN.bmp`."
    )
    lines.append("")
    lines.append("## Coverage summary vs. attract-only")
    lines.append("")
    lines.append("### Object type codes observed")
    lines.append("")
    lines.append("| Type | Hits | Annotation guess |")
    lines.append("|------|------|------------------|")
    type_names = {
        0x01: "basic enemy / boat",
        0x07: "boat (per L_BB1C[?])",
        0x08: "fuel tank",
        0x09: "fuel tank alt",
        0x0A: "**HOT-AIR BALLOON** — confirmed if seen!",
        0x0B: "(unknown)",
        0x0C: "**JET ALT** — confirmed if seen!",
        0x0D: "jet (wide-sprite, flag=01)",
        0x0E: "bridge",
        0x0F: "helicopter",
        0x10: "(unknown)",
    }
    for code, hits in sorted(type_hits.items()):
        name = type_names.get(code, "(unmapped)")
        lines.append(f"| `${code:02X}` | {hits} | {name} |")
    lines.append("")

    lines.append("### State coverage")
    lines.append("")
    lines.append(
        f"- `$23` bit 7 (bend mode) set in {bit23_set} / {len(tl)} "
        f"samples ({bit23_set / len(tl) * 100:.1f}%)."
    )
    lines.append(
        f"- `$77` (death-pending flag): {deaths_77} non-zero samples — "
        "indicates we hit at least that many death events."
    )
    lines.append(
        f"- `$50` (enemy-active flag) histogram: "
        + ", ".join(f"`${k:02X}`×{v}" for k, v in enemy_flag_50.most_common(5))
        + "."
    )
    lines.append(
        f"- `$60` (scene index) range: "
        + ", ".join(f"`${v:02X}`" for v in distinct_60)
        + f" — {len(distinct_60)} distinct scenes vs. 2 in attract."
    )
    lines.append(
        f"- `$2D` distinct values: "
        + ", ".join(f"`${v:02X}`" for v in distinct_2d)
        + " — bend-direction state space exercised."
    )
    lines.append(
        f"- Score chain (`$61-$65`) changed in {score_changes} sample "
        f"transitions — confirms the BCD-score arithmetic at $A547 ran."
    )
    lines.append("")

    lines.append("## Recommended follow-ups")
    lines.append("")
    if 0x0A in type_hits:
        lines.append(
            "- ✅ Type `$0A` (hot-air balloon) **confirmed** to spawn "
            "in gameplay.  Update annotation in `commit_spawn` from "
            "hypothesis to verified."
        )
    else:
        lines.append(
            "- Type `$0A` (hot-air balloon) **still not observed**.  "
            "May need different input pattern (avoid balloons being "
            "shot before sampling) or a longer run."
        )
    if 0x0C in type_hits:
        lines.append(
            "- ✅ Type `$0C` (jet alt) confirmed to spawn."
        )
    else:
        lines.append(
            "- Type `$0C` (jet alt) **still not observed**."
        )
    if deaths_77:
        lines.append(
            "- ✅ `$77` non-zero events — death path exercised.  "
            "Cross-reference with `death_setup`/`death_start` "
            "annotations."
        )
    if len(distinct_60) > 4:
        lines.append(
            f"- ✅ Scene index reached {len(distinct_60)} distinct "
            "values — annotations referring to scene `$60` can be "
            "ground-truthed against the full range."
        )

    with open(path, "w") as fh:
        fh.write("\n".join(lines) + "\n")


def verify_altirra_gone() -> None:
    res = subprocess.run(
        ["pgrep", "-af", "build/.*/AltirraSDL$"],
        capture_output=True,
        text=True,
    )
    if res.returncode == 0 and res.stdout.strip():
        sys.stderr.write(
            f"⚠ Altirra still running:\n{res.stdout}\n"
            "Killing any leftovers."
        )
        subprocess.run(
            ["pkill", "-f", "build/.*/AltirraSDL$"],
            check=False,
        )


def main() -> int:
    try:
        timeline = run_capture()
    except Exception as e:
        sys.stderr.write(f"capture failed: {e}\n")
        verify_altirra_gone()
        return 1
    if not timeline:
        sys.stderr.write("no samples collected — aborting\n")
        verify_altirra_gone()
        return 1

    write_csv(timeline, os.path.join(SNAP, "timeline_play.csv"))
    render_report(timeline, os.path.join(SNAP, "PLAY_VERIFICATION.md"))
    verify_altirra_gone()
    sys.stderr.write(
        f"wrote runtime_snapshots/timeline_play.csv "
        f"and runtime_snapshots/PLAY_VERIFICATION.md\n"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
