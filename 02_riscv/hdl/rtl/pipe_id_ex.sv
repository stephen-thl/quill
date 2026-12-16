`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// pipe_id_ex: ID/EX pipeline register
// -----------------------------------------------------------------------------

module pipe_id_ex (
    // Clock and reset
    input  logic                                clk_i,
    input  logic                                rst_ni,

    // Pipeline control
    input  logic                                stall_pipe_i,

    // Execute control inputs
    input  ctrl_pkg::ex_ctrl_t                  ex_ctrl_id_i,

    // Memory control inputs
    input  ctrl_pkg::mem_ctrl_t                 mem_ctrl_id_i,

    // Write-back control inputs
    input  ctrl_pkg::wb_ctrl_t                  wb_ctrl_id_i,

    // Data inputs
    input  logic [core_pkg::DATA_WIDTH-1:0]     pc_id_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     rs1_data_id_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     rs2_data_id_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     imm_id_i,

    // Register address inputs
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs1_addr_id_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs2_addr_id_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_id_i,

    // Forwarding inputs
    input  logic                                rs1_fwd_wb_i,
    input  logic                                rs2_fwd_wb_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     wb_data_i,

    // Commit-port tracking inputs
    input  logic                                valid_id_i,
    input  logic [isa_pkg::INSTR_WIDTH-1:0]     instr_id_i,

    // Execute control outputs
    output ctrl_pkg::ex_ctrl_t                  ex_ctrl_ex_o,

    // Memory control outputs
    output ctrl_pkg::mem_ctrl_t                 mem_ctrl_ex_o,

    // Write-back control outputs
    output ctrl_pkg::wb_ctrl_t                  wb_ctrl_ex_o,

    // Data outputs
    output logic [core_pkg::DATA_WIDTH-1:0]     pc_ex_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     rs1_data_ex_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     rs2_data_ex_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     imm_ex_o,

    // Register address outputs
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs1_addr_ex_o,
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs2_addr_ex_o,
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_ex_o,

    // Forwarding outputs
    output logic                                rs1_fwd_wb_ex_o,
    output logic                                rs2_fwd_wb_ex_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     wb_data_ex_o,

    // Commit-port tracking outputs
    output logic                                valid_ex_o,
    output logic [isa_pkg::INSTR_WIDTH-1:0]     instr_ex_o
);

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // ID/EX pipeline register
    // -------------------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            // Execute control
            ex_ctrl_ex_o <= '0;

            // Memory control
            mem_ctrl_ex_o.mem_rw     <= RW_READ;
            mem_ctrl_ex_o.mem_size   <= MEM_WORD;
            mem_ctrl_ex_o.load_sign  <= LOAD_SIGNED;

            // Write-back control
            wb_ctrl_ex_o <= '0;

            // Data path
            pc_ex_o       <= '0;
            rs1_data_ex_o <= '0;
            rs2_data_ex_o <= '0;
            imm_ex_o      <= '0;

            // Register addresses
            rs1_addr_ex_o <= '0;
            rs2_addr_ex_o <= '0;
            rd_addr_ex_o  <= '0;

            // Forwarding
            rs1_fwd_wb_ex_o <= 1'b0;
            rs2_fwd_wb_ex_o <= 1'b0;
            wb_data_ex_o    <= '0;

            // Commit-port tracking
            valid_ex_o <= 1'b0;
            instr_ex_o <= NOP_INSTR;
        end
        else begin
            // -----------------------------------------------------------------
            // Pipeline stall / bubble insertion
            // -----------------------------------------------------------------
            //
            // A data hazard does not freeze the entire ID/EX register.
            // Instead, side-effecting MEM/WB controls are neutralized so the
            // EX stage receives a bubble while the datapath continues forward.
            //

            if (stall_pipe_i) begin
                // Memory control bubble
                mem_ctrl_ex_o.mem_rw     <= RW_READ;
                mem_ctrl_ex_o.mem_size   <= MEM_WORD;
                mem_ctrl_ex_o.load_sign  <= LOAD_SIGNED;

                // Write-back control bubble
                wb_ctrl_ex_o <= '0;

                // The bubble does not retire
                valid_ex_o <= 1'b0;
            end
            else begin
                mem_ctrl_ex_o <= mem_ctrl_id_i;
                wb_ctrl_ex_o  <= wb_ctrl_id_i;

                valid_ex_o <= valid_id_i;
            end

            // Execute control
            ex_ctrl_ex_o <= ex_ctrl_id_i;

            // Data path
            pc_ex_o       <= pc_id_i;
            rs1_data_ex_o <= rs1_data_id_i;
            rs2_data_ex_o <= rs2_data_id_i;
            imm_ex_o      <= imm_id_i;

            // Register addresses
            rs1_addr_ex_o <= rs1_addr_id_i;
            rs2_addr_ex_o <= rs2_addr_id_i;
            rd_addr_ex_o  <= rd_addr_id_i;

            // WB-to-EX forwarding information
            rs1_fwd_wb_ex_o <= rs1_fwd_wb_i;
            rs2_fwd_wb_ex_o <= rs2_fwd_wb_i;
            wb_data_ex_o    <= wb_data_i;

            // Commit-port tracking (instruction word only; valid is above)
            instr_ex_o <= instr_id_i;
        end
    end

endmodule
