#!/usr/bin/env python3
"""
6502 disassembler emitting MADS-syntax assembler source.

Round-trip workflow (see project_disasm_experiments memory):
  1. python3 disasm.py <rom.bin> <base-addr-hex> > out.s
  2. mads out.s -o:out.bin
  3. cmp <rom.bin> out.bin  → must report no differences

Tracing is recursive-descent from the cartridge entry points (CARTAD
and CARTCS at $BFFE/$BFFA) and from any DLI/VBI handler installed via
the standard OS shadow vectors ($0200-$0227).  Bytes reached by the
trace are emitted as instructions; everything else is emitted as
`.byte` data — which still reassembles byte-identically.
"""

import sys
from typing import Dict, List, Optional, Set, Tuple

# Addressing modes — name → (byte_length, mads_operand_template).
# `{}` in the template is filled with the formatted operand value.
IMP = ("imp", 1, "")           # implied                 (e.g. CLC)
ACC = ("acc", 1, "")           # accumulator             (e.g. ROL A)  emitted bare
IMM = ("imm", 2, "#${:02X}")   # immediate               (e.g. LDA #$10)
ZP  = ("zp",  2, "${:02X}")    # zero-page direct
ZPX = ("zpx", 2, "${:02X},x")
ZPY = ("zpy", 2, "${:02X},y")
ABS = ("abs", 3, "${:04X}")
ABX = ("abx", 3, "${:04X},x")
ABY = ("aby", 3, "${:04X},y")
IND = ("ind", 3, "(${:04X})")  # only used by JMP indirect
IZX = ("izx", 2, "(${:02X},x)")
IZY = ("izy", 2, "(${:02X}),y")
REL = ("rel", 2, "")           # branch displacement; resolved to a label

# Stock 6502 opcode table.  Entries for undocumented / unstable opcodes
# are filled with ("???",IMP) so the disassembler stops tracing at them
# (treat as data); the corresponding bytes are still emitted as `.byte`
# values so the assembler round-trips byte-identically.
OPCODES: Dict[int, Tuple[str, Tuple]] = {}

def _t(table):
    for entry in table:
        op, mnem, mode = entry
        OPCODES[op] = (mnem, mode)

_t([
    (0x00,"brk",IMP),(0x01,"ora",IZX),(0x05,"ora",ZP), (0x06,"asl",ZP),
    (0x08,"php",IMP),(0x09,"ora",IMM),(0x0a,"asl",ACC),(0x0d,"ora",ABS),
    (0x0e,"asl",ABS),
    (0x10,"bpl",REL),(0x11,"ora",IZY),(0x15,"ora",ZPX),(0x16,"asl",ZPX),
    (0x18,"clc",IMP),(0x19,"ora",ABY),(0x1d,"ora",ABX),(0x1e,"asl",ABX),
    (0x20,"jsr",ABS),(0x21,"and",IZX),(0x24,"bit",ZP), (0x25,"and",ZP),
    (0x26,"rol",ZP), (0x28,"plp",IMP),(0x29,"and",IMM),(0x2a,"rol",ACC),
    (0x2c,"bit",ABS),(0x2d,"and",ABS),(0x2e,"rol",ABS),
    (0x30,"bmi",REL),(0x31,"and",IZY),(0x35,"and",ZPX),(0x36,"rol",ZPX),
    (0x38,"sec",IMP),(0x39,"and",ABY),(0x3d,"and",ABX),(0x3e,"rol",ABX),
    (0x40,"rti",IMP),(0x41,"eor",IZX),(0x45,"eor",ZP), (0x46,"lsr",ZP),
    (0x48,"pha",IMP),(0x49,"eor",IMM),(0x4a,"lsr",ACC),(0x4c,"jmp",ABS),
    (0x4d,"eor",ABS),(0x4e,"lsr",ABS),
    (0x50,"bvc",REL),(0x51,"eor",IZY),(0x55,"eor",ZPX),(0x56,"lsr",ZPX),
    (0x58,"cli",IMP),(0x59,"eor",ABY),(0x5d,"eor",ABX),(0x5e,"lsr",ABX),
    (0x60,"rts",IMP),(0x61,"adc",IZX),(0x65,"adc",ZP), (0x66,"ror",ZP),
    (0x68,"pla",IMP),(0x69,"adc",IMM),(0x6a,"ror",ACC),(0x6c,"jmp",IND),
    (0x6d,"adc",ABS),(0x6e,"ror",ABS),
    (0x70,"bvs",REL),(0x71,"adc",IZY),(0x75,"adc",ZPX),(0x76,"ror",ZPX),
    (0x78,"sei",IMP),(0x79,"adc",ABY),(0x7d,"adc",ABX),(0x7e,"ror",ABX),
    (0x81,"sta",IZX),(0x84,"sty",ZP), (0x85,"sta",ZP), (0x86,"stx",ZP),
    (0x88,"dey",IMP),(0x8a,"txa",IMP),(0x8c,"sty",ABS),(0x8d,"sta",ABS),
    (0x8e,"stx",ABS),
    (0x90,"bcc",REL),(0x91,"sta",IZY),(0x94,"sty",ZPX),(0x95,"sta",ZPX),
    (0x96,"stx",ZPY),(0x98,"tya",IMP),(0x99,"sta",ABY),(0x9a,"txs",IMP),
    (0x9d,"sta",ABX),
    (0xa0,"ldy",IMM),(0xa1,"lda",IZX),(0xa2,"ldx",IMM),(0xa4,"ldy",ZP),
    (0xa5,"lda",ZP), (0xa6,"ldx",ZP), (0xa8,"tay",IMP),(0xa9,"lda",IMM),
    (0xaa,"tax",IMP),(0xac,"ldy",ABS),(0xad,"lda",ABS),(0xae,"ldx",ABS),
    (0xb0,"bcs",REL),(0xb1,"lda",IZY),(0xb4,"ldy",ZPX),(0xb5,"lda",ZPX),
    (0xb6,"ldx",ZPY),(0xb8,"clv",IMP),(0xb9,"lda",ABY),(0xba,"tsx",IMP),
    (0xbc,"ldy",ABX),(0xbd,"lda",ABX),(0xbe,"ldx",ABY),
    (0xc0,"cpy",IMM),(0xc1,"cmp",IZX),(0xc4,"cpy",ZP), (0xc5,"cmp",ZP),
    (0xc6,"dec",ZP), (0xc8,"iny",IMP),(0xc9,"cmp",IMM),(0xca,"dex",IMP),
    (0xcc,"cpy",ABS),(0xcd,"cmp",ABS),(0xce,"dec",ABS),
    (0xd0,"bne",REL),(0xd1,"cmp",IZY),(0xd5,"cmp",ZPX),(0xd6,"dec",ZPX),
    (0xd8,"cld",IMP),(0xd9,"cmp",ABY),(0xdd,"cmp",ABX),(0xde,"dec",ABX),
    (0xe0,"cpx",IMM),(0xe1,"sbc",IZX),(0xe4,"cpx",ZP), (0xe5,"sbc",ZP),
    (0xe6,"inc",ZP), (0xe8,"inx",IMP),(0xe9,"sbc",IMM),(0xea,"nop",IMP),
    (0xec,"cpx",ABS),(0xed,"sbc",ABS),(0xee,"inc",ABS),
    (0xf0,"beq",REL),(0xf1,"sbc",IZY),(0xf5,"sbc",ZPX),(0xf6,"inc",ZPX),
    (0xf8,"sed",IMP),(0xf9,"sbc",ABY),(0xfd,"sbc",ABX),(0xfe,"inc",ABX),
])
# Unfilled slots = undocumented; we treat them as "stop trace, emit as
# data" — the linear-sweep fallback won't touch them either since the
# byte will be flagged as data and emitted via `.byte`.

