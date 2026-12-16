`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_instr_reg: directed testbench for instr_reg
// -----------------------------------------------------------------------------

module tb_instr_reg;

    import core_pkg::*;
    import isa_pkg::*;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------

    localparam time CLK_PERIOD = 10ns;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic                   clk;
    logic                   rst_n;

    logic                   instr_en;
    logic                   flush;

    logic [INSTR_WIDTH-1:0] mem_data;
    logic [DATA_WIDTH-1:0]  pc_in;

    logic [INSTR_WIDTH-1:0] instr;
    logic [DATA_WIDTH-1:0]  pc_out;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    instr_reg u_dut (
        .clk_i      (clk),
        .rst_ni     (rst_n),

        .instr_en_i (instr_en),
        .flush_i    (flush),

        .mem_data_i (mem_data),
        .pc_i       (pc_in),

        .instr_o    (instr),
        .pc_o       (pc_out)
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
    // Output check
    // -------------------------------------------------------------------------

    task automatic check_outputs (
        input string                  test_name,
        input logic [INSTR_WIDTH-1:0] expected_instr,
        input logic [DATA_WIDTH-1:0]  expected_pc
    );
        if ((instr === expected_instr) &&
            (pc_out === expected_pc)) begin
            pass_count++;
            $display("PASS | %-20s | Instr = %08h | PC = %08h", test_name, instr, pc_out);
        end
        else begin
            fail_count++;

            $error("FAIL | %-20s | Instr Exp = %08h Act = %08h | PC Exp = %08h Act = %08h",
                   test_name, expected_instr, instr, expected_pc, pc_out);
        end
    endtask

    // -------------------------------------------------------------------------
    // Reset
    // -------------------------------------------------------------------------

    task automatic reset_dut();
        instr_en = 1'b0;
        flush    = 1'b0;
        mem_data = '0;
        pc_in    = '0;
        rst_n    = 1'b1;
        #1;
        rst_n = 1'b0;
        #1;
        check_outputs("RESET", NOP_INSTR, '0);

        rst_n = 1'b1;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Capture
    // -------------------------------------------------------------------------

    task automatic capture (
        input logic [INSTR_WIDTH-1:0] test_instr,
        input logic [DATA_WIDTH-1:0]  test_pc
    );
        @(negedge clk);
        instr_en = 1'b1;
        flush    = 1'b0;
        mem_data = test_instr;
        pc_in    = test_pc;
        @(posedge clk);
        #1;
        check_outputs("CAPTURE", test_instr, test_pc);
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        logic [INSTR_WIDTH-1:0] saved_instr;
        logic [DATA_WIDTH-1:0]  saved_pc;

        $display("\n========================================");
        $display("Directed Instruction Register Tests");
        $display("========================================\n");

        // Reset
        $display("[TEST] Reset");
        reset_dut();

        // Normal capture
        $display("\n[TEST] Normal capture");

        capture(
            32'h0050_0093,     // addi x1, x0, 5
            32'h0000_0100
        );

        capture(
            32'h0030_0113,     // addi x2, x0, 3
            32'h0000_0104
        );

        // Stall / hold
        $display("\n[TEST] Hold");
        saved_instr = instr;
        saved_pc    = pc_out;
        @(negedge clk);
        instr_en = 1'b0;
        flush    = 1'b0;

        // Inputs deliberately change.
        mem_data = 32'h0020_81B3;
        pc_in    = 32'h0000_0108;
        @(posedge clk);
        #1;
        check_outputs("HOLD", saved_instr, saved_pc);

        // Resume after hold
        $display("\n[TEST] Resume");

        capture(
            32'h0020_81B3,     // add x3, x1, x2
            32'h0000_0108
        );

        // Flush
        // Important:
        // flush only replaces instruction with NOP.
        // PC remains unchanged.
        $display("\n[TEST] Flush");
        saved_pc = pc_out;
        @(negedge clk);
        instr_en = 1'b0;
        flush    = 1'b1;
        mem_data = 32'hFFFF_FFFF;
        pc_in    = 32'hDEAD_BEEF;
        @(posedge clk);
        #1;
        check_outputs("FLUSH", NOP_INSTR, saved_pc);

        // Capture after flush
        $display("\n[TEST] Capture after flush");

        capture(
            32'h0041_8203,     // lw x4, 4(x3)
            32'h0000_010C
        );

        // Flush has priority over enable
        $display("\n[TEST] Flush priority");
        saved_pc = pc_out;
        @(negedge clk);
        instr_en = 1'b1;
        flush    = 1'b1;
        mem_data = 32'h0020_8223;
        pc_in    = 32'h0000_0110;
        @(posedge clk);
        #1;
        check_outputs("FLUSH > ENABLE", NOP_INSTR, saved_pc);

        // Synchronous capture timing
        // Input changes must not affect output before posedge.
        $display("\n[TEST] Capture timing");
        capture(32'h0050_0093, 32'h0000_0200);

        saved_instr = instr;
        saved_pc    = pc_out;
        @(negedge clk);
        instr_en = 1'b1;
        flush    = 1'b0;
        mem_data = 32'h0030_0113;
        pc_in    = 32'h0000_0204;

        // No positive edge yet.
        #1;
        check_outputs("BEFORE POSEDGE", saved_instr, saved_pc);

        @(posedge clk);
        #1;
        check_outputs("AFTER POSEDGE", 32'h0030_0113, 32'h0000_0204);

        // Consecutive captures
        $display("\n[TEST] Consecutive captures");
        capture(32'h0010_0093, 32'h0000_0300);
        capture(32'h0020_0113, 32'h0000_0304);
        capture(32'h0030_0193, 32'h0000_0308);

        // Asynchronous reset
        $display("\n[TEST] Asynchronous reset");
        capture(32'h0020_81B3, 32'h0000_0400);

        // Assert reset away from positive clock edge.
        @(negedge clk);
        #2;
        rst_n = 1'b0;
        #1;
        check_outputs("ASYNC RESET", NOP_INSTR, '0);

        rst_n = 1'b1;
        #1;

        // Reset priority
        // reset > flush > enable
        $display("\n[TEST] Reset priority");
        capture(32'h0050_0093, 32'h0000_0500);

        @(negedge clk);
        instr_en = 1'b1;
        flush    = 1'b1;
        mem_data = 32'hFFFF_FFFF;
        pc_in    = 32'hDEAD_BEEF;
        rst_n    = 1'b0;
        #1;
        check_outputs("RESET PRIORITY", NOP_INSTR, '0);

        rst_n = 1'b1;
        flush = 1'b0;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        rst_n    = 1'b1;
        instr_en = 1'b0;
        flush    = 1'b0;
        mem_data = '0;
        pc_in    = '0;
        directed_tests();

        $display("\n========================================");
        $display("Instruction Register Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL INSTRUCTION REGISTER TESTS PASSED");
        end
        else begin
            $error("INSTRUCTION REGISTER TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_instr_reg.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_instr_reg, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_instr_reg.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_instr_reg);
`endif
        end
    end

endmodule
