#!/bin/bash
# Mutation check for loads/stores: every mutant of core.sv must make the test FAIL.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut
python scripts/assemble.py tests/prog2.s -o sim/prog2.hex > /dev/null || exit 1
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core.sv
    rm -rf sim/mut/rtl; mkdir -p sim/mut/rtl
    cp rtl/*.sv sim/mut/rtl/
    sed -i "$2" sim/mut/rtl/core.sv
    if cmp -s rtl/core.sv sim/mut/rtl/core.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if ! iverilog -g2012 -o sim/mut/m.vvp sim/mut/rtl/*.sv tb/core_ldst_tb.sv 2> sim/mut/err.txt; then
        echo "$1: COMPILE ERROR"; cat sim/mut/err.txt; bad=1; return
    fi
    if vvp sim/mut/m.vvp +hex=sim/prog2.hex | grep -q "ALL TESTS PASSED"; then
        echo "$1: SURVIVED  <-- the test missed this bug"; bad=1
    else
        echo "$1: caught (good)"
    fi
}

run "M1 lb loses sign extension " "s/{{24{ld_b\[7\]}},[[:space:]]*ld_b}/{24'd0, ld_b}/"
run "M2 lh loses sign extension " "s/{{16{ld_h\[15\]}},[[:space:]]*ld_h}/{16'd0, ld_h}/"
run "M3 lbu sign-extends        " "s/{24'd0, ld_b};[[:space:]]*\/\/ lbu/{{24{ld_b[7]}}, ld_b}; \/\/ lbu/"
run "M4 sb writes wrong lane    " "s/\[{alu_y\[1:0\], 3'b000} +: 8\]/[7:0]/"
run "M5 sh writes wrong half    " "s/dmem\[alu_y\[11:2\]\]\[{alu_y\[1\],[[:space:]]*4'b0000} +: 16\]/dmem[alu_y[11:2]][15:0]/"

if [ $bad -eq 0 ]; then echo "ALL MUTANTS CAUGHT"; else echo "SOME MUTANTS NOT CAUGHT"; exit 1; fi