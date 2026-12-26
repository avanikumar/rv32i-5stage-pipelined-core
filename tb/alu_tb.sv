`timescale 1ns/1ps
module alu_tb;
    reg  [31:0] a, b;
    reg  [3:0]  op;
    wire [31:0] y;
    wire        zero;
    integer errors = 0;

    alu dut (.a(a), .b(b), .op(op), .y(y), .zero(zero));

    task check(input [31:0] expected);
        begin
            #1;
            if (y !== expected) begin
                $display("FAIL op=%0d a=%h b=%h expected=%h got=%h", op, a, b, expected, y);
                errors = errors + 1;
            end
            if (zero !== (expected == 32'd0)) begin
                $display("FAIL zero flag op=%0d a=%h b=%h", op, a, b);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/alu.vcd");
        $dumpvars(0, alu_tb);

        op = 0; a = 32'd5;        b = 32'd7;         check(32'd12);          // ADD
                a = 32'hFFFFFFFF; b = 32'd1;         check(32'd0);           // wraps to 0, zero flag
        op = 1; a = 32'd10;       b = 32'd3;         check(32'd7);           // SUB
                a = 32'd3;        b = 32'd10;        check(32'hFFFFFFF9);
        op = 2; a = 32'hF0F0F0F0; b = 32'h0FF00FF0;  check(32'h00F000F0);    // AND
        op = 3;                                      check(32'hFFF0FFF0);    // OR
        op = 4;                                      check(32'hFF00FF00);    // XOR
        op = 5; a = 32'h00000001; b = 32'd4;         check(32'h00000010);    // SLL
        op = 6; a = 32'h80000000; b = 32'd4;         check(32'h08000000);    // SRL
        op = 7; a = 32'h80000000; b = 32'd4;         check(32'hF8000000);    // SRA
        op = 8; a = 32'hFFFFFFFF; b = 32'd1;         check(32'd1);           // SLT: -1 < 1
        op = 9; a = 32'hFFFFFFFF; b = 32'd1;         check(32'd0);           // SLTU: big > 1
        op = 8; a = 32'd1;        b = 32'd1;         check(32'd0);           // equal is not less

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TESTS FAILED", errors);
        $finish;
    end
endmodule