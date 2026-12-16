// -----------------------------------------------------------------------------
// instruction_generator: constrained-random program generator
// -----------------------------------------------------------------------------
// Constrained-random instruction generator. A program is:
//   setup (8):  addi $1-$4 with random values, then sw $1-$4 to the
//               four data addresses, so no register or memory location
//               is read before it is written
//   body:       random templates (individual, dependent pair, branch)
//   end (2):    addi $1, $0, 0x1234; sw $1, 0xFC($0)  (trick-box store)
// imem holds 64 words, so the body is at most 54 instructions.
// -----------------------------------------------------------------------------

`ifndef INSTR_GEN_SV
`define INSTR_GEN_SV

`include "instruction.sv"

class instruction_generator;

    localparam int IMEM_WORDS = 64;
    localparam int SETUP_LEN  = 8;
    localparam int END_LEN    = 2;
    localparam int MAX_BODY   = IMEM_WORDS - SETUP_LEN - END_LEN;

    // Longest template: chained branch = beq + beq + 4 instructions after it
    // (a dependent pair is at most 1 + 3 + 1 = 5)
    localparam int MAX_TEMPLATE = 6;

    localparam bit [15:0] DATA_ADDR [4] = '{16'h40, 16'h44, 16'h48, 16'h4C};

    instruction instr_list[];   // the program, in order
    bit [31:0]  machine_code[]; // instr_list encoded

    rand int unsigned body_len;
    constraint c_body_len { body_len inside {[30:MAX_BODY]}; }

    // Statistics, printed by display_all()
    int n_pairs[5];             // ALU->ALU, LW->ALU, SW->LW, SW->SW, LW->SW
    int n_gaps[4];              // instructions between a dependent pair (0-3)
    int n_taken, n_not_taken;   // intended outcome; coverage records the real one

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------
    function void append(instruction t);
        instr_list = new[instr_list.size() + 1](instr_list);
        instr_list[instr_list.size() - 1] = t;
    endfunction

    // ADDI is not one of the random instructions, so it is built directly
    // (used only in setup and end of program)
    function void append_addi(bit [4:0] rt, bit [15:0] imm);
        instruction t = new();
        t.op  = instruction::OP_ADDI;
        t.rs  = 0;
        t.rt  = rt;
        t.rd  = 0;
        t.imm = imm;
        append(t);
    endfunction

    function void append_sw(bit [4:0] rt, bit [15:0] addr);
        instruction t = new();
        t.op  = instruction::OP_SW;
        t.rs  = 0;
        t.rt  = rt;
        t.rd  = 0;
        t.imm = addr;
        append(t);
    endfunction

    function int body_size();
        return instr_list.size() - SETUP_LEN;
    endfunction

    // -------------------------------------------------------------------------
    // Setup and end of program
    // -------------------------------------------------------------------------
    function void gen_setup();
        for (int r = 1; r <= 4; r++) begin
            append_addi(r, $urandom_range(1, 255));
        end
        for (int k = 0; k < 4; k++) begin
            append_sw(k + 1, DATA_ADDR[k]);
        end
    endfunction

    function void gen_end();
        append_addi(1, instruction::TRICKBOX_DATA);
        append_sw(1, instruction::TRICKBOX_ADDR);
    endfunction

    // -------------------------------------------------------------------------
    // Individual instruction (any of the five except BEQ;
    // branches come only from gen_branch so their targets stay valid)
    // -------------------------------------------------------------------------
    function void gen_individual();
        instruction t = new();
        if (!t.randomize() with { op != OP_BEQ; }) $fatal(1, "t.randomize() failed");
        append(t);
    endfunction

    // -------------------------------------------------------------------------
    // Filler between a dependent pair: like gen_individual, but it
    //   - never writes avoid_reg    (ADD/AND rd, LW rt)
    //   - never loads/stores avoid_addr
    // so the distance coverage measures equals the gap chosen here.
    // 0 means "nothing to avoid" ($0 is never a destination and 0x0000
    // is not a data address).
    // -------------------------------------------------------------------------
    function void gen_filler(bit [4:0] avoid_reg = 0, bit [15:0] avoid_addr = 0);
        instruction t = new();
        if (!t.randomize() with {
            op != OP_BEQ;
            (avoid_reg  != 0 && op inside {OP_ADD, OP_AND}) -> rd  != avoid_reg;
            (avoid_reg  != 0 && op == OP_LW)                -> rt  != avoid_reg;
            (avoid_addr != 0 && op inside {OP_LW, OP_SW})   -> imm != avoid_addr;
        }) $fatal(1, "t.randomize() failed");
        append(t);
    endfunction

    // -------------------------------------------------------------------------
    // Dependent pair with 0-3 instructions between them
    // (coverage distance 1-4, matching MAX_GAP = 4)
    //   0: ADD/AND writes rd,   a later ADD/AND reads it
    //   1: LW writes rt,        a later ADD/AND reads it
    //   2: SW stores address A, a later LW loads A   (ST_LD)
    //   3: SW stores address A, a later SW stores A  (ST_ST)
    //   4: LW loads address A,  a later SW stores A  (LD_ST)
    // -------------------------------------------------------------------------
    function void gen_pair();
        instruction first  = new();
        instruction second = new();
        int kind = $urandom_range(0, 4);
        int gap  = $urandom_range(0, 3);
        bit [4:0]  dep_reg  = 0;
        bit [15:0] dep_addr = 0;

        case (kind)
            0: begin
                if (!first.randomize() with { op inside {OP_ADD, OP_AND}; }) $fatal(1, "first.randomize() failed");
                dep_reg = first.rd;
            end
            1: begin
                if (!first.randomize() with { op == OP_LW; }) $fatal(1, "first.randomize() failed");
                dep_reg = first.rt;
            end
            2, 3: begin
                if (!first.randomize() with { op == OP_SW; }) $fatal(1, "first.randomize() failed");
                dep_addr = first.imm;
            end
            4: begin
                if (!first.randomize() with { op == OP_LW; }) $fatal(1, "first.randomize() failed");
                dep_addr = first.imm;
            end
        endcase
        append(first);

        if (kind >= 2) repeat (gap) gen_filler(0, dep_addr);
        else           repeat (gap) gen_filler(dep_reg, 0);

        case (kind)
            2: begin
                if (!second.randomize() with { op == OP_LW; imm == dep_addr; }) $fatal(1, "second.randomize() failed");
            end
            3, 4: begin
                if (!second.randomize() with { op == OP_SW; imm == dep_addr; }) $fatal(1, "second.randomize() failed");
            end
            default: begin
                  if (!second.randomize() with { op inside {OP_ADD, OP_AND};
                                                    rs == dep_reg || rt == dep_reg; }) $fatal(1, "second.randomize() failed");
            end
        endcase
        append(second);

        n_pairs[kind]++;
        n_gaps[gap]++;
    endfunction

    // -------------------------------------------------------------------------
    // Branch template (no ADDI):
    //   taken     : beq $r, $r  (always equal -> always taken)
    //   not taken : beq $a, $b  (a != b, almost always not taken;
    // -------------------------------------------------------------------------
    function void gen_branch(bit chain_ok = 1);
        instruction br = new();
        bit taken = $urandom_range(0, 1);

        // if (!obj.randomize()) instead of assert (obj.randomize()): Verilator
        // 5.054 skips an assert(randomize()) inside if/else or case branches.
        if (taken) begin
            if (!br.randomize() with { op == OP_BEQ; rs == rt; }) $fatal(1, "br.randomize() failed");
        end
        else begin
            if (!br.randomize() with { op == OP_BEQ; rs != rt; }) $fatal(1, "br.randomize() failed");
        end
        append(br);

        if (taken) n_taken++;
        else       n_not_taken++;

        if (!taken && chain_ok && $urandom_range(0, 2) == 0) begin
            gen_branch(0);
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
                    2: gen_branch();
                endcase
            end
        end
        gen_end();

        foreach (instr_list[i]) begin
            instr_list[i].pc = 4 * i;
        end
    endfunction

    // -------------------------------------------------------------------------
    // Assembler: instr_list -> machine code, written to a hex file
    // that the testbench loads with $readmemh
    // -------------------------------------------------------------------------
    function void generate_machine_code(string filename);
        bit [31:0] image [IMEM_WORDS];  // full imem contents; unused words are 0

        machine_code = new[instr_list.size()];
        foreach (instr_list[i]) begin
            machine_code[i] = instr_list[i].encode();
        end

        foreach (image[i]) begin
            image[i] = (i < machine_code.size()) ? machine_code[i] : 32'h0;
        end
        $writememh(filename, image);
    endfunction

    function void display_all();
        $display("Program: %0d instructions (%0d body)", instr_list.size(), body_size() - END_LEN);
        foreach (instr_list[i]) begin
            $display("  %3h  %08h  %s", instr_list[i].pc, machine_code[i], instr_list[i].convert2string());
        end
        $display("Pairs ALU->ALU %0d, LW->ALU %0d, SW->LW %0d, SW->SW %0d, LW->SW %0d; gaps 0-3: %0d %0d %0d %0d; BEQ taken %0d, not taken %0d",
                 n_pairs[0], n_pairs[1], n_pairs[2], n_pairs[3], n_pairs[4],
                 n_gaps[0], n_gaps[1], n_gaps[2], n_gaps[3],
                 n_taken, n_not_taken);
    endfunction

endclass

`endif
