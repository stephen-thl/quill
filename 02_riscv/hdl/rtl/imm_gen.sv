`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// imm_gen: immediate generator
// -----------------------------------------------------------------------------

module imm_gen (
    input  logic [core_pkg::DATA_WIDTH-1:0] instr_i,
    input  ctrl_pkg::imm_sel_t              imm_sel_i,

    output logic [core_pkg::DATA_WIDTH-1:0] imm_o
);

    import core_pkg::*;
    import ctrl_pkg::*;

    always_comb begin

        unique case (imm_sel_i)

            IMM_I: begin
                imm_o = {
                    {20{instr_i[31]}},
                    instr_i[31:20]
                };
            end

            IMM_S: begin
                imm_o = {
                    {20{instr_i[31]}},
                    instr_i[31:25],
                    instr_i[11:7]
                };
            end

            IMM_B: begin
                imm_o = {
                    {19{instr_i[31]}},
                    instr_i[31],
                    instr_i[7],
                    instr_i[30:25],
                    instr_i[11:8],
                    1'b0
                };
            end

            IMM_U: begin
                imm_o = {
                    instr_i[31:12],
                    12'b0
                };
            end

            IMM_J: begin
                imm_o = {
                    {11{instr_i[31]}},
                    instr_i[31],
                    instr_i[19:12],
                    instr_i[20],
                    instr_i[30:21],
                    1'b0
                };
            end

            default: begin
                imm_o = '0;
            end

        endcase

    end

endmodule
