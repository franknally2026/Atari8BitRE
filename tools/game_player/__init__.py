"""
game_player — pluggable game-play agent framework.

Public API:

    from game_player import (
        Action,
        StateView,
        Policy,
        GameSession,
        RunConfig, run_episode, verify_emulator_gone,
        TimelineLogger, EpisodeSummary,
    )

Plus the bundled policies in `game_player.policies`:

    from game_player.policies.chaos import ChaosPolicy
    from game_player.policies.scripted import ScriptedPolicy

Game-specific policies (e.g. River Raid) live next to the
project's data, not here.
"""

from .action import Action
from .state import StateView
from .policy import Policy
from .session import GameSession
from .runner import RunConfig, run_episode, verify_emulator_gone
from .logger import TimelineLogger, EpisodeSummary

__all__ = [
    "Action", "StateView", "Policy", "GameSession",
    "RunConfig", "run_episode", "verify_emulator_gone",
    "TimelineLogger", "EpisodeSummary",
]
