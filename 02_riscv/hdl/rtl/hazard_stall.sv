`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// hazard_stall: load-use and branch stalls
// -----------------------------------------------------------------------------

module hazard_stall (
    // ID-stage source usage
    input  logic rs1_used_id_i,
    input  logic rs2_used_id_i,

    // Dependencies
    input  logic rs1_id_dep_ex_i,
    input  logic rs2_id_dep_ex_i,
    input  logic rs1_id_dep_mem_i,
    input  logic rs2_id_dep_mem_i,

    input  logic ex_is_load_i,
    input  logic mem_is_load_i,

    input  logic ctrl_uses_rs1_i,
    input  logic ctrl_uses_rs2_i,

    // Pipeline control
    output logic stall_pipe_o
);

    logic stall_load_use;
    logic stall_ctrl_ex;
    logic stall_ctrl_load;

    assign stall_load_use =
        ex_is_load_i &&
        (
            (rs1_used_id_i && rs1_id_dep_ex_i) ||
            (rs2_used_id_i && rs2_id_dep_ex_i)
        );

    assign stall_ctrl_ex =
        (ctrl_uses_rs1_i && rs1_id_dep_ex_i) ||
        (ctrl_uses_rs2_i && rs2_id_dep_ex_i);

    assign stall_ctrl_load =
        mem_is_load_i &&
        (
            (ctrl_uses_rs1_i && rs1_id_dep_mem_i) ||
            (ctrl_uses_rs2_i && rs2_id_dep_mem_i)
        );

    assign stall_pipe_o =
        stall_load_use ||
        stall_ctrl_ex  ||
        stall_ctrl_load;

endmodule
