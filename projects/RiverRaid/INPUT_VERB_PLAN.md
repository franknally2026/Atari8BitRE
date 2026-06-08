# Test-mode `input` verb — design and execution plan

The verification pass (Phase 1) confirmed many annotations from
attract-mode behaviour, but several code paths were not exercised:

- Hot-air balloon (type `$0A`) — never spawns in attract mode.
- Type `$0C` (jet alt) — same.
- `death_setup` / `death_start` — no death events.
- Score wrap (`$A5/$A6` reaching `$A2`).
- Scene-index advancing past `$02`.
- Per-row sprite-shape tables at `$B7EA-$BAAE` (709 bytes) and
  `$BC81-$BEED` (621 bytes), which are pixel data whose mapping
  to in-game sprites can't be inferred from code alone.

To exercise these, AltirraSDL test mode needs to inject
controller input.  Once that exists, a scripted gameplay session
can drive River Raid through bridges, fuel pickups, balloons, and
deaths while sampling the same state we measured in attract.

## Step 1 — Add `input` verb to AltirraSDL

File: `src/AltirraSDL/source/ui/testmode/ui_testmode.cpp`.

Wire two APIs the simulator already exposes:

- `ATInputManager::OnButtonDown(unit, code)` /
  `OnButtonUp(unit, code)` for joystick directions and trigger.
  Codes: `kATInputCode_JoyStick1Left/Right/Up/Down`,
  `kATInputCode_JoyButton0` (+ headers from `inputdefs.h`).
- `ATGTIAEmulator::SetConsoleSwitch(bit, down)` for the three
  console buttons.  Bit assignments (from `touch_controls.cpp`):
  `0x01` = START, `0x02` = SELECT, `0x04` = OPTION.

Wire-format examples:

    input joy 0 up                  # press joystick-1 up
    input joy 0 fire                # press joystick-1 trigger
    input joy 0 release_all         # release every joy-1 direction + fire
    input console start             # press START (down)
    input console start up          # release START
    input console select
    input console option up

Errors return `{"ok":false,"error":"..."}` in the existing format.

Implementation sketch (after the `mem_read` block in
`HandleVerb()`):

```cpp
if (verb == "input") {
    std::string sub = NextToken(cmd);
    if (sub == "joy") {
        int unit = std::stoi(NextToken(cmd));
        std::string action = NextToken(cmd);
        if (unit < 0 || unit > 3)
            return JsonError("unit must be 0..3");
        ATInputManager *im = g_sim.GetInputManager();
        if (!im) return JsonError("no input manager");
        if (action == "release_all") {
            for (int i = 0; i < 4; ++i)
                im->OnButtonUp(unit, kATInputCode_JoyStick1Left + i);
            im->OnButtonUp(unit, kATInputCode_JoyButton0);
            return "{\"ok\":true}";
        }
        int code = -1;
        if (action == "left")  code = kATInputCode_JoyStick1Left;
        else if (action == "right") code = kATInputCode_JoyStick1Right;
        else if (action == "up")    code = kATInputCode_JoyStick1Up;
        else if (action == "down")  code = kATInputCode_JoyStick1Down;
        else if (action == "fire")  code = kATInputCode_JoyButton0;
        else return JsonError("unknown action");
        // press, schedule release via a follow-up `release_all` or by
        // pairing each press with an opposite release in the script.
        im->OnButtonDown(unit, code);
        return "{\"ok\":true}";
    }
    if (sub == "console") {
        std::string button = NextToken(cmd);
        std::string state  = NextToken(cmd);   // "up" → release
        uint8 bit = (button == "start")  ? 0x01 :
                    (button == "select") ? 0x02 :
                    (button == "option") ? 0x04 : 0;
        if (!bit) return JsonError("unknown console button");
        ATGTIAEmulator *gtia = g_sim.GetGTIA();
        if (!gtia) return JsonError("no gtia");
        gtia->SetConsoleSwitch(bit, state != "up");
        return "{\"ok\":true}";
    }
    return JsonError("usage: input joy <unit> <action> | input console <btn> [up]");
}
```

Build via the existing CMake preset (`build.sh` or directly with
`cmake --build build/linux-release -j`).

## Step 2 — Python client helpers

File: `tools/testmode_client.py`.

Add two methods to `TestModeSession`:

```python
def input_joy(self, unit: int, action: str) -> None:
    self.send(f"input joy {unit} {action}")

def input_console(self, button: str, down: bool = True) -> None:
    suffix = "" if down else " up"
    self.send(f"input console {button}{suffix}")
```

No deep abstraction.  The caller drives press/release scheduling
manually so we have explicit control over frame timing.

## Step 3 — Scripted gameplay session

File: `projects/RiverRaid/play.py`.

Goal: drive River Raid through enough gameplay to capture:

- A bridge crossing.
- A fuel pickup (type `$08` / `$09`).
- A hot-air balloon if one appears (type `$0A`).
- A jet alt (type `$0C`).
- A death event (collide with the riverbank).
- Several screen rows of scene progression.

Sequence:

1. Boot River Raid with `--cartmapper 1 --cart "River Raid.bin"`.
2. Wait 60 frames for cold-boot.
3. Press START (down), wait 30 frames, release START.
4. Wait 60 frames for game to begin.
5. Main loop — for each 30-frame slice, decide an action:
   - Most slices: hold "up" (forward = throttle in River Raid)
     for the slice.
   - Periodically: tap fire.
   - Occasionally: nudge left/right for one slice.
6. Every 30 frames: read $0500-$05FF and the same zero-page
   bytes as `verify.py`.
7. Every 300 frames: take a screenshot.
8. Stop after either 3000 frames OR when a death is detected
   (`$50` toggles to a death-state value — to be determined from
   the captured timeline; if unclear, just run the full budget).

Output:

- `runtime_snapshots/timeline_play.csv`
- `runtime_snapshots/play_NNNN.bmp`
- `runtime_snapshots/PLAY_VERIFICATION.md`

Bounded execution: 150 s wall-clock cap.

## Step 4 — Annotate sprite-shape tables

Two big-gap targets in `COVERAGE.md`:

- `L_B7EA-$BAAE` (709 bytes) — sprite shape data (looks like
  player-1 horizontal strips from byte patterns).
- `L_BF2E-$BEED` (621 bytes) — main sprite-frame data + text
  bitmap pool.

Approach:

1. From play.py captures, for each frame where a known type code
   is in a slot, read the corresponding bytes from `$0900-$09FF`
   (player-1 graphics buffer) or `$06C0-$08FF` (the various sprite
   buffers populated from `L_BEEE`, `L_BF2E`, `L_BF9E`, `L_BFB6`).
2. Cross-reference the buffer contents back to their ROM source
   addresses (we know which shape table they were copied from).
3. Add inline `; ASCII-art row` comments rendered with
   `tools/render_sprite.py --comment`.

For tables that *don't* end up in a known buffer, leave the
"deferred" annotation but document what the gameplay captures
told us about which rows are touched.

## Order of execution

1. Step 1 (AltirraSDL input verb) — must be done first, includes
   a rebuild + manual smoke test via raw socket REPL.
2. Step 2 (Python wrappers) — trivial, immediately follows.
3. Step 3 (play.py) — biggest payoff, runs against the new binary.
4. Step 4 (sprite-shape annotation) — uses Step 3 captures.

Cross-repo discipline:

- AltirraSDL changes commit in `~/git/AltirraSDL` (separate repo).
- Atari8bitRE changes commit in `~/git/Atari8bitRE` (this repo).
- Both commits described in their own log message; no
  attribution lines per the global preference.
