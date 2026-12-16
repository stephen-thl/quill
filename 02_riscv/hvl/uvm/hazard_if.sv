`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// hazard_if: hazard-unit signals for white-box coverage
// -----------------------------------------------------------------------------
// White-box view of the hazard unit for coverage (rv_coverage: cg_fwd_ex,
// cg_fwd_id, cg_stall). Connected in tb_top by hierarchical references
// into u_dut.u_core.
//
// The instruction words in ID and EX let the coverage collector decide
// whether a forward select actually feeds an operand the instruction uses
// (an I-type instruction has no rs2, so a match on its rs2 field means
// nothing).
// -----------------------------------------------------------------------------

`ifndef HAZARD_IF_SV
`define HAZARD_IF_SV

interface hazard_if (input logic clk);

    logic        rst_n;

    // Instructions in ID and EX
    logic        valid_id;
    logic [31:0] instr_id;
    logic        valid_ex;
    logic [31:0] instr_ex;

    // Stall causes (hazard_stall.sv)
    logic        stall_load_use;
    logic        stall_ctrl_ex;
    logic        stall_ctrl_load;

    // EX-stage bypass selects, in mux priority order
    logic        rs1_fwd_mem;       // from MEM
    logic        rs2_fwd_mem;
    logic        rs1_fwd_wb;        // from WB
    logic        rs2_fwd_wb;
    logic        rs1_fwd_wb_q;      // WB value captured while the consumer was in ID
    logic        rs2_fwd_wb_q;

    // ID-stage bypass selects for branches / JALR
    logic        ctrl_rs1_fwd_mem;
    logic        ctrl_rs2_fwd_mem;
    logic        ctrl_rs1_fwd_wb;
    logic        ctrl_rs2_fwd_wb;

    clocking cb @(posedge clk);
        default input #1step;
        input rst_n, valid_id, instr_id, valid_ex, instr_ex,
              stall_load_use, stall_ctrl_ex, stall_ctrl_load,
              rs1_fwd_mem, rs2_fwd_mem, rs1_fwd_wb, rs2_fwd_wb,
              rs1_fwd_wb_q, rs2_fwd_wb_q,
              ctrl_rs1_fwd_mem, ctrl_rs2_fwd_mem, ctrl_rs1_fwd_wb, ctrl_rs2_fwd_wb;
    endclocking

endinterface

`endif
