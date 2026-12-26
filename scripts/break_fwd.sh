#!/bin/bash
# Bug-injection check for forwarding: each deliberately broken copy of core_pipe.sv must make
# the back-to-back-dependency regression FAIL.  The real rtl/ folder is never modified.
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/mut5
bad=0

run() {   # $1 = name, $2 = sed expression applied to a COPY of core_pipe.sv
    rm -rf sim/mut5/rtl; mkdir -p sim/mut5/rtl
    cp rtl/*.sv sim/mut5/rtl/
    sed -i "$2" sim/mut5/rtl/core_pipe.sv
    if cmp -s rtl/core_pipe.sv sim/mut5/rtl/core_pipe.sv; then
        echo "$1: mutation did not apply (check the sed pattern)"; bad=1; return
    fi
    if python3 scripts/run_random.py --core pipe --pad fwd --rtl-dir sim/mut5/rtl --seeds 200 > sim/mut5/out.txt 2>&1; then
        echo "$1: SURVIVED  <-- the regression missed this bug"; bad=1
    else
        echo "$1: caught ($(grep -c '^FAIL' sim/mut5/out.txt) programs failed)"
    fi
}

run "A no forwarding from MEM (rs1)  " "s/wire fwd_m1 = m_reg_write/wire fwd_m1 = 1'b0 \&\& m_reg_write/"
run "B no forwarding from WB (rs2)   " "s/wire fwd_w2 = w_reg_write/wire fwd_w2 = 1'b0 \&\& w_reg_write/"
run "C no register-file bypass (rs1) " "s/(wb_we \&\& wb_rd != 5'd0 \&\& wb_rd == id_rs1) ? wb_data/1'b0 ? wb_data/"
run "D forwards writes to x0         " "s/m_reg_write \&\& !m_mem_to_reg \&\& m_rd != 5'd0 \&\& m_rd == ex_rs1/m_reg_write \&\& !m_mem_to_reg \&\& m_rd == ex_rs1/"
run "E WB wins over MEM              " "s/fwd_m1 ? m_fwd : (fwd_w1 ? w_data : ex_rd1)/fwd_w1 ? w_data : (fwd_m1 ? m_fwd : ex_rd1)/"
run "F store data not forwarded      " "s/m_rs2v <= ex_rs2v;/m_rs2v <= ex_rd2;/"
run "G branch compare not forwarded  " "s/3'b000: ex_take = (ex_rs1v == ex_rs2v);/3'b000: ex_take = (ex_rd1 == ex_rd2);/"

if [ $bad -eq 0 ]; then echo "ALL BUGS CAUGHT"; else echo "SOME BUGS NOT CAUGHT"; exit 1; fi