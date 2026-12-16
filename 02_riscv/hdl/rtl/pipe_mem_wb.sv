`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// pipe_mem_wb: MEM/WB pipeline register
// -----------------------------------------------------------------------------

module pipe_mem_wb (
    // Clock and reset
    input  logic                                clk_i,
    input  logic                                rst_ni,

    // Write-back control input
    input  ctrl_pkg::wb_ctrl_t                  wb_ctrl_mem_i,

    // Write-back data inputs
    input  logic [core_pkg::DATA_WIDTH-1:0]     alu_result_mem_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     mem_data_mem_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     pc_plus_4_mem_i,

    // Destination register input
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_mem_i,

    // Commit-port tracking inputs
    input  logic                                valid_mem_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     pc_mem_i,
    input  logic [isa_pkg::INSTR_WIDTH-1:0]     instr_mem_i,
    input  ctrl_pkg::mem_ctrl_t                 mem_ctrl_mem_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     store_data_mem_i,

    // Write-back control output
    output ctrl_pkg::wb_ctrl_t                  wb_ctrl_wb_o,

    // Write-back data outputs
    output logic [core_pkg::DATA_WIDTH-1:0]     alu_result_wb_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     mem_data_wb_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     pc_plus_4_wb_o,

    // Destination register output
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_wb_o,

    // Commit-port tracking outputs
    output logic                                valid_wb_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     pc_wb_o,
    output logic [isa_pkg::INSTR_WIDTH-1:0]     instr_wb_o,
    output ctrl_pkg::mem_ctrl_t                 mem_ctrl_wb_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     store_data_wb_o
);

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // MEM/WB pipeline register
    // -------------------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            // Write-back control
            wb_ctrl_wb_o <= '0;

            // Write-back data
            alu_result_wb_o <= '0;
            mem_data_wb_o   <= '0;
            pc_plus_4_wb_o  <= '0;

            // Destination register
            rd_addr_wb_o <= '0;

            // Commit-port tracking
            valid_wb_o               <= 1'b0;
            pc_wb_o                  <= '0;
            instr_wb_o               <= NOP_INSTR;
            mem_ctrl_wb_o.mem_rw     <= RW_READ;
            mem_ctrl_wb_o.mem_size   <= MEM_WORD;
            mem_ctrl_wb_o.load_sign  <= LOAD_SIGNED;
            store_data_wb_o          <= '0;
        end
        else begin
            // Write-back control
            wb_ctrl_wb_o <= wb_ctrl_mem_i;

            // Write-back data
            alu_result_wb_o <= alu_result_mem_i;
            mem_data_wb_o   <= mem_data_mem_i;
            pc_plus_4_wb_o  <= pc_plus_4_mem_i;

            // Destination register
            rd_addr_wb_o <= rd_addr_mem_i;

            // Commit-port tracking
            valid_wb_o      <= valid_mem_i;
            pc_wb_o         <= pc_mem_i;
            instr_wb_o      <= instr_mem_i;
            mem_ctrl_wb_o   <= mem_ctrl_mem_i;
            store_data_wb_o <= store_data_mem_i;
        end
    end

endmodule
