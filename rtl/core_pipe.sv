// 5-stage pipelined RV32I core: IF, ID, EX, MEM, WB.
//
// STEP 8 STATUS: complete hazard handling.
//   * data hazards: forwarding from EX/MEM and MEM/WB, register-file bypass in ID
//   * load-use hazard: one-cycle stall
//   * control hazards: branches and jumps resolve in EX; when one redirects the PC, the two
//     younger instructions already fetched (in IF and ID) are flushed into bubbles
// Any RV32I program (within the memory limits) runs with no nops inserted by the programmer.
module core_pipe (input clk, rst);
    // ------------------------------------------------------------------ IF
    reg  [31:0] pc;
    reg  [31:0] imem [0:1023];
    reg  [31:0] dmem [0:1023];
    wire [31:0] if_instr = imem[pc[11:2]];

    initial begin : load_prog
        integer k;
        reg [1023:0] f;
        for (k = 0; k < 1024; k = k + 1) imem[k] = 32'h00000013;   // unused memory = nop
        if ($value$plusargs("hex=%s", f)) $readmemh(f, imem);
    end

    // IF/ID register
    reg [31:0] id_pc, id_instr;
    reg        id_valid;

    // (declared here so that every later stage can read them for forwarding)
    // EX/MEM register
    reg [31:0] m_pc, m_instr, m_y, m_rs2v, m_pc4;
    reg [4:0]  m_rd;
    reg [2:0]  m_f3;
    reg        m_valid, m_reg_write, m_mem_write, m_mem_to_reg, m_link;

    // MEM/WB register
    reg [31:0] w_pc, w_instr, w_data, w_saddr, w_sdata;
    reg [4:0]  w_rd;
    reg        w_valid, w_reg_write;

    // ------------------------------------------------------------------ ID
    wire [4:0] id_rs1 = id_instr[19:15], id_rs2 = id_instr[24:20], id_rd = id_instr[11:7];
    wire [2:0] id_f3  = id_instr[14:12];

    wire        c_reg_write, c_alu_src, c_mem_read, c_mem_write, c_mem_to_reg;
    wire        c_branch, c_jal, c_jalr, c_lui, c_auipc;
    wire [3:0]  c_alu_op;
    wire [31:0] id_imm, id_rd1, id_rd2;
    wire        wb_we;
    wire [4:0]  wb_rd;
    wire [31:0] wb_data;

    control ctl (.opcode(id_instr[6:0]), .funct3(id_f3), .funct7_5(id_instr[30]),
                 .reg_write(c_reg_write), .alu_src(c_alu_src), .mem_read(c_mem_read),
                 .mem_write(c_mem_write), .mem_to_reg(c_mem_to_reg), .branch(c_branch),
                 .jal(c_jal), .jalr(c_jalr), .lui(c_lui), .auipc(c_auipc), .alu_op(c_alu_op));
    immgen ig (.instr(id_instr), .imm(id_imm));
    regfile rf (.clk(clk), .we(wb_we), .ra1(id_rs1), .ra2(id_rs2), .wa(wb_rd),
                .wd(wb_data), .rd1(id_rd1), .rd2(id_rd2));

    // Register-file bypass: a value being written back this cycle is seen by the instruction
    // reading in ID (the register file itself only updates at the clock edge).
    wire [31:0] id_a = (wb_we && wb_rd != 5'd0 && wb_rd == id_rs1) ? wb_data : id_rd1;
    wire [31:0] id_b = (wb_we && wb_rd != 5'd0 && wb_rd == id_rs2) ? wb_data : id_rd2;

    // ID/EX register
    reg [31:0] ex_pc, ex_instr, ex_rd1, ex_rd2, ex_imm;
    reg [4:0]  ex_rd, ex_rs1, ex_rs2;
    reg [2:0]  ex_f3;
    reg [3:0]  ex_alu_op;
    reg        ex_valid, ex_reg_write, ex_alu_src, ex_mem_write, ex_mem_to_reg;
    reg        ex_branch, ex_jal, ex_jalr, ex_lui, ex_auipc;

    // Load-use hazard: a load in EX has no data yet, so an instruction in ID that needs its
    // result must wait one cycle.  Then the load is in MEM/WB and the data is forwarded.
    wire id_uses_rs1 = !(id_instr[6:0] == 7'b0110111 || id_instr[6:0] == 7'b0010111 ||
                         id_instr[6:0] == 7'b1101111);                      // lui, auipc, jal
    wire id_uses_rs2 =   id_instr[6:0] == 7'b0110011 || id_instr[6:0] == 7'b1100011 ||
                         id_instr[6:0] == 7'b0100011;                       // R-type, branch, store
    wire stall = ex_mem_to_reg && ex_rd != 5'd0 &&
                 ((id_uses_rs1 && ex_rd == id_rs1) || (id_uses_rs2 && ex_rd == id_rs2));

    // ------------------------------------------------------------------ EX
    // Forwarding: take the newest value of rs1/rs2 from the EX/MEM register (an instruction
    // one ahead) or the MEM/WB register (two ahead) instead of the stale register-file read.
    // Loads are not forwarded from MEM (their data is not ready): the stall above covers that.
    // (A jal/jalr result never needs forwarding from MEM: the instructions behind it are flushed,
    //  so the first instruction that can read the link register is already past EX/MEM.)
    wire [31:0] m_fwd = m_y;
    wire fwd_m1 = m_reg_write && !m_mem_to_reg && m_rd != 5'd0 && m_rd == ex_rs1;
    wire fwd_m2 = m_reg_write && !m_mem_to_reg && m_rd != 5'd0 && m_rd == ex_rs2;
    wire fwd_w1 = w_reg_write && w_rd != 5'd0 && w_rd == ex_rs1;
    wire fwd_w2 = w_reg_write && w_rd != 5'd0 && w_rd == ex_rs2;
    wire [31:0] ex_rs1v = fwd_m1 ? m_fwd : (fwd_w1 ? w_data : ex_rd1);
    wire [31:0] ex_rs2v = fwd_m2 ? m_fwd : (fwd_w2 ? w_data : ex_rd2);

    wire [31:0] ex_y;
    wire [31:0] ex_a = ex_auipc ? ex_pc : (ex_lui ? 32'd0 : ex_rs1v);
    wire [31:0] ex_b = (ex_alu_src | ex_lui | ex_auipc) ? ex_imm : ex_rs2v;
    alu u_alu (.a(ex_a), .b(ex_b), .op(ex_alu_op), .y(ex_y), .zero());

    reg ex_take;
    always @(*) begin
        case (ex_f3)
            3'b000: ex_take = (ex_rs1v == ex_rs2v);
            3'b001: ex_take = (ex_rs1v != ex_rs2v);
            3'b100: ex_take = ($signed(ex_rs1v) <  $signed(ex_rs2v));
            3'b101: ex_take = ($signed(ex_rs1v) >= $signed(ex_rs2v));
            3'b110: ex_take = (ex_rs1v <  ex_rs2v);
            3'b111: ex_take = (ex_rs1v >= ex_rs2v);
            default: ex_take = 1'b0;
        endcase
    end

    wire        ex_redirect = ex_jal | ex_jalr | (ex_branch & ex_take);
    wire [31:0] ex_target   = ex_jalr ? (ex_y & 32'hFFFFFFFE) : (ex_pc + ex_imm);

    // Control hazard: a taken branch or a jump resolves in EX, so the two instructions behind
    // it (one in ID, one being fetched) are on the wrong path and must be thrown away.
    wire        flush       = ex_redirect;

    // ------------------------------------------------------------------ MEM
    wire [31:0] word = dmem[m_y[11:2]];
    wire [7:0]  ld_b = word[{m_y[1:0], 3'b000} +: 8];
    wire [15:0] ld_h = word[{m_y[1],   4'b0000} +: 16];
    reg  [31:0] m_rdata;
    always @(*) begin
        case (m_f3)
            3'b000:  m_rdata = {{24{ld_b[7]}},  ld_b};   // lb
            3'b001:  m_rdata = {{16{ld_h[15]}}, ld_h};   // lh
            3'b100:  m_rdata = {24'd0, ld_b};            // lbu
            3'b101:  m_rdata = {16'd0, ld_h};            // lhu
            default: m_rdata = word;                     // lw
        endcase
    end

    always @(posedge clk) begin
        if (m_mem_write) begin
            case (m_f3)
                3'b000:  dmem[m_y[11:2]][{m_y[1:0], 3'b000} +: 8]  <= m_rs2v[7:0];    // sb
                3'b001:  dmem[m_y[11:2]][{m_y[1],   4'b0000} +: 16] <= m_rs2v[15:0];  // sh
                default: dmem[m_y[11:2]] <= m_rs2v;                                   // sw
            endcase
        end
    end

    wire [31:0] m_result = m_link ? m_pc4 : (m_mem_to_reg ? m_rdata : m_y);

    // ------------------------------------------------------------------ WB
    assign wb_we   = w_reg_write;
    assign wb_rd   = w_rd;
    assign wb_data = w_data;

    // ------------------------------------------------------------------ pipeline registers
    always @(posedge clk) begin
        if (rst) begin
            pc <= 32'd0;
            id_pc <= 32'd0; id_instr <= 32'd0; id_valid <= 1'b0;
            ex_pc <= 32'd0; ex_instr <= 32'd0; ex_rd1 <= 32'd0; ex_rd2 <= 32'd0; ex_imm <= 32'd0;
            ex_rd <= 5'd0; ex_rs1 <= 5'd0; ex_rs2 <= 5'd0; ex_f3 <= 3'd0; ex_alu_op <= 4'd0; ex_valid <= 1'b0;
            ex_reg_write <= 1'b0; ex_alu_src <= 1'b0; ex_mem_write <= 1'b0; ex_mem_to_reg <= 1'b0;
            ex_branch <= 1'b0; ex_jal <= 1'b0; ex_jalr <= 1'b0; ex_lui <= 1'b0; ex_auipc <= 1'b0;
            m_pc <= 32'd0; m_instr <= 32'd0; m_y <= 32'd0; m_rs2v <= 32'd0; m_pc4 <= 32'd0;
            m_rd <= 5'd0; m_f3 <= 3'd0; m_valid <= 1'b0; m_reg_write <= 1'b0;
            m_mem_write <= 1'b0; m_mem_to_reg <= 1'b0; m_link <= 1'b0;
            w_pc <= 32'd0; w_instr <= 32'd0; w_data <= 32'd0; w_saddr <= 32'd0; w_sdata <= 32'd0;
            w_rd <= 5'd0; w_valid <= 1'b0; w_reg_write <= 1'b0;
        end else begin
            // IF -> ID   (frozen while stalled)
            if (!stall) begin
                pc       <= ex_redirect ? ex_target : pc + 32'd4;
                id_pc    <= pc;
                id_instr <= flush ? 32'h00000013 : if_instr;
                id_valid <= !flush;
            end
            // ID -> EX   (a stall or a flush sends a bubble: an instruction that does nothing
            //             and never retires)
            if (stall || flush) begin
                ex_instr <= 32'h00000013; ex_valid <= 1'b0; ex_rd <= 5'd0;
                ex_reg_write <= 1'b0; ex_mem_write <= 1'b0; ex_mem_to_reg <= 1'b0;
                ex_branch <= 1'b0; ex_jal <= 1'b0; ex_jalr <= 1'b0;
                ex_lui <= 1'b0; ex_auipc <= 1'b0;
            end else begin
                ex_pc <= id_pc; ex_instr <= id_instr; ex_valid <= id_valid;
                ex_rd1 <= id_a; ex_rd2 <= id_b; ex_imm <= id_imm;
                ex_rd <= id_rd; ex_rs1 <= id_rs1; ex_rs2 <= id_rs2; ex_f3 <= id_f3; ex_alu_op <= c_alu_op;
                ex_reg_write <= c_reg_write; ex_alu_src <= c_alu_src;
                ex_mem_write <= c_mem_write; ex_mem_to_reg <= c_mem_to_reg;
                ex_branch <= c_branch; ex_jal <= c_jal; ex_jalr <= c_jalr;
                ex_lui <= c_lui; ex_auipc <= c_auipc;
            end
            // EX -> MEM
            m_pc <= ex_pc; m_instr <= ex_instr; m_valid <= ex_valid;
            m_y <= ex_y; m_rs2v <= ex_rs2v; m_pc4 <= ex_pc + 32'd4;
            m_rd <= ex_rd; m_f3 <= ex_f3;
            m_reg_write <= ex_reg_write; m_mem_write <= ex_mem_write;
            m_mem_to_reg <= ex_mem_to_reg; m_link <= ex_jal | ex_jalr;
            // MEM -> WB
            w_pc <= m_pc; w_instr <= m_instr; w_valid <= m_valid;
            w_rd <= m_rd; w_reg_write <= m_reg_write; w_data <= m_result;
            w_saddr <= m_mem_write ? m_y : 32'd0;
            w_sdata <= !m_mem_write ? 32'd0 :
                       (m_f3 == 3'b000) ? {24'd0, m_rs2v[7:0]} :
                       (m_f3 == 3'b001) ? {16'd0, m_rs2v[15:0]} : m_rs2v;
        end
    end
endmodule