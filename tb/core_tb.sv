module core_tb;
    reg clk = 0, rst = 1;
    integer errors = 0;
    core dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    task check(input [4:0] r, input [31:0] exp);
        begin
            if (dut.rf.regs[r] !== exp) begin
                $display("FAIL x%0d expected=%h got=%h", r, exp, dut.rf.regs[r]);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("sim/core.vcd"); $dumpvars(0, core_tb);
        repeat (2) @(posedge clk);
        #1 rst = 0;
        repeat (100) @(posedge clk);
        #1;
        check(1, 32'd5);        check(2, 32'd7);
        check(3, 32'd12);       check(4, 32'd2);
        check(5, 32'd12);
        check(6, 32'd0);
        check(7, 32'd1);
        check(8, 32'd40);
        check(9, 32'd0);
        check(10, 32'd0);
        check(11, 32'h12345000);
        if (dut.dmem[0] !== 32'd12) begin
            $display("FAIL dmem[0] expected=0000000c got=%h", dut.dmem[0]);
            errors = errors + 1;
        end
        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TESTS FAILED", errors);
        $finish;
    end
endmodule