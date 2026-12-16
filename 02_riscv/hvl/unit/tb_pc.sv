`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_pc: directed testbench for pc
// -----------------------------------------------------------------------------

module tb_pc;

    import core_pkg::*;
    import isa_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------

    localparam time CLK_PERIOD = 10ns;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic                  clk;
    logic                  rst_n;

    logic                  pc_en;

    branch_t               branch;
    jump_t                 jump;
    logic                  branch_taken;

    logic [DATA_WIDTH-1:0] instr_pc;
    logic [DATA_WIDTH-1:0] imm;
    logic [DATA_WIDTH-1:0] rs1_data;

    logic [DATA_WIDTH-1:0] pc;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    pc u_dut (
        .clk_i          (clk),
        .rst_ni         (rst_n),

        .pc_en_i        (pc_en),

        .branch_i       (branch),
        .jump_i         (jump),
        .branch_taken_i (branch_taken),

        .instr_pc_i     (instr_pc),
        .imm_i          (imm),
        .rs1_data_i     (rs1_data),

        .pc_o           (pc)
    );

    // -------------------------------------------------------------------------
    // Clock generation
    // -------------------------------------------------------------------------

    initial begin
        clk = 1'b0;

        forever begin
            #(CLK_PERIOD / 2) clk = ~clk;
        end
    end

    // -------------------------------------------------------------------------
    // Reset
    // -------------------------------------------------------------------------

    task automatic reset_dut();
        pc_en        = 1'b0;
        branch       = BR_NONE;
        jump         = JUMP_NONE;
        branch_taken = 1'b0;
        instr_pc     = '0;
        imm          = '0;
        rs1_data     = '0;
        rst_n        = 1'b1;
        #1;
        rst_n = 1'b0;
        #1;

        if (pc === '0) begin
            pass_count++;
            $display("PASS | %-18s | PC = %08h", "RESET", pc);
        end
        else begin
            fail_count++;
            $error("FAIL | %-18s | Expected = %08h | Actual = %08h", "RESET", '0, pc);
        end

        rst_n = 1'b1;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // PC check
    // -------------------------------------------------------------------------

    task automatic check_pc(input string test_name, input logic [DATA_WIDTH-1:0] expected);
        if (pc === expected) begin
            pass_count++;
            $display("PASS | %-18s | PC = %08h", test_name, pc);
        end
        else begin
            fail_count++;
            $error("FAIL | %-18s | Expected = %08h | Actual = %08h", test_name, expected, pc);
        end
    endtask

    // -------------------------------------------------------------------------
    // Sequential PC update
    // -------------------------------------------------------------------------

    task automatic step_pc();
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_NONE;
        branch_taken = 1'b0;
        imm          = '0;
        rs1_data     = '0;
        @(posedge clk);
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        logic [DATA_WIDTH-1:0] pc_before;

        $display("\n========================================");
        $display("Directed Program Counter Tests");
        $display("========================================\n");

        // Reset
        $display("[TEST] Reset");
        reset_dut();

        // Sequential PC
        $display("\n[TEST] Sequential PC");
        step_pc();
        check_pc("SEQUENTIAL", DATA_WIDTH'(PC_INCR));
        step_pc();
        check_pc("SEQUENTIAL", DATA_WIDTH'(2 * PC_INCR));
        step_pc();
        check_pc("SEQUENTIAL", DATA_WIDTH'(3 * PC_INCR));

        // PC stall
        $display("\n[TEST] PC stall");
        pc_before = pc;
        @(negedge clk);
        pc_en = 1'b0;
        @(posedge clk);
        #1;
        check_pc("STALL", pc_before);

        // Resume after stall
        $display("\n[TEST] Resume after stall");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_NONE;
        branch_taken = 1'b0;
        @(posedge clk);
        #1;
        check_pc("RESUME", pc_before + DATA_WIDTH'(PC_INCR));

        // Branch not taken
        $display("\n[TEST] Branch not taken");
        pc_before = pc;
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_EQ;
        jump         = JUMP_NONE;
        branch_taken = 1'b0;
        instr_pc     = 32'h0000_0100;
        imm          = 32'h0000_0020;
        @(posedge clk);
        #1;
        check_pc("BRANCH NOT TAKEN", pc_before + DATA_WIDTH'(PC_INCR));

        // Branch taken - positive offset
        $display("\n[TEST] Branch taken positive");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_EQ;
        jump         = JUMP_NONE;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_0100;
        imm          = 32'h0000_0020;
        @(posedge clk);
        #1;
        check_pc("BRANCH +OFFSET", 32'h0000_0120);

        // Branch taken - negative offset
        // 0x100 + (-0x20) = 0xE0
        $display("\n[TEST] Branch taken negative");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NE;
        jump         = JUMP_NONE;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_0100;
        imm          = 32'hFFFF_FFE0;
        @(posedge clk);
        #1;
        check_pc("BRANCH -OFFSET", 32'h0000_00E0);

        // BR_NONE must ignore branch_taken
        $display("\n[TEST] BR_NONE");
        pc_before = pc;
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_NONE;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_1000;
        imm          = 32'h0000_0100;
        @(posedge clk);
        #1;
        check_pc("BR_NONE", pc_before + DATA_WIDTH'(PC_INCR));

        // JAL
        $display("\n[TEST] JAL");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_JAL;
        branch_taken = 1'b0;
        instr_pc     = 32'h0000_0200;
        imm          = 32'h0000_0040;
        @(posedge clk);
        #1;
        check_pc("JAL", 32'h0000_0240);

        // JAL negative offset
        $display("\n[TEST] JAL negative offset");
        @(negedge clk);
        pc_en    = 1'b1;
        branch   = BR_NONE;
        jump     = JUMP_JAL;
        instr_pc = 32'h0000_0200;
        imm      = 32'hFFFF_FFC0;
        @(posedge clk);
        #1;
        check_pc("JAL -OFFSET", 32'h0000_01C0);

        // JALR even target
        // 0x1000 + 0x20 = 0x1020
        $display("\n[TEST] JALR");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_JALR;
        branch_taken = 1'b0;
        rs1_data     = 32'h0000_1000;
        imm          = 32'h0000_0020;
        @(posedge clk);
        #1;
        check_pc("JALR", 32'h0000_1020);

        // JALR clears bit 0
        // 0x1000 + 0x21 = 0x1021
        //                        v
        //                     0x1020
        $display("\n[TEST] JALR bit 0 clear");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_NONE;
        jump         = JUMP_JALR;
        branch_taken = 1'b0;
        rs1_data     = 32'h0000_1000;
        imm          = 32'h0000_0021;
        @(posedge clk);
        #1;
        check_pc("JALR BIT0 CLEAR", 32'h0000_1020);

        // Jump priority over branch
        $display("\n[TEST] Jump priority");
        @(negedge clk);
        pc_en        = 1'b1;
        branch       = BR_EQ;
        jump         = JUMP_JAL;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_2000;
        imm          = 32'h0000_0040;
        @(posedge clk);
        #1;

        // Both branch and JAL would use the same target with the current
        // inputs, so use JALR below for an observable priority check.

        @(negedge clk);
        branch       = BR_EQ;
        jump         = JUMP_JALR;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_2000;
        rs1_data     = 32'h0000_3000;
        imm          = 32'h0000_0020;
        @(posedge clk);
        #1;

        // Branch target = 0x2020
        // JALR target   = 0x3020
        //
        // JALR must win.

        check_pc("JUMP PRIORITY", 32'h0000_3020);

        // Stall during taken branch
        $display("\n[TEST] Stall during branch");
        pc_before = pc;
        @(negedge clk);
        pc_en        = 1'b0;
        branch       = BR_EQ;
        jump         = JUMP_NONE;
        branch_taken = 1'b1;
        instr_pc     = 32'h0000_4000;
        imm          = 32'h0000_0100;
        @(posedge clk);
        #1;
        check_pc("STALL + BRANCH", pc_before);

        // Stall during jump
        $display("\n[TEST] Stall during jump");
        pc_before = pc;
        @(negedge clk);
        pc_en    = 1'b0;
        jump     = JUMP_JAL;
        instr_pc = 32'h0000_5000;
        imm      = 32'h0000_0100;
        @(posedge clk);
        #1;
        check_pc("STALL + JUMP", pc_before);

        // Asynchronous reset
        $display("\n[TEST] Asynchronous reset");

        // Assert reset away from positive clock edge.

        @(negedge clk);
        #2;
        rst_n = 1'b0;
        #1;
        check_pc("ASYNC RESET", 32'h0000_0000);

        rst_n = 1'b1;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        rst_n        = 1'b1;
        pc_en        = 1'b0;
        branch       = BR_NONE;
        jump         = JUMP_NONE;
        branch_taken = 1'b0;
        instr_pc     = '0;
        imm          = '0;
        rs1_data     = '0;
        directed_tests();

        $display("\n========================================");
        $display("Program Counter Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL PROGRAM COUNTER TESTS PASSED");
        end
        else begin
            $error("PROGRAM COUNTER TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_pc.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_pc, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_pc.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_pc);
`endif
        end
    end

endmodule
