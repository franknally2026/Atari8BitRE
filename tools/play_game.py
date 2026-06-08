#!/usr/bin/env python3
"""
Generic Atari game-play CLI.

Loads a cart, picks a Policy by name, and runs an episode through
the ``game_player`` framework.  Two modes:

    --watch      visible window, real-time speed (60 Hz)
    (default)    warp mode (turbo); good for capture / exploration

Built-in policies:

    chaos        random inputs (seeded for reproducibility)
    scripted     replay a CSV of actions (--script PATH)

Game-specific policies are imported by dotted path:

    --policy projects.RiverRaid.riverraid_play:RiverRaidBestPolicy

(In which case the file is imported as a module relative to the
repo root.)

Examples:

    # Random play on River Raid, capture timeline + screenshots
    python3 tools/play_game.py projects/RiverRaid/"River Raid.bin" \
        --policy chaos --budget-frames 6000

    # Replay a known input pattern
    python3 tools/play_game.py path/to/cart.bin \
        --policy scripted --script path/to/actions.csv

    # Watch the smart River Raid agent play
    python3 tools/play_game.py projects/RiverRaid/"River Raid.bin" \
        --policy projects.RiverRaid.riverraid_play:RiverRaidBestPolicy \
        --watch --budget-frames 18000
"""

from __future__ import annotations

import argparse
import importlib
import importlib.util
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from game_player import (  # noqa: E402
    EpisodeSummary, Policy, RunConfig, TimelineLogger,
    run_episode, verify_emulator_gone,
)


def _import_policy_class(spec: str, repo_root: Path) -> type:
    """Resolve a `module:Class` string to the actual class object.

    `module` can be:
    - one of the built-in shortcuts (chaos, scripted)
    - a dotted path relative to the repo root (e.g.
      `projects.RiverRaid.riverraid_play`).

    `Class` is the class name inside that module.
    """
    if ":" not in spec:
        raise ValueError(
            f"--policy expects 'module:Class', got {spec!r}"
        )
    module_spec, class_name = spec.split(":", 1)
    # Allow dotted-path imports rooted at the repo so policy files
    # can live anywhere convenient.
    sys.path.insert(0, str(repo_root))
    module = importlib.import_module(module_spec)
    cls = getattr(module, class_name, None)
    if cls is None:
        raise ValueError(f"{module_spec} has no class {class_name!r}")
    return cls


def make_policy(args, repo_root: Path) -> Policy:
    name = args.policy.lower()
    if name == "chaos":
        from game_player.policies.chaos import ChaosPolicy
        return ChaosPolicy(seed=args.seed)
    if name == "scripted":
        if not args.script:
            raise SystemExit("--policy scripted requires --script PATH")
        from game_player.policies.scripted import ScriptedPolicy
        return ScriptedPolicy(Path(args.script))
    # Otherwise it's a dotted module:Class spec.
    cls = _import_policy_class(args.policy, repo_root)
    return cls()


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        description="Generic Atari game-play agent driver.",
    )
    p.add_argument("cart", help="path to .bin / .car cart image")
    p.add_argument(
        "--policy", required=True,
        help="policy: 'chaos', 'scripted', or 'module:Class' dotted path",
    )
    p.add_argument(
        "--script",
        help="for --policy scripted: path to actions.csv",
    )
    p.add_argument(
        "--seed", type=int, default=0xC401C0DE,
        help="for --policy chaos: PRNG seed (default 0xC401C0DE)",
    )
    p.add_argument(
        "--watch", action="store_true",
        help="real-time speed; no warp (so a human can watch)",
    )
    p.add_argument(
        "--budget-frames", type=int, default=6000,
        help="cap on emulator frames per episode",
    )
    p.add_argument(
        "--wall-budget", type=float, default=600.0,
        help="overall wall-clock safety cap in seconds",
    )
    p.add_argument(
        "--snapshot-dir", required=True,
        help="output directory for CSV, screenshots, summary",
    )
    p.add_argument(
        "--cartmapper", type=int, default=1,
        help="--cartmapper for AltirraSDL (default 1)",
    )
    return p


def main() -> int:
    args = build_parser().parse_args()
    repo_root = HERE.parent  # tools/.. = repo root
    snapshot_dir = Path(args.snapshot_dir)
    snapshot_dir.mkdir(parents=True, exist_ok=True)

    policy = make_policy(args, repo_root)

    csv_path = snapshot_dir / f"timeline_{policy.name}.csv"
    summary_path = snapshot_dir / f"SUMMARY_{policy.name}.md"

    logger = TimelineLogger(
        csv_path=csv_path,
        snapshot_dir=snapshot_dir,
    )

    config = RunConfig(
        cart_path=Path(args.cart),
        policy=policy,
        snapshot_dir=snapshot_dir,
        csv_path=csv_path,
        summary_path=summary_path,
        budget_frames=args.budget_frames,
        warp=not args.watch,
        watch=args.watch,
        wall_clock_budget_seconds=args.wall_budget,
    )

    summary = run_episode(config, logger)
    logger.flush()

    es = EpisodeSummary()
    es.add_section("Run", [
        f"- Cart: `{summary['cart']}`",
        f"- Policy: `{summary['policy_name']}`",
        f"- Frames: {summary['frames_run']}",
        f"- Samples: {summary['samples']}",
        f"- Wall clock: {summary['wall_clock_seconds']} s",
        f"- Mode: {'watch (real-time)' if summary['watch'] else 'warp'}",
    ])
    # Bubble up any extra summary fields the policy added.
    extras = {
        k: v for k, v in summary.items()
        if k not in ("frames_run", "samples", "wall_clock_seconds",
                     "warp", "watch", "policy_name", "cart")
    }
    if extras:
        es.add_section("Policy report", [
            f"- {k}: {v}" for k, v in extras.items()
        ])
    es.write(summary_path)

    verify_emulator_gone()
    sys.stderr.write(
        f"wrote {csv_path}\n"
        f"wrote {summary_path}\n"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
