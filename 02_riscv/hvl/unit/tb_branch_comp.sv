`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_branch_comp: directed testbench for branch_comp
// -----------------------------------------------------------------------------

module tb_branch_comp;

    import core_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] rs1_data;
    logic [DATA_WIDTH-1:0] rs2_data;
    branch_t               branch;
    logic                  branch_taken;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    branch_comp u_dut (
        .rs1_data_i     (rs1_data),
        .rs2_data_i     (rs2_data),
        .branch_i       (branch),
        .branch_taken_o (branch_taken)
    );

    // -------------------------------------------------------------------------
    // Reference model
    // -------------------------------------------------------------------------

    function automatic logic branch_reference (
        input logic [DATA_WIDTH-1:0] rs1,
        input logic [DATA_WIDTH-1:0] rs2,
        input branch_t               branch_op
    );
        case (branch_op)
            BR_EQ: branch_reference = (rs1 == rs2);
            BR_NE: branch_reference = (rs1 != rs2);

            BR_LT:
                branch_reference =
                    ($signed(rs1) < $signed(rs2));

            BR_GE:
                branch_reference =
                    ($signed(rs1) >= $signed(rs2));

            BR_LTU:  branch_reference = (rs1 < rs2);
            BR_GEU:  branch_reference = (rs1 >= rs2);
            default: branch_reference = 1'b0;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Test task
    // -------------------------------------------------------------------------

    task automatic check_branch (
        input branch_t               branch_op,
        input logic [DATA_WIDTH-1:0] rs1,
        input logic [DATA_WIDTH-1:0] rs2
    );
        logic expected;

        branch   = branch_op;
        rs1_data = rs1;
        rs2_data = rs2;
        #1;
        expected = branch_reference(rs1, rs2, branch_op);

        if (branch_taken === expected) begin
            pass_count++;

            $display("PASS | %-7s | RS1 = %08h | RS2 = %08h | Taken = %0b",
                     branch_op.name(), rs1, rs2, branch_taken);
        end
        else begin
            fail_count++;

            $error("FAIL | %-7s | RS1 = %08h | RS2 = %08h | Expected = %0b | Actual = %0b",
                   branch_op.name(), rs1, rs2, expected, branch_taken);
        end
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        $display("\n========================================");
        $display("Directed Branch Comparator Tests");
        $display("========================================\n");

        // BR_NONE
        check_branch(BR_NONE, 32'd0,         32'd0);
        check_branch(BR_NONE, 32'd1,         32'd2);
        check_branch(BR_NONE, 32'hFFFF_FFFF, 32'hFFFF_FFFF);

        // BEQ
        check_branch(BR_EQ, 32'd0,         32'd0);
        check_branch(BR_EQ, 32'd10,        32'd10);
        check_branch(BR_EQ, 32'd10,        32'd20);
        check_branch(BR_EQ, 32'hFFFF_FFFF, 32'hFFFF_FFFF);

        // BNE
        check_branch(BR_NE, 32'd0,         32'd0);
        check_branch(BR_NE, 32'd10,        32'd20);
        check_branch(BR_NE, 32'd10,        32'd10);
        check_branch(BR_NE, 32'hFFFF_FFFF, 32'd0);

        // BLT - signed
        check_branch(BR_LT, 32'd1,         32'd2);
        check_branch(BR_LT, 32'd2,         32'd1);
        check_branch(BR_LT, 32'd5,         32'd5);

        // -1 < 1
        check_branch(BR_LT, 32'hFFFF_FFFF, 32'd1);

        // 1 < -1
        check_branch(BR_LT, 32'd1,         32'hFFFF_FFFF);

        // INT_MIN < INT_MAX
        check_branch(BR_LT, 32'h8000_0000, 32'h7FFF_FFFF);

        // -2 < -1
        check_branch(BR_LT, 32'hFFFF_FFFE, 32'hFFFF_FFFF);

        // BGE - signed
        check_branch(BR_GE, 32'd2,         32'd1);
        check_branch(BR_GE, 32'd1,         32'd2);
        check_branch(BR_GE, 32'd5,         32'd5);

        // -1 >= 1
        check_branch(BR_GE, 32'hFFFF_FFFF, 32'd1);

        // 1 >= -1
        check_branch(BR_GE, 32'd1,         32'hFFFF_FFFF);

        // INT_MAX >= INT_MIN
        check_branch(BR_GE, 32'h7FFF_FFFF, 32'h8000_0000);

        // -1 >= -2
        check_branch(BR_GE, 32'hFFFF_FFFF, 32'hFFFF_FFFE);

        // BLTU - unsigned
        check_branch(BR_LTU, 32'd1,         32'd2);
        check_branch(BR_LTU, 32'd2,         32'd1);
        check_branch(BR_LTU, 32'd5,         32'd5);
        check_branch(BR_LTU, 32'hFFFF_FFFF, 32'd1);
        check_branch(BR_LTU, 32'd1,         32'hFFFF_FFFF);
        check_branch(BR_LTU, 32'h8000_0000, 32'h7FFF_FFFF);

        // BGEU - unsigned
        check_branch(BR_GEU, 32'd2,         32'd1);
        check_branch(BR_GEU, 32'd1,         32'd2);
        check_branch(BR_GEU, 32'd5,         32'd5);
        check_branch(BR_GEU, 32'hFFFF_FFFF, 32'd1);
        check_branch(BR_GEU, 32'd1,         32'hFFFF_FFFF);
        check_branch(BR_GEU, 32'h8000_0000, 32'h7FFF_FFFF);
    endtask

    // -------------------------------------------------------------------------
    // Random tests
    // -------------------------------------------------------------------------

    task automatic random_tests(input int iterations);
        logic [DATA_WIDTH-1:0] random_rs1;
        logic [DATA_WIDTH-1:0] random_rs2;

        $display("\n========================================");
        $display("Random Branch Comparator Tests");
        $display("========================================\n");

        for (int i = 0; i < iterations; i++) begin
            random_rs1 = $urandom();
            random_rs2 = $urandom();
            check_branch(BR_NONE, random_rs1, random_rs2);
            check_branch(BR_EQ,   random_rs1, random_rs2);
            check_branch(BR_NE,   random_rs1, random_rs2);
            check_branch(BR_LT,   random_rs1, random_rs2);
            check_branch(BR_GE,   random_rs1, random_rs2);
            check_branch(BR_LTU,  random_rs1, random_rs2);
            check_branch(BR_GEU,  random_rs1, random_rs2);
        end
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        rs1_data = '0;
        rs2_data = '0;
        branch   = BR_NONE;
        #1;
        directed_tests();
        random_tests(100);

        $display("\n========================================");
        $display("Branch Comparator Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL BRANCH COMPARATOR TESTS PASSED");
        end
        else begin
            $error("BRANCH COMPARATOR TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_branch_comp.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_branch_comp, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_branch_comp.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_branch_comp);
`endif
        end
    end

endmodule
