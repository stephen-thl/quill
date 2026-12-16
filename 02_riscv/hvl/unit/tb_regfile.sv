`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_regfile: directed testbench for regfile
// -----------------------------------------------------------------------------

module tb_regfile;

    import core_pkg::*;
    import isa_pkg::*;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------

    localparam time CLK_PERIOD = 10ns;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic                      clk;
    logic                      rst_n;

    logic [REG_ADDR_WIDTH-1:0] rs1_addr;
    logic [REG_ADDR_WIDTH-1:0] rs2_addr;

    logic [DATA_WIDTH-1:0]     rs1_data;
    logic [DATA_WIDTH-1:0]     rs2_data;

    logic                      write_en;
    logic [REG_ADDR_WIDTH-1:0] rd_addr;
    logic [DATA_WIDTH-1:0]     rd_data;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // Reference model
    // -------------------------------------------------------------------------

    logic [DATA_WIDTH-1:0] ref_regs [0:REG_COUNT-1];

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    regfile u_dut (
        .clk_i       (clk),
        .rst_ni      (rst_n),

        .rs1_addr_i  (rs1_addr),
        .rs2_addr_i  (rs2_addr),
        .rs1_data_o  (rs1_data),
        .rs2_data_o  (rs2_data),

        .write_en_i  (write_en),
        .rd_addr_i   (rd_addr),
        .rd_data_i   (rd_data)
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
    // Reference model reset
    // -------------------------------------------------------------------------

    task automatic clear_reference();
        for (int i = 0; i < REG_COUNT; i++) begin
            ref_regs[i] = '0;
        end
    endtask

    // -------------------------------------------------------------------------
    // Reset task
    // -------------------------------------------------------------------------

    task automatic reset_dut();
        rst_n    = 1'b1;
        write_en = 1'b0;
        rd_addr  = '0;
        rd_data  = '0;
        rs1_addr = '0;
        rs2_addr = '0;
        #1;
        rst_n = 1'b0;
        #1;
        clear_reference();

        rst_n = 1'b1;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Write task
    // -------------------------------------------------------------------------

    task automatic write_reg (
        input logic [REG_ADDR_WIDTH-1:0] addr,
        input logic [DATA_WIDTH-1:0]     data
    );
        @(negedge clk);
        write_en = 1'b1;
        rd_addr  = addr;
        rd_data  = data;
        @(posedge clk);
        #1;

        if (addr != REG_ZERO_ADDR) begin
            ref_regs[addr] = data;
        end

        @(negedge clk);
        write_en = 1'b0;
        rd_addr  = '0;
        rd_data  = '0;
    endtask

    // -------------------------------------------------------------------------
    // Read check task
    // -------------------------------------------------------------------------

    task automatic check_read (
        input logic [REG_ADDR_WIDTH-1:0] addr1,
        input logic [REG_ADDR_WIDTH-1:0] addr2
    );
        logic [DATA_WIDTH-1:0] expected1;
        logic [DATA_WIDTH-1:0] expected2;

        rs1_addr = addr1;
        rs2_addr = addr2;
        #1;

        expected1 =
            (addr1 == REG_ZERO_ADDR) ? '0 : ref_regs[addr1];

        expected2 =
            (addr2 == REG_ZERO_ADDR) ? '0 : ref_regs[addr2];

        if ((rs1_data === expected1) &&
            (rs2_data === expected2)) begin
            pass_count++;

            $display("PASS | RS1 = x%02d Data = %08h | RS2 = x%02d Data = %08h",
                     addr1, rs1_data, addr2, rs2_data);
        end
        else begin
            fail_count++;

            $error("FAIL | RS1 = x%02d Exp = %08h Act = %08h | RS2 = x%02d Exp = %08h Act = %08h",
                   addr1, expected1, rs1_data, addr2, expected2, rs2_data);
        end
    endtask

    // -------------------------------------------------------------------------
    // Check single register
    // -------------------------------------------------------------------------

    task automatic check_reg(input logic [REG_ADDR_WIDTH-1:0] addr);
        check_read(addr, REG_ZERO_ADDR);
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        $display("\n========================================");
        $display("Directed Register File Tests");
        $display("========================================\n");

        // Reset
        $display("[TEST] Reset all registers");
        reset_dut();

        for (int i = 0; i < REG_COUNT; i++) begin
            check_reg(REG_ADDR_WIDTH'(i));
        end

        // Basic write / read
        $display("\n[TEST] Basic write/read");
        write_reg(REG_ADDR_WIDTH'(1), 32'h1234_5678);
        check_reg(REG_ADDR_WIDTH'(1));
        write_reg(REG_ADDR_WIDTH'(2), 32'hABCD_EF01);
        check_reg(REG_ADDR_WIDTH'(2));

        // Dual asynchronous read
        $display("\n[TEST] Dual read");
        check_read(REG_ADDR_WIDTH'(1), REG_ADDR_WIDTH'(2));

        // Same register on both read ports
        $display("\n[TEST] Same register dual read");
        check_read(REG_ADDR_WIDTH'(1), REG_ADDR_WIDTH'(1));

        // Overwrite register
        $display("\n[TEST] Register overwrite");
        write_reg(REG_ADDR_WIDTH'(1), 32'hDEAD_BEEF);
        check_reg(REG_ADDR_WIDTH'(1));

        // Write x0
        $display("\n[TEST] Write x0");
        write_reg(REG_ZERO_ADDR, 32'hFFFF_FFFF);
        check_reg(REG_ZERO_ADDR);

        // Write disabled
        $display("\n[TEST] Write disabled");
        write_reg(REG_ADDR_WIDTH'(5), 32'h1111_1111);

        @(negedge clk);
        write_en = 1'b0;
        rd_addr  = REG_ADDR_WIDTH'(5);
        rd_data  = 32'h2222_2222;
        @(posedge clk);
        #1;
        check_reg(REG_ADDR_WIDTH'(5));

        // All registers
        $display("\n[TEST] All registers");

        for (int i = 1; i < REG_COUNT; i++) begin
            write_reg(REG_ADDR_WIDTH'(i), DATA_WIDTH'(32'h1000_0000 + i));
        end

        for (int i = 0; i < REG_COUNT; i++) begin
            check_reg(REG_ADDR_WIDTH'(i));
        end

        // Asynchronous read
        $display("\n[TEST] Asynchronous read");
        rs1_addr = REG_ADDR_WIDTH'(1);
        rs2_addr = REG_ADDR_WIDTH'(2);
        #1;
        check_read(REG_ADDR_WIDTH'(1), REG_ADDR_WIDTH'(2));

        // Change addresses without waiting for a clock edge.

        rs1_addr = REG_ADDR_WIDTH'(10);
        rs2_addr = REG_ADDR_WIDTH'(20);
        #1;
        check_read(REG_ADDR_WIDTH'(10), REG_ADDR_WIDTH'(20));

        // Asynchronous reset after registers contain data
        $display("\n[TEST] Asynchronous reset");
        write_reg(REG_ADDR_WIDTH'(10), 32'hAAAA_AAAA);
        write_reg(REG_ADDR_WIDTH'(20), 32'h5555_5555);
        check_read(REG_ADDR_WIDTH'(10), REG_ADDR_WIDTH'(20));

        // Assert reset between clock edges.

        @(negedge clk);
        #2;
        rst_n = 1'b0;
        clear_reference();

        #1;
        check_read(REG_ADDR_WIDTH'(10), REG_ADDR_WIDTH'(20));

        rst_n = 1'b1;
        #1;
    endtask

    // -------------------------------------------------------------------------
    // Random tests
    // -------------------------------------------------------------------------

    task automatic random_tests(input int iterations);
        logic [REG_ADDR_WIDTH-1:0] random_rd;
        logic [REG_ADDR_WIDTH-1:0] random_rs1;
        logic [REG_ADDR_WIDTH-1:0] random_rs2;
        logic [DATA_WIDTH-1:0]     random_data;

        $display("\n========================================");
        $display("Random Register File Tests");
        $display("========================================\n");

        for (int i = 0; i < iterations; i++) begin
            random_rd   = $urandom_range(REG_COUNT - 1, 0);
            random_rs1  = $urandom_range(REG_COUNT - 1, 0);
            random_rs2  = $urandom_range(REG_COUNT - 1, 0);
            random_data = $urandom();
            write_reg(random_rd, random_data);
            check_read(random_rs1, random_rs2);
        end
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        rst_n    = 1'b1;
        rs1_addr = '0;
        rs2_addr = '0;
        write_en = 1'b0;
        rd_addr  = '0;
        rd_data  = '0;
        clear_reference();
        directed_tests();
        random_tests(100);

        $display("\n========================================");
        $display("Register File Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL REGISTER FILE TESTS PASSED");
        end
        else begin
            $error("REGISTER FILE TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_regfile.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_regfile, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_regfile.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_regfile);
`endif
        end
    end

endmodule
