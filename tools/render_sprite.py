#!/usr/bin/env python3
"""
Render Atari sprite / character data as ASCII art.

The Atari 8-bit family encodes a single glyph or sprite row as one byte
where bit 7 = leftmost pixel.  Most game shapes are 8 bytes tall × 8
pixels wide (one cell), though sprites can be taller (continued across
adjacent bytes vertically).

Two main use cases:

  python3 render_sprite.py <rom> <hex_addr> <hex_size>
        Print ASCII art for every 8-byte chunk in the given range.

  python3 render_sprite.py --comment <rom> <hex_addr> <hex_size>
        Print as a `; ` comment block ready to paste into a MADS source.

Hard-coded examples from River Raid (8 KB ROM at $A000) — when run
without arguments, dump every known shape table.
"""

import sys
import os

PIXEL_SET   = "##"   # double-width because Atari pixels are ~2:1 aspect
PIXEL_CLEAR = ".."


def render_glyph(eight_bytes, indent="", invert=False):
    """Render a list of 8 bytes as an 8×8 ASCII bitmap (8 rows)."""
    out = []
    for b in eight_bytes:
        row = ""
        for bit in range(7, -1, -1):  # bit 7 = leftmost pixel
            is_set = (b >> bit) & 1
            if invert:
                is_set ^= 1
            row += PIXEL_SET if is_set else PIXEL_CLEAR
        out.append(f"{indent}{row}  ${b:02X}")
    return out


def render_block(rom_bytes, base_offset, count, label=None, comment=False):
    """Render a `count`-byte block of glyphs (count must be a multiple of 8)."""
    pieces = []
    addr = 0xA000 + base_offset
    if label:
        pieces.append(f"-- {label} ($+{base_offset:04X} → ${addr:04X}, {count} bytes) --")
    for glyph_idx in range(count // 8):
        gstart = base_offset + glyph_idx * 8
        glyph = rom_bytes[gstart:gstart + 8]
        pieces.append(f"\n  glyph {glyph_idx:2d}  @ ${0xA000 + gstart:04X}:")
        pieces.extend(render_glyph(glyph, indent="    "))
    if comment:
        return "\n".join("; " + line if line else ";" for line in "\n".join(pieces).split("\n"))
    return "\n".join(pieces)


# Known sprite-shape tables in River Raid (ROM-relative offsets).
# Each is (rom_offset, length, label).
KNOWN_TABLES = [
    (0x0BB70 - 0xA000, 0x3C, "L_BB70 — custom HUD font (copied to $1000)"),
    (0x0BEEE - 0xA000, 0x40, "L_BEEE — sprite buffer 0 (copied to $06C0)"),
    (0x0BF2E - 0xA000, 0x70, "L_BF2E — player-1 vertical strip (copied to $0818)"),
    (0x0BF9E - 0xA000, 0x18, "L_BF9E — small sprite (copied to $08D0)"),
    (0x0BFB6 - 0xA000, 0x30, "L_BFB6 — flame/bullet anim (copied to $07D0)"),
]


def main():
    args = sys.argv[1:]
    comment = False
    if args and args[0] == "--comment":
        comment = True
        args = args[1:]

    if not args:
        rom_path = os.path.join(
            os.path.dirname(os.path.abspath(__file__)),
            "..", "projects", "RiverRaid", "River Raid.bin",
        )
        if not os.path.exists(rom_path):
            print(f"no ROM at default path {rom_path}", file=sys.stderr)
            sys.exit(2)
        rom = open(rom_path, "rb").read()
        for off, sz, label in KNOWN_TABLES:
            print(render_block(rom, off, sz, label, comment=comment))
            print()
        return

    if len(args) < 3:
        print("usage: render_sprite.py [--comment] <rom> <hex_addr> <hex_size>",
              file=sys.stderr)
        print("       render_sprite.py [--comment]   (no args → river-raid known tables)",
              file=sys.stderr)
        sys.exit(2)

    rom = open(args[0], "rb").read()
    addr = int(args[1], 16)
    size = int(args[2], 16)
    base_off = addr - 0xA000
    print(render_block(rom, base_off, size, label=f"${addr:04X}", comment=comment))


if __name__ == "__main__":
    main()
