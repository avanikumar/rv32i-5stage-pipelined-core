module control (
    input  [6:0] opcode,
    input  [2:0] funct3,
    input        funct7_5,          // instr[30]
    output reg   reg_write, alu_src, mem_read, mem_write, mem_to_reg,
    output reg   branch, jal, jalr, lui, auipc,
    output reg [3:0] alu_op         // 0 ADD,1 SUB,2 AND,3 OR,4 XOR,5 SLL,6 SRL,7 SRA,8 SLT,9 SLTU
);
    reg [3:0] alu_r, alu_i;

    always @(*) begin
        case (funct3)
            3'b000: alu_r = funct7_5 ? 4'd1 : 4'd0;   // sub / add
            3'b001: alu_r = 4'd5;                     // sll
            3'b010: alu_r = 4'd8;                     // slt
            3'b011: alu_r = 4'd9;                     // sltu
            3'b100: alu_r = 4'd4;                     // xor
            3'b101: alu_r = funct7_5 ? 4'd7 : 4'd6;   // sra / srl
            3'b110: alu_r = 4'd3;                     // or
            3'b111: alu_r = 4'd2;                     // and
        endcase
        // For I-type, bit 30 is part of the immediate for ADDI, so ADDI is always ADD
        alu_i =(funct3 == 3'b000) ? 4'd0 : alu_r;

        reg_write = 0; alu_src = 0; mem_read = 0; mem_write = 0; mem_to_reg = 0;
        branch = 0; jal = 0; jalr = 0; lui = 0; auipc = 0; alu_op = 4'd0;

        case (opcode)
            7'b0110011: begin reg_write = 1; alu_op = alu_r; end                        // R-type
            7'b0010011: begin reg_write = 1; alu_src = 1; alu_op = alu_i; end           // I-type ALU
            7'b0000011: begin reg_write = 1; alu_src = 1; mem_read = 1; mem_to_reg = 1; end // load
            7'b0100011: begin alu_src = 1; mem_write = 1; end                           // store
            7'b1100011: begin branch = 1; alu_op = 4'd1; end                            // branch
            7'b1101111: begin reg_write = 1; jal = 1; end                               // jal
            7'b1100111: begin reg_write = 1; alu_src = 1; jalr = 1; end                 // jalr
            7'b0110111: begin reg_write = 1; lui = 1; end                               // lui
            7'b0010111: begin reg_write = 1; auipc = 1; end                             // auipc
            default: ;
        endcase
    end
endmodule