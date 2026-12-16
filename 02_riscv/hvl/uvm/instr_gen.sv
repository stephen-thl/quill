// -----------------------------------------------------------------------------
// instruction_generator: constrained-random program generator
// -----------------------------------------------------------------------------
// Constrained-random instruction generator. A program is:
//   setup (13): lui x5, 0x40000 (data base), then lui + addi for each of
//               x1-x4 (random 32-bit values), then sw x1-x4 to the four
//               data words, so no register or data word is read before
//               it is written
//   body:       random templates (individual, dependent pair, control flow)
//   end (3):    lui x1, 0x1; addi x1, x1, 0x234; sw x1, 0xFC(x5)
//               (trick-box store of 0x1234 to 0x4000_00FC)
// Every branch and jump goes forward by 1-4 instructions and is followed
// by at least 4 instructions, so every program reaches the end.
// -----------------------------------------------------------------------------

`ifndef INSTR_GEN_SV
`define INSTR_GEN_SV

`include "instruction.sv"

class instruction_generator;

    typedef instruction::op_e op_e;

    localparam int IMEM_WORDS = 1024;
    localparam int SETUP_LEN  = 13;
    localparam int END_LEN    = 3;
    localparam int MAX_BODY   = IMEM_WORDS - SETUP_LEN - END_LEN;

    // Longest template: chained control flow = branch + auipc + jalr +
    // 4 instructions after it (a dependent pair is at most 1 + 3 + 1 = 5)
    localparam int MAX_TEMPLATE = 7;

    instruction instr_list[];   // the program, in order
    bit [31:0]  machine_code[]; // instr_list encoded

    rand int unsigned body_len;
    constraint c_body_len { body_len inside {[200:400]}; }

    // Statistics, printed by display_all()
    int n_pairs[5];             // ALU->ALU, LOAD->ALU, ST->LD, ST->ST, LD->ST
    int n_gaps[4];              // instructions between a dependent pair (0-3)
    int n_taken, n_not_taken;   // branches on equal registers (outcome known)
    int n_data_br;              // branches on different registers (outcome from data)
    int n_jal, n_jalr;

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------
    function void append(instruction t);
        instr_list = new[instr_list.size() + 1](instr_list);
        instr_list[instr_list.size() - 1] = t;
    endfunction

    // Fixed instructions (setup, end, auipc x6) are built directly
    function void append_fixed(op_e op, bit [4:0] rd, bit [4:0] rs1, bit [4:0] rs2, int imm);
        instruction t = new();
        t.op  = op;
        t.rd  = rd;
        t.rs1 = rs1;
        t.rs2 = rs2;
        t.imm = imm;
        append(t);
    endfunction

    function int body_size();
        return instr_list.size() - SETUP_LEN;
    endfunction

    // -------------------------------------------------------------------------
    // Setup and end of program
    // -------------------------------------------------------------------------
    function void gen_setup();
        bit [31:0] v;
        append_fixed(instruction::OP_LUI, instruction::DATA_BASE_REG, 0, 0,
                     instruction::DATA_BASE >> 12);
        for (int r = 1; r <= 4; r++) begin
            v = $urandom();
            // lui + addi: addi sign-extends its 12 bits, so round the upper part
            append_fixed(instruction::OP_LUI,  r, 0, 0, (v + 32'h800) >> 12);
            append_fixed(instruction::OP_ADDI, r, r, 0, int'({{20{v[11]}}, v[11:0]}));
        end
        for (int k = 0; k < 4; k++) begin
            append_fixed(instruction::OP_SW, 0, instruction::DATA_BASE_REG, k + 1,
                         instruction::DATA_OFF + 4 * k);
        end
    endfunction

    function void gen_end();
        append_fixed(instruction::OP_LUI,  1, 0, 0, instruction::TRICKBOX_DATA >> 12);
        append_fixed(instruction::OP_ADDI, 1, 1, 0, instruction::TRICKBOX_DATA & 'hFFF);
        append_fixed(instruction::OP_SW,   0, instruction::DATA_BASE_REG, 1,
                     instruction::TRICKBOX_OFF);
    endfunction

    // -------------------------------------------------------------------------
    // Individual instruction (anything but branches and jumps). The
    // opcode is picked first, uniformly: left to the solver, some opcodes
    // come out far more often than others.
    // -------------------------------------------------------------------------
    localparam op_e PLAIN_OPS [29] = '{
        instruction::OP_ADD,  instruction::OP_SUB,  instruction::OP_SLL,   instruction::OP_SLT,
        instruction::OP_SLTU, instruction::OP_XOR,  instruction::OP_SRL,   instruction::OP_SRA,
        instruction::OP_OR,   instruction::OP_AND,  instruction::OP_ADDI,  instruction::OP_SLTI,
        instruction::OP_SLTIU, instruction::OP_XORI, instruction::OP_ORI,  instruction::OP_ANDI,
        instruction::OP_SLLI, instruction::OP_SRLI, instruction::OP_SRAI,  instruction::OP_LUI,
        instruction::OP_AUIPC, instruction::OP_LB,  instruction::OP_LH,    instruction::OP_LW,
        instruction::OP_LBU,  instruction::OP_LHU,  instruction::OP_SB,    instruction::OP_SH,
        instruction::OP_SW};

    function op_e pick_op();
        return PLAIN_OPS[$urandom_range(0, 28)];
    endfunction

    function void gen_individual();
        instruction t = new();
        op_e        p = pick_op();
        if (!t.randomize() with { op == p; }) $fatal(1, "t.randomize() failed");
        append(t);
    endfunction

    // -------------------------------------------------------------------------
    // Filler between a dependent pair: like gen_individual, but it
    //   - never writes avoid_reg
    //   - never loads/stores the data word at offset avoid_word
    // so the distance coverage measures equals the gap chosen here.
    // 0 means "nothing to avoid".
    // -------------------------------------------------------------------------
    function void gen_filler(bit [4:0] avoid_reg = 0, int avoid_word = 0);
        instruction t = new();
        op_e        p = pick_op();
        if (!t.randomize() with {
            op == p;
            (avoid_reg != 0 && !(op inside {OP_SB, OP_SH, OP_SW})) -> rd != avoid_reg;
            (avoid_word != 0 && op inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU,
                                           OP_SB, OP_SH, OP_SW})
                -> !(imm inside {[avoid_word:avoid_word + 3]});
        }) $fatal(1, "t.randomize() failed");
        append(t);
    endfunction

    // -------------------------------------------------------------------------
    // Dependent pair with 0-3 instructions between them
    // (coverage distance 1-4, matching MAX_GAP = 4)
    //   0: ALU/LUI/AUIPC writes rd, a later ALU instruction reads it
    //   1: load writes rd,          a later ALU instruction reads it
    //   2: store to word A,         a later load from A    (ST_LD)
    //   3: store to word A,         a later store to A     (ST_ST)
    //   4: load from word A,        a later store to A     (LD_ST)
    // The two memory accesses may have different sizes; they share the word.
    // -------------------------------------------------------------------------
    function void gen_pair();
        instruction first  = new();
        instruction second = new();
        int kind = $urandom_range(0, 4);
        int gap  = $urandom_range(0, 3);
        bit [4:0] dep_reg  = 0;
        int       dep_word = 0;

        case (kind)
            0: begin
                if (!first.randomize() with {
                    op inside {OP_ADD, OP_SUB, OP_SLL, OP_SLT, OP_SLTU, OP_XOR, OP_SRL,
                               OP_SRA, OP_OR, OP_AND, OP_ADDI, OP_SLTI, OP_SLTIU, OP_XORI,
                               OP_ORI, OP_ANDI, OP_SLLI, OP_SRLI, OP_SRAI, OP_LUI, OP_AUIPC};
                }) $fatal(1, "first.randomize() failed");
                dep_reg = first.rd;
            end
            1, 4: begin
                if (!first.randomize() with { op inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU}; }) begin
                    $fatal(1, "first.randomize() failed");
                end
                dep_reg  = first.rd;
                dep_word = first.imm & ~3;
            end
            default: begin
                if (!first.randomize() with { op inside {OP_SB, OP_SH, OP_SW}; }) begin
                    $fatal(1, "first.randomize() failed");
                end
                dep_word = first.imm & ~3;
            end
        endcase
        append(first);

        if (kind >= 2) repeat (gap) gen_filler(0, dep_word);
        else           repeat (gap) gen_filler(dep_reg, 0);

        case (kind)
            2: begin
                if (!second.randomize() with {
                    op inside {OP_LB, OP_LH, OP_LW, OP_LBU, OP_LHU};
                    imm inside {[dep_word:dep_word + 3]};
                }) $fatal(1, "second.randomize() failed");
            end
            3, 4: begin
                if (!second.randomize() with {
                    op inside {OP_SB, OP_SH, OP_SW};
                    imm inside {[dep_word:dep_word + 3]};
                }) $fatal(1, "second.randomize() failed");
            end
            default: begin
                if (!second.randomize() with {
                    op inside {OP_ADD, OP_SUB, OP_SLL, OP_SLT, OP_SLTU, OP_XOR, OP_SRL,
                               OP_SRA, OP_OR, OP_AND, OP_ADDI, OP_SLTI, OP_SLTIU, OP_XORI,
                               OP_ORI, OP_ANDI, OP_SLLI, OP_SRLI, OP_SRAI};
                    rs1 == dep_reg || rs2 == dep_reg;
                }) $fatal(1, "second.randomize() failed");
            end
        endcase
        append(second);

        n_pairs[kind]++;
        n_gaps[gap]++;
    endfunction

    // -------------------------------------------------------------------------
    // Control-flow template, then 4 random instructions:
    //   branch, taken     : beq/bge/bgeu on the same register
    //   branch, not taken : bne/blt/bltu on the same register
    //   branch, from data : any branch on two different registers
    //   jal               : jal rd, +8..+20
    //   jalr              : auipc x6, 0; jalr rd, 12..24(x6)
    // A branch that is not certainly taken may be followed directly by a
    // second control-flow template (chain); a chained template is never the
    // jalr one, since the first branch could skip its auipc.
    // -------------------------------------------------------------------------
    function void gen_ctrl(bit chain_ok = 1);
        instruction t = new();
        bit         may_fall = 0;

        t.ctrl_ok = 1;
        // if (!obj.randomize()) instead of assert (obj.randomize()): Verilator
        // 5.054 skips an assert(randomize()) inside if/else or case branches.
        randcase
            1: begin
                if (!t.randomize() with { op inside {OP_BEQ, OP_BGE, OP_BGEU}; rs1 == rs2; }) begin
                    $fatal(1, "t.randomize() failed");
                end
                n_taken++;
            end
            1: begin
                if (!t.randomize() with { op inside {OP_BNE, OP_BLT, OP_BLTU}; rs1 == rs2; }) begin
                    $fatal(1, "t.randomize() failed");
                end
                n_not_taken++;
                may_fall = 1;
            end
            2: begin
                if (!t.randomize() with {
                    op inside {OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU}; rs1 != rs2;
                }) $fatal(1, "t.randomize() failed");
                n_data_br++;
                may_fall = 1;
            end
            1: begin
                if (!t.randomize() with { op == OP_JAL; }) $fatal(1, "t.randomize() failed");
                n_jal++;
            end
            // not in a chain: a taken first branch could skip the auipc
            (chain_ok ? 1 : 0): begin
                append_fixed(instruction::OP_AUIPC, instruction::JUMP_BASE_REG, 0, 0, 0);
                if (!t.randomize() with { op == OP_JALR; }) $fatal(1, "t.randomize() failed");
                n_jalr++;
            end
        endcase
        append(t);

        if (may_fall && chain_ok && $urandom_range(0, 2) == 0) begin
            gen_ctrl(0);
        end
        else begin
            repeat (4) gen_individual();
        end
    endfunction

    // -------------------------------------------------------------------------
    // Main function: builds instr_list
    // -------------------------------------------------------------------------
    function void generate_sequence();
        instr_list = new[0];
        if (!this.randomize()) $fatal(1, "this.randomize() failed");

        gen_setup();
        while (body_size() < body_len) begin
            if (body_len - body_size() < MAX_TEMPLATE) begin
                gen_individual();
            end
            else begin
                randcase
                    3: gen_individual();
                    4: gen_pair();
                    3: gen_ctrl();
                endcase
            end
        end
        gen_end();

        foreach (instr_list[i]) begin
            instr_list[i].pc = 4 * i;
        end
    endfunction

    // First and last+4 byte address of the random body (for coverage)
    function bit [31:0] body_start_pc(); return 4 * SETUP_LEN;                     endfunction
    function bit [31:0] body_end_pc();   return 4 * (instr_list.size() - END_LEN); endfunction

    // -------------------------------------------------------------------------
    // Assembler: instr_list -> machine code, written to a hex file
    // -------------------------------------------------------------------------
    // The rest of imem is filled with NOP (addi x0, x0, 0): the core reports
    // an all-zero word as an illegal instruction as soon as it is decoded,
    // and the words after the trick-box store are fetched before $finish.
    localparam bit [31:0] NOP = 32'h0000_0013;

    function void generate_machine_code(string filename);
        bit [31:0] image [IMEM_WORDS];  // full imem contents; unused words are NOP

        machine_code = new[instr_list.size()];
        foreach (instr_list[i]) begin
            machine_code[i] = instr_list[i].encode();
        end

        foreach (image[i]) begin
            image[i] = (i < machine_code.size()) ? machine_code[i] : NOP;
        end
        $writememh(filename, image);
    endfunction

    function void display_all();
        $display("Program: %0d instructions (%0d body)", instr_list.size(),
                 instr_list.size() - SETUP_LEN - END_LEN);
        foreach (instr_list[i]) begin
            $display("  %4h  %08h  %s", instr_list[i].pc, machine_code[i],
                     instr_list[i].convert2string());
        end
        $display("Pairs ALU->ALU %0d, LOAD->ALU %0d, ST->LD %0d, ST->ST %0d, LD->ST %0d; gaps 0-3: %0d %0d %0d %0d",
                 n_pairs[0], n_pairs[1], n_pairs[2], n_pairs[3], n_pairs[4],
                 n_gaps[0], n_gaps[1], n_gaps[2], n_gaps[3]);
        $display("Branches taken %0d, not taken %0d, from data %0d; jal %0d, jalr %0d",
                 n_taken, n_not_taken, n_data_br, n_jal, n_jalr);
    endfunction

endclass

`endif