# Instructions whose execution does not fall through to the next byte.
TERMINATORS = {"jmp", "rts", "rti", "brk"}
# Conditional branches (REL) and JSR — they DO fall through.

# Atari OS shadow vectors that, when STA'd by the cart, install game-
# defined interrupt handlers.  Detecting these gives the trace queue
# more entry points and lets us decode (not just dump) the handlers.
# Pair-coded: (lo_addr, hi_addr).  Addresses verified against
# src/h/at/atcore/ksyms.h.
OS_VECTORS = {
    (0x0200, 0x0201): "VDSLST",   # display-list interrupt
    (0x0202, 0x0203): "VPRCED",
    (0x0204, 0x0205): "VINTER",
    (0x0208, 0x0209): "VKEYBD",
    (0x020A, 0x020B): "VSERIN",
    (0x020C, 0x020D): "VSEROR",
    (0x020E, 0x020F): "VSEROC",
    (0x0210, 0x0211): "VTIMR1",
    (0x0212, 0x0213): "VTIMR2",
    (0x0214, 0x0215): "VTIMR4",
    (0x0216, 0x0217): "VIMIRQ",
    (0x0222, 0x0223): "VVBLKI",   # immediate VBI (NOT $0224 — that's VVBLKD)
    (0x0224, 0x0225): "VVBLKD",   # deferred VBI
    (0x0226, 0x0227): "CDTMA1",   # countdown-timer-1 JSR target
}

