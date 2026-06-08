#!/usr/bin/env python3
"""
River Raid play-agent — game-specific State view and "best player"
policy.

Built on the generic ``game_player`` framework
(``tools/game_player/``).  This file contributes:

- ``RiverRaidState`` — wraps a generic StateView with semantic
  accessors backed by the reverse-engineered memory layout in
  ``riverraid_doc.s`` and ``runtime_snapshots/VERIFICATION.md``.
- ``RiverRaidBestPolicy`` — memory-aware policy that aims to
  score, refuel, and survive (eventually cross a bridge so the
  scene index ``$60`` advances).
- An ``argparse`` entry point so you can run it standalone:

      python3 riverraid_play.py --watch
      python3 riverraid_play.py --budget-frames 12000

Pairs with ``tools/play_game.py`` which can wire any policy onto
any cart — this module is the River-Raid-specific glue.
"""

from __future__ import annotations

import argparse
import os
import sys
from collections import Counter
from pathlib import Path
from typing import List, Optional

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parent.parent / "tools"
sys.path.insert(0, str(TOOLS))

from game_player import (  # noqa: E402
    Action, EpisodeSummary, Policy, RunConfig, StateView,
    TimelineLogger, run_episode, verify_emulator_gone,
)


# =====================================================================
# Game-state view
# =====================================================================

