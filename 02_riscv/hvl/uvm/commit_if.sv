`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// commit_if: core commit (retire) port watched by the monitor
// -----------------------------------------------------------------------------
// The core's commit (retire) port, watched by the monitor.
//
//   clk, rst_n : processor clock and reset (active low)
//   valid      : an instruction retires this cycle
//   pc, instr  : its address and machine code
//
// Instructions retire in program order and a squashed instruction never
// retires, so unlike the MIPS testbench no shadow pipeline is needed. Whether a
// branch was taken is seen from the pc of the next retired instruction.
// -----------------------------------------------------------------------------

`ifndef COMMIT_IF_SV
`define COMMIT_IF_SV

interface commit_if (input logic clk);
    logic        rst_n;
    logic        valid;
    logic [31:0] pc;
    logic [31:0] instr;

    // Sample the values the pipeline registers see at each rising edge.
    clocking cb @(posedge clk);
        default input #1step;
        input rst_n, valid, pc, instr;
    endclocking
endinterface

`endif
