# RV32I 5-Stage Pipelined Core

![Language](https://img.shields.io/badge/language-SystemVerilog-blue)
![ISA](https://img.shields.io/badge/ISA-RV32I-green)
![License](https://img.shields.io/badge/license-MIT-lightgrey)
![Status](https://img.shields.io/badge/status-in%20progress-orange)

A classic 5-stage pipelined RISC-V CPU core implementing the RV32I base integer instruction set, written in SystemVerilog. The project covers the full flow from microarchitecture to verification to FPGA implementation, with a focus on correct hazard handling and a rigorous, reference-checked verification methodology.

## Project goals
- Implement the complete RV32I base integer ISA
- Build a 5-stage in-order pipeline (IF, ID, EX, MEM, WB)
- Resolve data hazards with forwarding, and load-use hazards with a stall
- Handle control hazards (branches and jumps) with pipeline flush, then improve with branch prediction
- Verify correctness at several levels: directed tests, official compliance tests, and co-simulation against the Spike reference model
- Implement and demonstrate the core on an FPGA board

## Microarchitecture

```
        +------+    +------+    +------+    +------+    +------+
   PC-->|  IF  |--->|  ID  |--->|  EX  |--->| MEM  |--->|  WB  |
        +------+    +------+    +------+    +------+    +------+
         Fetch      Decode,     ALU,        Data        Write
                    reg read,   branch      memory      back
                    imm gen     resolve     access
            ^          |           ^   ^        |           |
            |          v           |   |        |           |
            |    Hazard unit       +---+--------+-----------+
            +--- (stall/flush)     Forwarding unit
```

| Stage | Responsibilities |
|---|---|
| **IF** | Fetch the instruction from instruction memory and update the PC |
| **ID** | Decode, read the register file, generate immediates, produce control signals |
| **EX** | ALU operations, branch comparison and target calculation |
| **MEM** | Load and store access to data memory |
| **WB** | Write the result back to the register file |

## Hazard handling

| Hazard | Cause | Solution |
|---|---|---|
| Data (RAW) | An instruction needs a result that is still in the pipeline | Forwarding from EX/MEM and MEM/WB to the ALU inputs |
| Load-use | A load result is needed by the next instruction | One-cycle stall plus a bubble |
| Control | Branches and jumps change the PC | Resolve in EX and flush the wrong-path instructions |
| Structural | Two stages need the same resource | Separate instruction and data memories; register file written in first half and read in second half of the cycle |

## Verification strategy
Correctness is checked in layers, from simple to rigorous:

1. **Unit tests:** a self-checking testbench for each module (ALU, register file, hazard and forwarding units)
2. **Directed tests:** hand-written assembly covering every instruction and each hazard combination
3. **RISC-V compliance:** the official `riscv-arch-test` suite for RV32I
4. **Co-simulation:** the same programs run on Spike (the golden ISA simulator) and on this core, with a Python script comparing the retirement traces instruction by instruction
5. **Random testing:** constrained-random instruction streams (riscv-dv) to catch hazard bugs that directed tests miss

## Repository structure
| Folder | Contents |
|---|---|
| `rtl/` | SystemVerilog design files |
| `tb/` | Testbenches |
| `tests/` | Assembly test programs |
| `scripts/` | Run scripts and the Spike-vs-RTL trace comparison |
| `fpga/` | FPGA top-level wrapper and constraints |
| `docs/` | Diagrams, waveforms and result write-ups |

## Tools
| Purpose | Tool |
|---|---|
| Simulation | Icarus Verilog / Verilator, GTKWave |
| Toolchain | RISC-V GNU toolchain |
| Reference model | Spike |
| FPGA | Vivado (target board to be added) |
| Scripting | Python, Make |

## Results
Filled in with measured numbers as each milestone is completed.

| Metric | Result |
|---|---|
| RV32I compliance tests passed | TBD |
| Spike co-simulation programs matched | TBD |
| CPI on benchmark | TBD |
| Max clock frequency (FPGA) | TBD |
| FPGA resource usage (LUT / FF) | TBD |

## Roadmap
- [x] Repository setup
- [ ] Single-cycle core
- [ ] 5-stage pipeline
- [ ] Forwarding unit
- [ ] Load-use hazard detection
- [ ] Branch and jump handling
- [ ] Directed assembly tests
- [ ] RISC-V compliance tests
- [ ] Spike co-simulation
- [ ] Random testing
- [ ] FPGA implementation
- [ ] Stretch: branch predictor (2-bit BHT)
- [ ] Stretch: CSRs and trap handling

## Bugs found and fixed
A running log of notable bugs and their root causes will be kept in `docs/bugs.md`.

## References
- *The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA*
- Patterson and Hennessy, *Computer Organization and Design: RISC-V Edition*
- Harris and Harris, *Digital Design and Computer Architecture: RISC-V Edition*
- Spike RISC-V ISA Simulator
- riscv-arch-test and riscv-dv

## Author
Avani Kumar, B.Tech, Electronics and Communication Engineering

## License
MIT