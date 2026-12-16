`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// pipe_ex_mem: EX/MEM pipeline register
// -----------------------------------------------------------------------------

module pipe_ex_mem (
    // Clock and reset
    input  logic                                clk_i,
    input  logic                                rst_ni,

    // Memory control input
    input  ctrl_pkg::mem_ctrl_t                 mem_ctrl_ex_i,

    // Write-back control input
    input  ctrl_pkg::wb_ctrl_t                  wb_ctrl_ex_i,

    // Data inputs
    input  logic [core_pkg::DATA_WIDTH-1:0]     alu_result_ex_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     store_data_ex_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     pc_plus_4_ex_i,

    // Destination register input
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_ex_i,

    // Commit-port tracking inputs
    input  logic                                valid_ex_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     pc_ex_i,
    input  logic [isa_pkg::INSTR_WIDTH-1:0]     instr_ex_i,

    // Memory control output
    output ctrl_pkg::mem_ctrl_t                 mem_ctrl_mem_o,

    // Write-back control output
    output ctrl_pkg::wb_ctrl_t                  wb_ctrl_mem_o,

    // Data outputs
    output logic [core_pkg::DATA_WIDTH-1:0]     alu_result_mem_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     store_data_mem_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     pc_plus_4_mem_o,

    // Destination register output
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_mem_o,

    // Commit-port tracking outputs
    output logic                                valid_mem_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     pc_mem_o,
    output logic [isa_pkg::INSTR_WIDTH-1:0]     instr_mem_o
);

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // EX/MEM pipeline register
    // -------------------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            // Memory control
            mem_ctrl_mem_o.mem_rw    <= RW_READ;
            mem_ctrl_mem_o.mem_size  <= MEM_WORD;
            mem_ctrl_mem_o.load_sign <= LOAD_SIGNED;

            // Write-back control
            wb_ctrl_mem_o <= '0;

            // Data
            alu_result_mem_o <= '0;
            store_data_mem_o <= '0;
            pc_plus_4_mem_o  <= '0;

            // Destination register
            rd_addr_mem_o <= '0;

            // Commit-port tracking
            valid_mem_o <= 1'b0;
            pc_mem_o    <= '0;
            instr_mem_o <= NOP_INSTR;
        end
        else begin
            // Memory control
            mem_ctrl_mem_o <= mem_ctrl_ex_i;

            // Write-back control
            wb_ctrl_mem_o <= wb_ctrl_ex_i;

            // Data
            alu_result_mem_o <= alu_result_ex_i;
            store_data_mem_o <= store_data_ex_i;
            pc_plus_4_mem_o  <= pc_plus_4_ex_i;

            // Destination register
            rd_addr_mem_o <= rd_addr_ex_i;

            // Commit-port tracking
            valid_mem_o <= valid_ex_i;
            pc_mem_o    <= pc_ex_i;
            instr_mem_o <= instr_ex_i;
        end
    end

endmodule
