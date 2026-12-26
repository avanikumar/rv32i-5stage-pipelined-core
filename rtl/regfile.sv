module regfile (
    input         clk, we,
    input  [4:0]  ra1, ra2, wa,
    input  [31:0] wd,
    output [31:0] rd1, rd2
);
    reg [31:0] regs [0:31];
    integer i;
    initial for (i = 0; i < 32; i = i + 1) regs[i] = 32'd0;

    // One write port, on the clock edge. x0 can never be written.
    always @(posedge clk)
        if (we && wa != 5'd0) regs[wa] <= wd;

    // Two read ports; x0 always reads zero
    assign rd1 = (ra1 == 5'd0) ? 32'd0 : regs[ra1];
    assign rd2 = (ra2 == 5'd0) ? 32'd0 : regs[ra2];
endmodule