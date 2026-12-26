`timescale 1ns/1ps
module regfile_tb;
    reg         clk = 0, we = 0;
    reg  [4:0]  ra1 = 0, ra2 = 0, wa = 0;
    reg  [31:0] wd = 0;
    wire [31:0] rd1, rd2;
    integer errors = 0;

    regfile dut (.clk(clk), .we(we), .ra1(ra1), .ra2(ra2),
                 .wa(wa), .wd(wd), .rd1(rd1), .rd2(rd2));
    always #5 clk = ~clk;

    task write_reg(input [4:0] r, input [31:0] v);
        begin
            @(negedge clk); we = 1; wa = r; wd = v;
            @(negedge clk); we = 0;
        end
    endtask

    task check_read(input [4:0] r1, input [31:0] e1, input [4:0] r2, input [31:0] e2);
        begin
            ra1 = r1; ra2 = r2; #1;
            if (rd1 !== e1) begin
                $display("FAIL port1 x%0d expected=%h got=%h", r1, e1, rd1);
                errors = errors + 1;
            end
            if (rd2 !== e2) begin
                $display("FAIL port2 x%0d expected=%h got=%h", r2, e2, rd2);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/regfile.vcd");
        $dumpvars(0, regfile_tb);

        write_reg(5'd5,  32'hDEADBEEF);
        write_reg(5'd31, 32'hCAFEBABE);
        check_read(5'd5, 32'hDEADBEEF, 5'd31, 32'hCAFEBABE);   // two ports at once

        write_reg(5'd0, 32'h12345678);                          // x0 must stay zero
        check_read(5'd0, 32'd0, 5'd0, 32'd0);

        @(negedge clk); we = 0; wa = 5'd5; wd = 32'h11111111;   // we=0 must not write
        @(negedge clk);
        check_read(5'd5, 32'hDEADBEEF, 5'd1, 32'd0);            // untouched reg is zero

        write_reg(5'd5, 32'h0000ABCD);                          // overwrite
        check_read(5'd5, 32'h0000ABCD, 5'd31, 32'hCAFEBABE);

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TESTS FAILED", errors);
        $finish;
    end
endmodule