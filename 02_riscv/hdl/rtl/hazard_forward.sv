`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// hazard_forward: forwarding selects for ID and EX
// -----------------------------------------------------------------------------

module hazard_forward (
    // ID-stage source usage
    input  logic rs1_used_id_i,
    input  logic rs2_used_id_i,

    // Dependencies
    input  logic rs1_id_dep_mem_i,
    input  logic rs2_id_dep_mem_i,
    input  logic rs1_id_dep_wb_i,
    input  logic rs2_id_dep_wb_i,

    input  logic rs1_ex_dep_mem_i,
    input  logic rs2_ex_dep_mem_i,
    input  logic rs1_ex_dep_wb_i,
    input  logic rs2_ex_dep_wb_i,

    input  logic ctrl_uses_rs1_i,
    input  logic ctrl_uses_rs2_i,

    // EX-stage forwarding
    output logic rs1_fwd_mem_o,
    output logic rs2_fwd_mem_o,
    output logic rs1_fwd_wb_ex_o,
    output logic rs2_fwd_wb_ex_o,

    // WB-to-ID forwarding (captured into ID/EX)
    output logic rs1_fwd_wb_id_o,
    output logic rs2_fwd_wb_id_o,

    // ID-stage control-flow forwarding
    output logic ctrl_rs1_fwd_mem_o,
    output logic ctrl_rs2_fwd_mem_o,
    output logic ctrl_rs1_fwd_wb_o,
    output logic ctrl_rs2_fwd_wb_o
);

    // -------------------------------------------------------------------------
    // EX-stage forwarding
    // -------------------------------------------------------------------------

    assign rs1_fwd_mem_o   = rs1_ex_dep_mem_i;
    assign rs2_fwd_mem_o   = rs2_ex_dep_mem_i;

    assign rs1_fwd_wb_ex_o = rs1_ex_dep_wb_i;
    assign rs2_fwd_wb_ex_o = rs2_ex_dep_wb_i;

    // -------------------------------------------------------------------------
    // WB-to-ID forwarding
    // -------------------------------------------------------------------------

    assign rs1_fwd_wb_id_o = rs1_used_id_i && rs1_id_dep_wb_i;
    assign rs2_fwd_wb_id_o = rs2_used_id_i && rs2_id_dep_wb_i;

    // -------------------------------------------------------------------------
    // ID-stage control-flow forwarding
    // -------------------------------------------------------------------------

    assign ctrl_rs1_fwd_mem_o = ctrl_uses_rs1_i && rs1_id_dep_mem_i;
    assign ctrl_rs2_fwd_mem_o = ctrl_uses_rs2_i && rs2_id_dep_mem_i;

    assign ctrl_rs1_fwd_wb_o  = ctrl_uses_rs1_i && rs1_id_dep_wb_i;
    assign ctrl_rs2_fwd_wb_o  = ctrl_uses_rs2_i && rs2_id_dep_wb_i;

endmodule
