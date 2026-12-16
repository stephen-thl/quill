`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// isa_pkg: RV32I instruction formats, opcodes and encodings
// -----------------------------------------------------------------------------

package isa_pkg;

    import core_pkg::*;

    // -------------------------------------------------------------------------
    // Instruction format
    // -------------------------------------------------------------------------

    parameter int unsigned INSTR_WIDTH    = 32;
    parameter int unsigned OPCODE_WIDTH   = 7;
    parameter int unsigned FUNCT3_WIDTH   = 3;
    parameter int unsigned FUNCT7_WIDTH   = 7;
    parameter int unsigned REG_COUNT      = 32;
    parameter int unsigned REG_ADDR_WIDTH = 5;

    // -------------------------------------------------------------------------
    // Data organization
    // -------------------------------------------------------------------------

    parameter int unsigned BYTE_WIDTH    = 8;
    parameter int unsigned BYTE_EN_WIDTH = DATA_WIDTH / BYTE_WIDTH;
    parameter int unsigned WORD_BYTES    = DATA_WIDTH / BYTE_WIDTH;

    // -------------------------------------------------------------------------
    // Instruction field positions
    // -------------------------------------------------------------------------

    parameter int unsigned OPCODE_MSB = 6;
    parameter int unsigned OPCODE_LSB = 0;

    parameter int unsigned RD_MSB     = 11;
    parameter int unsigned RD_LSB     = 7;

    parameter int unsigned FUNCT3_MSB = 14;
    parameter int unsigned FUNCT3_LSB = 12;

    parameter int unsigned RS1_MSB    = 19;
    parameter int unsigned RS1_LSB    = 15;

    parameter int unsigned RS2_MSB    = 24;
    parameter int unsigned RS2_LSB    = 20;

    parameter int unsigned FUNCT7_MSB = 31;
    parameter int unsigned FUNCT7_LSB = 25;

    // -------------------------------------------------------------------------
    // Architectural register addresses
    // -------------------------------------------------------------------------

    parameter logic [REG_ADDR_WIDTH-1:0] REG_ZERO_ADDR =
        REG_ADDR_WIDTH'(0);

    // -------------------------------------------------------------------------
    // ISA constants
    // -------------------------------------------------------------------------

    // ADDI x0, x0, 0
    parameter logic [INSTR_WIDTH-1:0] NOP_INSTR =
        INSTR_WIDTH'(32'h0000_0013);

    // RV32I instructions are 4 bytes
    parameter logic [INSTR_WIDTH-1:0] PC_INCR =
        INSTR_WIDTH'(WORD_BYTES);

    // -------------------------------------------------------------------------
    // Opcode definitions
    // -------------------------------------------------------------------------

    typedef enum logic [OPCODE_WIDTH-1:0] {
        OPCODE_LOAD     = 7'b0000011,
        OPCODE_MISC_MEM = 7'b0001111,
        OPCODE_OP_IMM   = 7'b0010011,
        OPCODE_AUIPC    = 7'b0010111,
        OPCODE_STORE    = 7'b0100011,
        OPCODE_OP       = 7'b0110011,
        OPCODE_LUI      = 7'b0110111,
        OPCODE_BRANCH   = 7'b1100011,
        OPCODE_JALR     = 7'b1100111,
        OPCODE_JAL      = 7'b1101111,
        OPCODE_SYSTEM   = 7'b1110011
    } opcode_t;

    // -------------------------------------------------------------------------
    // funct3 definitions
    // -------------------------------------------------------------------------

    typedef enum logic [FUNCT3_WIDTH-1:0] {
        FUNCT3_000 = 3'b000,
        FUNCT3_001 = 3'b001,
        FUNCT3_010 = 3'b010,
        FUNCT3_011 = 3'b011,
        FUNCT3_100 = 3'b100,
        FUNCT3_101 = 3'b101,
        FUNCT3_110 = 3'b110,
        FUNCT3_111 = 3'b111
    } funct3_t;

    // -------------------------------------------------------------------------
    // funct7 definitions
    // -------------------------------------------------------------------------

    typedef enum logic [FUNCT7_WIDTH-1:0] {
        FUNCT7_BASE = 7'b0000000,
        FUNCT7_ALT  = 7'b0100000
    } funct7_t;

    // -------------------------------------------------------------------------
    // Instruction decode definitions
    // -------------------------------------------------------------------------

    typedef enum logic [5:0] {
        // R-type arithmetic / logic
        INSTR_ADD,
        INSTR_SUB,
        INSTR_SLL,
        INSTR_SLT,
        INSTR_SLTU,
        INSTR_XOR,
        INSTR_SRL,
        INSTR_SRA,
        INSTR_OR,
        INSTR_AND,

        // I-type arithmetic / logic
        INSTR_ADDI,
        INSTR_SLTI,
        INSTR_SLTIU,
        INSTR_XORI,
        INSTR_ORI,
        INSTR_ANDI,
        INSTR_SLLI,
        INSTR_SRLI,
        INSTR_SRAI,

        // Load
        INSTR_LB,
        INSTR_LH,
        INSTR_LW,
        INSTR_LBU,
        INSTR_LHU,

        // Store
        INSTR_SB,
        INSTR_SH,
        INSTR_SW,

        // Branch
        INSTR_BEQ,
        INSTR_BNE,
        INSTR_BLT,
        INSTR_BGE,
        INSTR_BLTU,
        INSTR_BGEU,

        // Jump
        INSTR_JAL,
        INSTR_JALR,

        // Upper immediate
        INSTR_LUI,
        INSTR_AUIPC,

        // Memory ordering
        INSTR_FENCE,

        // System
        INSTR_ECALL,
        INSTR_EBREAK,

        // Invalid / unsupported instruction
        INSTR_INVALID
    } instr_code_t;

endpackage