# Symbolic names for hardware register addresses.  When --doc is passed
# these are emitted instead of raw hex operands.  Two tables: one for
# *write* operands (STA/STX/STY/STZ/INC/DEC/ASL/LSR/ROL/ROR) and one for
# *read* operands (LDA/LDX/LDY/CMP/CPX/CPY/BIT/EOR/ORA/AND/ADC/SBC).
# The split matters for GTIA $D000-$D01F and POKEY $D200-$D20F where the
# same address has different read and write semantics.
HW_WRITE_NAMES = {
    # GTIA writes
    0xD000: "hposp0", 0xD001: "hposp1", 0xD002: "hposp2", 0xD003: "hposp3",
    0xD004: "hposm0", 0xD005: "hposm1", 0xD006: "hposm2", 0xD007: "hposm3",
    0xD008: "sizep0", 0xD009: "sizep1", 0xD00A: "sizep2", 0xD00B: "sizep3",
    0xD00C: "sizem",
    0xD00D: "grafp0", 0xD00E: "grafp1", 0xD00F: "grafp2", 0xD010: "grafp3",
    0xD011: "grafm",
    0xD012: "colpm0", 0xD013: "colpm1", 0xD014: "colpm2", 0xD015: "colpm3",
    0xD016: "colpf0", 0xD017: "colpf1", 0xD018: "colpf2", 0xD019: "colpf3",
    0xD01A: "colbk", 0xD01B: "prior", 0xD01C: "vdelay", 0xD01D: "gractl",
    0xD01E: "hitclr", 0xD01F: "consol",
    # POKEY writes
    0xD200: "audf1", 0xD201: "audc1", 0xD202: "audf2", 0xD203: "audc2",
    0xD204: "audf3", 0xD205: "audc3", 0xD206: "audf4", 0xD207: "audc4",
    0xD208: "audctl", 0xD209: "stimer", 0xD20A: "skres", 0xD20B: "potgo",
    0xD20D: "serout", 0xD20E: "irqen", 0xD20F: "skctl",
    # PIA (read/write same)
    0xD300: "porta", 0xD301: "portb", 0xD302: "pactl", 0xD303: "pbctl",
    # ANTIC (mostly write-only)
    0xD400: "dmactl", 0xD401: "chactl", 0xD402: "dlistl", 0xD403: "dlisth",
    0xD404: "hscrol", 0xD405: "vscrol", 0xD407: "pmbase", 0xD409: "chbase",
    0xD40A: "wsync", 0xD40B: "vcount", 0xD40C: "penh", 0xD40D: "penv",
    0xD40E: "nmien", 0xD40F: "nmires",
}
HW_READ_NAMES = {
    # GTIA reads (collisions + triggers + PAL)
    0xD000: "m0pf",  0xD001: "m1pf",  0xD002: "m2pf",  0xD003: "m3pf",
    0xD004: "p0pf",  0xD005: "p1pf",  0xD006: "p2pf",  0xD007: "p3pf",
    0xD008: "m0pl",  0xD009: "m1pl",  0xD00A: "m2pl",  0xD00B: "m3pl",
    0xD00C: "p0pl",  0xD00D: "p1pl",  0xD00E: "p2pl",  0xD00F: "p3pl",
    0xD010: "trig0", 0xD011: "trig1", 0xD012: "trig2", 0xD013: "trig3",
    0xD014: "pal_flag",
    0xD01F: "consol",   # readable for console switches
    # POKEY reads (POT0-7, ALLPOT, KBCODE, RANDOM, SERIN, IRQST, SKSTAT)
    0xD200: "pot0",   0xD201: "pot1", 0xD202: "pot2", 0xD203: "pot3",
    0xD204: "pot4",   0xD205: "pot5", 0xD206: "pot6", 0xD207: "pot7",
    0xD208: "allpot", 0xD209: "kbcode", 0xD20A: "random",
    0xD20D: "serin",  0xD20E: "irqst",  0xD20F: "skstat",
    # PIA
    0xD300: "porta", 0xD301: "portb", 0xD302: "pactl", 0xD303: "pbctl",
    # ANTIC reads (VCOUNT, PENH/V, NMIST=NMIRES on read)
    0xD40B: "vcount", 0xD40C: "penh", 0xD40D: "penv",
}
# OS-page shadow vectors and timer counters — these are *always* the same
# name regardless of R/W, so put them in both tables.
_OS_PAGE2 = {
    0x0200: "vdslst", 0x0202: "vprced", 0x0204: "vinter", 0x0206: "vbreak",
    0x0208: "vkeybd", 0x020A: "vserin", 0x020C: "vseror", 0x020E: "vseroc",
    0x0210: "vtimr1", 0x0212: "vtimr2", 0x0214: "vtimr4", 0x0216: "vimirq",
    0x0218: "cdtmv1", 0x021A: "cdtmv2", 0x021C: "cdtmv3", 0x021E: "cdtmv4",
    0x0220: "cdtmv5", 0x0222: "vvblki", 0x0224: "vvblkd", 0x0226: "cdtma1",
    0x0228: "cdtma2",
}
# Also include the high byte of each 16-bit vector so "STA $0201" emits
# "vdslst+1" semantically — we approximate by adding an entry for addr+1.
for _addr, _name in list(_OS_PAGE2.items()):
    HW_WRITE_NAMES[_addr] = _name
    HW_READ_NAMES[_addr] = _name
    # Define high-byte alias: e.g. $0201 → "vdslst+1".  We just register
    # the +1 entry with a synthesised name so the operand emitter can
    # find it; MADS will resolve the expression naturally if we emit it
    # as "vdslst+1", but for simplicity we register the name verbatim.
    HW_WRITE_NAMES[_addr + 1] = _name + "+1"
    HW_READ_NAMES[_addr + 1] = _name + "+1"

# Loads (read the operand address) — used to pick HW_READ_NAMES.
READ_MNEMS = {"lda", "ldx", "ldy", "cmp", "cpx", "cpy", "bit",
              "eor", "ora", "and", "adc", "sbc"}
# Stores (write the operand address) — used to pick HW_WRITE_NAMES.
# INC/DEC/ASL/LSR/ROL/ROR read AND write; we treat them as writes since
# the *resulting* value is what matters for hardware semantics.
WRITE_MNEMS = {"sta", "stx", "sty", "inc", "dec",
               "asl", "lsr", "rol", "ror"}

# Generic cart-trailer ABI bytes.  These four addresses are fixed by
# the Atari OS cart-loader contract (any 8 KB right cart at $A000-$BFFF
# has them), so naming them here is universally correct.
#
# Anything game-specific (DLI/VBI/IRQ handler targets, helper-subroutine
# entry points, table labels, named main-loop sections) must NOT live
# here.  Pass per-ROM symbol files via --labels <file>.csv instead.
CART_TRAILER_LABELS: Dict[int, str] = {
    0xBFFA: "cart_trailer",   # start of mandatory 6-byte cart footer
    0xBFFC: "cart_id",        # $00 = cart present
    0xBFFD: "cart_flags",     # bit 7 = init on cold start only
    0xBFFE: "cart_init_vec",  # the 2-byte CARTAD pointer
}


def load_labels_csv(path: str) -> Dict[int, str]:
    """Load a per-ROM symbol file.

    Format: one record per line, `addr_hex,name` (comma- or
    whitespace-separated).  Lines starting with `#` are comments.
    Hex addresses may optionally be prefixed with `$` or `0x`.
    """
    out: Dict[int, str] = {}
    with open(path, "r") as fh:
        for lineno, raw in enumerate(fh, 1):
            line = raw.split("#", 1)[0].strip()
            if not line:
                continue
            # accept comma, semicolon, or whitespace separator
            for sep in (",", ";", "\t", " "):
                if sep in line:
                    addr_s, name = line.split(sep, 1)
                    break
            else:
                raise ValueError(
                    f"{path}:{lineno}: expected `addr,name`, got: {raw!r}"
                )
            addr_s = addr_s.strip().lstrip("$").lower()
            if addr_s.startswith("0x"):
                addr_s = addr_s[2:]
            try:
                addr = int(addr_s, 16)
            except ValueError as e:
                raise ValueError(
                    f"{path}:{lineno}: bad hex address {addr_s!r}"
                ) from e
            name = name.strip()
            if not name:
                raise ValueError(f"{path}:{lineno}: empty label name")
            if addr in out:
                raise ValueError(
                    f"{path}:{lineno}: address ${addr:04X} already named "
                    f"{out[addr]!r}"
                )
            out[addr] = name
    return out

