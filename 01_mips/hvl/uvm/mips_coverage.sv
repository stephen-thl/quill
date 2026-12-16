// -----------------------------------------------------------------------------
// mips_coverage: functional coverage collector
// -----------------------------------------------------------------------------
// Functional coverage collector (uvm_subscriber).
//
// Transactions arrive through the subscriber's built-in uvm_analysis_imp
// (analysis_export), which calls write() for every committed instruction.
//
// Only the random body of the program is covered: the setup prologue
// (first skip_first instructions), every ADDI, and the trick-box store to
// 0xFC are ignored.
//
// Covergroups
//   cg_instr   : fields of single instructions, incl. BEQ taken/not taken
//   cg_order   : back-to-back instruction pairs, and what follows a BEQ
//   cg_reg_dep : register read-after-write dependencies, gap 1-4
//   cg_mem_dep : memory dependencies through 0x40-0x4C, gap 1-4
//
// Gap = distance in committed instructions (1 = back-to-back). For each
// source operand only the closest older producer within 4 instructions
// counts, because that is the value the operand really depends on.
// -----------------------------------------------------------------------------

`ifndef MIPS_COVERAGE_SV
`define MIPS_COVERAGE_SV

class mips_coverage extends uvm_subscriber #(instruction);
    `uvm_component_utils(mips_coverage)

    typedef instruction::op_e op_e;
    typedef enum {ST_LD, ST_ST, LD_ST} mem_kind_e;   // older -> younger

    localparam int MAX_GAP = 4;

    // Handle the testbench uses to print a summary just before $finish.
    static mips_coverage inst;

    int unsigned skip_first = 8;   // setup instructions (set by the testbench)
    int unsigned n_seen;           // all committed instructions
    int unsigned n_sampled;        // body instructions sampled

    instruction hist[$];           // hist[0] = previous body instruction

    // -------------------------------------------------------------------------
    // 1. Single-instruction fields
    // -------------------------------------------------------------------------
    covergroup cg_instr with function sample(instruction t);
        option.per_instance = 1;

        cp_op: coverpoint t.op {
            bins add_ = {instruction::OP_ADD};
            bins and_ = {instruction::OP_AND};
            bins lw_  = {instruction::OP_LW};
            bins sw_  = {instruction::OP_SW};
            bins beq_ = {instruction::OP_BEQ};
        }

        // rs is a register for ADD/AND/BEQ (it is the $0 base for LW/SW)
        cp_rs: coverpoint t.rs iff (t.op inside {instruction::OP_ADD,
                                                 instruction::OP_AND,
                                                 instruction::OP_BEQ}) {
            bins r[] = {[1:4]};
        }

        // rt: source for ADD/AND/BEQ/SW, destination for LW
        cp_rt: coverpoint t.rt {
            bins r[] = {[1:4]};
        }

        cp_rd: coverpoint t.rd iff (t.op inside {instruction::OP_ADD,
                                                 instruction::OP_AND}) {
            bins r[] = {[1:4]};
        }

        cp_addr: coverpoint t.imm iff (t.op inside {instruction::OP_LW,
                                                    instruction::OP_SW}) {
            bins a40 = {16'h0040};
            bins a44 = {16'h0044};
            bins a48 = {16'h0048};
            bins a4c = {16'h004C};
        }

        cp_offset: coverpoint t.imm iff (t.op == instruction::OP_BEQ) {
            bins off[] = {[1:4]};
        }

        cp_taken: coverpoint t.taken iff (t.op == instruction::OP_BEQ) {
            bins not_taken = {1'b0};
            bins taken     = {1'b1};
        }

        x_op_rs: cross cp_op, cp_rs {
            ignore_bins mem = binsof(cp_op.lw_) || binsof(cp_op.sw_);
        }

        x_op_rt: cross cp_op, cp_rt;

        x_op_rd: cross cp_op, cp_rd {
            ignore_bins not_alu = binsof(cp_op.lw_) || binsof(cp_op.sw_) ||
                                  binsof(cp_op.beq_);
        }

        x_op_addr: cross cp_op, cp_addr {
            ignore_bins not_mem = binsof(cp_op.add_) || binsof(cp_op.and_) ||
                                  binsof(cp_op.beq_);
        }

        x_offset_taken: cross cp_offset, cp_taken;
    endgroup

    // -------------------------------------------------------------------------
    // 2. Instruction order (previous -> current)
    // -------------------------------------------------------------------------
    covergroup cg_order with function sample(op_e prev, op_e cur, bit prev_taken);
        option.per_instance = 1;

        cp_prev: coverpoint prev {
            bins add_ = {instruction::OP_ADD};
            bins and_ = {instruction::OP_AND};
            bins lw_  = {instruction::OP_LW};
            bins sw_  = {instruction::OP_SW};
            bins beq_ = {instruction::OP_BEQ};
        }

        cp_cur: coverpoint cur {
            bins add_ = {instruction::OP_ADD};
            bins and_ = {instruction::OP_AND};
            bins lw_  = {instruction::OP_LW};
            bins sw_  = {instruction::OP_SW};
            bins beq_ = {instruction::OP_BEQ};
        }

        // Outcome of the previous instruction when it was a BEQ
        cp_prev_branch: coverpoint prev_taken iff (prev == instruction::OP_BEQ) {
            bins not_taken = {1'b0};
            bins taken     = {1'b1};
        }

        x_prev_cur:       cross cp_prev, cp_cur;          // 25 orders
        x_after_branch:   cross cp_prev_branch, cp_cur;   // next instr after taken / not-taken BEQ
    endgroup

    // -------------------------------------------------------------------------
    // 3. Register dependencies (RAW) and gaps
    // -------------------------------------------------------------------------
    covergroup cg_reg_dep with function sample(op_e prod, op_e cons,
                                               int unsigned gap,
                                               bit [4:0] r, bit is_rt);
        option.per_instance = 1;

        cp_prod: coverpoint prod {          // instructions that write a register
            bins add_ = {instruction::OP_ADD};
            bins and_ = {instruction::OP_AND};
            bins lw_  = {instruction::OP_LW};
        }

        cp_cons: coverpoint cons {          // instructions that read a register
            bins add_ = {instruction::OP_ADD};
            bins and_ = {instruction::OP_AND};
            bins sw_  = {instruction::OP_SW};
            bins beq_ = {instruction::OP_BEQ};
        }

        cp_gap: coverpoint gap {
            bins g[] = {[1:MAX_GAP]};
        }

        cp_reg: coverpoint r {
            bins reg_[] = {[1:4]};
        }

        cp_src: coverpoint is_rt {          // which consumer operand
            bins rs = {1'b0};
            bins rt = {1'b1};
        }

        x_prod_cons_gap: cross cp_prod, cp_cons, cp_gap;     // 3 x 4 x 4 = 48

        x_prod_cons_src: cross cp_prod, cp_cons, cp_src {
            ignore_bins sw_rs = binsof(cp_cons.sw_) && binsof(cp_src.rs);  // SW reads only rt
        }

        x_reg_gap: cross cp_reg, cp_gap;                      // 4 x 4 = 16
    endgroup

    // -------------------------------------------------------------------------
    // 4. Memory dependencies and gaps
    // -------------------------------------------------------------------------
    covergroup cg_mem_dep with function sample(mem_kind_e kind,
                                               int unsigned gap,
                                               bit [15:0] addr);
        option.per_instance = 1;

        cp_kind: coverpoint kind;           // ST_LD, ST_ST, LD_ST

        cp_gap: coverpoint gap {
            bins g[] = {[1:MAX_GAP]};
        }

        cp_addr: coverpoint addr {
            bins a40 = {16'h0040};
            bins a44 = {16'h0044};
            bins a48 = {16'h0048};
            bins a4c = {16'h004C};
        }

        x_kind_gap: cross cp_kind, cp_gap;                    // 3 x 4 = 12

        // SW -> LW of the same address, at every address and gap
        x_st_ld_addr_gap: cross cp_kind, cp_addr, cp_gap {
            ignore_bins not_st_ld = binsof(cp_kind) intersect {ST_ST, LD_ST};
        }
    endgroup

    // -------------------------------------------------------------------------
    // Construction
    // -------------------------------------------------------------------------
    function new(string name = "mips_coverage", uvm_component parent = null);
        super.new(name, parent);
        cg_instr   = new();
        cg_order   = new();
        cg_reg_dep = new();
        cg_mem_dep = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        void'(uvm_config_db#(int unsigned)::get(this, "", "skip_first", skip_first));
        inst = this;
    endfunction

    // -------------------------------------------------------------------------
    // Analysis write: one committed instruction
    // -------------------------------------------------------------------------
    function void write(instruction t);
        n_seen++;
        if (n_seen <= skip_first) begin
            return;
        end
        if (t.op == instruction::OP_ADDI) begin
            return;
        end
        if (t.op == instruction::OP_SW && t.imm == instruction::TRICKBOX_ADDR) begin
            return;
        end

        n_sampled++;

        cg_instr.sample(t);

        if (hist.size() > 0) begin
            cg_order.sample(hist[0].op, t.op, hist[0].taken);
        end

        sample_reg_dep(t);
        sample_mem_dep(t);

        hist.push_front(t);
        if (hist.size() > MAX_GAP) begin
            void'(hist.pop_back());
        end
    endfunction

    // Register written by an instruction (0 = none)
    static function bit [4:0] dest_of(instruction t);
        case (t.op)
            instruction::OP_ADD,
            instruction::OP_AND: return t.rd;
            instruction::OP_LW:  return t.rt;
            default:             return 5'd0;
        endcase
    endfunction

    function void sample_reg_dep(instruction t);
        if (t.op inside {instruction::OP_ADD, instruction::OP_AND, instruction::OP_BEQ}) begin
            sample_src(t, t.rs, 1'b0);
            sample_src(t, t.rt, 1'b1);
        end
        else if (t.op == instruction::OP_SW) begin
            sample_src(t, t.rt, 1'b1);       // store data
        end
    endfunction

    // Closest older writer of register r within MAX_GAP instructions
    function void sample_src(instruction t, bit [4:0] r, bit is_rt);
        foreach (hist[i]) begin
            if (dest_of(hist[i]) == r) begin
                cg_reg_dep.sample(hist[i].op, t.op, i + 1, r, is_rt);
                return;
            end
        end
    endfunction

    function void sample_mem_dep(instruction t);
        if (t.op == instruction::OP_LW) begin
            // closest older store to the same address
            foreach (hist[i]) begin
                if (hist[i].op == instruction::OP_SW && hist[i].imm == t.imm) begin
                    cg_mem_dep.sample(ST_LD, i + 1, t.imm);
                    return;
                end
            end
        end
        else if (t.op == instruction::OP_SW) begin
            // closest older load or store to the same address
            foreach (hist[i]) begin
                if (hist[i].op inside {instruction::OP_LW, instruction::OP_SW} &&
                    hist[i].imm == t.imm) begin
                    cg_mem_dep.sample((hist[i].op == instruction::OP_SW) ? ST_ST : LD_ST,
                                      i + 1, t.imm);
                    return;
                end
            end
        end
    endfunction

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
        $display("  (this run only; total over runs: make cov)");
        $display("-----------------------------------------------------");
    endfunction

    function void report_phase(uvm_phase phase);
        print_summary();
    endfunction

endclass

`endif
