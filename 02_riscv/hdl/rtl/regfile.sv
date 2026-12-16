`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// regfile: 32 x 32-bit register file
// -----------------------------------------------------------------------------

module regfile (
    // Clock and reset
    input  logic                                clk_i,
    input  logic                                rst_ni,

    // Read ports
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs1_addr_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rs2_addr_i,

    output logic [core_pkg::DATA_WIDTH-1:0]     rs1_data_o,
    output logic [core_pkg::DATA_WIDTH-1:0]     rs2_data_o,

    // Write port
    input  logic                                write_en_i,
    input  logic [isa_pkg::REG_ADDR_WIDTH-1:0]  rd_addr_i,
    input  logic [core_pkg::DATA_WIDTH-1:0]     rd_data_i
);

    import core_pkg::*;
    import isa_pkg::*;

    // -------------------------------------------------------------------------
    // Register storage
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] regs [0:REG_COUNT-1];

    // -------------------------------------------------------------------------
    // Asynchronous read
    // -------------------------------------------------------------------------

    assign rs1_data_o =
        (rs1_addr_i == REG_ZERO_ADDR) ? '0 : regs[rs1_addr_i];

    assign rs2_data_o =
        (rs2_addr_i == REG_ZERO_ADDR) ? '0 : regs[rs2_addr_i];

    // -------------------------------------------------------------------------
    // Synchronous write / asynchronous active-low reset
    // -------------------------------------------------------------------------

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < REG_COUNT; i++) begin
                regs[i] <= '0;
            end
        end
        else begin
            if (write_en_i && (rd_addr_i != REG_ZERO_ADDR)) begin
                regs[rd_addr_i] <= rd_data_i;
            end
        end
    end

endmodule
