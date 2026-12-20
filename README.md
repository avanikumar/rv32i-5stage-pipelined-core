# rv32i-5stage-pipelined-core



A 5-stage pipelined RISC-V (RV32I) CPU core written in SystemVerilog, with data forwarding, hazard detection and branch handling.



\*\*Status:\*\* In progress



\## Goals

\- Implement the RV32I base integer instruction set

\- 5-stage pipeline: IF, ID, EX, MEM, WB

\- Data forwarding and load-use stall

\- Branch and jump handling with pipeline flush

\- Verify against the RISC-V compliance tests and the Spike reference simulator

\- Run on an FPGA board



\## Progress

\- \[x] Repository setup

\- \[ ] Single-cycle core

\- \[ ] 5-stage pipeline

\- \[ ] Forwarding unit

\- \[ ] Load-use hazard detection

\- \[ ] Branch and jump handling

\- \[ ] Directed assembly tests

\- \[ ] RISC-V compliance tests

\- \[ ] Spike co-simulation

\- \[ ] Random testing

\- \[ ] FPGA implementation



\## Repository structure

| Folder | Contents |

|---|---|

| `rtl/` | SystemVerilog design files |

| `tb/` | Testbenches |

| `tests/` | Assembly test programs |

| `scripts/` | Run and comparison scripts |

| `fpga/` | FPGA wrapper and constraints |

| `docs/` | Diagrams, waveforms and results |



\## Tools

To be filled in as the project progresses (simulator, toolchain, FPGA tools).



\## Results

To be added once verification and FPGA runs are complete.



\## License

MIT

