#!/usr/bin/env python3
"""Regression runner: runs directed and random programs on the RTL and on the C++ reference
model, then compares the two instruction traces.   Usage: python3 scripts/run_random.py --seeds 50
Needs: g++, iverilog, vvp."""
import argparse
import glob
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
from assemble import assemble          # noqa: E402
from compare_trace import compare      # noqa: E402
from gen_random import generate        # noqa: E402

SIM = os.path.join(ROOT, "sim")
WORK = os.path.join(SIM, "regress")
ISS = os.path.join(SIM, "iss")
TRACE_VVP = os.path.join(SIM, "trace.vvp")


def run(cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)


def build(rtl_dir):
    os.makedirs(WORK, exist_ok=True)
    run(["g++", "-O2", "-std=c++17", "-o", ISS, os.path.join(ROOT, "iss", "rv32i_iss.cpp")])
    rtl = sorted(glob.glob(os.path.join(rtl_dir, "*.sv")))
    run(["iverilog", "-g2012", "-o", TRACE_VVP] + rtl + [os.path.join(ROOT, "tb", "core_trace_tb.sv")])


def write_hex(words, path):
    with open(path, "w") as f:
        f.write("\n".join(f"{w:08X}" for w in words) + "\n")


def check_program(name, hex_path):
    model = os.path.join(WORK, f"{name}.model.trace")
    rtl = os.path.join(WORK, f"{name}.rtl.trace")
    with open(model, "w") as f:
        run([ISS, hex_path], stdout=f)
    run(["vvp", TRACE_VVP, f"+hex={hex_path}", f"+trace={rtl}"], stdout=subprocess.DEVNULL)
    return compare(model, rtl)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", type=int, default=50, help="number of random programs")
    ap.add_argument("--start", type=int, default=1, help="first seed")
    ap.add_argument("--instr", type=int, default=60, help="instructions per random program")
    ap.add_argument("--rtl-dir", default=os.path.join(ROOT, "rtl"), help="folder with the RTL to test")
    args = ap.parse_args()

    build(args.rtl_dir)
    jobs = []
    for name in ("prog1", "prog2"):                     # directed programs
        src = os.path.join(ROOT, "tests", name + ".s")
        hex_path = os.path.join(WORK, name + ".hex")
        with open(src) as f:
            write_hex(assemble(f.read()), hex_path)
        jobs.append((name, hex_path, None))
    for seed in range(args.start, args.start + args.seeds):
        asm = generate(seed, args.instr)
        hex_path = os.path.join(WORK, f"rand_{seed}.hex")
        write_hex(assemble(asm), hex_path)
        jobs.append((f"rand_{seed}", hex_path, asm))

    failed = 0
    for name, hex_path, asm in jobs:
        err = check_program(name, hex_path)
        if err:
            failed += 1
            print(f"FAIL {name}: {err}")
            if asm:
                path = os.path.join(WORK, name + ".s")
                with open(path, "w") as f:
                    f.write(asm)
                print(f"     program saved to {os.path.relpath(path, ROOT)}")
    total = len(jobs)
    print(f"{total - failed}/{total} programs match the reference model")
    if failed:
        print("REGRESSION FAILED")
        sys.exit(1)
    print("REGRESSION PASSED")


if __name__ == "__main__":
    main()