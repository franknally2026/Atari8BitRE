# Dynamic verification — River Raid

Drove AltirraSDL in attract mode for 1500 frames, sampling every
30 frames (== 47 samples) of zero-page state and the object array
`$0500-$05FF`.  Took four screenshots at frames 120 / 600 / 1200 /
1500.  Raw data: `timeline_attract.csv`.

## Findings by hypothesis

### H1 — Object type codes in `$0500,x`

**Verdict:** *partial confirmation*.

Six distinct non-zero type codes appeared during attract mode (across
47 samples × 11 slots):

| Type | Hits | Cross-referenced with screenshots → annotation guess |
|------|------|-----------------------------------------------------|
| `$01` | 142 | basic enemy / generic boat (most common) |
| `$08` | 29  | fuel-tank pickup |
| `$09` | 30  | fuel-tank alt variant (paired with `$08` in slot+1) |
| `$0D` | 88  | jet (often appears with `flag=01` → wide sprite) |
| `$0E` | 8   | **bridge** — confirmed visually at frame 1200 |
| `$0F` | 84  | helicopter (always appears with `flag=00`) |

Codes `$0A` (hot-air balloon hypothesised at `commit_spawn`) and
`$0C` (jet alt) never appeared in 1500 frames of attract — they
likely require active gameplay or a later scene index.

### H2 — `$23` bit semantics

**Verdict:** *confirmed (refined)*.

Observed values across the run: `$14`, `$80`, `$10`.  Decomposing:

| Value | bit7 | bit4 | bit2 | Behaviour |
|-------|------|------|------|-----------|
| `$14` | 0    | 1    | 1    | default state, river straight, bridge-eligible |
| `$80` | 1    | 0    | 0    | **bend mode active** (frames 1050-1080 in the run) |
| `$10` | 0    | 1    | 0    | post-bend / bridge-eligible-only |

Bit 7 transitions twice (set→cleared) during a bend cycle.  Bit 4
(bridge-eligible) is cleared while bit 7 is set — confirming the
mutual-exclusion in the annotation at `river_bend_restart`.  Bit 2
appears to be a sub-scene marker (toggles when entering a new
segment).

### H3 — `$2D` bend direction

**Verdict:** *confirmed and refined*.

Observed four distinct values:

| `$2D` | Bit pattern | River edge `$54` correlation |
|-------|-------------|------------------------------|
| `$00` | 00000000    | $54 = $1C (default straight) |
| `$40` | 01000000    | $54 = $00..$06 (river narrows / shifts L) |
| `$80` | 10000000    | $54 = $00 (extreme shift)  |
| `$C0` | 11000000    | $54 = $08..$10 (mid-bend transition) |

So `$2D` is a **2-bit signed-magnitude direction encoding**, not just
"bit 7 = sign":

- bit 7 = primary direction (positive/negative bend)
- bit 6 = magnitude (mild vs. extreme bend)

The annotation should be updated to reflect this 4-state semantics
rather than a simple bit-7 flag.

### H4 — `$36` decoration direction

**Verdict:** *confirmed*.

`$36` was non-zero in 40% of samples.  Distribution: `$00` (28), `$81`
(12), `$01` (7).  Bit 7 selects horizontal direction (`$81` = "$01
with direction-bit set").  This matches the annotation at
`spawn_decoration` ($A96C).

### H5 — `$54` river-edge column

**Verdict:** *confirmed*.

`$54` held steady at `$1C` for ~900 frames (default straight river),
then varied through `$20`, `$36`, `$06`, `$00`, `$10`, `$08`, `$0A`
between frames 1020 and 1410 — corresponding to the river-bend
cycle.  Smooth-scroll semantics at `scroll_river_edge` are correct.

### H6 — `$AA-$AC` PRNG state

**Verdict:** *confirmed*.

46 distinct 3-byte tuples out of 47 samples = the PRNG advances
every frame.  Matches the annotation at `L_B183` / `L_B194`.

### H7 — `$60` scene index

**Verdict:** *attract-only inconclusive*.

`$60` went $01 → $02 once across the run.  Net forward motion, no
decrements observed.  Need a much longer run (or controlled gameplay)
to see the full scene-index range.

### H9 — `$32` spawn-throttle decrement

**Verdict:** *confirmed (subtle)*.

`$32` was re-armed 27 times across 47 samples (every ~50 frames).
Re-arm events match the `sta $32` at `commit_spawn` ($AD37).  The
`dec $32` at `spawn_throttle_tick` ($AE94) decrements between
re-arms.  Note: the read at L_ABE1 uses `ldy $32 / dey / bmi …`
which **tests** whether `$32` reached zero — it doesn't modify the
memory.  Annotation is correct.

### H10 — `$4D` / `$4E` / `$51` list-head pointers

**Verdict:** *confirmed*.

- `$4D`: range `$01-$08`, 26 changes (head of primary list)
- `$4E`: range `$01-$0B`, 26 changes (head of secondary list)
- `$51`: stuck at `$0B` for the entire run (= "list full" sentinel
  for the optional hot-air-balloon slot, which never spawns in
  attract).

All three move within the 0..$0B slot range — consistent with the
annotation's "object-array head pointers" description.

## What attract mode does NOT exercise

Phenomena confirmed absent from attract-mode capture, so their
annotations remain hypotheses:

- **Hot-air balloon (type `$0A`)** — `commit_spawn` upgrades fuel
  ($08) to balloon ($0A) under specific PRNG + scene conditions
  that don't trigger in attract.
- **Score advancement / bonus-life** — score column `$A5/$A6`
  never reached the `$A2` wrap threshold.
- **Player death sequence** (`death_setup` / `death_start`).
- **POKEY sound paths** — `$0B`-driven engine drone state.
- **Scene-index advancing past `$02`** — full progression LUT at
  `L_BA8F` etc. unexercised.

To exercise these, the test-mode protocol would need a controller-
input verb so we could drive the plane into a fuel tank, a bridge,
the riverbank, etc.

## Actionable annotation fixes

1. **`$2D` semantics** (most important): update the comment at
   `river_bend_restart` ($A72B) and surrounding sites to describe
   the 4-state `$00/$40/$80/$C0` encoding instead of "bit 7 = bend
   direction".  Bit 6 = magnitude, bit 7 = primary direction.

2. **Object types** (low priority): add a `; type table` block
   above `commit_spawn` listing the six attract-mode-observed
   codes with their best-guess identities.

3. **`$23` bit 2**: not previously annotated.  Add a note that
   bit 2 toggles per-segment (seen flipping at scene boundaries).
