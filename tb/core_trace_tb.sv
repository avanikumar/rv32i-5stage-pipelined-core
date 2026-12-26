// Runs a program on the core and writes one trace line per retired instruction:
//   PC INSTR RD WDATA SADDR SDATA   (same format as the C++ reference simulator)
// Data memory starts at zero, like the simulator's. Stops at "jal x0, 0".
// Usage: vvp sim/trace.vvp +hex=prog.hex +trace=out.trace
module core_trace_tb;
    reg clk = 0, rst = 1;
    core dut (.clk(clk), .rst(rst));
    always #5 clk = ~clk;

    integer fd, i, cycles;
    reg [1023:0] tf;
    reg [31:0] logged_rd, logged_wd, s_addr, s_data;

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

    // sample on the falling edge: all combinational values of the current instruction are stable
    always @(negedge clk) if (!rst) begin
        cycles = cycles + 1;
        logged_rd = (dut.reg_write && dut.rd != 0) ? {27'd0, dut.rd} : 32'd0;
        logged_wd = (logged_rd != 0) ? dut.wb_data : 32'd0;
        s_addr = 32'd0; s_data = 32'd0;
        if (dut.mem_write) begin
            s_addr = dut.alu_y;
            case (dut.funct3)
                3'b000:  s_data = {24'd0, dut.rd2[7:0]};
                3'b001:  s_data = {16'd0, dut.rd2[15:0]};
                default: s_data = dut.rd2;
            endcase
        end
        $fwrite(fd, "%08x %08x %02d %08x %08x %08x\n",
                dut.pc, dut.instr, logged_rd, logged_wd, s_addr, s_data);
        if (dut.instr === 32'h0000006F) begin
            $fclose(fd);
            $finish;
        end
        if (cycles > 200000) begin
            $display("TIMEOUT: program did not reach the end loop");
            $fclose(fd);
            $finish;
        end
    end
endmodule