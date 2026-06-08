# Generic game-play agent — design

## Goal

A reusable Python framework that can drive **any** Atari ROM
through AltirraSDL test-mode, with pluggable "policies" that decide
what input to send each tick.  Modes:

- **chaos** — random inputs (stress-test, capture wide state).
- **scripted** — replay a recorded action sequence (deterministic).
- **knowledge** — hand-coded "this is how the game works" policy,
  using memory addresses we've already reverse-engineered.
- **explorer** — probe inputs systematically, log what each one
  changes, build a knowledge file the next run can load.
- **best** — once a knowledge file exists, play to maximise score
  / survive longest / finish the game.

User-facing CLI (`tools/play_game.py`):

    play_game.py <cart.bin> --policy <name> [--watch] [--budget-frames N]
                            [--knowledge FILE.json] [--record OUT.csv]

- `--watch` runs the emulator at normal speed with the SDL window
  visible so the user can see the agent play.
- Without `--watch`, the run is warp-speed for fast capture.

## Architecture — `tools/game_player/`

```
tools/game_player/
  __init__.py
  session.py            GameSession: lifecycle + IPC + speed mode
  state.py              StateView: per-tick memory + screen snapshot
  action.py             Action: a 1-tick input directive
  policy.py             Policy ABC + decide(state) → Action contract
  policies/
    chaos.py            random actions
    scripted.py         replay a CSV of actions
    explorer.py         systematic input probing + knowledge writer
    knowledge.py        load JSON knowledge file, act on it
  runner.py             main loop: tick → state → decide → act → log
  logger.py             timeline CSV + screenshots + action history
```

`tools/play_game.py` is the CLI entry point — a thin wrapper that
selects the policy class and runs `GameSession`.

### Core types

```python
@dataclass
class Action:
    joy_directions: frozenset[str]   # subset of {"up","down","left","right"}
    fire: bool                       # joystick trigger
    console: frozenset[str]          # subset of {"start","select","option"}
    description: str                 # for the action log
```

The session applies an Action by computing the *delta* against the
previous tick's input state — direction X is pressed only if it
wasn't pressed last tick, released only if it was.  Console keys
fire as one-shot edges (down for one tick, up the next).

```python
@dataclass
class StateView:
    frame: int
    zp: bytes                       # $00-$FF
    obj: bytes                      # $0500-$05FF (or game-specific window)
    screenshot_path: Optional[Path] # populated on milestone frames

    def byte(self, addr: int) -> int: ...
    def word(self, addr: int) -> int: ...
```

`StateView` is generic.  Game-specific policies subclass with
helpers (e.g. `RiverRaidState.player_lane`, `.fuel_remaining`).

### Policy contract

```python
class Policy(ABC):
    name: str
    def on_session_start(self, session: GameSession) -> None: ...
    def initial_inputs(self) -> Iterable[Action]: ...
    @abstractmethod
    def decide(self, state: StateView, prev: list[StateView]) -> Action: ...
    def on_session_end(self, summary: dict) -> None: ...
```

`initial_inputs()` yields the boot/startup sequence (e.g.
"press START to begin").  `decide()` is called every `SAMPLE_EVERY`
frames.

### Watch mode

The SDL window is always shown by test-mode.  In watch mode we:

1. Don't issue `wait_frames N` (which runs at warp) — instead
   `time.sleep(N / 60.0)` in Python so the emulator runs at its
   normal SDL frame pacing.
2. Optionally call a new `set_turbo off` verb (added later) to be
   sure warp isn't enabled.

For first cut, **watch = no wait_frames, just real-time sleeps**.
That keeps the diff small and the user can see the agent play.

## Plug-in points for new games

Adding support for a new game means writing:

1. A `StateView` subclass exposing game-specific properties
   (score, lives, level, etc.) by parsing the memory bytes.
2. (Optional) a knowledge-based `Policy` subclass using those
   properties.

Reusing the chaos/scripted/explorer policies needs **no** per-game
code — they work on raw memory bytes.