class RiverRaidState:
    """Wraps a StateView and exposes River-Raid-specific properties.

    Addresses come from the annotated source (`riverraid_doc.s`):

    - $23 bit 7  → river-bend mode active
    - $23 bit 4  → bridge-eligible flag
    - $2D bits   → bend direction encoding ($00/$40/$80/$C0)
    - $52        → player horizontal lane (~0..$40, center ~$20-$28)
    - $54        → river-edge column (~$00..$36)
    - $60        → scene index (advances when bridges crossed)
    - $61-$65    → BCD score chain (5 nibbles, low byte = ones)
    - $77        → death-pending flag (non-zero shortly after a crash)
    - $050B,x    → secondary type for slot x  (active object marker)
    - $0500,x    → primary type code for slot x  (0..0x0F)
    - $0516,x    → column position for slot x
    - $0521,x    → flags for slot x (size, direction)
    """

    # Type codes confirmed from VERIFICATION.md (attract + gameplay
    # capture).  Hypotheses kept where attract-only verification was
    # inconclusive.
    TYPE_BASIC_ENEMY = 0x01
    TYPE_BOAT        = 0x07
    TYPE_FUEL_A      = 0x08
    TYPE_FUEL_B      = 0x09
    TYPE_BALLOON     = 0x0A   # hypothesis
    TYPE_JET_ALT     = 0x0C   # hypothesis
    TYPE_JET         = 0x0D
    TYPE_BRIDGE      = 0x0E
    TYPE_HELICOPTER  = 0x0F

    HARMFUL_TYPES = frozenset({
        TYPE_BASIC_ENEMY, TYPE_BOAT, TYPE_BALLOON,
        TYPE_JET_ALT, TYPE_JET, TYPE_HELICOPTER,
    })
    FUEL_TYPES = frozenset({TYPE_FUEL_A, TYPE_FUEL_B})
    BRIDGE_TYPES = frozenset({TYPE_BRIDGE})
    # Shooting any of these gives score.
    SHOOTABLE_TYPES = HARMFUL_TYPES | BRIDGE_TYPES | FUEL_TYPES

    def __init__(self, sv: StateView) -> None:
        self._sv = sv

    # ---- bytes -------------------------------------------------------

    @property
    def status_23(self) -> int:    return self._sv.zp_byte(0x23)
    @property
    def bend_2d(self) -> int:      return self._sv.zp_byte(0x2D)
    @property
    def player_lane(self) -> int:  return self._sv.zp_byte(0x52)
    @property
    def river_edge(self) -> int:   return self._sv.zp_byte(0x54)
    @property
    def scene_index(self) -> int:  return self._sv.zp_byte(0x60)
    @property
    def death_flag(self) -> int:   return self._sv.zp_byte(0x77)

    # ---- composite ---------------------------------------------------

    @property
    def in_bend(self) -> bool:
        return bool(self.status_23 & 0x80)

    @property
    def score_bcd(self) -> int:
        """Score as a plain decimal int.

        River Raid stores the BCD score across $63-$65, with $65 the
        low byte (ones+tens) and $63 the high byte (ten-thousands+
        hundred-thousands).  $61-$62 are the FUEL BCD level — confirmed
        by `riverraid_doc.s:1612` ("--- fuel depot pickup: advance BCD
        fuel at $61/$62 ---").
        """
        result = 0
        for addr in (0x63, 0x64, 0x65):
            b = self._sv.zp_byte(addr)
            hi = (b >> 4) & 0x0F
            lo = b & 0x0F
            if hi > 9 or lo > 9:
                return -1
            result = result * 100 + hi * 10 + lo
        return result

    @property
    def fuel_bcd(self) -> int:
        """Fuel level as a plain decimal int (BCD at $61/$62)."""
        result = 0
        for addr in (0x61, 0x62):
            b = self._sv.zp_byte(addr)
            hi = (b >> 4) & 0x0F
            lo = b & 0x0F
            if hi > 9 or lo > 9:
                return -1
            result = result * 100 + hi * 10 + lo
        return result

    @property
    def fuel_pickup_count(self) -> int:
        """How many fuel depots have been collected (resets at refuel)."""
        return self._sv.zp_byte(0x2E)

    def slot(self, x: int) -> dict:
        """Slot data for x in 0..10.

        Y position lives in zero-page at `$0C + slot`.  Each frame the
        main loop increments every slot's Y by 1 (per `advance_objects`
        annotation at line ~2850 in the source) — so Y increases as
        an object scrolls down toward the player.  Y near $00 = newly
        spawned at top of playfield; Y near $C0 = passed the player.
        """
        return {
            "slot": x,
            "type": self._sv.obj_byte(0x0500 + x),
            "alt_type": self._sv.obj_byte(0x050B + x),
            "x_pos": self._sv.obj_byte(0x0516 + x),
            "flag": self._sv.obj_byte(0x0521 + x),
            "y_pos": self._sv.zp_byte(0x0C + x),
        }

    def active_slots(self) -> List[dict]:
        """Slots whose primary type is non-zero."""
        return [self.slot(s) for s in range(11) if self.slot(s)["type"] != 0]

    # Y range constants — empirically calibrated by watching a slot
    # spawn at low Y and scroll up.  Tunable.
    Y_FAR       = 0x30   # spawned, far away (low threat)
    Y_NEAR      = 0x70   # close enough to matter
    Y_VERY_NEAR = 0x90   # urgent — about to hit
    Y_PASSED    = 0xB0   # below player, no longer relevant

    def threats(self) -> List[dict]:
        """Return harmful slots ordered by urgency (most urgent first).

        Urgency combines vertical proximity (smaller Y_PASSED - y_pos
        means closer) with lateral proximity (smaller |x_pos - lane|
        means more on a collision course).  Already-passed objects
        (y_pos > Y_PASSED) are excluded.
        """
        out = []
        for entry in self.active_slots():
            if entry["type"] not in self.HARMFUL_TYPES:
                continue
            y = entry["y_pos"]
            if y > self.Y_PASSED:
                continue
            if y < self.Y_FAR:
                continue
            dx = abs(entry["x_pos"] - self.player_lane)
            urgency = (self.Y_PASSED - y) + max(0, 0x30 - dx) * 3
            entry["urgency"] = urgency
            entry["dx"] = entry["x_pos"] - self.player_lane
            entry["dy"] = self.Y_PASSED - y
            out.append(entry)
        out.sort(key=lambda e: -e["urgency"])
        return out

    def shootables_in_line(self, lateral_window: int = 0x08) -> List[dict]:
        """All shootable objects vertically ahead of the player whose
        column is within `lateral_window` pixels of our lane —
        meaning a fired shot is likely to hit."""
        out = []
        for entry in self.active_slots():
            if entry["type"] not in self.SHOOTABLE_TYPES:
                continue
            if entry["y_pos"] >= self.Y_PASSED:
                continue
            if abs(entry["x_pos"] - self.player_lane) > lateral_window:
                continue
            out.append(entry)
        return out

    def nearest_fuel(self, lateral_window: int = 0x20) -> Optional[dict]:
        """Nearest in-flight fuel depot within `lateral_window` of
        the player's lane.  Used to steer the agent onto a refuel
        when fuel is low."""
        candidates = []
        for entry in self.active_slots():
            if entry["type"] not in self.FUEL_TYPES:
                continue
            if entry["y_pos"] >= self.Y_PASSED:
                continue
            dx = abs(entry["x_pos"] - self.player_lane)
            if dx > lateral_window:
                continue
            candidates.append((entry["y_pos"], dx, entry))
        if not candidates:
            return None
        # Closest in Y first; among ties, smallest lateral offset.
        candidates.sort(key=lambda c: (-c[0], c[1]))
        return candidates[0][2]

    def nearest_bridge(self) -> Optional[dict]:
        """Bridge ahead, if any."""
        for entry in self.active_slots():
            if entry["type"] in self.BRIDGE_TYPES and entry["y_pos"] < self.Y_PASSED:
                return entry
        return None

    def river_center(self) -> int:
        """Approximate horizontal center of the navigable river,
        derived from $54 (left edge).  Right edge is roughly
        $54 + $40 with attract-mode-confirmed values."""
        return self.river_edge + 0x20


