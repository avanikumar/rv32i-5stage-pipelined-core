# RV32I 5-Stage Pipelined RISC-V Core

![CI](https://github.com/avanikumar/rv32i-5stage-pipelined-core/actions/workflows/sim.yml/badge.svg)
![SystemVerilog](https://img.shields.io/badge/HDL-SystemVerilog-blue)
![ISA](https://img.shields.io/badge/ISA-RV32I-green)
![License](https://img.shields.io/badge/license-MIT-lightgrey)

A 5-stage pipelined RV32I processor core in SystemVerilog, built together with the verification
environment used to check it: a C++ reference simulator, a random program generator, bare-metal
C tests, a Verilator C++ testbench with code coverage, and fault-injection checks that prove the
tests can actually detect bugs. Everything runs in GitHub Actions.

## What is implemented

- **RTL**: the base RV32I integer instruction set (loads and stores of bytes, halfwords and words,
  branches, jumps, ALU, LUI/AUIPC). `rtl/core.sv` is a single-cycle version used as the starting
  point; `rtl/core_pipe.sv` is the 5-stage pipeline.
- **Hazard handling**: data forwarding, a register-file bypass, a one-cycle load-use stall and a
  branch/jump flush. Programs need no inserted NOPs.
- **Reference model**: `iss/rv32i_iss.cpp`, a C++ instruction-set simulator that prints one line per
  retired instruction.
- **Verification flow**: random programs, bare-metal C programs and directed programs run on the
  RTL and on the model; the instruction traces must match exactly.

## Microarchitecture

```
  IF  ->  ID  ->  EX  ->  MEM  ->  WB
  fetch   decode  ALU     data     register
          regfile branch  memory   write
          read    resolve access
```

| Hazard | Handling |
|---|---|
| Data (result needed 1 or 2 instructions later) | Forwarding from the EX/MEM and MEM/WB registers into EX |
| Data (result needed 3 instructions later) | Bypass in ID: a value being written back is visible to the instruction reading in the same cycle |
| Load-use | The instruction in ID waits one cycle (bubble into EX) |
| Control | Branches and jumps resolve in EX; when the PC is redirected, the two younger instructions already fetched are flushed |

No branch prediction: every taken branch or jump costs 2 cycles, a not-taken branch costs none.
The cycle count of any program is `instructions + 3 + load-use stalls + 2 x taken branches/jumps`
(`scripts/perf_model.py`), and the Verilator regression checks this formula exactly.

## Verification

| Layer | What it checks |
|---|---|
| Unit testbenches (Icarus Verilog) | ALU, register file, decoder, single-cycle core |
| Python tests (pytest) | Assembler encodings, reference simulator, trace comparison, random generator, cycle model |
| Random regression | Loop-free random programs (ALU, loads/stores, forward branches, jal/jalr, writes to x0) run on the RTL and the C++ model; retirement traces are compared line by line |
| Bare-metal C tests | `tests/c/*.c` compiled at -O0 and -O2 with `riscv64-unknown-elf-gcc -march=rv32i`, run with a custom start-up file and linker script; each must report success and match the model's trace |
| Verilator C++ testbench | `tb/pipe_tb.cpp` runs the pipeline, compares the trace and the exact cycle count, and collects code coverage |
| Fault injection | Deliberately broken copies of the RTL (`scripts/break_*.sh`); every test layer must fail on each of them |

## Results

| Check | Result |
|---|---|
| pytest | 43 tests pass |
| Single-cycle core vs model | 202 programs match |
| Pipeline vs model, four NOP-padding styles (full, forwarding-only, stall-only, none) | 202 programs match in each |
| Bare-metal C tests (4 programs x 2 optimisation levels), single-cycle and pipeline | 8/8 on both |
| Verilator: trace and exact cycle count | 210/210 programs (2 directed, 200 random, 8 C) |
| Code coverage of the RTL (Verilator, all programs together) | line 98.4% (61/62), branch 91.7% (11/12), toggle 89.9% (1401/1558) |
| Injected faults detected | 41 of 41 (13 on the single-cycle core, 25 functional and 3 performance faults on the pipeline) |
| CPI | 1.32 on the C programs (1.16 to 1.53), 1.23 on the random programs (includes pipeline fill on short programs) |

The two uncovered points are not reachable by any program: the ALU's defensive `default` case
(the decoder never produces that operation) and the testbench-loader branch for "no program file given".
Toggle coverage is below 100% mainly because PC and address bits above bit 11 never change with
4 KB memories.

## What the verification found

The injected-fault checks also exposed weaknesses in the tests themselves, which were fixed:

- A `jalr` fault that did not clear bit 0 of the target survived the first random generator;
  it now uses odd offsets.
- A fault that forwarded writes to `x0` survived; the generator now writes to `x0` regularly.
- The first padded pipeline regression failed on 45 of 202 programs. The cause was the generator
  reading a link register after a jump had skipped its padding, not an RTL bug; the generator was fixed.
- A "link value not forwarded from MEM" fault could not be detected because the path is unreachable
  once the flush exists, so that dead logic was removed instead of left untested.
- Performance-only faults (a stall that fires too often) pass every trace comparison, which is why
  the exact cycle-count check exists.

## How to run

Tested on Ubuntu 24.04 (WSL).

```bash
sudo apt-get install -y iverilog verilator make g++ gcc-riscv64-unknown-elf python3-pytest

python3 -m pytest tests -q                                   # Python tests
python3 scripts/run_random.py --seeds 200                    # single-cycle core vs model
python3 scripts/run_random.py --core pipe --pad none --seeds 200   # pipeline, no NOPs
python3 scripts/run_c_tests.py --core pipe                   # bare-metal C tests on the pipeline
python3 scripts/run_verilator.py --seeds 200                 # Verilator, coverage, cycle count
bash scripts/break_flush.sh                                  # fault injection (also break_pipe/fwd/stall/perf/...)
```

`--pad` selects how many NOPs the generator inserts: `full` (3 after every instruction), `fwd`,
`stall`, or `none`. These correspond to the stages in which the pipeline was built up.

## Repository layout

| Path | Contents |
|---|---|
| `rtl/` | ALU, register file, immediate generator, control, single-cycle core, pipelined core |
| `tb/` | SystemVerilog testbenches and the Verilator C++ testbench |
| `iss/` | C++ reference simulator |
| `sw/` | Start-up code and linker script for the bare-metal C tests |
| `tests/` | Directed programs, C tests, pytest files |
| `scripts/` | Assembler, program generator, regression runners, trace and cycle models, fault-injection scripts |
| `.github/workflows/` | CI |

## Limitations

- No CSRs, exceptions or interrupts. `ecall`, `ebreak` and `fence` execute as no-ops.
- Separate 4 KB instruction and data memories (Harvard). Loads cannot read the instruction memory,
  so C tests use only stack and zero-initialised data (the linker script enforces this).
- Tests use naturally aligned accesses; misaligned behaviour is not specified or tested.
- Not synthesised: there are no FPGA, timing or area results.
- Not compared against Spike and not run against the official RISC-V compliance suite.

## Possible next steps

Run `riscv-arch-test` and a Spike co-simulation, add branch prediction, synthesise for an FPGA.

## Author

Avani Kumar, B.Tech in Electronics and Communication Engineering, Gujarat Technological University.

## License

MIT