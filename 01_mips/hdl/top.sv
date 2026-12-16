`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// top: MIPS core with instruction and data memories
// -----------------------------------------------------------------------------

module top (
    input  logic clk,
    input  logic reset,
    output logic [31:0] writedata,
    output logic [31:0] dataadr,
    output logic memwrite
);
    logic [31:0] pcF, instrF, readdata;

    mips u_mips (
        .clk(clk), .reset(reset), .pcF(pcF), .instrF(instrF),
        .memwriteM(memwrite), .aluoutM(dataadr), .writedataM(writedata),
        .readdataM(readdata)
    );

    imem u_imem (.a(pcF[7:2]), .rd(instrF));
    dmem u_dmem (.clk(clk), .we(memwrite), .a(dataadr), .wd(writedata), .rd(readdata));
endmodule

module dmem (
    input logic clk, we,
    input logic [31:0] a, wd,
    output logic [31:0] rd
);
    logic [31:0] RAM [0:63];
    assign rd = RAM[a[31:2]];
    always_ff @(posedge clk) if (we) RAM[a[31:2]] <= wd;
endmodule

module imem (
    input logic [5:0] a,
    output logic [31:0] rd
);
    logic [31:0] RAM [0:63];
    // synopsys translate_off
    initial begin
        for (int i = 0; i < 64; i++) begin
            RAM[i] = 32'b0;
        end
        $readmemh("../rtl/memfile.dat", RAM);
    end
    assign rd = RAM[a];
    // synopsys translate_on
endmodule
