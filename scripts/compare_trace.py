#!/usr/bin/env python3
"""Compare two instruction traces line by line. Exit code 1 on the first mismatch."""
import sys

NAMES = ["pc", "instr", "rd", "wdata", "saddr", "sdata"]


def compare(ref_path, dut_path):
    with open(ref_path) as f:
        ref = [l.split() for l in f if l.strip()]
    with open(dut_path) as f:
        dut = [l.split() for l in f if l.strip()]
    for n, (r, d) in enumerate(zip(ref, dut), start=1):
        if r != d:
            diffs = [f"{NAMES[k]}: model={r[k]} rtl={d[k]}" for k in range(6) if r[k] != d[k]]
            return (f"mismatch at instruction #{n} (pc={r[0]} instr={r[1]}): " + ", ".join(diffs))
    if len(ref) != len(dut):
        return f"length mismatch: model={len(ref)} lines, rtl={len(dut)} lines"
    return None


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("usage: compare_trace.py model.trace rtl.trace")
        sys.exit(2)
    err = compare(sys.argv[1], sys.argv[2])
    if err:
        print("FAIL:", err)
        sys.exit(1)
    print("trace match")