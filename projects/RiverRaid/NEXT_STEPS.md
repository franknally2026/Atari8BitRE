# River Raid annotation — verification pass

After the initial annotation of `riverraid_doc.s` ($A000-$BFFF
covered), several load-bearing claims in the comments are
**inferred from context** rather than verified.  The "??" and
"(inferred)" markers list them explicitly.

This file documents the next round of work and tracks progress
through four phases.

## Phase 1 — Dynamic verification (highest value)

Goal: convert each "??" and "(inferred)" into either a verified
fact (with a memory snapshot or screenshot as evidence) or a
correction.

### Load-bearing hypotheses to verify

| ID  | Claim | How to verify |
|-----|-------|---------------|
| H1  | Object type codes in `$0500,x`: 0=empty, 1=basic enemy, 7=boat, 8=fuel, $0A=hot-air balloon, $0C=jet, $0D=helicopter, $0E=bridge | Capture `$0500-$05FF` snapshots at long-running attract mode; cross-reference with screenshots to identify which on-screen sprite owns which type byte. |
| H2  | `$23` bit 7 toggles between bend-mode and straight river; bit 4 flags bridge-eligible | Sample `$23` across 2000+ frames in attract mode; correlate with screenshots showing bridges vs. straight river. |
| H3  | `$2D` bit 7 = bend direction (left vs. right curve) | Watch `$2D` transitions during a curving river segment; correlate with on-screen river shape. |
| H4  | `$36` = horizontal direction for the mid-cycle decoration sprite | Sample `$36` whenever a decorative sprite appears (rocky outcrop, gas-station pylons). |
| H5  | `$54` / `$53` = river-edge column / colour | Already plausible from code; verify by checking `$54` against on-screen left river bank. |
| H6  | `$AA-$AC` = 3-byte LCG state (already verified earlier via L_B194 disassembly) | Snapshot at known frame counts, advance, check LCG-shift signature. |
| H7  | `$60` = scene index (advances through table at L_BA8F) | Sample `$60` over a long attract; should advance discretely. |
| H8  | `$0521,x` = sprite-flag byte (size/direction) per slot | Cross-reference with object-array snapshots when type is known. |
| H9  | `$32` = spawn-throttle countdown | Sample `$32` repeatedly; should decrement each frame, jump on spawn events. |
| H10 | `$4D / $4E / $51` = head-of-list pointers for object array | Snapshot at known spawn events; the pointers should advance after row-scroll wraps. |

### Method

Use `tools/testmode_client.py` to drive AltirraSDL with River Raid
loaded.  The new helper script `tools/verify_riverraid.py`
performs a long attract-mode run and dumps:

- Every 60 frames: a screenshot + a memory snapshot of the
  relevant addresses ($23, $2D, $36, $52-$60, $0500-$05FF).
- A timeline CSV showing the value of each tracked byte per
  sample.

The annotator then reviews the CSV + screenshots side-by-side and
either confirms or corrects each hypothesis in `riverraid_doc.s`.

## Phase 2 — Label rename round 2

Replace cryptic `L_XXXX` labels in the main-loop body with
descriptive names now that the structure is understood.  Each
rename is applied via `tools/disasm.py`'s `LABEL_RENAMES` dict
and verified by re-running the disassembler and confirming
byte-identity.

Proposed renames (subject to refinement after Phase 1):

| Address | Current   | Proposed                |
|---------|-----------|-------------------------|
| $A72B   | L_A72B    | river_bend_restart      |
| $A7E0   | L_A7E0    | commit_bend_target      |
| $A7FB   | L_A7FB    | scroll_river_edge       |
| $A826   | L_A826    | player_lane_logic       |
| $A8C4   | L_A8C4    | check_obj_collision_neg |
| $A929   | L_A929    | check_obj_collision_pos |
| $A96C   | L_A96C    | spawn_decoration        |
| $A9D7   | L_A9D7    | hud_score_tick          |
| $AA7A   | L_AA7A    | blit_bank_sprites       |
| $AB7C   | L_AB7C    | advance_objects         |
| $ABF3   | L_ABF3    | spawn_dispatcher        |
| $AC00   | L_AC00    | spawn_bridge            |
| $AC23   | L_AC23    | spawn_enemy             |
| $AD37   | L_AD37    | commit_spawn            |
| $ADA6   | L_ADA6    | init_bridge_anim        |
| $ADCD   | L_ADCD    | spawn_roving_enemy      |
| $AE94   | L_AE94    | spawn_throttle_tick     |
| $AE99   | L_AE99    | frame_tail              |

## Phase 3 — Top-of-file TOC

Add an auto-generated table of contents at the top of
`riverraid_doc.s` listing every section header ("Section: …" or
"---") with its line number, so the 6.3K-line file is
navigable.

Tool: `tools/build_toc.py` scans the file for `; Section:` and
`; -- name ($AXXX) --` markers, emits a markdown-style table
that is pasted (or inserted) into the file's header comment.

## Phase 4 — Coverage map

Mechanical tool that scans `riverraid_doc.s` and emits a
per-instruction coverage measurement:

- For each address in $A000-$BFFF, classify the corresponding
  line as **annotated** (line carries a `; …` inline comment OR
  is within 5 lines below a `; Section:` / `; --` header) or
  **bare** (no inline comment in the line, no section header
  nearby).
- Report total annotated / bare ratio.
- List the 10 longest runs of bare lines (= biggest gaps).

Tool: `tools/coverage_map.py`.  Output: a `COVERAGE.md` in the
RiverRaid project listing gap addresses for follow-up.

## Execution order

1. **Phase 2 (label rename)** — fast and concrete.  Done first so
   that snapshots and TOC use descriptive names.
2. **Phase 4 (coverage map)** — runs against the renamed file,
   identifies the actual gaps.
3. **Phase 3 (TOC)** — generated after Phase 2 so the table uses
   the new names.
4. **Phase 1 (dynamic verification)** — biggest, slowest, and the
   one that may force comment edits.  Runs last so any
   verification-driven changes happen against a clean,
   labelled, TOC-bearing file.

After every phase: `mads riverraid_doc.s -o:check.bin` and `cmp`
against the canonical ROM.  Byte-identity is the invariant.

## Status (2026-05-12)

All four phases complete.

- **Phase 2 done** — 18 main-loop labels renamed via `labels.csv`;
  the disassembler (`tools/disasm.py`) is now fully generic.
- **Phase 4 done** — `tools/coverage_map.py` ships;
  `COVERAGE.md` reports 67.6 % byte coverage at window=10.
- **Phase 3 done** — `tools/build_toc.py` ships; TOC is spliced
  into `riverraid_doc.s` between `TOC:BEGIN` / `TOC:END`
  sentinels.
- **Phase 1 done** — `verify.py` ships; ran a 1500-frame attract-
  mode capture (47 samples + 4 screenshots).  Findings in
  `runtime_snapshots/VERIFICATION.md`.  Key results:
    - `$2D` is a 4-state encoding ($00/$40/$80/$C0), not a
      simple bit-7 flag — annotation updated.
    - Type codes `$01`, `$08`, `$09`, `$0D`, `$0E`, `$0F`
      confirmed visually; `$0A` / `$0C` remain hypotheses.
    - `$23` / `$2D` / `$36` / `$54` / PRNG state / `$32` /
      list-head pointers all behave as annotated.

## Open follow-ups

To exercise the still-unverified annotations (hot-air balloon,
death sequence, score wrap, scene-index full range), the test-
mode protocol needs a controller-input verb so the verification
script can drive the plane.  That's a feature request on
AltirraSDL, not a River Raid annotation task.