def disassemble(
    rom: bytes,
    base: int,
    doc_mode: bool = False,
    extra_labels: Optional[Dict[int, str]] = None,
    label_prefix: str = "",
) -> str:
    """Disassemble one contiguous block of bytes loaded at `base`.

    `label_prefix` is prepended to every auto-generated `L_XXXX`
    label so the same physical address can appear across multiple
    XEX segments without colliding when MADS reassembles the whole
    file.  Renamed labels (from labels.csv) and the cart-trailer
    ABI labels are NOT prefixed — they're intended to be globally
    unique already.
    """
    end = base + len(rom)
    visited: Set[int] = set()              # bytes that are instructions
    instr_start: Set[int] = set()          # first byte of each instruction
    labels: Dict[int, str] = {}            # in-cart targets that need a label
    pending_lohi: Dict[int, int] = {}      # low byte STA → high address PC

    # In --doc mode, merge the generic cart-trailer ABI labels with any
    # per-ROM symbol file the caller supplied.  Outside --doc, neither
    # source is applied (raw output uses L_XXXX everywhere).
    rename_map: Dict[int, str] = {}
    if doc_mode:
        rename_map.update(CART_TRAILER_LABELS)
        if extra_labels:
            rename_map.update(extra_labels)

    def in_rom(addr: int) -> bool:
        return base <= addr < end

    def byte(addr: int) -> int:
        return rom[addr - base]

    def add_label(addr: int) -> None:
        if in_rom(addr) and addr not in labels:
            if addr in rename_map:
                labels[addr] = rename_map[addr]
            else:
                labels[addr] = f"{label_prefix}L_{addr:04X}"

    # Recursive-descent trace.  Queue holds addresses to visit; each
    # entry is the start of a basic block (or an instruction).
    queue: List[int] = []

    def seed(addr: int, why: str = "") -> None:
        if in_rom(addr) and addr not in instr_start:
            queue.append(addr)

    # Cart entry points — only seed if the segment covers the
    # mandatory cart-trailer addresses ($BFFA-$BFFF).  XEX segments
    # and partial bins won't contain those, in which case there is
    # no entry-point hint and we rely solely on cross-references
    # discovered as labels are introduced from other sources (e.g.
    # the --labels CSV).
    if in_rom(0xBFFA) and in_rom(0xBFFF):
        cartcs = byte(0xBFFA) | (byte(0xBFFB) << 8)
        cartad = byte(0xBFFE) | (byte(0xBFFF) << 8)
        seed(cartad, "CARTAD")
        seed(cartcs, "CARTCS")
        add_label(cartad)
        add_label(cartcs)
    else:
        # For non-cart segments, seed from the start of the segment
        # so we at least try to trace from the load address.
        seed(base, "segment start")
        add_label(base)

    while queue:
        pc = queue.pop()
        if pc in instr_start:
            continue
        while in_rom(pc):
            if pc in instr_start:
                break  # already disassembled from here
            opcode = byte(pc)
            entry = OPCODES.get(opcode)
            if entry is None:
                # Undocumented opcode — bail out, treat the rest as data.
                break
            mnem, mode = entry
            length = mode[1]
            if pc + length > end:
                break  # would overflow ROM
            # Mark all bytes of this instruction as visited code.
            for off in range(length):
                visited.add(pc + off)
            instr_start.add(pc)

            # Follow control flow / record references.
            if mode is REL:
                disp = byte(pc + 1)
                if disp & 0x80:
                    disp -= 0x100
                target = pc + 2 + disp
                if in_rom(target):
                    add_label(target)
                    seed(target, "branch")
                pc += 2
                continue
            if mnem == "jsr":
                target = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(target):
                    add_label(target)
                    seed(target, "JSR")
                pc += 3
                continue
            if mnem == "jmp" and mode is ABS:
                target = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(target):
                    add_label(target)
                    seed(target, "JMP")
                # Unconditional — stop linear trace.
                break
            if mnem == "jmp" and mode is IND:
                # Indirect — can't follow without runtime data.
                break
            if mnem in {"rts", "rti", "brk"}:
                break

            # Reference tracking for non-branch instructions: if the
            # operand is an absolute address that falls in the ROM,
            # mark it (it could be a data label or a code label that
            # is only reached via an indirect jump table).
            if mode in (ABS, ABX, ABY):
                operand = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(operand):
                    add_label(operand)
                # Detect "STA $0200 / STA $0201" pattern for OS vectors.
                # We capture an in-flight LDA #lo / STA <lo>, then on
                # the next STA <hi> with matching pair we know the
                # accumulator-as-immediate target.  Simple stateful
                # peephole: track the last "LDA #imm" value.
                # (Implemented below outside the loop body for clarity.)
            pc += length

    # Second pass: peephole to find DLI/VBI/IRQ handler installs.
    # We're looking for "store a 16-bit immediate to an OS vector pair".
    # Real cartridges use any of three register pairs (A,X,Y) and may
    # install the high byte before the low byte.  We scan for any pair of
    # adjacent "load-imm then store-abs" instructions and remember the
    # (target_addr -> imm_value) bindings, then match against OS_VECTORS.
    #
    # Recognised load-imm opcodes: A9 (LDA), A2 (LDX), A0 (LDY).
    # Recognised store-abs opcodes: 8D (STA), 8E (STX), 8C (STY).
    # The register loaded must match the register stored.
    LOAD_IMM  = {0xA9: 'A', 0xA2: 'X', 0xA0: 'Y'}
    STORE_ABS = {0x8D: 'A', 0x8E: 'X', 0x8C: 'Y'}
    # addr -> immediate value that the cart wrote there during init.
    vector_stores: Dict[int, int] = {}
    sorted_starts = sorted(instr_start)
    for i, pc in enumerate(sorted_starts):
        op = byte(pc)
        if op not in LOAD_IMM:
            continue
        reg = LOAD_IMM[op]
        if i + 1 >= len(sorted_starts):
            continue
        npc = sorted_starts[i + 1]
        if npc != pc + 2:
            continue  # the store must be the very next instruction
        nop = byte(npc)
        if STORE_ABS.get(nop) != reg:
            continue  # store register must match the loaded one
        imm  = byte(pc + 1)
        addr = byte(npc + 1) | (byte(npc + 2) << 8)
        # Only care about the OS-vector address range.
        if 0x0200 <= addr <= 0x022F:
            vector_stores[addr] = imm
    # Now match pairs against OS_VECTORS.
    for (lo_v, hi_v), name in OS_VECTORS.items():
        if lo_v in vector_stores and hi_v in vector_stores:
            target = vector_stores[lo_v] | (vector_stores[hi_v] << 8)
            if in_rom(target):
                add_label(target)
                queue.append(target)

    # Drain queue again if new handlers were found.
    while queue:
        pc = queue.pop()
        if pc in instr_start:
            continue
        while in_rom(pc):
            if pc in instr_start:
                break
            opcode = byte(pc)
            entry = OPCODES.get(opcode)
            if entry is None:
                break
            mnem, mode = entry
            length = mode[1]
            if pc + length > end:
                break
            for off in range(length):
                visited.add(pc + off)
            instr_start.add(pc)
            if mode is REL:
                disp = byte(pc + 1)
                if disp & 0x80:
                    disp -= 0x100
                target = pc + 2 + disp
                if in_rom(target):
                    add_label(target)
                    queue.append(target)
                pc += 2
                continue
            if mnem == "jsr":
                target = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(target):
                    add_label(target)
                    queue.append(target)
                pc += 3
                continue
            if mnem == "jmp" and mode is ABS:
                target = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(target):
                    add_label(target)
                    queue.append(target)
                break
            if mnem == "jmp" and mode is IND:
                break
            if mnem in {"rts", "rti", "brk"}:
                break
            if mode in (ABS, ABX, ABY):
                operand = byte(pc + 1) | (byte(pc + 2) << 8)
                if in_rom(operand):
                    add_label(operand)
            pc += length

    # Always label cart trailer fields so the emitter can produce a
    # readable trailer regardless of whether they're code-referenced.
    for addr in (0xBFFA, 0xBFFC, 0xBFFD, 0xBFFE):
        add_label(addr)

    # Pick the hardware symbol (write-side vs read-side) for a given
    # mnemonic and address.  Returns None if no symbolic name is known.
    def hw_name(mnem: str, addr: int) -> Optional[str]:
        if mnem in READ_MNEMS:
            return HW_READ_NAMES.get(addr)
        if mnem in WRITE_MNEMS:
            return HW_WRITE_NAMES.get(addr)
        # Other mnemonics (branches, transfers, etc.) don't reach here
        # with an absolute operand worth resolving; fall back to write
        # name as a best guess.
        return HW_WRITE_NAMES.get(addr) or HW_READ_NAMES.get(addr)

    # Emit MADS source.
    lines: List[str] = []
    lines.append("; River Raid (Activision) — disassembled by disasm.py")
    lines.append("; Round-trip target: byte-identical reassembly with mads.")
    lines.append("")
    # h- suppresses the 6-byte Atari XEX load header (we want raw binary
    # for a cartridge ROM image); o+ keeps object output enabled; f+
    # enables fill so any holes between segments are padded with $FF
    # rather than truncated.  Mirrors src/Kernel/source/NoGame/main.s.
    lines.append("\topt h-o+f+")
    lines.append("")
    if doc_mode:
        # Pull in hardware-register and OS-vector equates as a separate
        # file so the symbol set is reusable across cartridges.
        lines.append("\ticl 'symbols.inc'")
        lines.append("")
    lines.append(f"\torg ${base:04X}")
    lines.append("")

    pc = base
    emitted_labels: Set[int] = set()
    while pc < end:
        if pc in labels:
            lines.append(f"{labels[pc]}")
            emitted_labels.add(pc)
        if pc in instr_start:
            mnem, mode = OPCODES[byte(pc)]
            length = mode[1]
            if mode is IMP or mode is ACC:
                # MADS encodes accumulator mode as the bare mnemonic
                # (e.g. `asl`, not `asl a`).  Writing `asl a` is parsed
                # by MADS as `asl <label A>` which then fails to resolve.
                lines.append(f"\t{mnem}")
            elif mode is REL:
                disp = byte(pc + 1)
                if disp & 0x80:
                    disp -= 0x100
                target = pc + 2 + disp
                op = labels.get(target, f"${target:04X}")
                lines.append(f"\t{mnem} {op}")
            elif mode is IMM:
                lines.append(f"\t{mnem} #${byte(pc + 1):02X}")
            elif mode in (ZP, ZPX, ZPY, IZX, IZY):
                template = mode[2]
                lines.append(f"\t{mnem} {template.format(byte(pc + 1))}")
            elif mode in (ABS, ABX, ABY, IND):
                addr = byte(pc + 1) | (byte(pc + 2) << 8)
                sym = hw_name(mnem, addr) if doc_mode else None
                # base_op = the bare address expression (no index suffix,
                # no parens); the mode-specific decoration is added below.
                if sym is not None:
                    base_op = sym
                elif addr in labels:
                    base_op = labels[addr]
                else:
                    base_op = f"${addr:04X}"
                if mode is ABS:
                    op = base_op
                elif mode is ABX:
                    op = base_op + ",x"
                elif mode is ABY:
                    op = base_op + ",y"
                elif mode is IND:
                    op = f"({base_op})"
                else:
                    op = base_op
                # MADS picks abs vs. zp by operand width; force absolute
                # by prefixing `a:` when the operand byte resolves to a
                # zero-page value but the original instruction was 3
                # bytes.  Required for any `xxx $00xx` that originally
                # used absolute addressing.
                if mode in (ABS, ABX, ABY, IND) and addr < 0x100:
                    op = "a:" + op
                lines.append(f"\t{mnem} {op}")
            else:
                # Shouldn't happen, but bail safely if it does.
                lines.append(f"\t.byte ${byte(pc):02X}")
            pc += length
            continue

        # Data run: emit bytes until we hit either a code byte or a
        # label, whichever comes first.  16 bytes per line for
        # readability.
        run_start = pc
        run_bytes: List[int] = []
        while pc < end and pc not in instr_start:
            if run_bytes and pc in labels:
                break
            if len(run_bytes) == 16:
                break
            run_bytes.append(byte(pc))
            pc += 1
        chunk = ",".join(f"${b:02X}" for b in run_bytes)
        lines.append(f"\t.byte {chunk}")

    # Some labels may point into the middle of an instruction's
    # operand bytes (typical when code uses absolute addressing into
    # what we traced as another instruction, or when data is mis-
    # traced as code).  pc never lands on those bytes, so they were
    # never emitted above.  Append them as MADS equates at the end
    # so every operand reference resolves.
    missing = sorted(set(labels.keys()) - emitted_labels)
    if missing:
        lines.append("")
        lines.append("; Labels that point inside an instruction's operand")
        lines.append("; bytes (or otherwise weren't reached by pc).  Emitted")
        lines.append("; as equates so cross-references resolve cleanly.")
        for addr in missing:
            lines.append(f"{labels[addr]} = ${addr:04X}")

    lines.append("")
    lines.append("; End of cartridge image.")
    return "\n".join(lines) + "\n"


