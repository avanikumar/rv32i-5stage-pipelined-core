#!/bin/bash
# Bug-injection check for the branch/jump flush: each deliberately broken copy of core_pipe.sv
# must make the nop-free regression FAIL (the trace must match the model exactly, with no extra
# or missing instructions).  The real rtl/ is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut7
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core_pipe.sv
    rm -rf sim/mut7/rtl; mkdir -p sim/mut7/rtl
    cp rtl/*.sv sim/mut7/rtl/
    sed -i "$2" sim/mut7/rtl/core_pipe.sv
    if cmp -s rtl/core_pipe.sv sim/mut7/rtl/core_pipe.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_random.py --core pipe --pad none --rtl-dir sim/mut7/rtl --seeds 200 > sim/mut7/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the regression missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut7/out.txt) programs failed)"
    fi
}

run "A instruction in ID not flushed  " "s/if (stall || flush) begin/if (stall) begin/"
run "B instruction in IF not flushed  " "s/id_instr <= flush ? 32'h00000013 : if_instr;/id_instr <= if_instr;/"
run "C jal and jalr do not flush      " "s/wire        flush       = ex_redirect;/wire        flush       = ex_branch \& ex_take;/"
run "D not-taken branches flush too   " "s/wire        flush       = ex_redirect;/wire        flush       = ex_redirect | ex_branch;/"
run "E jalr does not flush            " "s/wire        flush       = ex_redirect;/wire        flush       = ex_jal | (ex_branch \& ex_take);/"
run "F flushed slots still retire     " "s/id_valid <= !flush;/id_valid <= 1'b1;/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi