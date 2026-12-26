module decode_tb;
    reg  [31:0] instr;
    wire [31:0] imm;
    wire reg_write, alu_src, mem_read, mem_write, mem_to_reg;
    wire branch, jal, jalr, lui, auipc;
    wire [3:0] alu_op;
    integer errors = 0;

    immgen  ig (.instr(instr), .imm(imm));
    control ct (.opcode(instr[6:0]), .funct3(instr[14:12]), .funct7_5(instr[30]),
                .reg_write(reg_write), .alu_src(alu_src), .mem_read(mem_read),
                .mem_write(mem_write), .mem_to_reg(mem_to_reg), .branch(branch),
                .jal(jal), .jalr(jalr), .lui(lui), .auipc(auipc), .alu_op(alu_op));

    wire [9:0] flags = {reg_write, alu_src, mem_read, mem_write, mem_to_reg,
                        branch, jal, jalr, lui, auipc};

    task check_imm(input [31:0] i, input [31:0] exp);
        begin
            instr = i; #1;
            if (imm !== exp) begin
                $display("FAIL imm instr=%h expected=%h got=%h", i, exp, imm);
                errors = errors + 1;
            end
        end
    endtask

    task check_ctrl(input [31:0] i, input [9:0] exp_flags, input [3:0] exp_op);
        begin
            instr = i; #1;
            if (flags !== exp_flags || alu_op !== exp_op) begin
                $display("FAIL ctrl instr=%h expected=%b op=%0d got=%b op=%0d",
                         i, exp_flags, exp_op, flags, alu_op);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/decode.vcd"); $dumpvars(0, decode_tb);

        // Immediates
        check_imm(32'hFFF00093, 32'hFFFFFFFF);   // addi x1,x0,-1
        check_imm(32'hFFC0A183, 32'hFFFFFFFC);   // lw   x3,-4(x1)
        check_imm(32'h0020A423, 32'h00000008);   // sw   x2,8(x1)
        check_imm(32'h00208463, 32'h00000008);   // beq  +8
        check_imm(32'hFE000EE3, 32'hFFFFFFFC);   // beq  -4
        check_imm(32'h123452B7, 32'h12345000);   // lui  x5,0x12345
        check_imm(32'h00001097, 32'h00001000);   // auipc x1,1
        check_imm(32'h0080006F, 32'h00000008);   // jal  +8

        // Control: flags = {reg_write,alu_src,mem_read,mem_write,mem_to_reg,branch,jal,jalr,lui,auipc}
        check_ctrl(32'h002081B3, 10'b1000000000, 4'd0);  // add
        check_ctrl(32'h402081B3, 10'b1000000000, 4'd1);  // sub
        check_ctrl(32'h0020F1B3, 10'b1000000000, 4'd2);  // and
        check_ctrl(32'h0020A1B3, 10'b1000000000, 4'd8);  // slt
        check_ctrl(32'hFFF00093, 10'b1100000000, 4'd0);  // addi (bit 30 set, must stay ADD)
        check_ctrl(32'h0030D093, 10'b1100000000, 4'd6);  // srli
        check_ctrl(32'h4030D093, 10'b1100000000, 4'd7);  // srai
        check_ctrl(32'hFFC0A183, 10'b1110100000, 4'd0);  // lw
        check_ctrl(32'h0020A423, 10'b0101000000, 4'd0);  // sw
        check_ctrl(32'h00208463, 10'b0000010000, 4'd1);  // beq
        check_ctrl(32'h0080006F, 10'b1000001000, 4'd0);  // jal
        check_ctrl(32'h00008067, 10'b1100000100, 4'd0);  // jalr
        check_ctrl(32'h123452B7, 10'b1000000010, 4'd0);  // lui
        check_ctrl(32'h00001097, 10'b1000000001, 4'd0);  // auipc

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TESTS FAILED", errors);
        $finish;
    end
endmodule