# =====================================================================
# File-format detection and segment loading
# =====================================================================
#
# An Atari 8-bit "binary" can land on disk in several shapes:
#
#   .bin   raw cartridge image, no header.  Typical sizes:
#            8192   bytes  → 8 KB cart at $A000
#            16384  bytes  → 16 KB cart at $8000
#          Anything else needs an explicit `--base $XXXX`.
#
#   .car   raw cart PLUS a 16-byte CART header:
#            offset 0..3   ASCII "CART"
#            offset 4..7   cart type (big-endian uint32; type 1 =
#                          standard 8 KB cart at $A000, type 2 =
#                          16 KB cart at $8000, etc.)
#            offset 8..11  CRC of payload (big-endian)
#            offset 12..15 reserved (zeroes)
#          The remaining bytes are the cart payload.
#
#   .xex   Atari DOS binary, sequence of (start, end, data) segments
#          with optional $FFFF markers.
#
#   .atr   disk image — 16-byte header + raw sectors.  Not directly
#          disassemblable; the tool currently lists the disk header
#          and refuses to disassemble.  (Extract files first.)
#
# `detect_format()` inspects magic bytes; the file extension is only
# a fallback hint.  `load_segments()` returns a list of
# (base_addr, bytes) for the selected format.


def detect_format(data: bytes, ext: str = "") -> str:
    """Identify which of {bin, car, xex, atr} the file is."""
    if len(data) >= 4 and data[0:4] == b"CART":
        return "car"
    if len(data) >= 2 and data[0:2] == b"\xff\xff":
        return "xex"
    if len(data) >= 2 and data[0:2] == b"\x96\x02":
        return "atr"
    # Magic didn't match; fall back to the extension.
    ext = ext.lower().lstrip(".")
    if ext in ("car", "xex", "atr", "bin", "rom"):
        return "bin" if ext == "rom" else ext
    return "bin"


