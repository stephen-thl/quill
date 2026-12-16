`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// fetch_if: instruction-fetch interface watched by the monitor
// -----------------------------------------------------------------------------
// Instruction-fetch interface watched by the monitor.
//
//   clk, reset  : processor clock and reset
//   pc          : instruction-memory address (pcF)
//   instr       : instruction-memory read data (instrF)
//   stall       : fetch stall, i.e. PC write disable (stallF)
//   br_taken    : a BEQ in Execute is taken this cycle (pcsrcE)
//
// pc/instr alone are not enough: a taken BEQ with offset 1 holds pcF for
// one cycle, which looks exactly like a stall. stall and br_taken let the
// monitor tell which fetched instructions really execute and whether each
// BEQ was taken.
// -----------------------------------------------------------------------------

`ifndef FETCH_IF_SV
`define FETCH_IF_SV

interface fetch_if (input logic clk);
    logic        reset;
    logic [31:0] pc;
    logic [31:0] instr;
    logic        stall;
    logic        br_taken;

    // Sample the values the pipeline registers see at each rising edge.
    clocking cb @(posedge clk);
        default input #1step;
        input reset, pc, instr, stall, br_taken;
    endclocking
endinterface

`endif