## River Raid as the test bed

Once the framework is up, write `projects/RiverRaid/riverraid_play.py`:

- `RiverRaidState` extends `StateView` with `player_lane`,
  `score_bcd`, `fuel`, `enemies`, `is_alive`.
- `RiverRaidBestPolicy` decides each tick based on:
  - If an enemy is in the same lane within N rows → strafe
    away from it.
  - If a fuel depot is in the same lane and fuel is low →
    align to pick it up.
  - Otherwise → hold UP + fire periodically.
- Goal: cross at least one bridge (scene index `$60` > 1), aim
  for high score, capture screenshots at every scene change.

## Auto-learn ("you figure it out")

After the MVP works, add `policies/explorer.py`:

1. Boot cart, wait a fixed warm-up.
2. Try each console key for one tick, capture before/after
   memory and screen.  Record which key transitions the game out
   of attract mode (typically START).
3. Try each joystick direction + FIRE for several ticks each,
   record memory addresses that change predictably with each
   input.
4. Heuristic discovery: any zero-page byte that increases
   monotonically over a long run = likely a score; any byte that
   decreases on death events = likely lives/fuel.
5. Save the discovered knowledge to `<cart>.knowledge.json`.
6. A subsequent `--policy best --knowledge cart.knowledge.json`
   run uses it to play.

This is ambitious enough to defer until after the MVP is working.

## MVP scope for *this* batch

Concrete deliverables:

1. `tools/game_player/` framework (5 files: session, state,
   action, policy, runner; + skeleton `__init__.py`).
2. `tools/game_player/policies/chaos.py` — random actions.
3. `tools/game_player/policies/scripted.py` — replay CSV.
4. `tools/play_game.py` — CLI entry point.
5. `projects/RiverRaid/riverraid_play.py` — RR-specific state
   subclass + knowledge-based policy.  Goal: cross at least one
   bridge.
6. Run the RR policy in both warp and watch mode, confirm:
   - Score >> 470 from the previous attempt.
   - Bridge counter advances (scene index `$60` > 1).
   - Output to `runtime_snapshots/best_play_*.csv` + screenshots.

Explorer / auto-learn is **out of scope** for this batch — design
recorded above, implementation deferred.

## Open questions to confirm before implementing

1. **Verbs**: `set_speed turbo|normal` and `get_speed` added to
   AltirraSDL test-mode.  Sets the same `ATUISetTurbo()` the GUI's
   Tab key uses.
2. **Watch-mode pacing**: real-time sleeps in Python.  Acceptable
   small (~1 frame) latency between sleep end and next sample.
3. **Knowledge file format**: JSON keyed by ROM SHA256 so the same
   file can hold knowledge for many carts.  → defer until
   explorer is implemented.

## Known limitation: `wait_frames` is render-gated

Initial timing measurements show `wait_frames N` takes
~N/60 seconds in **both** `set_speed turbo` and `set_speed normal`
modes.  Reason: `ProcessPendingActions` (which decrements the
remaining frame count) is invoked from `ATTestModePostRender`,
which runs once per *rendered* frame.  SDL3's renderer has VSync
on by default, so rendered frames cap at ~60 Hz even when the
simulator is running in turbo mode.

This means the warp-mode advantage today is *only* CPU usage
(turbo skips the pacer's deliberate sleeps), not wall-clock
speed of `wait_frames`-driven captures.

**Workarounds for the framework**:

- For "watch" mode: this is exactly what we want.  No change.
- For "explore" / "fast capture" mode: avoid `wait_frames` and
  instead poll game state via `query_state` / `mem_read` while
  the simulator advances autonomously.  Resolution is coarser
  (~1 frame) but throughput isn't bottlenecked by render rate.

**Follow-up (defer)**: move the wait-frames decrement to a
non-render hook (e.g. inside `ATTestModePollCommands` using a
GTIA frame counter), so turbo mode actually accelerates frame
batching.  Tracked as a TODO in `INPUT_VERB_PLAN.md`.