# CART header types we know about.  Source: Altirra's cart-mapper
# catalogue.  Extend as needed; unknown types fall back to "8 KB at
# $A000" with a warning.
CART_TYPES: Dict[int, Tuple[int, str]] = {
    1: (0xA000, "Standard 8 KB"),
    2: (0x8000, "Standard 16 KB"),
    3: (0xA000, "OSS 16 KB type B"),
    4: (0x8000, "Atari 5200 32 KB"),
    5: (0xA000, "DB 32 KB"),
    8: (0xA000, "Williams 64 KB"),
    9: (0xA000, "Express 64 KB"),
}


def parse_xex(raw: bytes) -> List[Tuple[int, bytes]]:
    """Walk an XEX file into [(start_addr, data_bytes), ...]."""
    segments: List[Tuple[int, bytes]] = []
    i = 0
    if len(raw) >= 2 and raw[0:2] == b"\xff\xff":
        i = 2
    while i + 4 <= len(raw):
        if raw[i:i + 2] == b"\xff\xff":
            i += 2
            if i + 4 > len(raw):
                break
        start = raw[i] | (raw[i + 1] << 8)
        end = raw[i + 2] | (raw[i + 3] << 8)
        i += 4
        seg_len = end - start + 1
        if seg_len <= 0 or i + seg_len > len(raw):
            raise ValueError(
                f"XEX segment ${start:04X}-${end:04X} malformed "
                f"(seg_len={seg_len}, remaining={len(raw) - i})"
            )
        segments.append((start, raw[i:i + seg_len]))
        i += seg_len
    if i != len(raw):
        sys.stderr.write(
            f"warning: {len(raw) - i} trailing XEX bytes ignored\n"
        )
    return segments


