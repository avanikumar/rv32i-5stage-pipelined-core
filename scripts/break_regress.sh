#!/bin/bash
# Bug-injection check for the random regression: each deliberately broken copy of the core
# must make the RTL-vs-model regression FAIL.  The real rtl/ folder is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut2
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core.sv
    rm -rf sim/mut2/rtl; mkdir -p sim/mut2/rtl
    cp rtl/*.sv sim/mut2/rtl/
    sed -i "$2" sim/mut2/rtl/core.sv
    if cmp -s rtl/core.sv sim/mut2/rtl/core.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_random.py --rtl-dir sim/mut2/rtl --seeds 200 > sim/mut2/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the regression missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut2/out.txt) programs failed)"
    fi
}

run "A bltu compares signed       " "s/3'b110: take = (rd1 <  rd2);/3'b110: take = (\$signed(rd1) <  \$signed(rd2));/"
run "B jalr keeps bit 0           " "s/jalr ? (alu_y \& 32'hFFFFFFFE)/jalr ? alu_y/"
run "C lhu sign-extends           " "s/mem_rdata = {16'd0, ld_h};/mem_rdata = {{16{ld_h[15]}}, ld_h};/"
run "D bne behaves like beq       " "s/3'b001: take = (rd1 != rd2);/3'b001: take = (rd1 == rd2);/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi