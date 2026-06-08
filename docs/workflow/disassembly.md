# Round-trip disassembly workflow

This is the methodology used to produce every annotated source in
`projects/`.  The core idea is simple: **if you can reassemble the
disassembly into a byte-identical binary, the disassembly is correct
by construction.**

## Why byte-identity?

Conventional disassemblers produce "best-effort" listings: they
identify code regions, decode instructions, and dump the rest as
hex.  These are great for reading, but they have no objective
correctness check — a missed branch, a mis-identified data table,
a wrong addressing mode, all silently produce a "plausible" listing
that doesn't match the original.

When you require the listing to reassemble to the exact same bytes,
every one of those errors becomes a compile-time or compare-time
failure.  The disassembly either is correct or it doesn't pass.

The cost: you can't "clean up" the listing in ways that change byte
values, even when the original code is doing something obviously
wrong (a `nop` someone left in, a dead branch, padding bytes).  You
keep them because the binary keeps them.

## Inputs

- An Atari 8-bit binary: usually a cartridge ROM (`.bin`).  CAR-format
  carts (`.car`) have a 16-byte header that must be stripped first.
  The raw ROM is what gets disassembled.
- The base address: where the binary is mapped in the 6502 address
  space.  For an 8 KB cart this is `$A000`.  For a 16 KB cart, `$8000`.
  For an XEX (executable) the load segments tell you.

## Output artefacts

Per title, in `projects/<Title>/`:

```
Title.bin            The ROM (git-ignored — bring your own).
title.s              Raw disassembler output, plain L_xxxx labels.
title_doc.s          Hand-annotated version of the same.  Has equates
                     pulled in via `icl 'symbols.inc'`, descriptive
                     labels for known entry points, and inline
                     algorithmic comments.
symbols.inc          Symlink to ../../tools/symbols.inc.
```

Both `title.s` and `title_doc.s` must reassemble to a binary that is
byte-identical to `Title.bin`.  The plain one is kept for diffability
and as the source of truth for "what the disassembler actually
emitted before any human edits".

## Step-by-step

### 1. Place the ROM

Copy or extract the binary into `projects/<Title>/`.  Don't `git add`
it — the .gitignore catches `*.bin` but be defensive.

For a CAR-format file, strip the header:

```bash
dd if=Title.car of=Title.bin bs=16 skip=1
```

The header is `CART` magic + 4-byte type + 4-byte payload checksum +
4 bytes padding.  Verify the resulting `.bin` size matches the cart
size (8192 for an 8 KB cart, 16384 for 16 KB).

### 2. Plain disassembly

```bash
python3 ../../tools/disasm.py Title.bin A000 > title.s
```

The disassembler walks the ROM with recursive descent starting from
the cart trailer at `$BFFE` (init address) and `$BFFA` (cold-start
address).  It also detects OS-vector handler installs (LDA-imm /
STA-abs pairs targeting `$0200`-`$0228`) and seeds the trace from
those handlers too.

Bytes the trace doesn't reach are emitted as `.byte` data.  This is
correct by construction — anything that's not reachable as code is
either data or dead code, and either way it should round-trip as
the same byte values.

### 3. Verify plain round-trip

```bash
mads title.s -o:check.bin
cmp Title.bin check.bin    # must report no output
```

If `cmp` fails, see [Troubleshooting](#troubleshooting) below.  Do
not proceed to annotation until this passes.

### 4. Doc-mode disassembly

```bash
python3 ../../tools/disasm.py --doc Title.bin A000 > title_doc.s
```

The `--doc` flag:

- Adds `icl 'symbols.inc'` near the top of the output.
- Substitutes hardware register addresses (`$D000`-`$D40F`) with
  their symbolic names (`hposp0`, `audctl`, `nmien`, ...).  The
  read-side alias is picked when the mnemonic is a load (LDA, CMP,
  BIT, etc.), the write-side when it's a store.
- Substitutes OS shadow-vector addresses (`$0200` etc.) with their
  symbolic names (`vdslst`, `vimirq`, ...).
- Replaces a small set of well-known entry-point labels with
  descriptive names: `cart_init`, `irq_handler`, `dli_handler`,
  `vbi_handler`, `cart_trailer`, `cart_id`, `cart_flags`,
  `cart_init_vec`.

The output is still raw — no algorithmic annotations.  But it's
considerably more readable than the plain version.

Verify it round-trips:

```bash
mads title_doc.s -o:check.bin
cmp Title.bin check.bin
```

### 5. Annotate in chunks

Open `title_doc.s` and start adding comments.  The recipe:

1. **File header**: ~150 lines of narrative.  Cover the game's
   architecture, memory map, frame anatomy, cart-trailer breakdown.
2. **Section banners**: `; === Section: ... ===` marking major
   regions (cold-start, main loop, helpers, IRQ / VBI / DLI, data
   tables, trailer).
3. **Inline comments**: explain loops and algorithms.  Use step
   numbers for sequential init steps.  Mark uncertain interpretations
   with `(inferred)` or `??`.

**After every chunk** of ~50-200 lines edited, re-verify:

```bash
mads title_doc.s -o:check.bin && cmp Title.bin check.bin && echo OK
```

If it fails, your edit changed a non-comment character — back out
the last chunk and retry.

### 6. Final check

When you're done, compute the SHA256 of the reassembled output and
record it in the project's notes.  This is a 64-character
fingerprint that you can grep for to confirm correctness at any
future point.

```bash
sha256sum check.bin
```

Record it in `projects/<Title>/README.md` (or whatever notes file
you keep there).  Compare against the original:

```bash
sha256sum Title.bin check.bin
# Both lines must show the same hash.
```

## Troubleshooting

### `cmp` reports a difference

Get the offset of the first differing byte:

```bash
cmp -l Title.bin check.bin | head
```

The first column is the 1-based byte offset.  Subtract 1, add the
base address, and look at that address in your `.s` file.  Common
causes:

- **Accumulator mode mis-emit**: `asl a` becomes a wrong byte because
  MADS parses `a` as a label.  Use bare `asl` (the disassembler now
  emits this correctly).
- **ZP-vs-absolute confusion**: the original was a 3-byte ABS
  instruction with an operand below $0100.  The disassembler must
  emit `lda a:$0090` (prefixed `a:`) to force absolute mode.
- **Data run mis-decoded as code**: the disassembler followed a JMP
  into what's actually a data table, and decoded gibberish as
  instructions.  These usually produce assembler errors (undefined
  opcodes / labels), not silent byte differences — but if they
  happen to produce valid instructions of the same length, the
  bytes can match while the listing is wrong.  Cross-check by
  reading the surrounding code.
- **Label collisions**: a symbolic name in `symbols.inc` happens to
  shadow a cart-internal label.  Unlikely with the conservative
  naming used, but possible.

### MADS reports "Undeclared label"

You probably manually edited a symbol name to something that's not in
`symbols.inc` and not in the source file.  Re-run the disassembler
in `--doc` mode to regenerate, or grep for the missing label in
`tools/symbols.inc` to see if you mis-typed.

### Annotation broke byte-identity

You changed something other than a comment.  `git diff` (if the
project is committed) will show the change; otherwise `cmp -l` on the
output BIN tells you the offset.

The only changes that preserve byte-identity:
- Lines starting with `;` (full-line comments).
- The trailing portion of a line after a `;`.
- Whitespace before / between tokens.

Any change to a mnemonic, operand, label, or directive will change
the output and break the round-trip.

## Anti-patterns

- **Don't speculate confidently.**  "This is the river-LFSR PRNG"
  without evidence is a trap; "the value at $59 is rotated each
  frame — likely a deterministic randomiser" with a `?` is honest.
- **Don't write obvious comments.**  `lda #$00 ; load 0` is noise.
  Comments should describe loops and algorithms, not single
  instructions.
- **Don't break byte-identity for cosmetic reasons.**  If the
  original code has a dead branch or an oddly-placed `nop`, keep it.
  The whole point of round-trip is that the binary doesn't lie about
  what the author actually wrote.
- **Don't lose track of running emulator processes.**  When testing
  the reassembled binary in an emulator, always confirm the process
  exited cleanly before starting a second instance.
