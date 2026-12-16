`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// alu: RV32I ALU
// -----------------------------------------------------------------------------

module alu (
    input  logic [core_pkg::DATA_WIDTH-1:0] operand_a_i,
    input  logic [core_pkg::DATA_WIDTH-1:0] operand_b_i,
    input  alu_pkg::alu_op_t                alu_op_i,

    output logic [core_pkg::DATA_WIDTH-1:0] result_o
);

    import core_pkg::*;
    import alu_pkg::*;

    always_comb begin

        unique case (alu_op_i)

            ALU_ADD:
                result_o = operand_a_i + operand_b_i;

            ALU_SUB:
                result_o = operand_a_i - operand_b_i;

            ALU_SLL:
                result_o = operand_a_i << operand_b_i[4:0];

            ALU_SLT:
                result_o = DATA_WIDTH'(
                    $signed(operand_a_i) < $signed(operand_b_i)
                );

            ALU_SLTU:
                result_o = DATA_WIDTH'(
                    operand_a_i < operand_b_i
                );

            ALU_XOR:
                result_o = operand_a_i ^ operand_b_i;

            ALU_SRL:
                result_o = operand_a_i >> operand_b_i[4:0];

            ALU_SRA:
                result_o = $signed(operand_a_i) >>> operand_b_i[4:0];

            ALU_OR:
                result_o = operand_a_i | operand_b_i;

            ALU_AND:
                result_o = operand_a_i & operand_b_i;

            default:
                result_o = '0;

        endcase

    end

endmodule
