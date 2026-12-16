`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// memory: byte-addressable memory with sized, signed / unsigned access
// -----------------------------------------------------------------------------

module memory #(
    parameter int unsigned                     WORDS,
    parameter logic [core_pkg::DATA_WIDTH-1:0] BASE_ADDR
) (
    // Clock
    input  logic                            clk_i,

    // Memory interface
    input  logic                            write_en_i,
    input  ctrl_pkg::mem_size_t             size_i,
    input  ctrl_pkg::load_sign_t            load_sign_i,
    input  logic [core_pkg::DATA_WIDTH-1:0] addr_i,
    input  logic [core_pkg::DATA_WIDTH-1:0] wdata_i,

    output logic [core_pkg::DATA_WIDTH-1:0] rdata_o,
    output logic                            access_fault_o
);

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // Local parameters
    // -------------------------------------------------------------------------

    localparam int unsigned ADDR_WIDTH        = $clog2(WORDS);
    localparam int unsigned BYTE_OFFSET_WIDTH = $clog2(WORD_BYTES);

    // -------------------------------------------------------------------------
    // Memory
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] mem [0:WORDS-1];

    // -------------------------------------------------------------------------
    // Internal signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] addr_offset;
    logic [ADDR_WIDTH-1:0] word_index;
    logic [BYTE_OFFSET_WIDTH-1:0] byte_offset;

    logic valid_addr;
    logic aligned_addr;

    logic [DATA_WIDTH-1:0] current_value;
    logic [DATA_WIDTH-1:0] write_value;

    logic [DATA_WIDTH-1:0]     shifted_value;
    logic [BYTE_WIDTH-1:0]     read_byte;
    logic [2*BYTE_WIDTH-1:0]   read_half;

    // -------------------------------------------------------------------------
    // Address decode
    // -------------------------------------------------------------------------

    // External address is byte address, internal storage is 32-bit word array.
    // Little-endian lane organization
    // 31              24 23              16 15               8 7                0
    // +-----------------+------------------+------------------+------------------+
    // |     byte 3      |      byte 2      |      byte 1      |      byte 0      |
    // +-----------------+------------------+------------------+------------------+
    //       addr+3             addr+2             addr+1             addr+0

    // Convert an external byte address into an internal word index and lane.
    assign addr_offset = addr_i - BASE_ADDR;

    assign word_index =
        ADDR_WIDTH'(addr_offset >> BYTE_OFFSET_WIDTH);

    assign byte_offset =
        addr_offset[BYTE_OFFSET_WIDTH-1:0];

    assign valid_addr =
        (addr_i >= BASE_ADDR) &&
        (addr_i < BASE_ADDR + DATA_WIDTH'(WORDS * WORD_BYTES));

    // -------------------------------------------------------------------------
    // Alignment check
    // -------------------------------------------------------------------------

    // RV32I natural alignment:
    //   byte     : any byte address
    //   halfword : address[0] == 0
    //   word     : address[1:0] == 00

    // Byte:       Halfword:   Word:
    // 0x1000 ok   0x1000 ok   0x1000 ok
    // 0x1001 ok   0x1001 --   0x1001 --
    // 0x1002 ok   0x1002 ok   0x1002 --
    // 0x1003 ok   0x1003 --   0x1003 --

    always_comb begin

        unique case (size_i)

            MEM_BYTE:
                aligned_addr = 1'b1;

            MEM_HALF:
                aligned_addr = !byte_offset[0];

            MEM_WORD:
                aligned_addr = (byte_offset == '0);

            default:
                aligned_addr = 1'b0;

        endcase

    end

    assign access_fault_o =
        !valid_addr || !aligned_addr;

    assign current_value =
        valid_addr ? mem[word_index] : '0;

    // -------------------------------------------------------------------------
    // Read lane selection
    // -------------------------------------------------------------------------

    // Shift the addressed lane down to bit 0. Unlike an indexed part-select,
    // this never reaches past bit 31 (a halfword at byte offset 3 would).
    assign shifted_value =
        current_value >> (byte_offset * BYTE_WIDTH);

    assign read_byte = shifted_value[BYTE_WIDTH-1:0];
    assign read_half = shifted_value[2*BYTE_WIDTH-1:0];

    // -------------------------------------------------------------------------
    // Read data formatting
    // -------------------------------------------------------------------------

    always_comb begin

        rdata_o = '0;

        if (!access_fault_o) begin

            unique case (size_i)

                MEM_BYTE: begin
                    if (load_sign_i == LOAD_SIGNED) begin
                        rdata_o = {
                            {(DATA_WIDTH-BYTE_WIDTH){read_byte[BYTE_WIDTH-1]}},
                            read_byte
                        };
                    end
                    else begin
                        rdata_o = DATA_WIDTH'(read_byte);
                    end
                end

                MEM_HALF: begin
                    if (load_sign_i == LOAD_SIGNED) begin
                        rdata_o = {
                            {(DATA_WIDTH-2*BYTE_WIDTH){read_half[2*BYTE_WIDTH-1]}},
                            read_half
                        };
                    end
                    else begin
                        rdata_o = DATA_WIDTH'(read_half);
                    end
                end

                MEM_WORD: begin
                    rdata_o = current_value;
                end

                default: begin
                    rdata_o = '0;
                end

            endcase

        end

    end

    // -------------------------------------------------------------------------
    // Write data generation
    // -------------------------------------------------------------------------

    // Stores update only the addressed byte/halfword lane or the entire word.
    always_comb begin

        write_value = current_value;

        if (!access_fault_o) begin

            unique case (size_i)

                MEM_BYTE:
                    write_value[
                        byte_offset * BYTE_WIDTH
                        +: BYTE_WIDTH
                    ] = wdata_i[BYTE_WIDTH-1:0];

                MEM_HALF:
                    write_value[
                        byte_offset * BYTE_WIDTH
                        +: 2*BYTE_WIDTH
                    ] = wdata_i[2*BYTE_WIDTH-1:0];

                MEM_WORD:
                    write_value = wdata_i;

                default:
                    write_value = current_value;

            endcase

        end

    end

    // -------------------------------------------------------------------------
    // Memory write
    // -------------------------------------------------------------------------

    // The array has no reset, like a real SRAM. Clearing it on reset would
    // turn it into WORDS x 32 resettable flip-flops and would also wipe a
    // program preloaded with $readmemh. Testbenches initialize it instead.
    always_ff @(posedge clk_i) begin
        if (write_en_i && !access_fault_o) begin
            mem[word_index] <= write_value;
        end
    end

endmodule
