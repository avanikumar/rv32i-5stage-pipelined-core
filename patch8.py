import sys
def patch(path, pairs):
    s = open(path).read()
    for old, new in pairs:
        if s.count(old) != 1:
            sys.exit(f"{path}: could not find the expected text, nothing changed:\n{old}")
        s = s.replace(old, new)
    open(path, "w").write(s)

patch("rtl/core_pipe.sv", [
 ("""// STEP 7 STATUS: data forwarding + load-use stall.  There is still NO flush, so a program
// is only correct if every branch or jump is followed by 2 nops (they are fetched before the
// branch resolves; fixed by a flush in Step 8).
// Back-to-back dependencies work with no nops, including an instruction that uses the result
// of the load right before it (the pipeline waits one cycle).""",
  """// STEP 8 STATUS: complete hazard handling.
//   * data hazards: forwarding from EX/MEM and MEM/WB, register-file bypass in ID
//   * load-use hazard: one-cycle stall
//   * control hazards: branches and jumps resolve in EX; when one redirects the PC, the two
//     younger instructions already fetched (in IF and ID) are flushed into bubbles
// Any RV32I program (within the memory limits) runs with no nops inserted by the programmer."""),
 ("""    wire        ex_redirect = ex_jal | ex_jalr | (ex_branch & ex_take);
    wire [31:0] ex_target   = ex_jalr ? (ex_y & 32'hFFFFFFFE) : (ex_pc + ex_imm);
""",
  """    wire        ex_redirect = ex_jal | ex_jalr | (ex_branch & ex_take);
    wire [31:0] ex_target   = ex_jalr ? (ex_y & 32'hFFFFFFFE) : (ex_pc + ex_imm);

    // Control hazard: a taken branch or a jump resolves in EX, so the two instructions behind
    // it (one in ID, one being fetched) are on the wrong path and must be thrown away.
    wire        flush       = ex_redirect;
"""),
 ("""    wire [31:0] m_fwd = m_link ? m_pc4 : m_y;""",
  """    // (A jal/jalr result never needs forwarding from MEM: the instructions behind it are flushed,
    //  so the first instruction that can read the link register is already past EX/MEM.)
    wire [31:0] m_fwd = m_y;"""),
 ("""                id_instr <= if_instr;
                id_valid <= 1'b1;
            end
            // ID -> EX   (a stall sends a bubble: an instruction that does nothing and never retires)
            if (stall) begin""",
  """                id_instr <= flush ? 32'h00000013 : if_instr;
                id_valid <= !flush;
            end
            // ID -> EX   (a stall or a flush sends a bubble: an instruction that does nothing
            //             and never retires)
            if (stall || flush) begin"""),
])
patch("scripts/run_random.py", [
 ('''choices=["full", "fwd", "stall"], default="full",''', '''choices=["full", "fwd", "stall", "none"], default="full",'''),
 ('''"stall: only 2 nops after branches/jumps (Step 7)")''',
  '''"stall: only 2 nops after branches/jumps (Step 7).  "
                         "none: no nops at all (Step 8, the finished pipeline)")'''),
 ('''    pipe = args.core == "pipe"
''', '''    pipe = args.core == "pipe"
    pad = None if args.pad == "none" else args.pad
'''),
 ('''pad_program(text, args.pad if pipe else None)''', '''pad_program(text, pad if pipe else None)'''),
 ('''generate(seed, args.instr, pad=args.pad if pipe else None)''', '''generate(seed, args.instr, pad=pad if pipe else None)'''),
 ('''ignore_nops=pipe)''', '''ignore_nops=pipe and pad is not None)'''),
])
patch("scripts/run_c_tests.py", [
 ('''Usage: python3 scripts/run_c_tests.py [--rtl-dir DIR]     Needs''',
  '''Usage: python3 scripts/run_c_tests.py [--rtl-dir DIR] [--core single|pipe]     Needs'''),
 ('''    args = ap.parse_args()

    os.makedirs(OUT, exist_ok=True)
    build(args.rtl_dir)''',
  '''    ap.add_argument("--core", choices=["single", "pipe"], default="single",
                    help="single: core.sv   pipe: core_pipe.sv (the finished pipeline, no nops needed)")
    args = ap.parse_args()

    pipe = args.core == "pipe"
    vvp = os.path.join(SIM, "trace_pipe.vvp") if pipe else TRACE_VVP
    os.makedirs(OUT, exist_ok=True)
    build(args.rtl_dir, "core_pipe_trace_tb.sv" if pipe else "core_trace_tb.sv", vvp)'''),
 ('''run(["vvp", TRACE_VVP, f"+hex={hexf}", f"+trace={rtl_trace}"]''',
  '''run(["vvp", vvp, f"+hex={hexf}", f"+trace={rtl_trace}"]'''),
])
patch("scripts/break_stall.sh", [
 ('''s/            if (stall) begin\\$/            if (stall) begin id_valid <= 1'b0;/''',
  '''s/            if (stall || flush) begin\\$/            if (stall || flush) begin id_valid <= 1'b0;/'''),
])
patch("tb/core_pipe_trace_tb.sv", [("cycles > 20000", "cycles > 60000")])
print("patched core_pipe.sv, run_random.py, run_c_tests.py, break_stall.sh and the testbench")