#!/bin/bash
# Bug-injection check for the C tests: each deliberately broken copy of the core must make
# the C test run FAIL.  The real rtl/ folder is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut3
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core.sv
    rm -rf sim/mut3/rtl; mkdir -p sim/mut3/rtl
    cp rtl/*.sv sim/mut3/rtl/
    sed -i "$2" sim/mut3/rtl/core.sv
    if cmp -s rtl/core.sv sim/mut3/rtl/core.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_c_tests.py --rtl-dir sim/mut3/rtl > sim/mut3/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the C tests missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut3/out.txt) of 8 builds failed)"
    fi
}

run "A lb loses sign extension    " "s/{{24{ld_b\[7\]}},[[:space:]]*ld_b}/{24'd0, ld_b}/"
run "B bge compares unsigned      " "s/3'b101: take = (\$signed(rd1) >= \$signed(rd2));/3'b101: take = (rd1 >= rd2);/"
run "C sh writes wrong half       " "s/dmem\[alu_y\[11:2\]\]\[{alu_y\[1\],[[:space:]]*4'b0000} +: 16\]/dmem[alu_y[11:2]][15:0]/"
run "D jalr does not link         " "s/assign wb_data = (jal | jalr) ? pc + 32'd4 :/assign wb_data = (jal) ? pc + 32'd4 :/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi