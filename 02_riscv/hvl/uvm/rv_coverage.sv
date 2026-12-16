// -----------------------------------------------------------------------------
// rv_coverage: functional coverage collector
// -----------------------------------------------------------------------------
// Functional coverage collector (uvm_subscriber).
//
// Transactions arrive through the subscriber's built-in uvm_analysis_imp
// (analysis_export), which calls write() for every retired instruction.
//
// Only the random body of the program is covered: the setup prologue and
// the three end-of-program instructions (pc outside
// [body_start_pc, body_end_pc), set by the testbench) are ignored.
//
// Covergroups
//   cg_instr   : fields of single instructions, incl. branch taken / not taken
//   cg_order   : back-to-back instruction classes, and what follows a branch
//   cg_reg_dep : register read-after-write dependencies, gap 1-4
//   cg_mem_dep : memory dependencies through the 4 data words, gap 1-4
// and, white box, the hazard unit every clock (hazard_if):
//   cg_fwd_ex  : EX bypass source per operand: none / MEM / WB / WB captured in ID
//   cg_fwd_id  : ID bypass source for branch / JALR operands: none / MEM / WB
//   cg_stall   : stall cause, incl. the 2-cycle stall of a branch right after a load
//
// Gap = distance in retired instructions (1 = back-to-back). For each
// source operand only the closest older producer within 4 instructions
// counts, because that is the value the operand really depends on.
// -----------------------------------------------------------------------------

`ifndef RV_COVERAGE_SV
`define RV_COVERAGE_SV

class rv_coverage extends uvm_subscriber #(instruction);
    `uvm_component_utils(rv_coverage)

    typedef instruction::op_e    op_e;
    typedef instruction::class_e class_e;
    typedef enum {ST_LD, ST_ST, LD_ST} mem_kind_e;   // older -> younger
    typedef enum {FWD_NONE, FWD_MEM, FWD_WB, FWD_WB_Q} fwd_e;
    typedef enum {STALL_NONE, STALL_LOAD_USE, STALL_CTRL_EX,
                  STALL_LOAD_USE_CTRL_EX, STALL_CTRL_LOAD} stall_e;

    localparam int MAX_GAP = 4;

    // Handle the testbench uses to print a summary just before $finish.
    static rv_coverage inst;

    bit [31:0]   body_start_pc = 0;            // set by the testbench
    bit [31:0]   body_end_pc   = 32'hFFFF_FFFF;
    int unsigned n_seen;                       // all retired instructions
    int unsigned n_sampled;                    // body instructions sampled

    instruction hist[$];                       // hist[0] = previous body instruction

    virtual hazard_if hvif;                    // white-box view of the hazard unit

    // -------------------------------------------------------------------------
    // 1. Single-instruction fields
    // -------------------------------------------------------------------------
    covergroup cg_instr with function sample(instruction t, class_e cl,
                                             bit [1:0] word, bit [1:0] byte_off);
        option.per_instance = 1;

        cp_class: coverpoint cl;                // 7 classes

        cp_alu_op: coverpoint t.op iff (cl inside {instruction::CL_ALU_R, instruction::CL_ALU_I}) {
            bins op[] = {instruction::OP_ADD, instruction::OP_SUB, instruction::OP_SLL,
                         instruction::OP_SLT, instruction::OP_SLTU, instruction::OP_XOR,
                         instruction::OP_SRL, instruction::OP_SRA, instruction::OP_OR,
                         instruction::OP_AND, instruction::OP_ADDI, instruction::OP_SLTI,
                         instruction::OP_SLTIU, instruction::OP_XORI, instruction::OP_ORI,
                         instruction::OP_ANDI, instruction::OP_SLLI, instruction::OP_SRLI,
                         instruction::OP_SRAI};
        }

        cp_r_op: coverpoint t.op iff (cl == instruction::CL_ALU_R) {
            bins op[] = {instruction::OP_ADD, instruction::OP_SUB, instruction::OP_SLL,
                         instruction::OP_SLT, instruction::OP_SLTU, instruction::OP_XOR,
                         instruction::OP_SRL, instruction::OP_SRA, instruction::OP_OR,
                         instruction::OP_AND};
        }

        cp_imm_op: coverpoint t.op iff (cl == instruction::CL_ALU_I) {
            bins op[] = {instruction::OP_ADDI, instruction::OP_SLTI, instruction::OP_SLTIU,
                         instruction::OP_XORI, instruction::OP_ORI, instruction::OP_ANDI};
        }

        cp_shift_op: coverpoint t.op iff (cl == instruction::CL_ALU_I) {
            bins op[] = {instruction::OP_SLLI, instruction::OP_SRLI, instruction::OP_SRAI};
        }

        cp_upper_op: coverpoint t.op iff (cl == instruction::CL_UPPER) {
            bins op[] = {instruction::OP_LUI, instruction::OP_AUIPC};
        }

        cp_mem_op: coverpoint t.op iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE}) {
            bins op[] = {instruction::OP_LB, instruction::OP_LH, instruction::OP_LW,
                         instruction::OP_LBU, instruction::OP_LHU,
                         instruction::OP_SB, instruction::OP_SH, instruction::OP_SW};
        }

        cp_byte_op: coverpoint t.op iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE}) {
            bins op[] = {instruction::OP_LB, instruction::OP_LBU, instruction::OP_SB};
        }

        cp_half_op: coverpoint t.op iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE}) {
            bins op[] = {instruction::OP_LH, instruction::OP_LHU, instruction::OP_SH};
        }

        cp_br_op: coverpoint t.op iff (cl == instruction::CL_BRANCH) {
            bins op[] = {instruction::OP_BEQ, instruction::OP_BNE, instruction::OP_BLT,
                         instruction::OP_BGE, instruction::OP_BLTU, instruction::OP_BGEU};
        }

        cp_jump_op: coverpoint t.op iff (cl == instruction::CL_JUMP) {
            bins op[] = {instruction::OP_JAL, instruction::OP_JALR};
        }

        // Registers (x1-x4; x5/x6 are the fixed bases)
        cp_rd: coverpoint t.rd iff (cl inside {instruction::CL_ALU_R, instruction::CL_ALU_I,
                                               instruction::CL_UPPER, instruction::CL_LOAD}) {
            bins r[] = {[1:4]};
        }

        cp_rs1: coverpoint t.rs1 iff (cl inside {instruction::CL_ALU_R, instruction::CL_ALU_I,
                                                 instruction::CL_BRANCH}) {
            bins r[] = {[1:4]};
        }

        cp_rs2: coverpoint t.rs2 iff (cl inside {instruction::CL_ALU_R, instruction::CL_STORE,
                                                 instruction::CL_BRANCH}) {
            bins r[] = {[1:4]};
        }

        cp_link: coverpoint t.rd iff (cl == instruction::CL_JUMP) {
            bins x0      = {0};
            bins link[]  = {[1:4]};
        }

        // Immediates
        cp_imm: coverpoint t.imm iff (cl == instruction::CL_ALU_I &&
                                      !(t.op inside {instruction::OP_SLLI, instruction::OP_SRLI,
                                                     instruction::OP_SRAI})) {
            bins zero    = {0};
            bins neg_one = {-1};
            bins min     = {-2048};
            bins max     = {2047};
            bins neg     = {[-2047:-2]};
            bins pos     = {[1:2046]};
        }

        cp_shamt: coverpoint t.imm iff (t.op inside {instruction::OP_SLLI, instruction::OP_SRLI,
                                                     instruction::OP_SRAI}) {
            bins zero = {0};
            bins mid  = {[1:30]};
            bins max  = {31};
        }

        // Data word (0-3 = 0x40, 0x44, 0x48, 0x4C) and byte offset in it
        cp_word: coverpoint word iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE});

        cp_byte: coverpoint byte_off iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE});

        cp_half: coverpoint byte_off iff (cl inside {instruction::CL_LOAD, instruction::CL_STORE}) {
            bins low  = {0};
            bins high = {2};
        }

        cp_offset: coverpoint t.imm iff (cl == instruction::CL_BRANCH || t.op == instruction::OP_JAL) {
            bins skip[] = {8, 12, 16, 20};
        }

        cp_taken: coverpoint t.taken iff (cl == instruction::CL_BRANCH) {
            bins not_taken = {1'b0};
            bins taken     = {1'b1};
        }

        x_alu_rd:     cross cp_alu_op, cp_rd;          // 19 x 4
        x_alu_rs1:    cross cp_alu_op, cp_rs1;         // 19 x 4
        x_r_rs2:      cross cp_r_op, cp_rs2;           // 10 x 4
        x_imm:        cross cp_imm_op, cp_imm;         //  6 x 6
        x_shamt:      cross cp_shift_op, cp_shamt;     //  3 x 3
        x_mem_word:   cross cp_mem_op, cp_word;        //  8 x 4
        x_byte:       cross cp_byte_op, cp_byte;       //  3 x 4
        x_half:       cross cp_half_op, cp_half;       //  3 x 2
        x_br_taken:   cross cp_br_op, cp_taken;        //  6 x 2
        x_jump_link:  cross cp_jump_op, cp_link;       //  2 x 5
    endgroup

    // -------------------------------------------------------------------------
    // 2. Instruction order (previous -> current class)
    // -------------------------------------------------------------------------
    covergroup cg_order with function sample(class_e prev, class_e cur, bit prev_taken);
        option.per_instance = 1;

        cp_prev: coverpoint prev;
        cp_cur:  coverpoint cur;

        // Outcome of the previous instruction when it was a branch
        cp_prev_branch: coverpoint prev_taken iff (prev == instruction::CL_BRANCH) {
            bins not_taken = {1'b0};
            bins taken     = {1'b1};
        }

        x_prev_cur:     cross cp_prev, cp_cur;          // 7 x 7 = 49 orders
        x_after_branch: cross cp_prev_branch, cp_cur;   // next instr after taken / not-taken branch
    endgroup

    // -------------------------------------------------------------------------
    // 3. Register dependencies (RAW) and gaps
    // -------------------------------------------------------------------------
    covergroup cg_reg_dep with function sample(class_e prod, class_e cons,
                                               int unsigned gap,
                                               bit [4:0] r, bit is_rs2);
        option.per_instance = 1;

        cp_prod: coverpoint prod {          // instructions that write x1-x4
            bins alu_r = {instruction::CL_ALU_R};
            bins alu_i = {instruction::CL_ALU_I};
            bins upper = {instruction::CL_UPPER};
            bins load  = {instruction::CL_LOAD};
            bins jump  = {instruction::CL_JUMP};
        }

        cp_cons: coverpoint cons {          // instructions that read x1-x4
            bins alu_r  = {instruction::CL_ALU_R};
            bins alu_i  = {instruction::CL_ALU_I};
            bins store  = {instruction::CL_STORE};
            bins branch = {instruction::CL_BRANCH};
        }

        cp_gap: coverpoint gap {
            bins g[] = {[1:MAX_GAP]};
        }

        cp_reg: coverpoint r {
            bins reg_[] = {[1:4]};
        }

        cp_src: coverpoint is_rs2 {         // which consumer operand
            bins rs1 = {1'b0};
            bins rs2 = {1'b1};
        }

        x_prod_cons_gap: cross cp_prod, cp_cons, cp_gap;     // 5 x 4 x 4 = 80

        x_prod_cons_src: cross cp_prod, cp_cons, cp_src {
            ignore_bins alu_i_rs2 = binsof(cp_cons.alu_i) && binsof(cp_src.rs2);  // no rs2
            ignore_bins store_rs1 = binsof(cp_cons.store) && binsof(cp_src.rs1);  // rs1 is x5
        }

        x_reg_gap: cross cp_reg, cp_gap;                      // 4 x 4 = 16
    endgroup

    // -------------------------------------------------------------------------
    // 4. Memory dependencies (same data word) and gaps
    // -------------------------------------------------------------------------
    covergroup cg_mem_dep with function sample(mem_kind_e kind, int unsigned gap,
                                               bit [1:0] word,
                                               int unsigned old_bytes, int unsigned new_bytes);
        option.per_instance = 1;

        cp_kind: coverpoint kind;           // ST_LD, ST_ST, LD_ST

        cp_gap: coverpoint gap {
            bins g[] = {[1:MAX_GAP]};
        }

        cp_word: coverpoint word;           // 0x40, 0x44, 0x48, 0x4C

        cp_old_size: coverpoint old_bytes {
            bins b = {1};
            bins h = {2};
            bins w = {4};
        }

        cp_new_size: coverpoint new_bytes {
            bins b = {1};
            bins h = {2};
            bins w = {4};
        }

        x_kind_gap: cross cp_kind, cp_gap;                    // 3 x 4 = 12

        // store -> load of the same word, at every word and gap
        x_st_ld_word_gap: cross cp_kind, cp_word, cp_gap {
            ignore_bins not_st_ld = binsof(cp_kind) intersect {ST_ST, LD_ST};
        }

        // access sizes of the older and younger instruction
        x_kind_sizes: cross cp_kind, cp_old_size, cp_new_size;  // 3 x 3 x 3 = 27
    endgroup

    // -------------------------------------------------------------------------
    // 5. Hazard unit (white box), sampled every clock
    // -------------------------------------------------------------------------
    // EX bypass, for the operands an instruction reads in EX
    covergroup cg_fwd_ex with function sample(fwd_e src1, fwd_e src2, bit use1, bit use2);
        option.per_instance = 1;
        cp_rs1: coverpoint src1 iff (use1);
        cp_rs2: coverpoint src2 iff (use2);
        x_rs1_rs2: cross cp_rs1, cp_rs2;
    endgroup

    // ID bypass for a branch / JALR, in the cycle it resolves
    covergroup cg_fwd_id with function sample(fwd_e src1, fwd_e src2, bit use2);
        option.per_instance = 1;
        cp_rs1: coverpoint src1 { ignore_bins wb_q = {FWD_WB_Q}; }
        cp_rs2: coverpoint src2 iff (use2) { ignore_bins wb_q = {FWD_WB_Q}; }
        x_rs1_rs2: cross cp_rs1, cp_rs2;
    endgroup

    covergroup cg_stall with function sample(stall_e cause);
        option.per_instance = 1;
        cp_cause: coverpoint cause {
            bins none             = {STALL_NONE};
            bins load_use         = {STALL_LOAD_USE};
            bins ctrl_ex          = {STALL_CTRL_EX};
            bins load_use_ctrl_ex = {STALL_LOAD_USE_CTRL_EX};
            bins ctrl_load        = {STALL_CTRL_LOAD};
            // branch / JALR right after a load: 2 stall cycles
            bins ctrl_after_load  = (STALL_LOAD_USE_CTRL_EX => STALL_CTRL_LOAD);
        }
    endgroup

    // -------------------------------------------------------------------------
    // Construction
    // -------------------------------------------------------------------------
    function new(string name = "rv_coverage", uvm_component parent = null);
        super.new(name, parent);
        cg_instr   = new();
        cg_order   = new();
        cg_reg_dep = new();
        cg_mem_dep = new();
        cg_fwd_ex  = new();
        cg_fwd_id  = new();
        cg_stall   = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        void'(uvm_config_db#(bit [31:0])::get(this, "", "body_start_pc", body_start_pc));
        void'(uvm_config_db#(bit [31:0])::get(this, "", "body_end_pc",   body_end_pc));
        if (!uvm_config_db#(virtual hazard_if)::get(this, "", "hvif", hvif)) begin
            `uvm_fatal("NOVIF", "virtual hazard_if not set for the coverage collector")
        end
        inst = this;
    endfunction

    // -------------------------------------------------------------------------
    // Analysis write: one retired instruction
    // -------------------------------------------------------------------------
    function void write(instruction t);
        class_e cl;
        int     off;

        n_seen++;
        if (t.pc < body_start_pc || t.pc >= body_end_pc) begin
            return;
        end

        n_sampled++;
        cl  = t.get_class();
        off = t.imm - instruction::DATA_OFF;     // 0-15 for loads and stores

        cg_instr.sample(t, cl, off[3:2], off[1:0]);

        if (hist.size() > 0) begin
            cg_order.sample(hist[0].get_class(), cl, hist[0].taken);
        end

        sample_reg_dep(t);
        sample_mem_dep(t);

        hist.push_front(t);
        if (hist.size() > MAX_GAP) begin
            void'(hist.pop_back());
        end
    endfunction

    function void sample_reg_dep(instruction t);
        case (t.get_class())
            instruction::CL_ALU_R, instruction::CL_BRANCH: begin
                sample_src(t, t.rs1, 1'b0);
                sample_src(t, t.rs2, 1'b1);
            end
            instruction::CL_ALU_I: sample_src(t, t.rs1, 1'b0);
            instruction::CL_STORE: sample_src(t, t.rs2, 1'b1);   // store data
            default: ;
        endcase
    endfunction

    // Closest older writer of register r within MAX_GAP instructions
    function void sample_src(instruction t, bit [4:0] r, bit is_rs2);
        foreach (hist[i]) begin
            if (hist[i].dest() == r) begin
                cg_reg_dep.sample(hist[i].get_class(), t.get_class(), i + 1, r, is_rs2);
                return;
            end
        end
    endfunction

    // Closest older access to the same data word
    function void sample_mem_dep(instruction t);
        class_e cl = t.get_class();
        int     w  = (t.imm - instruction::DATA_OFF) >> 2;

        if (!(cl inside {instruction::CL_LOAD, instruction::CL_STORE})) begin
            return;
        end
        foreach (hist[i]) begin
            class_e hc = hist[i].get_class();
            if (!(hc inside {instruction::CL_LOAD, instruction::CL_STORE}) ||
                ((hist[i].imm - instruction::DATA_OFF) >> 2) != w)
                continue;
            if (hc == instruction::CL_STORE && cl == instruction::CL_LOAD) begin
                cg_mem_dep.sample(ST_LD, i + 1, w, hist[i].mem_bytes(), t.mem_bytes());
            end
            else if (hc == instruction::CL_STORE && cl == instruction::CL_STORE) begin
                cg_mem_dep.sample(ST_ST, i + 1, w, hist[i].mem_bytes(), t.mem_bytes());
            end
            else if (hc == instruction::CL_LOAD && cl == instruction::CL_STORE) begin
                cg_mem_dep.sample(LD_ST, i + 1, w, hist[i].mem_bytes(), t.mem_bytes());
            end
            else begin
                continue;                       // load -> load: no dependency
            end
            return;
        end
    endfunction

    // -------------------------------------------------------------------------
    // Hazard unit, every clock
    // -------------------------------------------------------------------------
    task run_phase(uvm_phase phase);
        instruction ex_i = new();
        instruction id_i = new();
        bit         ex_ok, id_ok;
        fwd_e       s1, s2;
        stall_e     cause;

        forever begin
            @(hvif.cb);
            if (hvif.cb.rst_n !== 1'b1) begin
                continue;
            end

            // EX bypass (branches and JALR read their operands in ID)
            ex_ok = hvif.cb.valid_ex && ex_i.decode(hvif.cb.instr_ex);
            if (ex_ok && !(ex_i.get_class() inside {instruction::CL_BRANCH, instruction::CL_JUMP}) &&
                (ex_i.reads_rs1() || ex_i.reads_rs2())) begin
                s1 = hvif.cb.rs1_fwd_mem  ? FWD_MEM  :
                     hvif.cb.rs1_fwd_wb   ? FWD_WB   :
                     hvif.cb.rs1_fwd_wb_q ? FWD_WB_Q : FWD_NONE;
                s2 = hvif.cb.rs2_fwd_mem  ? FWD_MEM  :
                     hvif.cb.rs2_fwd_wb   ? FWD_WB   :
                     hvif.cb.rs2_fwd_wb_q ? FWD_WB_Q : FWD_NONE;
                cg_fwd_ex.sample(s1, s2, ex_i.reads_rs1() && ex_i.rs1 != 0,
                                         ex_i.reads_rs2() && ex_i.rs2 != 0);
            end

            id_ok = hvif.cb.valid_id && id_i.decode(hvif.cb.instr_id);

            // ID bypass for a branch / JALR, in the cycle it resolves (no stall)
            if (id_ok && (id_i.get_class() == instruction::CL_BRANCH || id_i.op == instruction::OP_JALR) &&
                !(hvif.cb.stall_load_use || hvif.cb.stall_ctrl_ex || hvif.cb.stall_ctrl_load)) begin
                s1 = hvif.cb.ctrl_rs1_fwd_mem ? FWD_MEM :
                     hvif.cb.ctrl_rs1_fwd_wb  ? FWD_WB  : FWD_NONE;
                s2 = hvif.cb.ctrl_rs2_fwd_mem ? FWD_MEM :
                     hvif.cb.ctrl_rs2_fwd_wb  ? FWD_WB  : FWD_NONE;
                cg_fwd_id.sample(s1, s2, id_i.get_class() == instruction::CL_BRANCH);
            end

            // Stall cause, while ID holds an instruction
            if (id_ok) begin
                if (hvif.cb.stall_load_use && hvif.cb.stall_ctrl_ex) cause = STALL_LOAD_USE_CTRL_EX;
                else if (hvif.cb.stall_load_use)                     cause = STALL_LOAD_USE;
                else if (hvif.cb.stall_ctrl_ex)                      cause = STALL_CTRL_EX;
                else if (hvif.cb.stall_ctrl_load)                    cause = STALL_CTRL_LOAD;
                else                                                 cause = STALL_NONE;
                cg_stall.sample(cause);
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // Reporting
    // -------------------------------------------------------------------------
    function void print_summary();
        $display("---------------- Functional coverage ----------------");
        $display("  body instructions sampled : %0d", n_sampled);
        $display("  cg_instr   : %6.2f%%", cg_instr.get_inst_coverage());
        $display("  cg_order   : %6.2f%%", cg_order.get_inst_coverage());
        $display("  cg_reg_dep : %6.2f%%", cg_reg_dep.get_inst_coverage());
        $display("  cg_mem_dep : %6.2f%%", cg_mem_dep.get_inst_coverage());
        $display("  cg_fwd_ex  : %6.2f%%", cg_fwd_ex.get_inst_coverage());
        $display("  cg_fwd_id  : %6.2f%%", cg_fwd_id.get_inst_coverage());
        $display("  cg_stall   : %6.2f%%", cg_stall.get_inst_coverage());
        $display("  (this run only; total over runs: make cov)");
        $display("-----------------------------------------------------");
    endfunction

    function void report_phase(uvm_phase phase);
        print_summary();
    endfunction

endclass

`endif
