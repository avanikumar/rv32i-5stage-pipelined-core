#!/usr/bin/env python3
"""Bare-metal C tests: compile each tests/c/*.c with a RISC-V GCC (RV32I only, no OS, no libc),
run it on the C++ reference model and on the RTL, and check that
  1. the program reports success (a0 == 0 when it reaches the end loop), and
  2. the RTL instruction trace matches the model's, line by line.
Usage: python3 scripts/run_c_tests.py [--rtl-dir DIR] [--core single|pipe]     Needs: riscv64-unknown-elf-gcc, g++, iverilog."""
import argparse
import glob
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from compare_trace import compare                                   # noqa: E402
from run_random import ROOT, SIM, ISS, TRACE_VVP, build, run, write_hex   # noqa: E402

GCC = "riscv64-unknown-elf-gcc"
OBJCOPY = "riscv64-unknown-elf-objcopy"
OUT = os.path.join(SIM, "ctests")
FLAGS = ["-march=rv32i", "-mabi=ilp32", "-ffreestanding", "-nostdlib", "-nostartfiles",
         "-fno-jump-tables", "-mno-relax", "-static", "-Wall", "-Wextra",
         "-T", os.path.join(ROOT, "sw", "link.ld")]


def compile_to_hex(src, opt, name):
    elf = os.path.join(OUT, name + ".elf")
    binf = os.path.join(OUT, name + ".bin")
    hexf = os.path.join(OUT, name + ".hex")
    run([GCC] + FLAGS + [opt, os.path.join(ROOT, "sw", "crt0.S"), src, "-o", elf])
    run([OBJCOPY, "-O", "binary", "-j", ".text", elf, binf])
    data = open(binf, "rb").read()
    data += b"\0" * (-len(data) % 4)
    write_hex([int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)], hexf)
    return hexf, len(data) // 4


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl-dir", default=os.path.join(ROOT, "rtl"))
    ap.add_argument("--core", choices=["single", "pipe"], default="single",
                    help="single: core.sv   pipe: core_pipe.sv (the finished pipeline, no nops needed)")
    args = ap.parse_args()

    pipe = args.core == "pipe"
    vvp = os.path.join(SIM, "trace_pipe.vvp") if pipe else TRACE_VVP
    os.makedirs(OUT, exist_ok=True)
    build(args.rtl_dir, "core_pipe_trace_tb.sv" if pipe else "core_trace_tb.sv", vvp)
    failed = 0
    jobs = [(src, opt) for src in sorted(glob.glob(os.path.join(ROOT, "tests", "c", "*.c")))
            for opt in ("-O0", "-O2")]
    for src, opt in jobs:
        name = os.path.splitext(os.path.basename(src))[0] + opt.replace("-", "_")
        hexf, nwords = compile_to_hex(src, opt, name)

        model_out = subprocess.run([ISS, hexf, "-r"], capture_output=True, text=True, check=True).stdout
        model_trace = os.path.join(OUT, name + ".model.trace")
        regs = {}
        with open(model_trace, "w") as f:
            for line in model_out.splitlines():
                if line.startswith("x"):
                    k, v = line.split("=")
                    regs[int(k[1:])] = int(v, 16)
                else:
                    f.write(line + "\n")
        steps = sum(1 for _ in open(model_trace))

        rtl_trace = os.path.join(OUT, name + ".rtl.trace")
        run(["vvp", vvp, f"+hex={hexf}", f"+trace={rtl_trace}"], stdout=subprocess.DEVNULL)
        err = compare(model_trace, rtl_trace)

        problems = []
        if regs.get(10, 1) != 0:
            problems.append(f"program reported {regs.get(10)} failed check(s) (a0 != 0)")
        if err:
            problems.append("RTL differs from model: " + err)
        status = "FAIL" if problems else "ok  "
        print(f"{status} {name:<12} {nwords:4d} instructions of code, {steps:6d} executed")
        for p in problems:
            print("       ", p)
        failed += bool(problems)

    print(f"{len(jobs) - failed}/{len(jobs)} C test builds passed")
    if failed:
        print("C TESTS FAILED")
        sys.exit(1)
    print("C TESTS PASSED")


if __name__ == "__main__":
    main()