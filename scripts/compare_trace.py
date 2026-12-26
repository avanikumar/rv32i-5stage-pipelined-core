#!/usr/bin/env python3
"""Compare two instruction traces line by line. Exit code 1 on the first mismatch."""
import sys

NAMES = ["pc", "instr", "rd", "wdata", "saddr", "sdata"]


NOP = "00000013"


def load(path, ignore_nops):
    with open(path) as f:
        rows = [l.split() for l in f if l.strip()]
    if ignore_nops:                      # the pipeline may run wrong-path nops; they change nothing
        rows = [r for r in rows if r[1] != NOP]
    return rows


def compare(ref_path, dut_path, ignore_nops=False):
    ref = load(ref_path, ignore_nops)
    dut = load(dut_path, ignore_nops)
    for n, (r, d) in enumerate(zip(ref, dut), start=1):
        if r != d:
            diffs = [f"{NAMES[k]}: model={r[k]} rtl={d[k]}" for k in range(6) if r[k] != d[k]]
            return (f"mismatch at instruction #{n} (pc={r[0]} instr={r[1]}): " + ", ".join(diffs))
    if len(ref) != len(dut):
        return f"length mismatch: model={len(ref)} lines, rtl={len(dut)} lines"
    return None


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--ignore-nops"]
    if len(args) != 2:
        print("usage: compare_trace.py model.trace rtl.trace [--ignore-nops]")
        sys.exit(2)
    err = compare(args[0], args[1], ignore_nops="--ignore-nops" in sys.argv)
    if err:
        print("FAIL:", err)
        sys.exit(1)
    print("trace match")