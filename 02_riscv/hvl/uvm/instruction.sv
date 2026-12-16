// -----------------------------------------------------------------------------
// instruction: one instruction (generator and monitor transaction)
// -----------------------------------------------------------------------------
// One RV32I instruction. The generator builds programs from these;
// the monitor creates one per retired instruction.
//
// Conventions (same idea as the MIPS testbench):
//   x1-x4   data registers: every random instruction reads and writes
//           only these
//   x5      data base, 0x4000_0000 (set in setup, never written again);
//           loads and stores use offsets 0x40-0x4F from it
//           (4 words at 0x4000_0040, 0x44, 0x48, 0x4C)
//   x6      jump base: only "auipc x6, 0" right before a JALR writes it
//   branch / JAL offset: 8, 12, 16 or 20 bytes (skips 1-4 instructions)
//   trick-box: the program ends with
//            lui  x1, 0x1
//            addi x1, x1, 0x234
//            sw   x1, 0xFC(x5)      store 0x1234 to 0x4000_00FC
// -----------------------------------------------------------------------------

`ifndef INSTRUCTION_SV
`define INSTRUCTION_SV

`include "uvm_macros.svh"
import uvm_pkg::*;

class instruction extends uvm_transaction;
    `uvm_object_utils(instruction)

    typedef enum bit [5:0] {
        OP_ADD, OP_SUB, OP_SLL, OP_SLT, OP_SLTU, OP_XOR, OP_SRL, OP_SRA, OP_OR, OP_AND,
        OP_ADDI, OP_SLTI, OP_SLTIU, OP_XORI, OP_ORI, OP_ANDI, OP_SLLI, OP_SRLI, OP_SRAI,
        OP_LUI, OP_AUIPC,
        OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
        OP_SB, OP_SH, OP_SW,
        OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU,
        OP_JAL, OP_JALR
    } op_e;

    // Instruction classes, used by the generator and by coverage
    typedef enum bit [2:0] {CL_ALU_R, CL_ALU_I, CL_UPPER, CL_LOAD, CL_STORE,
                            CL_BRANCH, CL_JUMP} class_e;

    // Values from the conventions above
    localparam bit [4:0]  DATA_BASE_REG = 5'd5;
    localparam bit [4:0]  JUMP_BASE_REG = 5'd6;
    localparam bit [31:0] DATA_BASE     = 32'h4000_0000;
    localparam int        DATA_OFF      = 'h40;         // data words at DATA_BASE + 0x40..0x4F
    localparam int        TRICKBOX_OFF  = 'hFC;
    localparam bit [31:0] TRICKBOX_ADDR = DATA_BASE + TRICKBOX_OFF;
    localparam bit [31:0] TRICKBOX_DATA = 32'h0000_1234;

    // Instruction fields, as written in assembly. Unused fields are 0.
    //   imm: I/S-type -2048..2047, shifts 0..31, B/J byte offset,
    //        LUI/AUIPC the 20-bit upper value
    rand op_e       op;
    rand bit [4:0]  rd;
    rand bit [4:0]  rs1;
    rand bit [4:0]  rs2;
    rand int        imm;

    // Not randomized
    bit [31:0] pc;          // byte address of the instruction
    bit        taken;       // branches: 1 if taken (set by the monitor)
    bit        ctrl_ok;     // allow branches and jumps (generator's control-flow template)

    // Branches and jumps come only from the generator's control-flow
    // template, so their targets stay valid
    constraint c_op {
        !ctrl_ok -> !(op inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU,
                                 OP_JAL, OP_JALR});
    }

    constraint c_regs {
        if (op inside {OP_SB, OP_SH, OP_SW, OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU})
            rd == 0;
        else if (op == OP_JAL || op == OP_JALR)
            rd inside {[0:4]};      // x0: plain jump, x1-x4: jump and link
        else
            rd inside {[1:4]};

        if (op inside {OP_LUI, OP_AUIPC, OP_JAL})                  rs1 == 0;
        else if (op inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
                            OP_SB, OP_SH, OP_SW})                  rs1 == DATA_BASE_REG;
        else if (op == OP_JALR)                                    rs1 == JUMP_BASE_REG;
        else                                                       rs1 inside {[1:4]};

        if (op inside {OP_ADD, OP_SUB, OP_SLL, OP_SLT, OP_SLTU, OP_XOR, OP_SRL, OP_SRA,
                       OP_OR, OP_AND, OP_SB, OP_SH, OP_SW,
                       OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU})
            rs2 inside {[1:4]};
        else
            rs2 == 0;
    }

    constraint c_imm {
        if (op inside {OP_ADDI, OP_SLTI, OP_SLTIU, OP_XORI, OP_ORI, OP_ANDI}) {
            imm inside {[-2048:2047]};
            imm dist {0 := 1, -1 := 1, -2048 := 1, 2047 := 1, [-2047:-2] :/ 3, [1:2046] :/ 3};
        }
        else if (op inside {OP_SLLI, OP_SRLI, OP_SRAI}) {
            imm dist {0 := 1, 31 := 1, [1:30] :/ 3};
        }
        else if (op inside {OP_LUI, OP_AUIPC}) {
            imm inside {[0:'hFFFFF]};
        }
        else if (op inside {OP_LW, OP_SW}) {
            imm inside {'h40, 'h44, 'h48, 'h4C};
        }
        else if (op inside {OP_LH, OP_LHU, OP_SH}) {
            imm inside {[DATA_OFF:DATA_OFF+15]};
            imm % 2 == 0;
        }
        else if (op inside {OP_LB, OP_LBU, OP_SB}) {
            imm inside {[DATA_OFF:DATA_OFF+15]};
        }
        else if (op inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU, OP_JAL}) {
            imm inside {8, 12, 16, 20};
        }
        else if (op == OP_JALR) {
            imm inside {12, 16, 20, 24};   // from the auipc before it: skip 1-4
        }
        else {
            imm == 0;
        }
    }

    function new(string name = "instruction");
        super.new(name);
    endfunction

    // -------------------------------------------------------------------------
    // Classification
    // -------------------------------------------------------------------------
    function class_e get_class();
        case (op)
            OP_ADD, OP_SUB, OP_SLL, OP_SLT, OP_SLTU,
            OP_XOR, OP_SRL, OP_SRA, OP_OR, OP_AND:             return CL_ALU_R;
            OP_ADDI, OP_SLTI, OP_SLTIU, OP_XORI, OP_ORI,
            OP_ANDI, OP_SLLI, OP_SRLI, OP_SRAI:                return CL_ALU_I;
            OP_LUI, OP_AUIPC:                                  return CL_UPPER;
            OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU:               return CL_LOAD;
            OP_SB, OP_SH, OP_SW:                               return CL_STORE;
            OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU:  return CL_BRANCH;
            default:                                           return CL_JUMP;
        endcase
    endfunction

    // Register written (0 = none)
    function bit [4:0] dest();
        return (get_class() inside {CL_STORE, CL_BRANCH}) ? 5'd0 : rd;
    endfunction

    // Source registers the format has
    function bit reads_rs1();
        return !(get_class() == CL_UPPER || op == OP_JAL);
    endfunction

    function bit reads_rs2();
        return get_class() inside {CL_ALU_R, CL_STORE, CL_BRANCH};
    endfunction

    // Access size in bytes for loads and stores, else 0
    function int unsigned mem_bytes();
        case (op)
            OP_LB, OP_LBU, OP_SB: return 1;
            OP_LH, OP_LHU, OP_SH: return 2;
            OP_LW, OP_SW:         return 4;
            default:              return 0;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Fields -> 32-bit machine code (the assembler step)
    // -------------------------------------------------------------------------
    function bit [31:0] encode();
        bit [31:0] i = imm;
        case (op)
            OP_ADD:   return {7'b0000000, rs2, rs1, 3'b000, rd, 7'b0110011};
            OP_SUB:   return {7'b0100000, rs2, rs1, 3'b000, rd, 7'b0110011};
            OP_SLL:   return {7'b0000000, rs2, rs1, 3'b001, rd, 7'b0110011};
            OP_SLT:   return {7'b0000000, rs2, rs1, 3'b010, rd, 7'b0110011};
            OP_SLTU:  return {7'b0000000, rs2, rs1, 3'b011, rd, 7'b0110011};
            OP_XOR:   return {7'b0000000, rs2, rs1, 3'b100, rd, 7'b0110011};
            OP_SRL:   return {7'b0000000, rs2, rs1, 3'b101, rd, 7'b0110011};
            OP_SRA:   return {7'b0100000, rs2, rs1, 3'b101, rd, 7'b0110011};
            OP_OR:    return {7'b0000000, rs2, rs1, 3'b110, rd, 7'b0110011};
            OP_AND:   return {7'b0000000, rs2, rs1, 3'b111, rd, 7'b0110011};
            OP_ADDI:  return {i[11:0], rs1, 3'b000, rd, 7'b0010011};
            OP_SLTI:  return {i[11:0], rs1, 3'b010, rd, 7'b0010011};
            OP_SLTIU: return {i[11:0], rs1, 3'b011, rd, 7'b0010011};
            OP_XORI:  return {i[11:0], rs1, 3'b100, rd, 7'b0010011};
            OP_ORI:   return {i[11:0], rs1, 3'b110, rd, 7'b0010011};
            OP_ANDI:  return {i[11:0], rs1, 3'b111, rd, 7'b0010011};
            OP_SLLI:  return {7'b0000000, i[4:0], rs1, 3'b001, rd, 7'b0010011};
            OP_SRLI:  return {7'b0000000, i[4:0], rs1, 3'b101, rd, 7'b0010011};
            OP_SRAI:  return {7'b0100000, i[4:0], rs1, 3'b101, rd, 7'b0010011};
            OP_LUI:   return {i[19:0], rd, 7'b0110111};
            OP_AUIPC: return {i[19:0], rd, 7'b0010111};
            OP_LB:    return {i[11:0], rs1, 3'b000, rd, 7'b0000011};
            OP_LH:    return {i[11:0], rs1, 3'b001, rd, 7'b0000011};
            OP_LW:    return {i[11:0], rs1, 3'b010, rd, 7'b0000011};
            OP_LBU:   return {i[11:0], rs1, 3'b100, rd, 7'b0000011};
            OP_LHU:   return {i[11:0], rs1, 3'b101, rd, 7'b0000011};
            OP_SB:    return {i[11:5], rs2, rs1, 3'b000, i[4:0], 7'b0100011};
            OP_SH:    return {i[11:5], rs2, rs1, 3'b001, i[4:0], 7'b0100011};
            OP_SW:    return {i[11:5], rs2, rs1, 3'b010, i[4:0], 7'b0100011};
            OP_BEQ:   return {i[12], i[10:5], rs2, rs1, 3'b000, i[4:1], i[11], 7'b1100011};
            OP_BNE:   return {i[12], i[10:5], rs2, rs1, 3'b001, i[4:1], i[11], 7'b1100011};
            OP_BLT:   return {i[12], i[10:5], rs2, rs1, 3'b100, i[4:1], i[11], 7'b1100011};
            OP_BGE:   return {i[12], i[10:5], rs2, rs1, 3'b101, i[4:1], i[11], 7'b1100011};
            OP_BLTU:  return {i[12], i[10:5], rs2, rs1, 3'b110, i[4:1], i[11], 7'b1100011};
            OP_BGEU:  return {i[12], i[10:5], rs2, rs1, 3'b111, i[4:1], i[11], 7'b1100011};
            OP_JAL:   return {i[20], i[10:1], i[11], i[19:12], rd, 7'b1101111};
            OP_JALR:  return {i[11:0], rs1, 3'b000, rd, 7'b1100111};
            default:  return 32'h0;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // 32-bit machine code -> fields. Returns 0 if the word is not one of
    // the instructions above, and leaves op unchanged in that case.
    // -------------------------------------------------------------------------
    function bit decode(bit [31:0] w);
        bit [2:0] f3 = w[14:12];
        bit [6:0] f7 = w[31:25];
        int       imm_i = int'({{20{w[31]}}, w[31:20]});
        op_e      d;

        case (w[6:0])
            7'b0110011: begin
                case ({f7, f3})
                    {7'b0000000, 3'b000}: d = OP_ADD;
                    {7'b0100000, 3'b000}: d = OP_SUB;
                    {7'b0000000, 3'b001}: d = OP_SLL;
                    {7'b0000000, 3'b010}: d = OP_SLT;
                    {7'b0000000, 3'b011}: d = OP_SLTU;
                    {7'b0000000, 3'b100}: d = OP_XOR;
                    {7'b0000000, 3'b101}: d = OP_SRL;
                    {7'b0100000, 3'b101}: d = OP_SRA;
                    {7'b0000000, 3'b110}: d = OP_OR;
                    {7'b0000000, 3'b111}: d = OP_AND;
                    default: return 0;
                endcase
                imm = 0;
            end
            7'b0010011: begin
                case (f3)
                    3'b000: d = OP_ADDI;
                    3'b010: d = OP_SLTI;
                    3'b011: d = OP_SLTIU;
                    3'b100: d = OP_XORI;
                    3'b110: d = OP_ORI;
                    3'b111: d = OP_ANDI;
                    3'b001: if (f7 == 7'b0000000) d = OP_SLLI; else return 0;
                    3'b101: if      (f7 == 7'b0000000) d = OP_SRLI;
                            else if (f7 == 7'b0100000) d = OP_SRAI;
                            else return 0;
                endcase
                imm = (f3 inside {3'b001, 3'b101}) ? int'(w[24:20]) : imm_i;
            end
            7'b0110111: begin d = OP_LUI;   imm = int'(w[31:12]); end
            7'b0010111: begin d = OP_AUIPC; imm = int'(w[31:12]); end
            7'b0000011: begin
                case (f3)
                    3'b000: d = OP_LB;
                    3'b001: d = OP_LH;
                    3'b010: d = OP_LW;
                    3'b100: d = OP_LBU;
                    3'b101: d = OP_LHU;
                    default: return 0;
                endcase
                imm = imm_i;
            end
            7'b0100011: begin
                case (f3)
                    3'b000: d = OP_SB;
                    3'b001: d = OP_SH;
                    3'b010: d = OP_SW;
                    default: return 0;
                endcase
                imm = int'({{20{w[31]}}, w[31:25], w[11:7]});
            end
            7'b1100011: begin
                case (f3)
                    3'b000: d = OP_BEQ;
                    3'b001: d = OP_BNE;
                    3'b100: d = OP_BLT;
                    3'b101: d = OP_BGE;
                    3'b110: d = OP_BLTU;
                    3'b111: d = OP_BGEU;
                    default: return 0;
                endcase
                imm = int'({{19{w[31]}}, w[31], w[7], w[30:25], w[11:8], 1'b0});
            end
            7'b1101111: begin
                d   = OP_JAL;
                imm = int'({{11{w[31]}}, w[31], w[19:12], w[20], w[30:21], 1'b0});
            end
            7'b1100111: begin
                if (f3 != 3'b000) return 0;
                d   = OP_JALR;
                imm = imm_i;
            end
            default: return 0;
        endcase

        op  = d;
        rd  = (get_class() inside {CL_STORE, CL_BRANCH}) ? 5'd0 : w[11:7];
        rs1 = (get_class() == CL_UPPER || op == OP_JAL) ? 5'd0 : w[19:15];
        rs2 = (get_class() inside {CL_ALU_R, CL_STORE, CL_BRANCH}) ? w[24:20] : 5'd0;
        return 1;
    endfunction

    // -------------------------------------------------------------------------
    // Assembly text, for logs. Branch and JAL targets are absolute.
    // -------------------------------------------------------------------------
    virtual function string convert2string();
        string m = op.name();
        m = m.substr(3, m.len() - 1).tolower();     // drop "OP_"
        case (get_class())
            CL_ALU_R:  return $sformatf("%-5s x%0d, x%0d, x%0d", m, rd, rs1, rs2);
            CL_ALU_I:  return $sformatf("%-5s x%0d, x%0d, %0d", m, rd, rs1, imm);
            CL_UPPER:  return $sformatf("%-5s x%0d, 0x%0h", m, rd, imm);
            CL_LOAD:   return $sformatf("%-5s x%0d, 0x%0h(x%0d)", m, rd, imm, rs1);
            CL_STORE:  return $sformatf("%-5s x%0d, 0x%0h(x%0d)", m, rs2, imm, rs1);
            CL_BRANCH: return $sformatf("%-5s x%0d, x%0d, 0x%0h", m, rs1, rs2, pc + imm);
            default:   return (op == OP_JAL)
                              ? $sformatf("%-5s x%0d, 0x%0h", m, rd, pc + imm)
                              : $sformatf("%-5s x%0d, %0d(x%0d)", m, rd, imm, rs1);
        endcase
    endfunction

endclass

`endif