# =====================================================================
# Policy
# =====================================================================

class RiverRaidBestPolicy(Policy):
    """Knowledge-based policy for River Raid.

    Decision priorities each tick (highest to lowest):

    1. **Emergency evasion** — if a harmful object is *very close*
       in Y and roughly in our column, strafe sideways immediately.
    2. **Fuel low** — if fuel BCD has dropped below a threshold,
       steer onto the nearest fuel depot (no fire so we don't
       destroy it).
    3. **Threat in lane** — closest harmful object intersecting
       our column → strafe and fire.
    4. **Bridge alignment** — if a bridge is incoming, hold center
       of river and fire (need shot lined up to score the bridge).
    5. **Edge avoidance** — keep lane within river bounds.
    6. **Cruise** — hold UP + FIRE.

    Always: hold UP (max throttle) and FIRE on every tick — pulse
    fire was costing us hits.  In River Raid the gun's natural
    cooldown means most "fire" calls are no-ops anyway, but the
    edge-trigger semantics of our input verb mean every release/
    re-press is a fresh trigger pull.  Since the diff layer only
    sends a release_all when joy state changes, holding `fire=True`
    constant keeps the gun on the way the cart hardware expects.
    """

    name = "rrbest"

    # Fuel threshold below which we go into refuel-seeking mode.
    LOW_FUEL = 30   # BCD decimal; fuel meter ~99 at full

    def __init__(self) -> None:
        self._tick = 0
        self._max_score = 0
        self._distinct_scenes: set = set()
        self._death_seen = False
        self._fuel_history: List[int] = []
        self._last_action: Optional[Action] = None

    def initial_inputs(self):
        # Press START for one tick to leave attract mode.
        yield Action.console_press("start")

    def on_session_end(self, summary: dict) -> None:
        summary["best_score"] = self._max_score
        summary["scenes_visited"] = sorted(self._distinct_scenes)
        summary["death_seen"] = self._death_seen
        summary["min_fuel_seen"] = min(self._fuel_history) if self._fuel_history else None
        summary["final_fuel"] = self._fuel_history[-1] if self._fuel_history else None

    # ---- helpers -----------------------------------------------------

    def _navigate_to(
        self,
        target_x: int,
        current_lane: int,
        *,
        fire: bool = True,
        tolerance: int = 4,
    ) -> Action:
        """Build an Action that nudges player_lane toward target_x.

        NOTE: in River Raid pressing the LEFT joystick INCREASES $52,
        and RIGHT decreases it.  So to make $52 grow (toward higher
        numbers, away from the left bank), press LEFT.
        """
        delta = target_x - current_lane
        if delta > tolerance:
            return Action.joy_only("up", "left", fire=fire)
        if delta < -tolerance:
            return Action.joy_only("up", "right", fire=fire)
        return Action.joy_only("up", fire=fire)

    # ---- main decision ------------------------------------------------

    def decide(self, state: StateView, history: List[StateView]) -> Action:
        self._tick += 1
        rr = RiverRaidState(state)

        score = rr.score_bcd
        if score > 0:
            self._max_score = max(self._max_score, score)
        self._distinct_scenes.add(rr.scene_index)
        if rr.death_flag:
            self._death_seen = True
        fuel = rr.fuel_bcd
        if fuel >= 0:
            self._fuel_history.append(fuel)

        # 2026-05-12 — best score 36, achieved by pulsing the trigger
        # every other tick (iteration 7).  River Raid's trigger is
        # EDGE-triggered for firing, so holding `fire=True` only
        # emits one bullet per joy-state change.  See
        # project_riverraid_play_agent.md and
        # reference_testmode_input_verbs.md for the gory details.
        #
        # The priority-list policy below is reachable once a movement
        # pattern that survives at least one bridge is found.  Until
        # then, iterate on this short-circuit stub.
        fire_pulse = (self._tick % 2 == 0)
        return Action.joy_only("up", "left", fire=fire_pulse)

        edge = rr.river_edge          # left bank column
        right_bank = edge + 0x3C      # approximate right bank
        center = edge + 0x20          # river center
        lane = rr.player_lane

        # ---- PRIORITY 1: never hug the river bank --------------------
        # In River Raid, $52 GROWS when you press LEFT (away from
        # the left bank).  So if lane < edge + safety, press LEFT.
        if lane < edge + 0x0C:
            return Action.joy_only("up", "left", fire=True)
        if lane > right_bank - 0x04:
            return Action.joy_only("up", "right", fire=True)

        # ---- PRIORITY 2: dodge incoming threats ahead ---------------
        # In the cart's frame: threat to the right of us has
        # x_pos > lane, so dx > 0.  Press LEFT to move away (toward
        # higher $52).  Wait — enemy x_pos is in a different coord
        # system ($30-$90 typically) vs lane $52 ($1B-$40).  Treat
        # dx by sign only; pick direction empirically.
        most_urgent = None
        for entry in rr.active_slots():
            if entry["type"] not in RiverRaidState.HARMFUL_TYPES:
                continue
            y = entry["y_pos"]
            if not (0x60 <= y <= 0xA8):
                continue
            dx = entry["x_pos"] - lane
            if abs(dx) > 0x18:
                continue
            if most_urgent is None or y > most_urgent["y_pos"]:
                most_urgent = dict(entry)
                most_urgent["dx"] = dx
        if most_urgent is not None:
            dx = most_urgent["dx"]
            if dx >= 0:
                # Threat at-or-right-of us → strafe LEFT (= away,
                # because LEFT joystick increases $52).
                if lane >= right_bank - 0x08:
                    return Action.joy_only("up", "right", fire=True)
                return Action.joy_only("up", "left", fire=True)
            else:
                if lane <= edge + 0x10:
                    return Action.joy_only("up", "left", fire=True)
                return Action.joy_only("up", "right", fire=True)

        # ---- PRIORITY 3: refuel when low ----------------------------
        # Only divert if fuel < LOW_FUEL AND a depot is in range AND
        # taking the diversion won't crash us into a bank.
        if 0 <= fuel < self.LOW_FUEL:
            fuel_obj = rr.nearest_fuel(lateral_window=0x30)
            if fuel_obj is not None:
                target = max(edge + 0x10, min(fuel_obj["x_pos"], right_bank - 0x10))
                return self._navigate_to(
                    target, lane, fire=False, tolerance=2,
                )

        # ---- PRIORITY 4: bridge alignment ---------------------------
        bridge = rr.nearest_bridge()
        if bridge is not None:
            return self._navigate_to(center, lane, fire=True, tolerance=4)

        # ---- PRIORITY 5: cruise straight, fire ----------------------
        return self._navigate_to(center, lane, fire=True, tolerance=8)


