`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_alu: directed testbench for alu
// -----------------------------------------------------------------------------

module tb_alu;

    import core_pkg::*;
    import alu_pkg::*;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] operand_a;
    logic [DATA_WIDTH-1:0] operand_b;
    alu_op_t               alu_op;
    logic [DATA_WIDTH-1:0] result;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    alu u_dut (
        .operand_a_i (operand_a),
        .operand_b_i (operand_b),
        .alu_op_i    (alu_op),
        .result_o    (result)
    );

    // -------------------------------------------------------------------------
    // Reference model
    // -------------------------------------------------------------------------

    function automatic logic [DATA_WIDTH-1:0] alu_reference (
        input logic [DATA_WIDTH-1:0] a,
        input logic [DATA_WIDTH-1:0] b,
        input alu_op_t               op
    );
        case (op)
            ALU_ADD:  alu_reference = a + b;
            ALU_SUB:  alu_reference = a - b;
            ALU_SLL:  alu_reference = a << b[4:0];
            ALU_SLT:  alu_reference = DATA_WIDTH'($signed(a) < $signed(b));
            ALU_SLTU: alu_reference = DATA_WIDTH'(a < b);
            ALU_XOR:  alu_reference = a ^ b;
            ALU_SRL:  alu_reference = a >> b[4:0];
            ALU_SRA:  alu_reference = $signed(a) >>> b[4:0];
            ALU_OR:   alu_reference = a | b;
            ALU_AND:  alu_reference = a & b;
            default:  alu_reference = '0;
        endcase
    endfunction

    // -------------------------------------------------------------------------
    // Test task
    // -------------------------------------------------------------------------

    task automatic check_alu (
        input alu_op_t               op,
        input logic [DATA_WIDTH-1:0] a,
        input logic [DATA_WIDTH-1:0] b
    );
        logic [DATA_WIDTH-1:0] expected;

        alu_op    = op;
        operand_a = a;
        operand_b = b;
        #1;
        expected = alu_reference(a, b, op);

        if (result === expected) begin
            pass_count++;

            $display("PASS | %-8s | A = %08h | B = %08h | Result = %08h",
                     op.name(), a, b, result);
        end
        else begin
            fail_count++;

            $error("FAIL | %-8s | A = %08h | B = %08h | Expected = %08h | Actual = %08h",
                   op.name(), a, b, expected, result);
        end
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        $display("\n========================================");
        $display("Directed ALU Tests");
        $display("========================================\n");

        // ADD
        check_alu(ALU_ADD, 32'd10,        32'd20);
        check_alu(ALU_ADD, 32'd0,         32'd0);
        check_alu(ALU_ADD, 32'hFFFF_FFFF, 32'd1);
        check_alu(ALU_ADD, 32'h7FFF_FFFF, 32'd1);

        // SUB
        check_alu(ALU_SUB, 32'd20,        32'd10);
        check_alu(ALU_SUB, 32'd10,        32'd10);
        check_alu(ALU_SUB, 32'd0,         32'd1);
        check_alu(ALU_SUB, 32'h8000_0000, 32'd1);

        // SLL
        check_alu(ALU_SLL, 32'h0000_0001, 32'd0);
        check_alu(ALU_SLL, 32'h0000_0001, 32'd1);
        check_alu(ALU_SLL, 32'h0000_0001, 32'd31);
        check_alu(ALU_SLL, 32'h0000_0001, 32'hFFFF_FFFF);

        // SLT - signed
        check_alu(ALU_SLT, 32'd1,         32'd2);
        check_alu(ALU_SLT, 32'd2,         32'd1);
        check_alu(ALU_SLT, 32'd5,         32'd5);

        // -1 < 1
        check_alu(ALU_SLT, 32'hFFFF_FFFF, 32'd1);

        // 1 < -1
        check_alu(ALU_SLT, 32'd1,         32'hFFFF_FFFF);

        // INT_MIN < INT_MAX
        check_alu(ALU_SLT, 32'h8000_0000, 32'h7FFF_FFFF);

        // SLTU - unsigned
        check_alu(ALU_SLTU, 32'd1,         32'd2);
        check_alu(ALU_SLTU, 32'd2,         32'd1);
        check_alu(ALU_SLTU, 32'd5,         32'd5);

        // unsigned FFFFFFFF > 1
        check_alu(ALU_SLTU, 32'hFFFF_FFFF, 32'd1);

        // unsigned 1 < FFFFFFFF
        check_alu(ALU_SLTU, 32'd1,         32'hFFFF_FFFF);

        // XOR
        check_alu(ALU_XOR, 32'h0000_0000, 32'hFFFF_FFFF);
        check_alu(ALU_XOR, 32'hAAAA_AAAA, 32'h5555_5555);
        check_alu(ALU_XOR, 32'hAAAA_AAAA, 32'hAAAA_AAAA);

        // SRL
        check_alu(ALU_SRL, 32'h8000_0000, 32'd0);
        check_alu(ALU_SRL, 32'h8000_0000, 32'd1);
        check_alu(ALU_SRL, 32'h8000_0000, 32'd31);
        check_alu(ALU_SRL, 32'h8000_0000, 32'hFFFF_FFFF);

        // SRA
        // Positive value
        check_alu(ALU_SRA, 32'h4000_0000, 32'd1);

        // Negative value: sign bit should be replicated
        check_alu(ALU_SRA, 32'h8000_0000, 32'd1);
        check_alu(ALU_SRA, 32'h8000_0000, 32'd31);
        check_alu(ALU_SRA, 32'hFFFF_FFFF, 32'd4);

        // OR
        check_alu(ALU_OR, 32'h0000_0000, 32'hFFFF_FFFF);
        check_alu(ALU_OR, 32'hAAAA_AAAA, 32'h5555_5555);
        check_alu(ALU_OR, 32'h1234_0000, 32'h0000_5678);

        // AND
        check_alu(ALU_AND, 32'hFFFF_FFFF, 32'h1234_5678);
        check_alu(ALU_AND, 32'hAAAA_AAAA, 32'h5555_5555);
        check_alu(ALU_AND, 32'hFFFF_0000, 32'h1234_5678);
    endtask

    // -------------------------------------------------------------------------
    // Random tests
    // -------------------------------------------------------------------------

    task automatic random_tests(input int iterations);
        logic [DATA_WIDTH-1:0] random_a;
        logic [DATA_WIDTH-1:0] random_b;

        $display("\n========================================");
        $display("Random ALU Tests");
        $display("========================================\n");

        for (int i = 0; i < iterations; i++) begin
            random_a = $urandom();
            random_b = $urandom();
            check_alu(ALU_ADD,  random_a, random_b);
            check_alu(ALU_SUB,  random_a, random_b);
            check_alu(ALU_SLL,  random_a, random_b);
            check_alu(ALU_SLT,  random_a, random_b);
            check_alu(ALU_SLTU, random_a, random_b);
            check_alu(ALU_XOR,  random_a, random_b);
            check_alu(ALU_SRL,  random_a, random_b);
            check_alu(ALU_SRA,  random_a, random_b);
            check_alu(ALU_OR,   random_a, random_b);
            check_alu(ALU_AND,  random_a, random_b);
        end
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        operand_a = '0;
        operand_b = '0;
        alu_op    = ALU_ADD;
        #1;
        directed_tests();
        random_tests(100);

        $display("\n========================================");
        $display("ALU Test Summary");
        $display("========================================");
        $display("PASS = %0d", pass_count);
        $display("FAIL = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL ALU TESTS PASSED");
        end
        else begin
            $error("ALU TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_alu.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_alu, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_alu.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_alu);
`endif
        end
    end

endmodule
