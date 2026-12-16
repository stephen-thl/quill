`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_imm_gen: directed testbench for imm_gen
// -----------------------------------------------------------------------------

module tb_imm_gen;

    import core_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] instr;
    imm_sel_t              imm_sel;
    logic [DATA_WIDTH-1:0] imm;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    imm_gen u_dut (
        .instr_i   (instr),
        .imm_sel_i (imm_sel),
        .imm_o     (imm)
    );

    // -------------------------------------------------------------------------
    // Reference model
    // -------------------------------------------------------------------------

    function automatic logic [DATA_WIDTH-1:0] imm_reference (
        input logic [DATA_WIDTH-1:0] instr_ref,
        input imm_sel_t              sel
    );
        case (sel)
            IMM_I: begin
                imm_reference = {
                    {20{instr_ref[31]}},
                    instr_ref[31:20]
                };
            end

            IMM_S: begin
                imm_reference = {
                    {20{instr_ref[31]}},
                    instr_ref[31:25],
                    instr_ref[11:7]
                };
            end

            IMM_B: begin
                imm_reference = {
                    {19{instr_ref[31]}},
                    instr_ref[31],
                    instr_ref[7],
                    instr_ref[30:25],
                    instr_ref[11:8],
                    1'b0
                };
            end

            IMM_U: begin
                imm_reference = {
                    instr_ref[31:12],
                    12'b0
                };
            end

            IMM_J: begin
                imm_reference = {
                    {11{instr_ref[31]}},
                    instr_ref[31],
                    instr_ref[19:12],
                    instr_ref[20],
                    instr_ref[30:21],
                    1'b0
                };
            end

            default: begin
                imm_reference = '0;
            end
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Test task
    // -------------------------------------------------------------------------

    task automatic check_imm(input imm_sel_t sel, input logic [DATA_WIDTH-1:0] test_instr);
        logic [DATA_WIDTH-1:0] expected;

        imm_sel = sel;
        instr   = test_instr;
        #1;
        expected = imm_reference(test_instr, sel);

        if (imm === expected) begin
            pass_count++;
            $display("PASS | %-8s | Instr = %08h | Imm = %08h", sel.name(), test_instr, imm);
        end
        else begin
            fail_count++;

            $error("FAIL | %-8s | Instr = %08h | Expected = %08h | Actual = %08h",
                   sel.name(), test_instr, expected, imm);
        end
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        $display("\n========================================");
        $display("Directed Immediate Generator Tests");
        $display("========================================\n");

        // IMM_NONE
        check_imm(IMM_NONE, 32'h0000_0000);
        check_imm(IMM_NONE, 32'hFFFF_FFFF);
        check_imm(IMM_NONE, 32'h1234_5678);

        // I-type
        // imm[11:0] = instr[31:20]
        // imm = 0
        check_imm(IMM_I, 32'h0000_0000);

        // imm = 1
        check_imm(IMM_I, 32'h0010_0000);

        // imm = 0x7FF
        check_imm(IMM_I, 32'h7FF0_0000);

        // imm = -2048 = 0xFFFF_F800
        check_imm(IMM_I, 32'h8000_0000);

        // imm = -1 = 0xFFFF_FFFF
        check_imm(IMM_I, 32'hFFF0_0000);

        // addi-style immediate -4
        check_imm(IMM_I, 32'hFFC0_0000);

        // S-type
        // imm[11:5] = instr[31:25]
        // imm[4:0]  = instr[11:7]
        // imm = 0
        check_imm(IMM_S, 32'h0000_0000);

        // imm = 12
        check_imm(IMM_S, 32'h0000_0600);

        // imm = 0x7FF
        check_imm(IMM_S, 32'h7E00_0F80);

        // imm = -2048
        check_imm(IMM_S, 32'h8000_0000);

        // imm = -1
        check_imm(IMM_S, 32'hFE00_0F80);

        // B-type
        // imm[12]   = instr[31]
        // imm[11]   = instr[7]
        // imm[10:5] = instr[30:25]
        // imm[4:1]  = instr[11:8]
        // imm[0]    = 0
        // imm = 0
        check_imm(IMM_B, 32'h0000_0000);

        // imm = 2
        check_imm(IMM_B, 32'h0000_0100);

        // imm = 16
        check_imm(IMM_B, 32'h0000_0800);

        // imm = -2
        check_imm(IMM_B, 32'hFE00_0F80);

        // imm = -4096
        check_imm(IMM_B, 32'h8000_0000);

        // U-type
        // imm[31:12] = instr[31:12]
        check_imm(IMM_U, 32'h0000_0000);
        check_imm(IMM_U, 32'h1234_5678);
        check_imm(IMM_U, 32'hFFFF_FFFF);
        check_imm(IMM_U, 32'h8000_0000);

        // J-type
        // imm[20]    = instr[31]
        // imm[19:12] = instr[19:12]
        // imm[11]    = instr[20]
        // imm[10:1]  = instr[30:21]
        // imm[0]     = 0
        // imm = 0
        check_imm(IMM_J, 32'h0000_0000);

        // imm = 2
        check_imm(IMM_J, 32'h0020_0000);

        // imm = 16
        check_imm(IMM_J, 32'h0100_0000);

        // imm = -2
        check_imm(IMM_J, 32'hFFFF_F000);

        // imm = -1048576
        check_imm(IMM_J, 32'h8000_0000);
    endtask

    // -------------------------------------------------------------------------
    // Random tests
    // -------------------------------------------------------------------------

    task automatic random_tests(input int iterations);
        logic [DATA_WIDTH-1:0] random_instr;

        $display("\n========================================");
        $display("Random Immediate Generator Tests");
        $display("========================================\n");

        for (int i = 0; i < iterations; i++) begin
            random_instr = $urandom();
            check_imm(IMM_NONE, random_instr);
            check_imm(IMM_I,    random_instr);
            check_imm(IMM_S,    random_instr);
            check_imm(IMM_B,    random_instr);
            check_imm(IMM_U,    random_instr);
            check_imm(IMM_J,    random_instr);
        end
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        instr   = '0;
        imm_sel = IMM_NONE;
        #1;
        directed_tests();
        random_tests(100);

        $display("\n========================================");
        $display("Immediate Generator Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL IMMEDIATE GENERATOR TESTS PASSED");
        end
        else begin
            $error("IMMEDIATE GENERATOR TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_imm_gen.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_imm_gen, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_imm_gen.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_imm_gen);
`endif
        end
    end

endmodule