def parse_atr_header(raw: bytes) -> Dict[str, int]:
    """Return a parsed ATR header (magic, sector size, etc.).

    The 16-byte ATR header layout:
      offset 0..1   $0296 magic (little-endian = $96 $02)
      offset 2..3   image size in para (16-byte) units, low word
      offset 4..5   sector size in bytes (128 or 256)
      offset 6..7   image size in para units, high word
    The remainder of the 16 bytes is reserved/flags.
    """
    if len(raw) < 16 or raw[0:2] != b"\x96\x02":
        raise ValueError("not an ATR file")
    para_lo = raw[2] | (raw[3] << 8)
    sector_size = raw[4] | (raw[5] << 8)
    para_hi = raw[6] | (raw[7] << 8)
    total_para = para_lo | (para_hi << 16)
    return {
        "sector_size": sector_size,
        "image_bytes": total_para * 16,
        "total_sectors_approx": (total_para * 16) // max(sector_size, 1),
    }


def load_segments(
    data: bytes,
    fmt: str,
    default_base: Optional[int] = None,
) -> List[Tuple[int, bytes]]:
    """Return [(base_addr, bytes)] for the file in the given format."""
    if fmt == "bin":
        if default_base is None:
            if len(data) == 8192:
                default_base = 0xA000
            elif len(data) == 16384:
                default_base = 0x8000
            else:
                raise ValueError(
                    f"{len(data)}-byte raw binary needs an explicit "
                    f"--base address (8 KB → $A000, 16 KB → $8000)"
                )
        return [(default_base, data)]

    if fmt == "car":
        if len(data) < 16:
            raise ValueError("CAR file truncated (no 16-byte header)")
        cart_type = int.from_bytes(data[4:8], "big")
        info = CART_TYPES.get(cart_type)
        if info is None:
            sys.stderr.write(
                f"warning: CART type {cart_type} not in the type table — "
                f"assuming 8 KB at $A000\n"
            )
            base, label = 0xA000, "unknown"
        else:
            base, label = info
        sys.stderr.write(
            f"CART type {cart_type} ({label}) → load address ${base:04X}\n"
        )
        return [(base, data[16:])]

    if fmt == "xex":
        return parse_xex(data)

    if fmt == "atr":
        info = parse_atr_header(data)
        raise ValueError(
            f"ATR disk image: sector_size={info['sector_size']}, "
            f"image_bytes={info['image_bytes']}, "
            f"≈{info['total_sectors_approx']} sectors.  "
            f"Extract a file from the image (e.g. with atrtools or "
            f"a manual DOS-2 walk) and re-run on the .xex."
        )

    raise ValueError(f"unknown format: {fmt}")


def disassemble_segments(
    segments: List[Tuple[int, bytes]],
    *,
    doc_mode: bool = False,
    extra_labels: Optional[Dict[int, str]] = None,
    title: str = "",
    disasm_segment: Optional[int] = None,
    disasm_all: bool = False,
) -> str:
    """Render every segment under one MADS source file.

    Single-segment input (.bin / .car) goes through the recursive-
    descent core directly — output is identical to the cart-only
    workflow.

    Multi-segment input (.xex) is harder because XEX banking schemes
    routinely load several segments to overlapping address windows.
    A naive per-segment recursive descent then produces duplicate
    `L_XXXX` labels (and, worse, cross-segment label references that
    bind to the wrong segment's copy).  The safe default for
    multi-segment files is therefore to emit each segment as raw
    `.byte` data inside its own `org $XXXX` block.  That round-trips
    byte-identically and lets MADS reproduce the original XEX.

    Three opt-ins for code disassembly:

    - `disasm_segment=N` — only segment N is disassembled; others
      stay as `.byte` data.  Repeat with different N values to
      explore the file region by region.
    - `disasm_all=True` — every segment is disassembled.  Each
      gets its own `s##_` label prefix so duplicate addresses
      across segments don't collide; cross-segment references
      fall back to raw `$XXXX` hex (which is unavoidable for a
      bank-switched XEX anyway, since the runtime mapping isn't
      knowable statically).
    """
    if title:
        prefix = [f"; {title}", ""]
    else:
        prefix = []

    if len(segments) == 1:
        base, blob = segments[0]
        rendered = disassemble(
            blob, base,
            doc_mode=doc_mode, extra_labels=extra_labels,
        )
        if prefix:
            return "\n".join(prefix) + rendered
        return rendered

    out: List[str] = list(prefix)
    out.append(
        f"; {len(segments)} segment(s); MADS will emit an XEX.  "
        f"Use --disasm-segment N to disassemble one segment as code "
        f"(others stay as .byte data for byte-identical round-trip)."
    )
    out.append("")
    # MADS' default mode (no `opt h-`) emits an XEX file: $FFFF marker
    # + a 4-byte (start,end) header per `org` block.  That's what we
    # need for an XEX round-trip; the cart-only path uses `opt h-`
    # which strips those headers for flat .bin output.

    for idx, (base, blob) in enumerate(segments):
        out.append("")
        out.append(
            f"; ---- segment {idx}: ${base:04X}-${base + len(blob) - 1:04X} "
            f"({len(blob)} bytes) ----"
        )
        out.append(f"\torg ${base:04X}")

        # Special-case: the tiny INITAD/RUNAD writes ($02E0-$02E3)
        # are conventionally 2-byte vector segments — emit as .word.
        if base >= 0x02E0 and base + len(blob) <= 0x02E4:
            for off in range(0, len(blob), 2):
                if off + 1 < len(blob):
                    word = blob[off] | (blob[off + 1] << 8)
                    tag = (" ; RUNAD" if base + off == 0x02E0
                           else " ; INITAD" if base + off == 0x02E2
                           else "")
                    out.append(f"\t.word ${word:04X}{tag}")
                else:
                    out.append(f"\t.byte ${blob[off]:02X}")
            continue

        if disasm_segment == idx or disasm_all:
            # Full disassembly for this segment.  Prefix labels with
            # the segment index so the same address in two segments
            # produces two distinct labels and MADS sees no
            # duplicate-definition error.
            chunk = disassemble(
                blob, base,
                doc_mode=doc_mode, extra_labels=extra_labels,
                label_prefix=f"s{idx:02d}_",
            ).split("\n")
            skip = 0
            for k, line in enumerate(chunk):
                if line.strip().startswith("org "):
                    skip = k + 1
                    break
            out.extend(chunk[skip:])
            continue

        # Default: dump raw bytes, 16 per line.
        for off in range(0, len(blob), 16):
            chunk = blob[off:off + 16]
            bytes_text = ",".join(f"${b:02X}" for b in chunk)
            out.append(f"\t.byte {bytes_text}")

    out.append("")
    return "\n".join(out) + "\n"