# =====================================================================
# Custom logger that adds RR-specific columns
# =====================================================================

class RiverRaidLogger(TimelineLogger):

    def extra_columns(self, state):
        cols = super().extra_columns(state)
        rr = RiverRaidState(state)
        cols.append(("score", str(rr.score_bcd)))
        cols.append(("fuel", str(rr.fuel_bcd)))
        cols.append(("scene", f"0x{rr.scene_index:02X}"))
        cols.append(("lane", f"0x{rr.player_lane:02X}"))
        cols.append(("river_edge", f"0x{rr.river_edge:02X}"))
        cols.append(("status_23", f"0x{rr.status_23:02X}"))
        cols.append(("death_77", f"0x{rr.death_flag:02X}"))
        # Active-object summary: count + closest harmful Y
        actives = rr.active_slots()
        cols.append(("n_active", str(len(actives))))
        threats = rr.threats()
        if threats:
            cols.append(("closest_y", f"0x{threats[0]['y_pos']:02X}"))
            cols.append(("closest_dx", str(threats[0]["dx"])))
        else:
            cols.append(("closest_y", ""))
            cols.append(("closest_dx", ""))
        return cols


# =====================================================================
# CLI entry
# =====================================================================

def build_argparser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="River Raid play-agent (best-player policy).",
    )
    p.add_argument(
        "--cart", default=str(HERE / "River Raid.bin"),
        help="path to River Raid.bin",
    )
    p.add_argument(
        "--budget-frames", type=int, default=12000,
        help="max emulator frames per episode (default 12 000 ~= 200 s)",
    )
    p.add_argument(
        "--watch", action="store_true",
        help="watch mode: visible window, real-time speed",
    )
    p.add_argument(
        "--snapshot-dir", default=str(HERE / "runtime_snapshots"),
        help="where to write screenshots + CSV",
    )
    p.add_argument(
        "--wall-budget", type=float, default=600.0,
        help="overall wall-clock cap in seconds (safety net)",
    )
    return p


