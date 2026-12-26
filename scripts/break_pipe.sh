#!/bin/bash
# Bug-injection check for the pipelined core: each deliberately broken copy of core_pipe.sv
# must make the RTL-vs-model regression FAIL.  The real rtl/ folder is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut4
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core_pipe.sv
    rm -rf sim/mut4/rtl; mkdir -p sim/mut4/rtl
    cp rtl/*.sv sim/mut4/rtl/
    sed -i "$2" sim/mut4/rtl/core_pipe.sv
    if cmp -s rtl/core_pipe.sv sim/mut4/rtl/core_pipe.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_random.py --core pipe --rtl-dir sim/mut4/rtl --seeds 200 > sim/mut4/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the regression missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut4/out.txt) programs failed)"
    fi
}

run "A branch target is pc+4         " "s/: (ex_pc + ex_imm);/: (ex_pc + 32'd4);/"
run "B store data from rs1           " "s/m_rs2v <= ex_rs2v;/m_rs2v <= ex_rs1v;/"
run "C lb loses sign extension       " "s/{{24{ld_b\[7\]}},[[:space:]]*ld_b}/{24'd0, ld_b}/"
run "D loads not written back        " "s/m_link ? m_pc4 : (m_mem_to_reg ? m_rdata : m_y)/m_link ? m_pc4 : m_y/"
run "E bltu compares signed          " "s/3'b110: ex_take = (ex_rs1v <  ex_rs2v);/3'b110: ex_take = (\$signed(ex_rs1v) <  \$signed(ex_rs2v));/"
run "F link address is pc+8          " "s/m_pc4 <= ex_pc + 32'd4;/m_pc4 <= ex_pc + 32'd8;/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi