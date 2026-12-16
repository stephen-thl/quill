`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// branch_comp: branch comparator (ID stage)
// -----------------------------------------------------------------------------

module branch_comp (
    input  logic [core_pkg::DATA_WIDTH-1:0] rs1_data_i,
    input  logic [core_pkg::DATA_WIDTH-1:0] rs2_data_i,
    input  ctrl_pkg::branch_t               branch_i,

    output logic                            branch_taken_o
);

    import ctrl_pkg::*;

    always_comb begin

        unique case (branch_i)

            BR_EQ:
                branch_taken_o =
                    (rs1_data_i == rs2_data_i);

            BR_NE:
                branch_taken_o =
                    (rs1_data_i != rs2_data_i);

            BR_LT:
                branch_taken_o =
                    ($signed(rs1_data_i) < $signed(rs2_data_i));

            BR_GE:
                branch_taken_o =
                    ($signed(rs1_data_i) >= $signed(rs2_data_i));

            BR_LTU:
                branch_taken_o =
                    (rs1_data_i < rs2_data_i);

            BR_GEU:
                branch_taken_o =
                    (rs1_data_i >= rs2_data_i);

            default:
                branch_taken_o = 1'b0;

        endcase

    end

endmodule
