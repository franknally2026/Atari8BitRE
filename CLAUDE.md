# CLAUDE.md

Instructions for Claude Code (and any future agent) working in this
repository.  Skim this file before doing anything substantial.

## What this project is

A workshop for reverse-engineering Atari 8-bit cartridge and tape
ROMs.  The deliverables are:

1. **Annotated assembler sources** that reassemble byte-identically
   to the original ROM.  Byte-identity is non-negotiable — it's the
   only objective measure that the disassembly is correct.
2. **Hardware reference documentation** under `docs/hardware/`.  This
   is the canonical home for Atari 8-bit knowledge in this project;
   prefer adding to these docs over scattering hardware facts across
   annotation comments.
3. **Tooling**: `tools/disasm.py` (6502 → MADS disassembler) and
   `tools/symbols.inc` (hardware equates).

## Workflow

### Adding a new title

1. Create `projects/<Title>/` and place the ROM there (e.g.
   `Title.bin`).  ROMs are git-ignored — they live locally only.
2. Symlink the shared equates file:
   `ln -s ../../tools/symbols.inc symbols.inc`
3. Disassemble:
   `python3 ../../tools/disasm.py --doc Title.bin <base-hex> > title_doc.s`
   For an 8 KB cart at $A000, `<base-hex>` is `A000`.
4. Verify the baseline:
   `mads title_doc.s -o:check.bin && cmp Title.bin check.bin`
   Must pass before annotation.
5. Annotate in chunks.  After every chunk, re-run mads+cmp.  If a
   chunk breaks byte-identity, you broke something other than
   comments — back out and try again.

### Round-trip rule

The reassembled output MUST be byte-identical to the input.  This
catches:
- Mis-identified data vs. code regions (a byte dumped as `.byte` vs.
  decoded as an instruction can have the same byte value but assemble
  to a different position).
- Wrong addressing mode emission (`asl a` vs `asl` for accumulator;
  `lda $0090` may assemble as ZP or absolute).
- Symbolic-operand substitutions that resolve to a different
  numeric value.

If `cmp` fails, the first thing to check is which output byte differs
— `cmp -l Title.bin check.bin | head` shows offsets and values.  The
offset tells you which source line is at fault.

### MADS-isms to remember

- `opt h-o+f+` at top of file: suppress XEX header, keep object output,
  enable fill.  Required for cartridge ROMs (a 6-byte load header
  would shift everything by 6 bytes).
- Accumulator mode is bare mnemonic: `asl` not `asl a`.  Writing
  `asl a` is parsed as `asl <label A>` which fails to resolve.
- Force absolute on a zp value with `a:` prefix: `lda a:$0090,y`.
- `icl 'symbols.inc'` pulls in equates from a separate file.  MADS
  searches relative to the source file's directory.

## docs/hardware — when to read, when to write

**Read** these docs before:
- Annotating any DLI handler (read `antic.md`).
- Touching POKEY register writes (read `pokey.md`).
- Decoding GTIA collision regs or P/M setup (read `gtia.md`).
- Anything that touches the OS shadow vectors (read `system-architecture.md`
  and `register-map.md`).

**Write** to these docs when:
- You discover a hardware quirk that isn't already documented and
  that other titles in this corpus will likely depend on.
- You verify a previously-uncertain fact (e.g. a register's behaviour
  on PAL vs. NTSC) and can replace `(inferred)` with a citation.

Do **not** write down per-title trivia in `docs/hardware/`.  Those
notes belong in the project subdirectory's annotation.

## Annotation conventions

In annotated `.s` files:

- Use **section banners** (`; ===` headers) to mark major regions:
  cold-start, main loop, helpers, IRQ / VBI / DLI, data tables,
  trailer.
- Use **step numbers** for sequential init steps so a junior reader
  can match the comment to the surrounding code: `; ---- Step N: ...`
- Inline comments should describe **loops and algorithms**, not
  individual instructions.  Don't write `lda #$00 ; load zero`.
- Mark uncertain interpretations explicitly with `(inferred)` or
  a trailing `??`.  Confident-sounding speculation is worse than
  honest uncertainty.
- When you reference a hardware register or OS vector, prefer the
  symbolic name from `symbols.inc` rather than the hex address.
- After any non-trivial edit run mads+cmp.  Don't accumulate
  un-verified chunks.

## What NOT to do

- Don't commit `*.bin`, `*.car`, `*.rom`, `*.atr`, or screenshots —
  the .gitignore catches them but be explicit when staging.
- Don't modify the original output of `disasm.py` (raw `*.s`
  produced without `--doc`) — keep it around for diffability.  Edit
  the `*_doc.s` variant.
- Don't break byte-identity to make a comment fit better.  Comments
  are infinitely cheap; getting a different binary is a regression.
- Don't extend the hardware reference with information you can't
  back up.  Better to leave a gap than to introduce a wrong "fact".

## Git etiquette

- Never add Co-Authored-By or Claude/Anthropic attribution to commits
  (carrying over from the global preference).
- Commit messages: short imperative subject line, body explains the
  why if non-obvious.
- A round-trip-breaking commit is a bug — bisect-friendly history
  matters here because the byte-identity check is the regression
  signal.
