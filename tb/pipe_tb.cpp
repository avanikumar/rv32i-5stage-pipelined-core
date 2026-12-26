// Verilator C++ testbench for the pipelined core.
// Runs one program (+hex=prog.hex), writes one line per RETIRED instruction in the same format
// as the reference simulator (PC INSTR RD WDATA SADDR SDATA), and prints the cycle count.
// Usage: sim/vl/vcore +hex=prog.hex +trace=out.trace [+cov=coverage.dat]
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include "Vcore_pipe.h"
#include "Vcore_pipe___024root.h"
#include "verilated.h"

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    std::string trace_path, cov_path = "coverage.dat";
    for (int i = 1; i < argc; i++) {
        if (!strncmp(argv[i], "+trace=", 7)) trace_path = argv[i] + 7;
        if (!strncmp(argv[i], "+cov=", 5)) cov_path = argv[i] + 5;
    }
    if (trace_path.empty()) { fprintf(stderr, "ERROR: pass +trace=<file>\n"); return 2; }
    FILE *fd = fopen(trace_path.c_str(), "w");
    if (!fd) { perror("trace file"); return 2; }

    Vcore_pipe *top = new Vcore_pipe;
    auto *r = top->rootp;
    auto tick = [&]() { top->clk = 1; top->eval(); top->clk = 0; top->eval(); };

    top->clk = 0; top->rst = 1; top->eval();
    tick(); tick();
    top->rst = 0;

    const long LIMIT = 200000;
    long cycles = 0, retired = 0;
    bool done = false;
    while (!done && cycles < LIMIT) {
        tick();                                   // registers now hold the state after this clock edge
        cycles++;
        if (r->core_pipe__DOT__w_valid) {
            uint32_t rd = (r->core_pipe__DOT__w_reg_write && r->core_pipe__DOT__w_rd != 0)
                              ? r->core_pipe__DOT__w_rd : 0;
            uint32_t wd = rd ? r->core_pipe__DOT__w_data : 0;
            fprintf(fd, "%08x %08x %02u %08x %08x %08x\n", r->core_pipe__DOT__w_pc,
                    r->core_pipe__DOT__w_instr, rd, wd, r->core_pipe__DOT__w_saddr,
                    r->core_pipe__DOT__w_sdata);
            retired++;
            if (r->core_pipe__DOT__w_instr == 0x0000006Fu) done = true;
        }
    }
    fclose(fd);
    top->final();
    VerilatedCov::write(cov_path.c_str());        // coverage data (only if built with --coverage)
    delete top;
    if (!done) { printf("TIMEOUT after %ld cycles\n", cycles); return 1; }
    printf("cycles=%ld retired=%ld\n", cycles, retired);
    return 0;
}