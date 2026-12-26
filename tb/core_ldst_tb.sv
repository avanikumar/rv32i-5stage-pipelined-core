module core_ldst_tb;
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
        repeat (2) @(posedge clk);
        #1 rst = 0;
        repeat (60) @(posedge clk);
        #1;
        check(1,  32'h8081F2F3);
        check(2,  32'hFFFFFFF3);
        check(3,  32'h000000F3);
        check(4,  32'hFFFFFF80);
        check(5,  32'h00000081);
        check(6,  32'hFFFFF2F3);
        check(7,  32'h00008081);
        check(8,  32'hFFFF8081);
        check(10, 32'h808155F3);
        check(12, 32'h012355F3);
        check(14, 32'h7E2355F3);
        check(15, 32'h00000055);
        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d TESTS FAILED", errors);
        $finish;
    end
endmodule