#!/bin/bash
# Performance bug-injection check: each broken copy of core_pipe.sv still computes the right
# RESULTS (trace match) but wastes cycles, so only the exact cycle-count check can catch it.
# The real rtl/ is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut8
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core_pipe.sv
    rm -rf sim/mut8/rtl; mkdir -p sim/mut8/rtl
    cp rtl/*.sv sim/mut8/rtl/
    sed -i "$2" sim/mut8/rtl/core_pipe.sv
    if cmp -s rtl/core_pipe.sv sim/mut8/rtl/core_pipe.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_verilator.py --rtl-dir sim/mut8/rtl --seeds 200 > sim/mut8/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the cycle-count check missed this bug"; bad=1
    elif grep -q "cycle count" sim/mut8/out.txt; then
        echo "$1: caught ($(grep -c '^FAIL' sim/mut8/out.txt) programs failed on cycle count)"
    else
        echo "$1: failed, but not on cycle count (check sim/mut8/out.txt)"; bad=1
    fi
}

run "A stalls after every load        " "s/((id_uses_rs1 \&\& ex_rd == id_rs1) || (id_uses_rs2 \&\& ex_rd == id_rs2));/1'b1;/"
run "B stalls for loads into x0       " "s/wire stall = ex_mem_to_reg \&\& ex_rd != 5'd0 \&\&/wire stall = ex_mem_to_reg \&\&/"
run "C stalls for unused operands     " "s/(id_uses_rs1 \&\& ex_rd == id_rs1)/(ex_rd == id_rs1)/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi