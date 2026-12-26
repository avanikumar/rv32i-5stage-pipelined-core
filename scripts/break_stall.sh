#!/bin/bash
# Bug-injection check for the load-use stall: each deliberately broken copy of core_pipe.sv must
# make the load-heavy regression (no nops after loads) FAIL.  The real rtl/ is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut6
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core_pipe.sv
    rm -rf sim/mut6/rtl; mkdir -p sim/mut6/rtl
    cp rtl/*.sv sim/mut6/rtl/
    sed -i "$2" sim/mut6/rtl/core_pipe.sv
    if cmp -s rtl/core_pipe.sv sim/mut6/rtl/core_pipe.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_random.py --core pipe --pad stall --rtl-dir sim/mut6/rtl --seeds 200 > sim/mut6/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the regression missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut6/out.txt) programs failed)"
    fi
}

run "A never stalls                  " "s/wire stall = ex_mem_to_reg/wire stall = 1'b0 \&\& ex_mem_to_reg/"
run "B ignores rs2 of the consumer   " "s/(id_uses_rs2 \&\& ex_rd == id_rs2)/1'b0/"
run "C ignores rs1 of the consumer   " "s/(id_uses_rs1 \&\& ex_rd == id_rs1)/1'b0/"
run "D pc keeps running in a stall   " "s/                pc       <= ex_redirect ? ex_target : pc + 32'd4;/                pc       <= ex_redirect ? ex_target : pc + 32'd4;\n            end\n            if (stall) begin\n                pc <= pc + 32'd4;\n            end\n            if (!stall) begin/"
run "E stalled instruction is lost   " "s/            if (stall || flush) begin\$/            if (stall || flush) begin id_valid <= 1'b0;/"
run "F bubble keeps the load's rd    " "s/ex_valid <= 1'b0; ex_rd <= 5'd0;/ex_valid <= 1'b0;/;s/ex_reg_write <= 1'b0; ex_mem_write <= 1'b0; ex_mem_to_reg <= 1'b0;/ex_mem_write <= 1'b0; ex_mem_to_reg <= 1'b0;/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi