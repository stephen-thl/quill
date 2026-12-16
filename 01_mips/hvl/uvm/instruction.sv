// -----------------------------------------------------------------------------
// instruction: one instruction (generator and monitor transaction)
// -----------------------------------------------------------------------------
// One MIPS instruction. The generator (instr_gen) builds programs from these;
// the monitor (mips_monitor) creates one per fetched instruction.
//
// Conventions: registers $1-$4; LW/SW use base $0, addresses 0x40, 0x44,
// 0x48, 0x4C; BEQ offset 1-4; ADDI only in setup and the end-of-program
// trick-box store (addi $1, $0, 0x1234; sw $1, 0xFC($0)).
// -----------------------------------------------------------------------------

`ifndef INSTRUCTION_SV
`define INSTRUCTION_SV

`include "uvm_macros.svh"
import uvm_pkg::*;

class instruction extends uvm_transaction;
    `uvm_object_utils(instruction)

    typedef enum bit [2:0] {OP_ADD, OP_AND, OP_LW, OP_SW, OP_BEQ, OP_ADDI} op_e;

    // Values from the conventions above
    localparam bit [15:0] TRICKBOX_ADDR = 16'h00FC;
    localparam bit [15:0] TRICKBOX_DATA = 16'h1234;

    // Instruction fields. Unused fields are 0 (rd for I-type, imm for R-type).
    rand op_e       op;
    rand bit [4:0]  rs;     // source register (base register for LW/SW)
    rand bit [4:0]  rt;     // source register; destination for LW and ADDI
    rand bit [4:0]  rd;     // destination for ADD and AND
    rand bit [15:0] imm;    // LW/SW: data address. BEQ: offset in instructions.

    // Not randomized
    bit [31:0] pc;          // byte address of the instruction
    bit        taken;       // BEQ only: 1 if the branch was taken (set by the monitor)

    constraint c_op {
        op inside {OP_ADD, OP_AND, OP_LW, OP_SW, OP_BEQ};
    }

    constraint c_regs {
        rt inside {[1:4]};
        if (op inside {OP_LW, OP_SW}) rs == 0;
        else                          rs inside {[1:4]};
        if (op inside {OP_ADD, OP_AND}) rd inside {[1:4]};
        else                            rd == 0;
    }

    constraint c_imm {
        if (op inside {OP_LW, OP_SW}) imm inside {16'h0040, 16'h0044, 16'h0048, 16'h004C};
        else if (op == OP_BEQ)        imm inside {[1:4]};
        else                          imm == 0;
    }

    function new(string name = "instruction");
        super.new(name);
    endfunction

    // Fields -> 32-bit machine code (the assembler step)
    function bit [31:0] encode();
        case (op)
            OP_ADD:  return {6'b000000, rs, rt, rd, 5'd0, 6'b100000};
            OP_AND:  return {6'b000000, rs, rt, rd, 5'd0, 6'b100100};
            OP_LW:   return {6'b100011, rs, rt, imm};
            OP_SW:   return {6'b101011, rs, rt, imm};
            OP_BEQ:  return {6'b000100, rs, rt, imm};
            OP_ADDI: return {6'b001000, rs, rt, imm};
            default: return 32'h0;
        endcase
    endfunction

    // 32-bit machine code -> fields. Returns 0 if the word is not one of the
    // six instructions above (for example the all-zero words after the end
    // of the program), and leaves the fields unchanged in that case.
    function bit decode(bit [31:0] mc);
        op_e dec_op;
        case (mc[31:26])
            6'b000000: begin
                if      (mc[5:0] == 6'b100000) dec_op = OP_ADD;
                else if (mc[5:0] == 6'b100100) dec_op = OP_AND;
                else return 0;
            end
            6'b100011: dec_op = OP_LW;
            6'b101011: dec_op = OP_SW;
            6'b000100: dec_op = OP_BEQ;
            6'b001000: dec_op = OP_ADDI;
            default:   return 0;
        endcase
        op = dec_op;
        rs = mc[25:21];
        rt = mc[20:16];
        if (op inside {OP_ADD, OP_AND}) begin
            rd  = mc[15:11];
            imm = 0;
        end
        else begin
            rd  = 0;
            imm = mc[15:0];
        end
        return 1;
    endfunction

    // Assembly text, for logs
    // add virtual so that it can be overrided by child class
    virtual function string convert2string();
        case (op)
            OP_ADD:  return $sformatf("add  $%0d, $%0d, $%0d", rd, rs, rt);
            OP_AND:  return $sformatf("and  $%0d, $%0d, $%0d", rd, rs, rt);
            OP_LW:   return $sformatf("lw   $%0d, 0x%0h($%0d)", rt, imm, rs);
            OP_SW:   return $sformatf("sw   $%0d, 0x%0h($%0d)", rt, imm, rs);
            OP_BEQ:  return $sformatf("beq  $%0d, $%0d, %0d", rs, rt, imm);
            OP_ADDI: return $sformatf("addi $%0d, $%0d, 0x%0h", rt, rs, imm);
            default: return "unknown";
        endcase
    endfunction

endclass

`endif
