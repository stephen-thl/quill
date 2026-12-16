`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// hazard_dependency: register dependencies between pipeline stages
// -----------------------------------------------------------------------------

module hazard_dependency (
    // ID-stage source register addresses
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs1_addr_id_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs2_addr_id_i,

    // EX-stage source register addresses
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs1_addr_ex_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs2_addr_ex_i,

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

    // ID-stage consumer depends on producer in EX / MEM / WB
    output logic                               rs1_id_dep_ex_o,
    output logic                               rs2_id_dep_ex_o,
    output logic                               rs1_id_dep_mem_o,
    output logic                               rs2_id_dep_mem_o,
    output logic                               rs1_id_dep_wb_o,
    output logic                               rs2_id_dep_wb_o,

    // EX-stage consumer depends on producer in MEM / WB
    output logic                               rs1_ex_dep_mem_o,
    output logic                               rs2_ex_dep_mem_o,
    output logic                               rs1_ex_dep_wb_o,
    output logic                               rs2_ex_dep_wb_o,

    // Producer classification: load data only exists after MEM
    output logic                               ex_is_load_o,
    output logic                               mem_is_load_o,

    // Consumer classification: sources read in ID by branch / JALR
    output logic                               ctrl_uses_rs1_o,
    output logic                               ctrl_uses_rs2_o
);

    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // Producers
    // -------------------------------------------------------------------------

    // x0 is hard-wired to zero, so writes to it never create a dependency.
    logic ex_writes;
    logic mem_writes;
    logic wb_writes;

    assign ex_writes =
        wb_ctrl_ex_i.reg_write &&
        (rd_addr_ex_i != REG_ZERO_ADDR);

    assign mem_writes =
        wb_ctrl_mem_i.reg_write &&
        (rd_addr_mem_i != REG_ZERO_ADDR);

    assign wb_writes =
        wb_ctrl_wb_i.reg_write &&
        (rd_addr_wb_i != REG_ZERO_ADDR);

    assign ex_is_load_o =
        wb_ctrl_ex_i.reg_write &&
        (wb_ctrl_ex_i.wb_sel == WB_MEM);

    assign mem_is_load_o =
        wb_ctrl_mem_i.reg_write &&
        (wb_ctrl_mem_i.wb_sel == WB_MEM);

    // -------------------------------------------------------------------------
    // ID-stage consumers
    // -------------------------------------------------------------------------

    assign rs1_id_dep_ex_o  = ex_writes  && (rd_addr_ex_i  == rs1_addr_id_i);
    assign rs2_id_dep_ex_o  = ex_writes  && (rd_addr_ex_i  == rs2_addr_id_i);

    assign rs1_id_dep_mem_o = mem_writes && (rd_addr_mem_i == rs1_addr_id_i);
    assign rs2_id_dep_mem_o = mem_writes && (rd_addr_mem_i == rs2_addr_id_i);

    assign rs1_id_dep_wb_o  = wb_writes  && (rd_addr_wb_i  == rs1_addr_id_i);
    assign rs2_id_dep_wb_o  = wb_writes  && (rd_addr_wb_i  == rs2_addr_id_i);

    // -------------------------------------------------------------------------
    // EX-stage consumers
    // -------------------------------------------------------------------------

    assign rs1_ex_dep_mem_o = mem_writes && (rd_addr_mem_i == rs1_addr_ex_i);
    assign rs2_ex_dep_mem_o = mem_writes && (rd_addr_mem_i == rs2_addr_ex_i);

    assign rs1_ex_dep_wb_o  = wb_writes  && (rd_addr_wb_i  == rs1_addr_ex_i);
    assign rs2_ex_dep_wb_o  = wb_writes  && (rd_addr_wb_i  == rs2_addr_ex_i);

    // -------------------------------------------------------------------------
    // Control-flow consumers in ID
    // -------------------------------------------------------------------------

    // Branches compare rs1 and rs2 in ID. JALR adds rs1 to the immediate in ID.
    assign ctrl_uses_rs1_o =
        (branch_id_i != BR_NONE) ||
        (jump_id_i   == JUMP_JALR);

    assign ctrl_uses_rs2_o =
        (branch_id_i != BR_NONE);

endmodule
