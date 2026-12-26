#!/usr/bin/env python3
"""Verilator regression with code coverage and an exact cycle-count check.

Builds the pipelined core into a C++ model (tb/pipe_tb.cpp is the testbench), then runs
directed programs, random programs and (if a RISC-V GCC is installed) the bare-metal C tests.
Every program is checked three ways:
  1. the retirement trace must equal the C++ reference model's trace exactly,
  2. the cycle count must equal the analytical pipeline model (scripts/perf_model.py), so a stall
     or flush that fires when it should not is caught even though the results stay correct,
  3. its coverage data is merged into one report (line, branch and toggle coverage).
Usage: python3 scripts/run_verilator.py [--seeds 200] [--instr 60] [--rtl-dir DIR]
Needs: verilator, g++, make (and riscv64-unknown-elf-gcc for the C tests)."""
import argparse
import collections
import glob
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from assemble import assemble                       # noqa: E402
from compare_trace import compare                   # noqa: E402
from gen_random import generate                     # noqa: E402
from perf_model import expected_cycles              # noqa: E402
from run_random import ROOT, SIM, ISS, run, write_hex   # noqa: E402

VL = os.path.join(SIM, "vl")
BIN = os.path.join(VL, "vcore")
WORK = os.path.join(SIM, "vlregress")


def build_model(rtl_dir):
    run(["g++", "-O2", "-std=c++17", "-o", ISS, os.path.join(ROOT, "iss", "rv32i_iss.cpp")])
    rtl = [os.path.join(rtl_dir, f) for f in ("alu.sv", "control.sv", "immgen.sv", "regfile.sv", "core_pipe.sv")]
    cmd = ["verilator", "--cc", "--exe", "--build", "-O2", "--coverage", "--public-flat-rw",
           "-Wno-fatal", "-Wno-lint", "-Wno-style", "--top-module", "core_pipe", "-Mdir", VL] + rtl + \
          [os.path.join(ROOT, "tb", "pipe_tb.cpp"), "-o", "vcore"]
    run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def check(name, hex_path, covs):
    """Run one program on the model and the Verilator build. Returns an error string or None."""
    model_trace = os.path.join(WORK, name + ".model.trace")
    vl_trace = os.path.join(WORK, name + ".vl.trace")
    cov = os.path.join(WORK, name + ".cov")
    with open(model_trace, "w") as f:
        run([ISS, hex_path], stdout=f)
    out = subprocess.run([BIN, f"+hex={hex_path}", f"+trace={vl_trace}", f"+cov={cov}"],
                         capture_output=True, text=True)
    if out.returncode != 0:
        return "simulation failed: " + out.stdout.strip()
    covs.append(cov)
    err = compare(model_trace, vl_trace)
    if err:
        return err
    cycles = int(out.stdout.split("cycles=")[1].split()[0])
    rows = [l.split() for l in open(model_trace) if l.strip()]
    want = expected_cycles(rows)
    if cycles != want:
        return f"cycle count {cycles}, but the pipeline model says {want} (an extra or missing stall/flush)"
    return None


def read_coverage(path):
    """Returns {type: [hit, total]} and the lists of uncovered line/branch points."""
    stats = collections.defaultdict(lambda: [0, 0])
    holes = []
    for line in open(path):
        if not line.startswith("C '"):
            continue
        body, count = line[3:].rsplit("' ", 1)
        kv = dict(p.split("\x02", 1) for p in body.split("\x01") if "\x02" in p)
        kind = kv.get("page", "?").split("/")[0].replace("v_", "")
        stats[kind][1] += 1
        if int(count) > 0:
            stats[kind][0] += 1
        elif kind in ("line", "branch"):
            holes.append(f"{kv.get('f', '?')}:{kv.get('l', '?')} ({kind})")
    return stats, holes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seeds", type=int, default=200)
    ap.add_argument("--instr", type=int, default=60)
    ap.add_argument("--rtl-dir", default=os.path.join(ROOT, "rtl"))
    ap.add_argument("--min-line", type=float, default=0.0, help="fail if line coverage is below this %%")
    args = ap.parse_args()

    shutil.rmtree(WORK, ignore_errors=True)
    os.makedirs(WORK)
    build_model(args.rtl_dir)

    jobs = []
    for name in ("prog1", "prog2"):
        with open(os.path.join(ROOT, "tests", name + ".s")) as f:
            hex_path = os.path.join(WORK, name + ".hex")
            write_hex(assemble(f.read()), hex_path)
            jobs.append((name, hex_path))
    for seed in range(1, args.seeds + 1):
        hex_path = os.path.join(WORK, f"rand_{seed}.hex")
        write_hex(assemble(generate(seed, args.instr)), hex_path)
        jobs.append((f"rand_{seed}", hex_path))
    if shutil.which("riscv64-unknown-elf-gcc"):
        from run_c_tests import compile_to_hex, OUT
        os.makedirs(OUT, exist_ok=True)
        for src in sorted(glob.glob(os.path.join(ROOT, "tests", "c", "*.c"))):
            for opt in ("-O0", "-O2"):
                name = "c_" + os.path.splitext(os.path.basename(src))[0] + opt.replace("-", "_")
                jobs.append((name, compile_to_hex(src, opt, name)[0]))
    else:
        print("note: riscv64-unknown-elf-gcc not found, C tests skipped")

    covs, failed = [], 0
    for name, hex_path in jobs:
        err = check(name, hex_path, covs)
        if err:
            failed += 1
            print(f"FAIL {name}: {err}")
    print(f"{len(jobs) - failed}/{len(jobs)} programs match the model (trace and cycle count)")

    merged = os.path.join(WORK, "merged.dat")
    run(["verilator_coverage", "--write", merged] + covs, stdout=subprocess.DEVNULL)
    stats, holes = read_coverage(merged)
    print("code coverage of the RTL (all programs together):")
    for kind in ("line", "branch", "toggle"):
        hit, tot = stats[kind]
        print(f"  {kind:<7} {hit:5d} / {tot:5d}  {100.0 * hit / max(tot, 1):6.2f}%")
    if holes:
        print("  uncovered lines/branches: " + ", ".join(holes))
    line_pct = 100.0 * stats["line"][0] / max(stats["line"][1], 1)
    if failed or line_pct < args.min_line:
        print("VERILATOR REGRESSION FAILED")
        sys.exit(1)
    print("VERILATOR REGRESSION PASSED")


if __name__ == "__main__":
    main()