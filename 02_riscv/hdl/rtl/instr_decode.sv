`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// instr_decode: RV32I instruction decoder and control generation
// -----------------------------------------------------------------------------

module instr_decode (
    input  logic [isa_pkg::INSTR_WIDTH-1:0] instr_i,

    output isa_pkg::instr_code_t            instr_code_o,

    output logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs1_addr_o,
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0] rs2_addr_o,
    output logic [isa_pkg::REG_ADDR_WIDTH-1:0] rd_addr_o,

    output logic                               rs1_used_o,
    output logic                               rs2_used_o,

    output ctrl_pkg::imm_sel_t                 imm_sel_o,
    output ctrl_pkg::branch_t                  branch_o,
    output ctrl_pkg::jump_t                    jump_o,

    output ctrl_pkg::ex_ctrl_t                 ex_ctrl_o,
    output ctrl_pkg::mem_ctrl_t                mem_ctrl_o,
    output ctrl_pkg::wb_ctrl_t                 wb_ctrl_o
);

    import core_pkg::*;
    import alu_pkg::*;
    import ctrl_pkg::*;
    import isa_pkg::*;

    opcode_t opcode;
    funct3_t funct3;
    funct7_t funct7;

    // -------------------------------------------------------------------------
    // Instruction fields
    // -------------------------------------------------------------------------

    assign opcode = opcode_t'(instr_i[OPCODE_MSB:OPCODE_LSB]);
    assign funct3 = funct3_t'(instr_i[FUNCT3_MSB:FUNCT3_LSB]);
    assign funct7 = funct7_t'(instr_i[FUNCT7_MSB:FUNCT7_LSB]);

    assign rd_addr_o  = instr_i[RD_MSB:RD_LSB];
    assign rs1_addr_o = instr_i[RS1_MSB:RS1_LSB];
    assign rs2_addr_o = instr_i[RS2_MSB:RS2_LSB];

    // -------------------------------------------------------------------------
    // Instruction decode
    // -------------------------------------------------------------------------

    always_comb begin

        // ---------------------------------------------------------------------
        // Defaults
        // ---------------------------------------------------------------------

        instr_code_o = INSTR_INVALID;

        rs1_used_o = 1'b0;
        rs2_used_o = 1'b0;

        imm_sel_o = IMM_NONE;
        branch_o  = BR_NONE;
        jump_o    = JUMP_NONE;

        ex_ctrl_o.alu_op    = ALU_ADD;
        ex_ctrl_o.alu_src_a = ALU_SRC_RS1;
        ex_ctrl_o.alu_src_b = ALU_SRC_RS2;

        mem_ctrl_o.mem_rw    = RW_READ;
        mem_ctrl_o.mem_size  = MEM_WORD;
        mem_ctrl_o.load_sign = LOAD_SIGNED;

        wb_ctrl_o.reg_write = 1'b0;
        wb_ctrl_o.wb_sel    = WB_ALU;

        // ---------------------------------------------------------------------
        // Decode by opcode
        // ---------------------------------------------------------------------

        unique case (opcode)

            // -----------------------------------------------------------------
            // R-type
            // -----------------------------------------------------------------

            OPCODE_OP: begin

                rs1_used_o = 1'b1;
                rs2_used_o = 1'b1;

                wb_ctrl_o.reg_write = 1'b1;

                unique case (funct3)

                    FUNCT3_000: begin
                        unique case (funct7)
                            FUNCT7_BASE: begin
                                instr_code_o     = INSTR_ADD;
                                ex_ctrl_o.alu_op = ALU_ADD;
                            end

                            FUNCT7_ALT: begin
                                instr_code_o     = INSTR_SUB;
                                ex_ctrl_o.alu_op = ALU_SUB;
                            end

                            default: begin
                                instr_code_o        = INSTR_INVALID;
                                rs1_used_o          = 1'b0;
                                rs2_used_o          = 1'b0;
                                wb_ctrl_o.reg_write = 1'b0;
                            end
                        endcase
                    end

                    FUNCT3_001: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_SLL;
                            ex_ctrl_o.alu_op = ALU_SLL;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_010: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_SLT;
                            ex_ctrl_o.alu_op = ALU_SLT;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_011: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_SLTU;
                            ex_ctrl_o.alu_op = ALU_SLTU;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_100: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_XOR;
                            ex_ctrl_o.alu_op = ALU_XOR;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_101: begin
                        unique case (funct7)
                            FUNCT7_BASE: begin
                                instr_code_o     = INSTR_SRL;
                                ex_ctrl_o.alu_op = ALU_SRL;
                            end

                            FUNCT7_ALT: begin
                                instr_code_o     = INSTR_SRA;
                                ex_ctrl_o.alu_op = ALU_SRA;
                            end

                            default: begin
                                instr_code_o        = INSTR_INVALID;
                                rs1_used_o          = 1'b0;
                                rs2_used_o          = 1'b0;
                                wb_ctrl_o.reg_write = 1'b0;
                            end
                        endcase
                    end

                    FUNCT3_110: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_OR;
                            ex_ctrl_o.alu_op = ALU_OR;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_111: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_AND;
                            ex_ctrl_o.alu_op = ALU_AND;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            rs2_used_o          = 1'b0;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    default: begin
                        instr_code_o        = INSTR_INVALID;
                        rs1_used_o          = 1'b0;
                        rs2_used_o          = 1'b0;
                        wb_ctrl_o.reg_write = 1'b0;
                    end

                endcase
            end

            // -----------------------------------------------------------------
            // I-type ALU
            // -----------------------------------------------------------------

            OPCODE_OP_IMM: begin

                rs1_used_o = 1'b1;

                imm_sel_o = IMM_I;

                ex_ctrl_o.alu_src_b = ALU_SRC_IMM;

                wb_ctrl_o.reg_write = 1'b1;

                unique case (funct3)

                    FUNCT3_000: begin
                        instr_code_o     = INSTR_ADDI;
                        ex_ctrl_o.alu_op = ALU_ADD;
                    end

                    FUNCT3_010: begin
                        instr_code_o     = INSTR_SLTI;
                        ex_ctrl_o.alu_op = ALU_SLT;
                    end

                    FUNCT3_011: begin
                        instr_code_o     = INSTR_SLTIU;
                        ex_ctrl_o.alu_op = ALU_SLTU;
                    end

                    FUNCT3_100: begin
                        instr_code_o     = INSTR_XORI;
                        ex_ctrl_o.alu_op = ALU_XOR;
                    end

                    FUNCT3_110: begin
                        instr_code_o     = INSTR_ORI;
                        ex_ctrl_o.alu_op = ALU_OR;
                    end

                    FUNCT3_111: begin
                        instr_code_o     = INSTR_ANDI;
                        ex_ctrl_o.alu_op = ALU_AND;
                    end

                    FUNCT3_001: begin
                        if (funct7 == FUNCT7_BASE) begin
                            instr_code_o     = INSTR_SLLI;
                            ex_ctrl_o.alu_op = ALU_SLL;
                        end
                        else begin
                            instr_code_o        = INSTR_INVALID;
                            rs1_used_o          = 1'b0;
                            imm_sel_o           = IMM_NONE;
                            ex_ctrl_o.alu_src_b = ALU_SRC_RS2;
                            wb_ctrl_o.reg_write = 1'b0;
                        end
                    end

                    FUNCT3_101: begin
                        unique case (funct7)
                            FUNCT7_BASE: begin
                                instr_code_o     = INSTR_SRLI;
                                ex_ctrl_o.alu_op = ALU_SRL;
                            end

                            FUNCT7_ALT: begin
                                instr_code_o     = INSTR_SRAI;
                                ex_ctrl_o.alu_op = ALU_SRA;
                            end

                            default: begin
                                instr_code_o        = INSTR_INVALID;
                                rs1_used_o          = 1'b0;
                                imm_sel_o           = IMM_NONE;
                                ex_ctrl_o.alu_src_b = ALU_SRC_RS2;
                                wb_ctrl_o.reg_write = 1'b0;
                            end
                        endcase
                    end

                    default: begin
                        instr_code_o        = INSTR_INVALID;
                        rs1_used_o          = 1'b0;
                        imm_sel_o           = IMM_NONE;
                        ex_ctrl_o.alu_src_b = ALU_SRC_RS2;
                        wb_ctrl_o.reg_write = 1'b0;
                    end

                endcase
            end

            // -----------------------------------------------------------------
            // Load
            // -----------------------------------------------------------------

            OPCODE_LOAD: begin

                rs1_used_o = 1'b1;

                imm_sel_o = IMM_I;

                ex_ctrl_o.alu_op    = ALU_ADD;
                ex_ctrl_o.alu_src_b = ALU_SRC_IMM;

                mem_ctrl_o.mem_rw = RW_READ;

                wb_ctrl_o.reg_write = 1'b1;
                wb_ctrl_o.wb_sel    = WB_MEM;

                unique case (funct3)

                    FUNCT3_000: begin
                        instr_code_o         = INSTR_LB;
                        mem_ctrl_o.mem_size  = MEM_BYTE;
                        mem_ctrl_o.load_sign = LOAD_SIGNED;
                    end

                    FUNCT3_001: begin
                        instr_code_o         = INSTR_LH;
                        mem_ctrl_o.mem_size  = MEM_HALF;
                        mem_ctrl_o.load_sign = LOAD_SIGNED;
                    end

                    FUNCT3_010: begin
                        instr_code_o         = INSTR_LW;
                        mem_ctrl_o.mem_size  = MEM_WORD;
                        mem_ctrl_o.load_sign = LOAD_SIGNED;
                    end

                    FUNCT3_100: begin
                        instr_code_o         = INSTR_LBU;
                        mem_ctrl_o.mem_size  = MEM_BYTE;
                        mem_ctrl_o.load_sign = LOAD_UNSIGNED;
                    end

                    FUNCT3_101: begin
                        instr_code_o         = INSTR_LHU;
                        mem_ctrl_o.mem_size  = MEM_HALF;
                        mem_ctrl_o.load_sign = LOAD_UNSIGNED;
                    end

                    default: begin
                        instr_code_o        = INSTR_INVALID;
                        rs1_used_o          = 1'b0;
                        imm_sel_o           = IMM_NONE;
                        ex_ctrl_o.alu_src_b = ALU_SRC_RS2;
                        wb_ctrl_o.reg_write = 1'b0;
                        wb_ctrl_o.wb_sel    = WB_ALU;
                    end

                endcase
            end

            // -----------------------------------------------------------------
            // Store
            // -----------------------------------------------------------------

            OPCODE_STORE: begin

                rs1_used_o = 1'b1;
                rs2_used_o = 1'b1;

                imm_sel_o           = IMM_S;

                ex_ctrl_o.alu_op    = ALU_ADD;
                ex_ctrl_o.alu_src_b = ALU_SRC_IMM;

                mem_ctrl_o.mem_rw = RW_WRITE;

                unique case (funct3)

                    FUNCT3_000: begin
                        instr_code_o        = INSTR_SB;
                        mem_ctrl_o.mem_size = MEM_BYTE;
                    end

                    FUNCT3_001: begin
                        instr_code_o        = INSTR_SH;
                        mem_ctrl_o.mem_size = MEM_HALF;
                    end

                    FUNCT3_010: begin
                        instr_code_o        = INSTR_SW;
                        mem_ctrl_o.mem_size = MEM_WORD;
                    end

                    default: begin
                        instr_code_o        = INSTR_INVALID;
                        rs1_used_o          = 1'b0;
                        rs2_used_o          = 1'b0;
                        imm_sel_o           = IMM_NONE;
                        ex_ctrl_o.alu_src_b = ALU_SRC_RS2;
                        mem_ctrl_o.mem_rw   = RW_READ;
                    end

                endcase
            end

            // -----------------------------------------------------------------
            // Branch
            // -----------------------------------------------------------------

            OPCODE_BRANCH: begin

                rs1_used_o = 1'b1;
                rs2_used_o = 1'b1;

                imm_sel_o = IMM_B;

                unique case (funct3)

                    FUNCT3_000: begin
                        instr_code_o = INSTR_BEQ;
                        branch_o     = BR_EQ;
                    end

                    FUNCT3_001: begin
                        instr_code_o = INSTR_BNE;
                        branch_o     = BR_NE;
                    end

                    FUNCT3_100: begin
                        instr_code_o = INSTR_BLT;
                        branch_o     = BR_LT;
                    end

                    FUNCT3_101: begin
                        instr_code_o = INSTR_BGE;
                        branch_o     = BR_GE;
                    end

                    FUNCT3_110: begin
                        instr_code_o = INSTR_BLTU;
                        branch_o     = BR_LTU;
                    end

                    FUNCT3_111: begin
                        instr_code_o = INSTR_BGEU;
                        branch_o     = BR_GEU;
                    end

                    default: begin
                        instr_code_o = INSTR_INVALID;
                        rs1_used_o   = 1'b0;
                        rs2_used_o   = 1'b0;
                        imm_sel_o    = IMM_NONE;
                    end

                endcase
            end

            // -----------------------------------------------------------------
            // JAL
            // -----------------------------------------------------------------

            OPCODE_JAL: begin
                instr_code_o = INSTR_JAL;

                imm_sel_o = IMM_J;
                jump_o    = JUMP_JAL;

                wb_ctrl_o.reg_write = 1'b1;
                wb_ctrl_o.wb_sel    = WB_PC_PLUS4;
            end

            // -----------------------------------------------------------------
            // JALR
            // -----------------------------------------------------------------

            OPCODE_JALR: begin

                if (funct3 == FUNCT3_000) begin
                    instr_code_o = INSTR_JALR;

                    rs1_used_o = 1'b1;

                    imm_sel_o = IMM_I;
                    jump_o    = JUMP_JALR;

                    wb_ctrl_o.reg_write = 1'b1;
                    wb_ctrl_o.wb_sel    = WB_PC_PLUS4;
                end

            end

            // -----------------------------------------------------------------
            // LUI
            // -----------------------------------------------------------------

            OPCODE_LUI: begin
                instr_code_o = INSTR_LUI;

                imm_sel_o = IMM_U;

                ex_ctrl_o.alu_src_a = ALU_SRC_ZERO;
                ex_ctrl_o.alu_src_b = ALU_SRC_IMM;
                ex_ctrl_o.alu_op    = ALU_ADD;

                wb_ctrl_o.reg_write = 1'b1;
                wb_ctrl_o.wb_sel    = WB_ALU;
            end

            // -----------------------------------------------------------------
            // AUIPC
            // -----------------------------------------------------------------

            OPCODE_AUIPC: begin
                instr_code_o = INSTR_AUIPC;

                imm_sel_o = IMM_U;

                ex_ctrl_o.alu_src_a = ALU_SRC_PC;
                ex_ctrl_o.alu_src_b = ALU_SRC_IMM;
                ex_ctrl_o.alu_op    = ALU_ADD;

                wb_ctrl_o.reg_write = 1'b1;
                wb_ctrl_o.wb_sel    = WB_ALU;
            end

            // -----------------------------------------------------------------
            // FENCE
            // -----------------------------------------------------------------

            // This core issues and completes memory accesses strictly in
            // program order, so FENCE has nothing to wait for and executes as
            // a NOP. The fm/pred/succ, rs1 and rd fields are ignored, as the
            // spec allows. FENCE.I (funct3 = 001, Zifencei) is not
            // implemented and stays illegal.

            OPCODE_MISC_MEM: begin

                if (funct3 == FUNCT3_000) begin
                    instr_code_o = INSTR_FENCE;
                end

            end

            // -----------------------------------------------------------------
            // SYSTEM
            // -----------------------------------------------------------------

            OPCODE_SYSTEM: begin

                if (instr_i == 32'h0000_0073) begin
                    instr_code_o = INSTR_ECALL;
                end

                else if (instr_i == 32'h0010_0073) begin
                    instr_code_o = INSTR_EBREAK;
                end

            end

            default: begin
                instr_code_o = INSTR_INVALID;
            end

        endcase

    end

endmodule