def main() -> int:
    args = build_argparser().parse_args()

    snapshot_dir = Path(args.snapshot_dir)
    snapshot_dir.mkdir(parents=True, exist_ok=True)

    policy = RiverRaidBestPolicy()
    logger = RiverRaidLogger(
        csv_path=snapshot_dir / "timeline_rrbest.csv",
        snapshot_dir=snapshot_dir,
    )

    config = RunConfig(
        cart_path=Path(args.cart),
        policy=policy,
        snapshot_dir=snapshot_dir,
        csv_path=snapshot_dir / "timeline_rrbest.csv",
        summary_path=snapshot_dir / "RRBEST_VERIFICATION.md",
        budget_frames=args.budget_frames,
        warp=not args.watch,
        watch=args.watch,
        wall_clock_budget_seconds=args.wall_budget,
    )

    summary = run_episode(config, logger)
    logger.flush()

    es = EpisodeSummary()
    es.add_section("Run parameters", [
        f"- Cart: `{summary['cart']}`",
        f"- Policy: `{summary['policy_name']}`",
        f"- Frames run: {summary['frames_run']}",
        f"- Samples: {summary['samples']}",
        f"- Wall clock: {summary['wall_clock_seconds']} s",
        f"- Warp: {summary['warp']}, Watch: {summary['watch']}",
    ])

    # Build histograms from the logger's rows.
    type_hits: Counter = Counter()
    for row in logger.rows:
        for s in range(11):
            t = int(row[f"slot{s}_type"], 16)
            if t != 0:
                type_hits[t] += 1
    es.add_section("Object-type hits", [
        f"- ${k:02X}: {v}" for k, v in sorted(type_hits.items())
    ])

    es.add_section("Game-state outcomes", [
        f"- Best score: **{summary.get('best_score', 0)}**",
        f"- Scenes visited: {summary.get('scenes_visited', [])}",
        f"- Death event observed: {summary.get('death_seen', False)}",
    ])

    es.write(config.summary_path)
    verify_emulator_gone()

    sys.stderr.write(
        f"wrote {config.csv_path}\n"
        f"wrote {config.summary_path}\n"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
