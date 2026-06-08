#!/usr/bin/env python3
"""
Annotation coverage map for a MADS disassembly source file.

For each emitted byte in the ROM, the tool determines which source
line emitted it, and classifies that line as either:

  * **annotated** — has an inline `; …` comment, OR sits within
    ANNOTATE_WINDOW source lines below a comment block; OR
  * **bare**      — no inline comment, no nearby commentary.

A "comment block" is a run of one or more lines whose first
non-whitespace character is `;`.  Blank lines do not break a block's
coverage zone — the window is measured in *non-blank, non-comment*
source lines.

Output: a markdown coverage report listing total annotated/bare
bytes, the top-N longest bare runs, and (optionally) per-section
coverage if the source file uses recognizable section banners.

Usage:
    python3 coverage_map.py <source.s>
    python3 coverage_map.py <source.s> --output COVERAGE.md
    python3 coverage_map.py <source.s> --listing existing.lst

When no --listing is given, MADS is invoked on the source file to
produce a fresh listing in a temp directory.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Dict, List, Optional, Tuple

MADS = os.environ.get("MADS", "mads")

# How many non-blank, non-comment source lines after a comment block
# still "inherit" coverage from the block.
ANNOTATE_WINDOW = 10

# Top-N longest bare runs to list in the report.
TOP_N_GAPS = 15

# Threshold (in bytes) for a "gap of interest" listed in detail.
GAP_BYTES_THRESHOLD = 16

# Matches MADS listing lines that emit bytes.  Format:
#   "   <linenum> <ADDR> <BYTE1> [BYTE2]... [+]   <source>"
# where ADDR is 4 hex digits and bytes are 2 hex digits separated
# by spaces.  A trailing `+` means "byte list truncated — read the
# rest from the source line".
LISTING_RE = re.compile(
    r"^\s*(\d+)\s+([0-9A-Fa-f]{4})\s+((?:[0-9A-Fa-f]{2}\s+)+)(\+\s+)?"
)


def count_byte_operands(source_line: str) -> int:
    """Count comma-separated operands in a `.byte X,Y,Z` directive.

    Strips end-of-line comments and any leading mnemonic; returns 0
    if the line has no `.byte` directive.
    """
    code = source_line.split(";", 1)[0]
    idx = code.find(".byte")
    if idx < 0:
        return 0
    operands = code[idx + len(".byte"):].strip()
    if not operands:
        return 0
    return len([p for p in operands.split(",") if p.strip()])


def run_mads(source_path: Path) -> Path:
    """Invoke MADS to produce a listing, return path to the .lst file."""
    tmpdir = Path(tempfile.mkdtemp(prefix="covmap_"))
    out_bin = tmpdir / "out.bin"
    out_lst = tmpdir / "out.lst"
    proc = subprocess.run(
        [MADS, str(source_path), f"-o:{out_bin}", f"-l:{out_lst}"],
        capture_output=True,
        text=True,
        timeout=60,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        raise RuntimeError(f"mads failed with exit {proc.returncode}")
    if not out_lst.exists():
        raise RuntimeError(f"mads did not produce a listing at {out_lst}")
    return out_lst


def parse_listing(
    listing_path: Path,
    source_lines: List[str],
) -> Dict[int, Tuple[int, int]]:
    """Parse a MADS .lst file.

    Returns a dict mapping source-line-number → (address, byte_count).
    Source lines that emit no bytes are absent from the dict.

    MADS truncates long `.byte` runs in the listing with a trailing
    `+` marker; for those lines the byte count is re-derived from
    the source by counting `.byte` operands.
    """
    out: Dict[int, Tuple[int, int]] = {}
    with open(listing_path, "r", errors="replace") as fh:
        for raw in fh:
            m = LISTING_RE.match(raw)
            if not m:
                continue
            lineno = int(m.group(1))
            addr = int(m.group(2), 16)
            byte_run = m.group(3)
            truncated = m.group(4) is not None
            byte_count = len(byte_run.split())
            if truncated and 0 < lineno <= len(source_lines):
                op_count = count_byte_operands(source_lines[lineno - 1])
                if op_count > byte_count:
                    byte_count = op_count
            # If the same source line shows up multiple times (rare —
            # macros expanding), accumulate bytes.
            if lineno in out:
                prev_addr, prev_count = out[lineno]
                # Use the *earliest* address, sum byte counts.
                out[lineno] = (min(prev_addr, addr), prev_count + byte_count)
            else:
                out[lineno] = (addr, byte_count)
    return out


def classify_source(
    source_lines: List[str],
    window: int = ANNOTATE_WINDOW,
) -> Dict[int, bool]:
    """Classify each 1-indexed source line as annotated (True) or not.

    Lines that are pure comments or blank are reported True for
    convenience (callers filter by listing membership).
    """
    n = len(source_lines)
    is_comment = [False] * n
    is_blank = [False] * n
    has_inline = [False] * n
    for i, line in enumerate(source_lines):
        stripped = line.strip()
        if not stripped:
            is_blank[i] = True
            continue
        if stripped.startswith(";"):
            is_comment[i] = True
            continue
        # Code line — does it have an inline ; comment after the opcode?
        if ";" in line:
            has_inline[i] = True

    # Forward pass: distance in non-blank/non-comment lines since the
    # last comment line.  -1 means no preceding comment yet.
    dist_since_comment = [-1] * n
    d = -1
    for i in range(n):
        if is_comment[i]:
            d = 0
        elif is_blank[i]:
            pass  # blanks don't add to the window
        else:
            if d != -1:
                d += 1
            dist_since_comment[i] = d
            # Inline comments restart the window (the line itself acts
            # as a comment for whatever follows).
            if has_inline[i]:
                d = 0

    annotated: Dict[int, bool] = {}
    for i in range(n):
        if is_comment[i] or is_blank[i]:
            annotated[i + 1] = True
            continue
        if has_inline[i]:
            annotated[i + 1] = True
            continue
        d = dist_since_comment[i]
        annotated[i + 1] = 0 < d <= window
    return annotated


def build_coverage(
    source_lines: List[str],
    line_to_addr: Dict[int, Tuple[int, int]],
    annotated: Dict[int, bool],
) -> List[Tuple[int, bool, int]]:
    """Build a per-byte coverage record.

    Returns a list of (addr, annotated, source_lineno), one entry
    per emitted byte, sorted by address.
    """
    records: List[Tuple[int, bool, int]] = []
    for lineno, (addr, count) in line_to_addr.items():
        ann = annotated.get(lineno, False)
        for off in range(count):
            records.append((addr + off, ann, lineno))
    records.sort(key=lambda r: r[0])
    return records


def find_gaps(
    coverage: List[Tuple[int, bool, int]],
) -> List[Tuple[int, int, int, int]]:
    """Find contiguous bare runs.

    Returns list of (start_addr, end_addr_inclusive, byte_count,
    start_source_line).  Sorted by descending byte count.
    """
    gaps: List[Tuple[int, int, int, int]] = []
    cur_start: Optional[int] = None
    cur_line: Optional[int] = None
    prev_addr: Optional[int] = None
    for addr, ann, lineno in coverage:
        if ann:
            if cur_start is not None:
                gaps.append((
                    cur_start, prev_addr, prev_addr - cur_start + 1, cur_line,
                ))
                cur_start = None
                cur_line = None
        else:
            if cur_start is None:
                cur_start = addr
                cur_line = lineno
        prev_addr = addr
    if cur_start is not None:
        gaps.append((cur_start, prev_addr, prev_addr - cur_start + 1, cur_line))
    gaps.sort(key=lambda g: -g[2])
    return gaps


def render_report(
    source_path: Path,
    coverage: List[Tuple[int, bool, int]],
    gaps: List[Tuple[int, int, int, int]],
    window: int = ANNOTATE_WINDOW,
) -> str:
    total = len(coverage)
    annotated_bytes = sum(1 for _, ann, _ in coverage if ann)
    bare_bytes = total - annotated_bytes
    pct_ann = (100.0 * annotated_bytes / total) if total else 0.0
    pct_bare = 100.0 - pct_ann

    out = []
    out.append(f"# Annotation coverage — `{source_path.name}`")
    out.append("")
    out.append(f"Generated by `tools/coverage_map.py` (window = "
               f"{window} lines).")
    out.append("")
    out.append("## Summary")
    out.append("")
    out.append("| Metric | Value |")
    out.append("|--------|-------|")
    out.append(f"| Emitted bytes traced | {total} |")
    out.append(f"| Annotated bytes | {annotated_bytes} ({pct_ann:.1f}%) |")
    out.append(f"| Bare bytes | {bare_bytes} ({pct_bare:.1f}%) |")
    if gaps:
        longest = gaps[0]
        out.append(f"| Longest bare run | {longest[2]} bytes "
                   f"(${longest[0]:04X}-${longest[1]:04X}) |")
        out.append(f"| Total bare runs | {len(gaps)} |")
    out.append("")

    out.append(f"## Top {TOP_N_GAPS} longest bare runs")
    out.append("")
    out.append("| Range | Bytes | First source line |")
    out.append("|-------|-------|-------------------|")
    for start, end, count, lineno in gaps[:TOP_N_GAPS]:
        out.append(f"| ${start:04X}-${end:04X} | {count} | {lineno} |")
    out.append("")

    big_gaps = [g for g in gaps if g[2] >= GAP_BYTES_THRESHOLD]
    if len(big_gaps) > TOP_N_GAPS:
        out.append(f"## All gaps ≥ {GAP_BYTES_THRESHOLD} bytes")
        out.append("")
        out.append("| Range | Bytes | First source line |")
        out.append("|-------|-------|-------------------|")
        # Sort by address for the "all gaps" section.
        for start, end, count, lineno in sorted(big_gaps, key=lambda g: g[0]):
            out.append(f"| ${start:04X}-${end:04X} | {count} | {lineno} |")
        out.append("")

    return "\n".join(out) + "\n"


def main() -> int:
    p = argparse.ArgumentParser(
        description="Annotation coverage map for a MADS disassembly.",
    )
    p.add_argument("source", help="path to disassembly .s file")
    p.add_argument(
        "--listing",
        help="path to pre-built MADS .lst file (otherwise run MADS)",
    )
    p.add_argument(
        "--output",
        help="write the report to this file (default: stdout)",
    )
    p.add_argument(
        "--window",
        type=int,
        default=ANNOTATE_WINDOW,
        help=f"comment-coverage window in non-blank source lines "
             f"(default: {ANNOTATE_WINDOW})",
    )
    args = p.parse_args()

    source_path = Path(args.source).resolve()
    if not source_path.is_file():
        sys.stderr.write(f"no such file: {source_path}\n")
        return 2

    if args.listing:
        listing_path = Path(args.listing).resolve()
    else:
        listing_path = run_mads(source_path)

    with open(source_path, "r") as fh:
        source_lines = fh.read().splitlines()

    line_to_addr = parse_listing(listing_path, source_lines)
    if not line_to_addr:
        sys.stderr.write("listing produced no parseable address lines\n")
        return 2

    annotated = classify_source(source_lines, window=args.window)
    coverage = build_coverage(source_lines, line_to_addr, annotated)
    gaps = find_gaps(coverage)
    report = render_report(source_path, coverage, gaps, window=args.window)

    if args.output:
        Path(args.output).write_text(report)
        sys.stderr.write(f"wrote {args.output}\n")
    else:
        sys.stdout.write(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
