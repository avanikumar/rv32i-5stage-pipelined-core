module core (input clk, rst);
    reg  [31:0] pc;
    reg  [31:0] imem [0:1023];
    reg  [31:0] dmem [0:1023];
    wire [31:0] instr = imem[pc[11:2]];

    initial begin : load_prog
        reg [1023:0] f;
        if ($value$plusargs("hex=%s", f)) $readmemh(f, imem);
    end

    wire [4:0] rs1 = instr[19:15], rs2 = instr[24:20], rd = instr[11:7];
    wire [2:0] funct3 = instr[14:12];

    wire reg_write, alu_src, mem_read, mem_write, mem_to_reg;
    wire branch, jal, jalr, lui, auipc;
    wire [3:0] alu_op;
    wire [31:0] imm, rd1, rd2, alu_y, wb_data;

    control ctl (.opcode(instr[6:0]), .funct3(funct3), .funct7_5(instr[30]),
                 .reg_write(reg_write), .alu_src(alu_src), .mem_read(mem_read),
                 .mem_write(mem_write), .mem_to_reg(mem_to_reg), .branch(branch),
                 .jal(jal), .jalr(jalr), .lui(lui), .auipc(auipc), .alu_op(alu_op));
    immgen ig (.instr(instr), .imm(imm));
    regfile rf (.clk(clk), .we(reg_write), .ra1(rs1), .ra2(rs2), .wa(rd),
                .wd(wb_data), .rd1(rd1), .rd2(rd2));

    wire [31:0] alu_a = auipc ? pc : (lui ? 32'd0 : rd1);
    wire [31:0] alu_b = (alu_src | lui | auipc) ? imm : rd2;
    alu u_alu (.a(alu_a), .b(alu_b), .op(alu_op), .y(alu_y), .zero());

    reg take;
    always @(*) begin
        case (funct3)
            3'b000: take = (rd1 == rd2);
            3'b001: take = (rd1 != rd2);
            3'b100: take = ($signed(rd1) <  $signed(rd2));
            3'b101: take = ($signed(rd1) >= $signed(rd2));
            3'b110: take = (rd1 <  rd2);
            3'b111: take = (rd1 >= rd2);
            default: take = 1'b0;
        endcase
    end

    // ---- data memory: word, halfword and byte access (aligned addresses) ----
    wire [31:0] word   = dmem[alu_y[11:2]];
    wire [7:0]  ld_b   = word[{alu_y[1:0], 3'b000} +: 8];
    wire [15:0] ld_h   = word[{alu_y[1],   4'b0000} +: 16];
    reg  [31:0] mem_rdata;
    always @(*) begin
        case (funct3)
            3'b000:  mem_rdata = {{24{ld_b[7]}},  ld_b};   // lb
            3'b001:  mem_rdata = {{16{ld_h[15]}}, ld_h};   // lh
            3'b100:  mem_rdata = {24'd0, ld_b};            // lbu
            3'b101:  mem_rdata = {16'd0, ld_h};            // lhu
            default: mem_rdata = word;                     // lw
        endcase
    end

    always @(posedge clk) begin
        if (mem_write) begin
            case (funct3)
                3'b000:  dmem[alu_y[11:2]][{alu_y[1:0], 3'b000} +: 8]  <= rd2[7:0];   // sb
                3'b001:  dmem[alu_y[11:2]][{alu_y[1],   4'b0000} +: 16] <= rd2[15:0]; // sh
                default: dmem[alu_y[11:2]] <= rd2;                                    // sw
            endcase
        end
    end

    assign wb_data = (jal | jalr) ? pc + 32'd4 : (mem_to_reg ? mem_rdata : alu_y);

    wire [31:0] next_pc = jal  ? pc + imm :
                          jalr ? (alu_y & 32'hFFFFFFFE) :
                          (branch & take) ? pc + imm : pc + 32'd4;

    always @(posedge clk) begin
        if (rst) pc <= 32'd0;
        else     pc <= next_pc;
    end
endmodule