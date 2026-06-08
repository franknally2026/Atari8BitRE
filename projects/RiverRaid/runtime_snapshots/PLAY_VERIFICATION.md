# River Raid gameplay verification

Drove AltirraSDL through a scripted gameplay session for 3000 frames (94 samples at 30-frame spacing).  Input pattern: hold UP throughout, tap FIRE on ~half of slices, drift left/right periodically.  Raw timeline at `timeline_play.csv`; five screenshots `play_NNNN.bmp`.

## Coverage summary vs. attract-only

### Object type codes observed

| Type | Hits | Annotation guess |
|------|------|------------------|
| `$01` | 310 | basic enemy / boat |
| `$02` | 1 | (unmapped) |
| `$03` | 4 | (unmapped) |
| `$04` | 1 | (unmapped) |
| `$05` | 3 | (unmapped) |
| `$06` | 1 | (unmapped) |
| `$08` | 10 | fuel tank |
| `$09` | 9 | fuel tank alt |
| `$0D` | 137 | jet (wide-sprite, flag=01) |
| `$0F` | 71 | helicopter |

### State coverage

- `$23` bit 7 (bend mode) set in 1 / 94 samples (1.1%).
- `$77` (death-pending flag): 0 non-zero samples — indicates we hit at least that many death events.
- `$50` (enemy-active flag) histogram: `$FF`×94.
- `$60` (scene index) range: `$01` — 1 distinct scenes vs. 2 in attract.
- `$2D` distinct values: `$00` — bend-direction state space exercised.
- Score chain (`$61-$65`) changed in 9 sample transitions — confirms the BCD-score arithmetic at $A547 ran.

## Recommended follow-ups

- Type `$0A` (hot-air balloon) **still not observed**.  May need different input pattern (avoid balloons being shot before sampling) or a longer run.
- Type `$0C` (jet alt) **still not observed**.
