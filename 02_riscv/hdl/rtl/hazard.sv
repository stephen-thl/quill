`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// hazard: hazard unit: dependency check, forwarding and stall
// -----------------------------------------------------------------------------

module hazard (
    // ID-stage source register addresses
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs1_addr_id_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs2_addr_id_i,

    // EX-stage source register addresses
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs1_addr_ex_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs2_addr_ex_i,

    // ID-stage source usage
    input  logic                               rs1_used_id_i,
    input  logic                               rs2_used_id_i,

    // Destination register addresses
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rd_addr_ex_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rd_addr_mem_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rd_addr_wb_i,

    // Pipeline write-back control
    input  ctrl_pkg::wb_ctrl_t                 wb_ctrl_ex_i,
    input  ctrl_pkg::wb_ctrl_t                 wb_ctrl_mem_i,
    input  ctrl_pkg::wb_ctrl_t                 wb_ctrl_wb_i,

    // ID-stage control-flow information
    input  ctrl_pkg::branch_t                  branch_id_i,
    input  ctrl_pkg::jump_t                    jump_id_i,

    // EX-stage forwarding outputs
    output logic                               rs1_fwd_mem_o,
    output logic                               rs2_fwd_mem_o,
    output logic                               rs1_fwd_wb_ex_o,
    output logic                               rs2_fwd_wb_ex_o,

    // WB-to-ID forwarding outputs
    output logic                               rs1_fwd_wb_id_o,
    output logic                               rs2_fwd_wb_id_o,

    // ID-stage control-flow forwarding outputs
    output logic                               ctrl_rs1_fwd_mem_o,
    output logic                               ctrl_rs2_fwd_mem_o,
    output logic                               ctrl_rs1_fwd_wb_o,
    output logic                               ctrl_rs2_fwd_wb_o,

    // Pipeline control
    output logic                               stall_pipe_o
);

    // -------------------------------------------------------------------------
    // Internal signals
    // -------------------------------------------------------------------------

    logic rs1_id_dep_ex;
    logic rs2_id_dep_ex;
    logic rs1_id_dep_mem;
    logic rs2_id_dep_mem;
    logic rs1_id_dep_wb;
    logic rs2_id_dep_wb;

    logic rs1_ex_dep_mem;
    logic rs2_ex_dep_mem;
    logic rs1_ex_dep_wb;
    logic rs2_ex_dep_wb;

    logic ex_is_load;
    logic mem_is_load;

    logic ctrl_uses_rs1;
    logic ctrl_uses_rs2;

    // -------------------------------------------------------------------------
    // Dependency detection
    // -------------------------------------------------------------------------

    hazard_dependency u_dependency (
        .rs1_addr_id_i    (rs1_addr_id_i),
        .rs2_addr_id_i    (rs2_addr_id_i),

        .rs1_addr_ex_i    (rs1_addr_ex_i),
        .rs2_addr_ex_i    (rs2_addr_ex_i),

        .rd_addr_ex_i     (rd_addr_ex_i),
        .rd_addr_mem_i    (rd_addr_mem_i),
        .rd_addr_wb_i     (rd_addr_wb_i),

        .wb_ctrl_ex_i     (wb_ctrl_ex_i),
        .wb_ctrl_mem_i    (wb_ctrl_mem_i),
        .wb_ctrl_wb_i     (wb_ctrl_wb_i),

        .branch_id_i      (branch_id_i),
        .jump_id_i        (jump_id_i),

        .rs1_id_dep_ex_o  (rs1_id_dep_ex),
        .rs2_id_dep_ex_o  (rs2_id_dep_ex),
        .rs1_id_dep_mem_o (rs1_id_dep_mem),
        .rs2_id_dep_mem_o (rs2_id_dep_mem),
        .rs1_id_dep_wb_o  (rs1_id_dep_wb),
        .rs2_id_dep_wb_o  (rs2_id_dep_wb),

        .rs1_ex_dep_mem_o (rs1_ex_dep_mem),
        .rs2_ex_dep_mem_o (rs2_ex_dep_mem),
        .rs1_ex_dep_wb_o  (rs1_ex_dep_wb),
        .rs2_ex_dep_wb_o  (rs2_ex_dep_wb),

        .ex_is_load_o     (ex_is_load),
        .mem_is_load_o    (mem_is_load),

        .ctrl_uses_rs1_o  (ctrl_uses_rs1),
        .ctrl_uses_rs2_o  (ctrl_uses_rs2)
    );

    // -------------------------------------------------------------------------
    // Forwarding
    // -------------------------------------------------------------------------

    hazard_forward u_forward (
        .rs1_used_id_i      (rs1_used_id_i),
        .rs2_used_id_i      (rs2_used_id_i),

        .rs1_id_dep_mem_i   (rs1_id_dep_mem),
        .rs2_id_dep_mem_i   (rs2_id_dep_mem),
        .rs1_id_dep_wb_i    (rs1_id_dep_wb),
        .rs2_id_dep_wb_i    (rs2_id_dep_wb),

        .rs1_ex_dep_mem_i   (rs1_ex_dep_mem),
        .rs2_ex_dep_mem_i   (rs2_ex_dep_mem),
        .rs1_ex_dep_wb_i    (rs1_ex_dep_wb),
        .rs2_ex_dep_wb_i    (rs2_ex_dep_wb),

        .ctrl_uses_rs1_i    (ctrl_uses_rs1),
        .ctrl_uses_rs2_i    (ctrl_uses_rs2),

        .rs1_fwd_mem_o      (rs1_fwd_mem_o),
        .rs2_fwd_mem_o      (rs2_fwd_mem_o),
        .rs1_fwd_wb_ex_o    (rs1_fwd_wb_ex_o),
        .rs2_fwd_wb_ex_o    (rs2_fwd_wb_ex_o),

        .rs1_fwd_wb_id_o    (rs1_fwd_wb_id_o),
        .rs2_fwd_wb_id_o    (rs2_fwd_wb_id_o),

        .ctrl_rs1_fwd_mem_o (ctrl_rs1_fwd_mem_o),
        .ctrl_rs2_fwd_mem_o (ctrl_rs2_fwd_mem_o),
        .ctrl_rs1_fwd_wb_o  (ctrl_rs1_fwd_wb_o),
        .ctrl_rs2_fwd_wb_o  (ctrl_rs2_fwd_wb_o)
    );

    // -------------------------------------------------------------------------
    // Stall
    // -------------------------------------------------------------------------

    hazard_stall u_stall (
        .rs1_used_id_i    (rs1_used_id_i),
        .rs2_used_id_i    (rs2_used_id_i),

        .rs1_id_dep_ex_i  (rs1_id_dep_ex),
        .rs2_id_dep_ex_i  (rs2_id_dep_ex),
        .rs1_id_dep_mem_i (rs1_id_dep_mem),
        .rs2_id_dep_mem_i (rs2_id_dep_mem),

        .ex_is_load_i     (ex_is_load),
        .mem_is_load_i    (mem_is_load),

        .ctrl_uses_rs1_i  (ctrl_uses_rs1),
        .ctrl_uses_rs2_i  (ctrl_uses_rs2),

        .stall_pipe_o     (stall_pipe_o)
    );

endmodule
