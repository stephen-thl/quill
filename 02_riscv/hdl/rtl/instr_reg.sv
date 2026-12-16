`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// instr_reg: IF/ID instruction register
// -----------------------------------------------------------------------------

module instr_reg (
    // Clock and reset
    input  logic                            clk_i,
    input  logic                            rst_ni,

    // Pipeline / fetch control
    input  logic                            instr_en_i,
    input  logic                            flush_i,

    // Fetch inputs
    input  logic [isa_pkg::INSTR_WIDTH-1:0] mem_data_i,
    input  logic [core_pkg::DATA_WIDTH-1:0] pc_i,

    // ID-stage outputs
    output logic [isa_pkg::INSTR_WIDTH-1:0] instr_o,
    output logic [core_pkg::DATA_WIDTH-1:0] pc_o
);

    import core_pkg::*;
    import isa_pkg::*;

    // -------------------------------------------------------------------------
    // IF/ID instruction register
    // -------------------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            instr_o <= NOP_INSTR;
            pc_o    <= '0;
        end
        else if (flush_i) begin
            instr_o <= NOP_INSTR;
        end
        else if (instr_en_i) begin
            instr_o <= mem_data_i;
            pc_o    <= pc_i;
        end
    end

endmodule
