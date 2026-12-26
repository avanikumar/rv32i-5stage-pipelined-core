// Runs a program on the pipelined core and writes one trace line per RETIRED instruction
// (sampled in the WB stage), in the same format as the reference simulator:
//   PC INSTR RD WDATA SADDR SDATA
// Data memory starts at zero. Stops when "jal x0, 0" retires.
// Usage: vvp sim/trace_pipe.vvp +hex=prog.hex +trace=out.trace
module core_pipe_trace_tb;
    reg clk = 0, rst = 1;
    core_pipe dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    integer fd, i, cycles;
    reg [1023:0] tf;
    reg [31:0] logged_rd, logged_wd;

    initial begin
        for (i = 0; i < 1024; i = i + 1) dut.dmem[i] = 32'd0;
        if (!$value$plusargs("trace=%s", tf)) begin
            $display("ERROR: pass +trace=<file>");
            $finish;
        end
        fd = $fopen(tf, "w");
        cycles = 0;
        repeat (2) @(posedge clk);
        #1 rst = 0;
    end

    always @(negedge clk) if (!rst) begin
        cycles = cycles + 1;
        if (dut.w_valid) begin
            logged_rd = (dut.w_reg_write && dut.w_rd != 0) ? {27'd0, dut.w_rd} : 32'd0;
            logged_wd = (logged_rd != 0) ? dut.w_data : 32'd0;
            $fwrite(fd, "%08x %08x %02d %08x %08x %08x\n",
                    dut.w_pc, dut.w_instr, logged_rd, logged_wd, dut.w_saddr, dut.w_sdata);
            if (dut.w_instr === 32'h0000006F) begin
                $fclose(fd);
                $finish;
            end
        end
        if (cycles > 400000) begin
            $display("TIMEOUT: program did not reach the end loop");
            $fclose(fd);
            $finish;
        end
    end
endmodule