`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// cpu: RV32I CPU: core plus instruction and data memories
// -----------------------------------------------------------------------------
// Top-level RV32I CPU: five-stage pipeline core plus separate instruction and
// data memories (Harvard organization).
//
//   I-MEM: I_MEM_WORDS words at I_MEM_BASE_ADDR (read-only from the core)
//   D-MEM: D_MEM_WORDS words at D_MEM_BASE_ADDR
//
// Memory contents are not cleared by reset. A testbench loads them, for
// example with $readmemh into u_i_memory.mem and u_d_memory.mem.
// -----------------------------------------------------------------------------

module cpu (
    input  logic clk_i,
    input  logic rst_ni,

    output logic system_trap_o,
    output logic exception_o,

    // Commit (retire) port, passed through from the core (see core.sv)
    output logic                               commit_valid_o,
    output logic [core_pkg::DATA_WIDTH-1:0]    commit_pc_o,
    output logic [isa_pkg::INSTR_WIDTH-1:0]    commit_instr_o,
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0] commit_rd_addr_o,
    output logic [core_pkg::DATA_WIDTH-1:0]    commit_rd_wdata_o,
    output logic                               commit_load_o,
    output logic                               commit_store_o,
    output ctrl_pkg::mem_size_t                commit_mem_size_o,
    output logic [core_pkg::DATA_WIDTH-1:0]    commit_mem_addr_o,
    output logic [core_pkg::DATA_WIDTH-1:0]    commit_mem_wdata_o,
    output logic                               commit_trap_o
);

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // Core <-> memory signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0]  imem_addr;
    logic [INSTR_WIDTH-1:0] imem_rdata;
    logic                   imem_fault;

    logic                   dmem_write_en;
    mem_size_t              dmem_size;
    load_sign_t             dmem_load_sign;
    logic [DATA_WIDTH-1:0]  dmem_addr;
    logic [DATA_WIDTH-1:0]  dmem_wdata;
    logic [DATA_WIDTH-1:0]  dmem_rdata;
    logic                   dmem_fault;

    // -------------------------------------------------------------------------
    // Pipeline core
    // -------------------------------------------------------------------------

    core u_core (
        .clk_i            (clk_i),
        .rst_ni           (rst_ni),

        .imem_addr_o      (imem_addr),
        .imem_rdata_i     (imem_rdata),
        .imem_fault_i     (imem_fault),

        .dmem_write_en_o  (dmem_write_en),
        .dmem_size_o      (dmem_size),
        .dmem_load_sign_o (dmem_load_sign),
        .dmem_addr_o      (dmem_addr),
        .dmem_wdata_o     (dmem_wdata),
        .dmem_rdata_i     (dmem_rdata),
        .dmem_fault_i     (dmem_fault),

        .system_trap_o    (system_trap_o),
        .exception_o      (exception_o),

        .commit_valid_o     (commit_valid_o),
        .commit_pc_o        (commit_pc_o),
        .commit_instr_o     (commit_instr_o),
        .commit_rd_addr_o   (commit_rd_addr_o),
        .commit_rd_wdata_o  (commit_rd_wdata_o),
        .commit_load_o      (commit_load_o),
        .commit_store_o     (commit_store_o),
        .commit_mem_size_o  (commit_mem_size_o),
        .commit_mem_addr_o  (commit_mem_addr_o),
        .commit_mem_wdata_o (commit_mem_wdata_o),
        .commit_trap_o      (commit_trap_o)
    );

    // -------------------------------------------------------------------------
    // Instruction memory
    // -------------------------------------------------------------------------

    memory #(
        .WORDS     (I_MEM_WORDS),
        .BASE_ADDR (I_MEM_BASE_ADDR)
    ) u_i_memory (
        .clk_i          (clk_i),

        .write_en_i     (1'b0),
        .size_i         (MEM_WORD),
        .load_sign_i    (LOAD_UNSIGNED),

        .addr_i         (imem_addr),
        .wdata_i        ('0),

        .rdata_o        (imem_rdata),
        .access_fault_o (imem_fault)
    );

    // -------------------------------------------------------------------------
    // Data memory
    // -------------------------------------------------------------------------

    memory #(
        .WORDS     (D_MEM_WORDS),
        .BASE_ADDR (D_MEM_BASE_ADDR)
    ) u_d_memory (
        .clk_i          (clk_i),

        .write_en_i     (dmem_write_en),
        .size_i         (dmem_size),
        .load_sign_i    (dmem_load_sign),

        .addr_i         (dmem_addr),
        .wdata_i        (dmem_wdata),

        .rdata_o        (dmem_rdata),
        .access_fault_o (dmem_fault)
    );

endmodule