# =====================================================================
# CLI
# =====================================================================


USAGE = """\
usage: disasm.py [options] <file> [<base-hex>]

Recognises Atari file formats by magic bytes (extension is a fallback hint):

    .bin   raw cartridge image — 8 KB → $A000, 16 KB → $8000, else --base
    .car   8 / 16 KB CART-headered cart — load address comes from the header
    .xex   Atari DOS multi-segment executable — one `org` per segment
    .atr   disk image — listed and rejected (extract files first)

`base-hex` is optional and ignored for .car / .xex (their headers
already specify the load address).  For a raw .bin of a non-
standard size, supply --base $XXXX (or pass it as the trailing
positional argument like `disasm.py rom.bin A000`).

Options:
  --doc          emit symbolic operands (hardware regs, OS vectors)
                 and the four cart-trailer ABI labels at $BFFA-$BFFE.
                 Requires symbols.inc at assembly time.
  --labels FILE  load per-ROM (addr,name) renames from CSV.  Implies
                 --doc.  Format: one `addr,name` per row; `#` is a
                 comment.
  --base ADDR    override the load address for raw .bin files (hex,
                 with or without leading `$`).
  --format F     force a specific format: bin|car|xex|atr (default
                 is auto-detect).
  --disasm-segment N
                 for multi-segment .xex files, disassemble segment N
                 as code; other segments stay as .byte data for a
                 byte-identical round-trip.  Repeat with different
                 N values to explore each region.
  --disasm-all   disassemble every segment as code.  Each segment
                 gets its own `s##_` label prefix so addresses that
                 appear in multiple segments don't collide.
"""


def main() -> int:
    args = sys.argv[1:]
    doc_mode = False
    labels_path: Optional[str] = None
    forced_base: Optional[int] = None
    forced_format: Optional[str] = None
    disasm_segment: Optional[int] = None
    disasm_all = False

    i = 0
    positional: List[str] = []
    while i < len(args):
        a = args[i]
        if a == "--doc":
            doc_mode = True
        elif a == "--disasm-all":
            disasm_all = True
        elif a == "--labels":
            if i + 1 >= len(args):
                sys.stderr.write("--labels requires a file path\n")
                sys.exit(2)
            labels_path = args[i + 1]
            i += 1
        elif a.startswith("--labels="):
            labels_path = a.split("=", 1)[1]
        elif a == "--base":
            if i + 1 >= len(args):
                sys.stderr.write("--base requires a hex address\n")
                sys.exit(2)
            forced_base = int(args[i + 1].lstrip("$"), 16)
            i += 1
        elif a.startswith("--base="):
            forced_base = int(a.split("=", 1)[1].lstrip("$"), 16)
        elif a == "--format":
            if i + 1 >= len(args):
                sys.stderr.write("--format requires a value\n")
                sys.exit(2)
            forced_format = args[i + 1]
            i += 1
        elif a.startswith("--format="):
            forced_format = a.split("=", 1)[1]
        elif a == "--disasm-segment":
            if i + 1 >= len(args):
                sys.stderr.write("--disasm-segment requires an integer\n")
                sys.exit(2)
            disasm_segment = int(args[i + 1])
            i += 1
        elif a.startswith("--disasm-segment="):
            disasm_segment = int(a.split("=", 1)[1])
        elif a in ("-h", "--help"):
            sys.stderr.write(USAGE)
            sys.exit(0)
        else:
            positional.append(a)
        i += 1

    if len(positional) < 1 or len(positional) > 2:
        sys.stderr.write(USAGE)
        sys.exit(2)

    path = positional[0]
    if len(positional) == 2 and forced_base is None:
        forced_base = int(positional[1].lstrip("$"), 16)

    data = open(path, "rb").read()
    ext = "." + path.rsplit(".", 1)[-1] if "." in path else ""
    fmt = forced_format or detect_format(data, ext)

    extra_labels: Optional[Dict[int, str]] = None
    if labels_path:
        doc_mode = True
        extra_labels = load_labels_csv(labels_path)

    try:
        segments = load_segments(data, fmt, default_base=forced_base)
    except ValueError as e:
        sys.stderr.write(f"error: {e}\n")
        return 2
    sys.stderr.write(
        f"format: {fmt}  ·  segments: {len(segments)}  ·  "
        f"total bytes: {sum(len(b) for _, b in segments)}\n"
    )
    title = f"Disassembly of {path} ({fmt}, {len(segments)} segment(s))"
    sys.stdout.write(disassemble_segments(
        segments,
        doc_mode=doc_mode,
        extra_labels=extra_labels,
        title=title,
        disasm_segment=disasm_segment,
        disasm_all=disasm_all,
    ))
    return 0


if __name__ == "__main__":
    sys.exit(main())
