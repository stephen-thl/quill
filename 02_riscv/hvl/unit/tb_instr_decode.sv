`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_instr_decode: directed testbench for instr_decode
// -----------------------------------------------------------------------------

module tb_instr_decode;

    import core_pkg::*;
    import alu_pkg::*;
    import ctrl_pkg::*;
    import isa_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] instr;

    instr_code_t instr_code;

    logic [REG_ADDR_WIDTH-1:0] rs1_addr;
    logic [REG_ADDR_WIDTH-1:0] rs2_addr;
    logic [REG_ADDR_WIDTH-1:0] rd_addr;

    logic rs1_used;
    logic rs2_used;

    imm_sel_t imm_sel;
    branch_t  branch;
    jump_t    jump;

    ex_ctrl_t  ex_ctrl;
    mem_ctrl_t mem_ctrl;
    wb_ctrl_t  wb_ctrl;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // Expected result
    // -------------------------------------------------------------------------

    typedef struct {
        instr_code_t instr_code;

        logic rs1_used;
        logic rs2_used;

        imm_sel_t imm_sel;
        branch_t  branch;
        jump_t    jump;

        alu_op_t    alu_op;
        alu_src_a_t alu_src_a;
        alu_src_b_t alu_src_b;

        rw_mode_t   mem_rw;
        mem_size_t  mem_size;
        load_sign_t load_sign;

        logic    reg_write;
        wb_sel_t wb_sel;
    } expected_t;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    instr_decode u_dut (
        .instr_i      (instr),

        .instr_code_o (instr_code),

        .rs1_addr_o   (rs1_addr),
        .rs2_addr_o   (rs2_addr),
        .rd_addr_o    (rd_addr),

        .rs1_used_o   (rs1_used),
        .rs2_used_o   (rs2_used),

        .imm_sel_o    (imm_sel),
        .branch_o     (branch),
        .jump_o       (jump),

        .ex_ctrl_o    (ex_ctrl),
        .mem_ctrl_o   (mem_ctrl),
        .wb_ctrl_o    (wb_ctrl)
    );

    // -------------------------------------------------------------------------
    // Default expected control
    // -------------------------------------------------------------------------

    function automatic expected_t default_expected();
        expected_t exp;

        exp.instr_code = INSTR_INVALID;
        exp.rs1_used   = 1'b0;
        exp.rs2_used   = 1'b0;
        exp.imm_sel    = IMM_NONE;
        exp.branch     = BR_NONE;
        exp.jump       = JUMP_NONE;
        exp.alu_op     = ALU_ADD;
        exp.alu_src_a  = ALU_SRC_RS1;
        exp.alu_src_b  = ALU_SRC_RS2;
        exp.mem_rw     = RW_READ;
        exp.mem_size   = MEM_WORD;
        exp.load_sign  = LOAD_SIGNED;
        exp.reg_write  = 1'b0;
        exp.wb_sel     = WB_ALU;
        return exp;
    endfunction

    // -------------------------------------------------------------------------
    // Test task
    // -------------------------------------------------------------------------

    task automatic check_decode(input logic [DATA_WIDTH-1:0] test_instr, input expected_t expected);
        bit failed;

        instr = test_instr;
        #1;
        failed = 1'b0;

        if (instr_code !== expected.instr_code) begin
            failed = 1'b1;
        end

        if (rs1_used !== expected.rs1_used) begin
            failed = 1'b1;
        end

        if (rs2_used !== expected.rs2_used) begin
            failed = 1'b1;
        end

        if (imm_sel !== expected.imm_sel) begin
            failed = 1'b1;
        end

        if (branch !== expected.branch) begin
            failed = 1'b1;
        end

        if (jump !== expected.jump) begin
            failed = 1'b1;
        end

        if (ex_ctrl.alu_op !== expected.alu_op) begin
            failed = 1'b1;
        end

        if (ex_ctrl.alu_src_a !== expected.alu_src_a) begin
            failed = 1'b1;
        end

        if (ex_ctrl.alu_src_b !== expected.alu_src_b) begin
            failed = 1'b1;
        end

        if (mem_ctrl.mem_rw !== expected.mem_rw) begin
            failed = 1'b1;
        end

        if (mem_ctrl.mem_size !== expected.mem_size) begin
            failed = 1'b1;
        end

        if (mem_ctrl.load_sign !== expected.load_sign) begin
            failed = 1'b1;
        end

        if (wb_ctrl.reg_write !== expected.reg_write) begin
            failed = 1'b1;
        end

        if (wb_ctrl.wb_sel !== expected.wb_sel) begin
            failed = 1'b1;
        end

        // Register addresses are always extracted directly from instr_i.

        if (rs1_addr !== test_instr[RS1_MSB:RS1_LSB]) begin
            failed = 1'b1;
        end

        if (rs2_addr !== test_instr[RS2_MSB:RS2_LSB]) begin
            failed = 1'b1;
        end

        if (rd_addr !== test_instr[RD_MSB:RD_LSB]) begin
            failed = 1'b1;
        end

        if (!failed) begin
            pass_count++;

            $display("PASS | %-13s | Instr = %08h | rs1 = %02d | rs2 = %02d | rd = %02d",
                     expected.instr_code.name(), test_instr, rs1_addr, rs2_addr, rd_addr);
        end
        else begin
            fail_count++;

            $error("FAIL | Expected = %-13s | Actual = %-13s | Instr = %08h",
                   expected.instr_code.name(), instr_code.name(), test_instr);

            $display("       rs1_used : expected=%0b actual=%0b", expected.rs1_used, rs1_used);
            $display("       rs2_used : expected=%0b actual=%0b", expected.rs2_used, rs2_used);

            $display("       imm_sel  : expected=%s actual=%s",
                     expected.imm_sel.name(), imm_sel.name());

            $display("       branch   : expected=%s actual=%s",
                     expected.branch.name(), branch.name());

            $display("       jump     : expected=%s actual=%s",
                     expected.jump.name(), jump.name());

            $display("       alu_op   : expected=%s actual=%s",
                     expected.alu_op.name(), ex_ctrl.alu_op.name());

            $display("       src_a    : expected=%s actual=%s",
                     expected.alu_src_a.name(), ex_ctrl.alu_src_a.name());

            $display("       src_b    : expected=%s actual=%s",
                     expected.alu_src_b.name(), ex_ctrl.alu_src_b.name());

            $display("       mem_rw   : expected=%s actual=%s",
                     expected.mem_rw.name(), mem_ctrl.mem_rw.name());

            $display("       mem_size : expected=%s actual=%s",
                     expected.mem_size.name(), mem_ctrl.mem_size.name());

            $display("       load_sign: expected=%s actual=%s",
                     expected.load_sign.name(), mem_ctrl.load_sign.name());

            $display("       reg_write: expected=%0b actual=%0b",
                     expected.reg_write, wb_ctrl.reg_write);

            $display("       wb_sel   : expected=%s actual=%s",
                     expected.wb_sel.name(), wb_ctrl.wb_sel.name());
        end
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        expected_t exp;

        $display("\n========================================");
        $display("Directed Instruction Decoder Tests");
        $display("========================================\n");

        // R-type
        exp            = default_expected();
        exp.instr_code = INSTR_ADD;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_ADD;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_81B3, exp);   // add x3, x1, x2

        exp            = default_expected();
        exp.instr_code = INSTR_SUB;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SUB;
        exp.reg_write  = 1'b1;
        check_decode(32'h4020_81B3, exp);   // sub x3, x1, x2

        exp            = default_expected();
        exp.instr_code = INSTR_SLL;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SLL;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_91B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SLT;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SLT;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_A1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SLTU;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SLTU;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_B1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_XOR;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_XOR;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_C1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SRL;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SRL;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_D1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SRA;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_SRA;
        exp.reg_write  = 1'b1;
        check_decode(32'h4020_D1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_OR;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_OR;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_E1B3, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_AND;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.alu_op     = ALU_AND;
        exp.reg_write  = 1'b1;
        check_decode(32'h0020_F1B3, exp);

        // I-type ALU
        exp            = default_expected();
        exp.instr_code = INSTR_ADDI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_ADD;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_8193, exp);   // addi x3, x1, 12

        exp            = default_expected();
        exp.instr_code = INSTR_SLTI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_SLT;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_A193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SLTIU;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_SLTU;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_B193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_XORI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_XOR;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_C193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_ORI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_OR;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_E193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_ANDI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_AND;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h00C0_F193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SLLI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_SLL;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h0030_9193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SRLI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_SRL;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h0030_D193, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_SRAI;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_op     = ALU_SRA;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h4030_D193, exp);

        // Load
        exp            = default_expected();
        exp.instr_code = INSTR_LB;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_size   = MEM_BYTE;
        exp.load_sign  = LOAD_SIGNED;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_MEM;
        check_decode(32'h0040_8183, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_LH;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_size   = MEM_HALF;
        exp.load_sign  = LOAD_SIGNED;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_MEM;
        check_decode(32'h0040_9183, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_LW;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_size   = MEM_WORD;
        exp.load_sign  = LOAD_SIGNED;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_MEM;
        check_decode(32'h0040_A183, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_LBU;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_size   = MEM_BYTE;
        exp.load_sign  = LOAD_UNSIGNED;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_MEM;
        check_decode(32'h0040_C183, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_LHU;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_size   = MEM_HALF;
        exp.load_sign  = LOAD_UNSIGNED;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_MEM;
        check_decode(32'h0040_D183, exp);

        // Store
        exp            = default_expected();
        exp.instr_code = INSTR_SB;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.imm_sel    = IMM_S;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.mem_rw     = RW_WRITE;
        exp.mem_size   = MEM_BYTE;
        check_decode(32'h0020_8223, exp);

        exp.mem_size   = MEM_HALF;
        exp.instr_code = INSTR_SH;
        check_decode(32'h0020_9223, exp);

        exp.mem_size   = MEM_WORD;
        exp.instr_code = INSTR_SW;
        check_decode(32'h0020_A223, exp);

        // Branch
        exp            = default_expected();
        exp.instr_code = INSTR_BEQ;
        exp.rs1_used   = 1'b1;
        exp.rs2_used   = 1'b1;
        exp.imm_sel    = IMM_B;
        exp.branch     = BR_EQ;
        check_decode(32'h0020_8463, exp);

        exp.branch     = BR_NE;
        exp.instr_code = INSTR_BNE;
        check_decode(32'h0020_9463, exp);

        exp.branch     = BR_LT;
        exp.instr_code = INSTR_BLT;
        check_decode(32'h0020_C463, exp);

        exp.branch     = BR_GE;
        exp.instr_code = INSTR_BGE;
        check_decode(32'h0020_D463, exp);

        exp.branch     = BR_LTU;
        exp.instr_code = INSTR_BLTU;
        check_decode(32'h0020_E463, exp);

        exp.branch     = BR_GEU;
        exp.instr_code = INSTR_BGEU;
        check_decode(32'h0020_F463, exp);

        // Jump
        exp            = default_expected();
        exp.instr_code = INSTR_JAL;
        exp.imm_sel    = IMM_J;
        exp.jump       = JUMP_JAL;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_PC_PLUS4;
        check_decode(32'h0080_01EF, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_JALR;
        exp.rs1_used   = 1'b1;
        exp.imm_sel    = IMM_I;
        exp.jump       = JUMP_JALR;
        exp.reg_write  = 1'b1;
        exp.wb_sel     = WB_PC_PLUS4;
        check_decode(32'h0080_81E7, exp);

        // Upper immediate
        exp            = default_expected();
        exp.instr_code = INSTR_LUI;
        exp.imm_sel    = IMM_U;
        exp.alu_src_a  = ALU_SRC_ZERO;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h1234_51B7, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_AUIPC;
        exp.imm_sel    = IMM_U;
        exp.alu_src_a  = ALU_SRC_PC;
        exp.alu_src_b  = ALU_SRC_IMM;
        exp.reg_write  = 1'b1;
        check_decode(32'h1234_5197, exp);

        // System
        exp            = default_expected();
        exp.instr_code = INSTR_ECALL;
        check_decode(32'h0000_0073, exp);

        exp            = default_expected();
        exp.instr_code = INSTR_EBREAK;
        check_decode(32'h0010_0073, exp);

        // Invalid
        exp = default_expected();

        // Unsupported opcode
        check_decode(32'hFFFF_FFFF, exp);

        // Invalid R-type funct7
        check_decode(32'h0220_81B3, exp);

        // Invalid load funct3
        check_decode(32'h0040_B183, exp);

        // Invalid store funct3
        check_decode(32'h0020_B223, exp);

        // Invalid branch funct3
        check_decode(32'h0020_A463, exp);

        // Invalid JALR funct3
        check_decode(32'h0080_91E7, exp);
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        instr = '0;
        #1;
        directed_tests();

        $display("\n========================================");
        $display("Instruction Decoder Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL INSTRUCTION DECODER TESTS PASSED");
        end
        else begin
            $error("INSTRUCTION DECODER TEST FAILED: %0d failures", fail_count);
        end

        $finish;
    end

    // -------------------------------------------------------------------------
    // Waveform: FSDB (+define+FSDB) or VCD (+define+VCD)
    // -------------------------------------------------------------------------

    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_instr_decode.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_instr_decode, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_instr_decode.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_instr_decode);
`endif
        end
    end

endmodule
