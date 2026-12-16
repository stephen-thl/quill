`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// ctrl_pkg: control-signal types and structs for each pipeline stage
// -----------------------------------------------------------------------------

package ctrl_pkg;

    import core_pkg::*;
    import alu_pkg::*;

    // -------------------------------------------------------------------------
    // Execute-stage control
    // -------------------------------------------------------------------------

    // ADD:        ADDI:       AUIPC:      LUI:
    // A = rs1     A = rs1     A = PC      A = ZERO
    // B = rs2     B = imm     B = imm     B = imm

    typedef enum logic [1:0] {
        ALU_SRC_RS1,
        ALU_SRC_PC,
        ALU_SRC_ZERO
    } alu_src_a_t;

    typedef enum logic {
        ALU_SRC_RS2,
        ALU_SRC_IMM
    } alu_src_b_t;

    typedef enum logic [2:0] {
        IMM_NONE,
        IMM_I,      // ADDI, LW, JALR
        IMM_S,      // SW
        IMM_B,      // BEQ
        IMM_U,      // LUI, AUIPC
        IMM_J       // JAL
    } imm_sel_t;

    // -------------------------------------------------------------------------
    // Control-flow selection
    // -------------------------------------------------------------------------

    typedef enum logic [2:0] {
        BR_NONE,
        BR_EQ,
        BR_NE,
        BR_LT,      // signed compare
        BR_GE,      // signed compare
        BR_LTU,     // unsigned compare
        BR_GEU      // unsigned compare
    } branch_t;

    typedef enum logic [1:0] {
        JUMP_NONE,
        JUMP_JAL,
        JUMP_JALR
    } jump_t;

    // -------------------------------------------------------------------------
    // Memory control
    // -------------------------------------------------------------------------

    typedef enum logic [1:0] {
        MEM_BYTE,       // LB, LBU
        MEM_HALF,       // LH, LHU
        MEM_WORD        // LW
    } mem_size_t;

    typedef enum logic {
        LOAD_SIGNED,    // LB, LH
        LOAD_UNSIGNED   // LBU, LHU
    } load_sign_t;

    // -------------------------------------------------------------------------
    // Write-back selection
    // -------------------------------------------------------------------------

    typedef enum logic [1:0] {
        WB_ALU,         // ADD, ADDI, LUI, AUIPC
        WB_MEM,         // LB, LH, LW, LBU, LHU
        WB_PC_PLUS4     // JAL, JALR
    } wb_sel_t;

    // -------------------------------------------------------------------------
    // Pipeline control bundles
    // -------------------------------------------------------------------------

    typedef struct packed {
        alu_op_t    alu_op;
        alu_src_a_t alu_src_a;
        alu_src_b_t alu_src_b;
    } ex_ctrl_t;

    typedef struct packed {
        rw_mode_t   mem_rw;
        mem_size_t  mem_size;
        load_sign_t load_sign;
    } mem_ctrl_t;

    typedef struct packed {
        logic    reg_write;
        wb_sel_t wb_sel;
    } wb_ctrl_t;

endpackage
