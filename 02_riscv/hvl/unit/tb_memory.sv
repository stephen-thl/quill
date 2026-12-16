`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_memory: directed testbench for memory
// -----------------------------------------------------------------------------

module tb_memory;

    import core_pkg::*;
    import isa_pkg::*;
    import alu_pkg::*;
    import ctrl_pkg::*;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------

    localparam time CLK_PERIOD = 10ns;

    localparam int unsigned WORDS = 16;

    localparam logic [DATA_WIDTH-1:0] BASE_ADDR =
        32'h1000_0000;

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------

    logic                  clk;

    logic                  write_en;
    mem_size_t             size;
    load_sign_t            load_sign;
    logic [DATA_WIDTH-1:0] addr;
    logic [DATA_WIDTH-1:0] wdata;

    logic [DATA_WIDTH-1:0] rdata;
    logic                  access_fault;

    int pass_count = 0;
    int fail_count = 0;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------

    memory #(
        .WORDS     (WORDS),
        .BASE_ADDR (BASE_ADDR)
    ) u_dut (
        .clk_i          (clk),

        .write_en_i     (write_en),
        .size_i         (size),
        .load_sign_i    (load_sign),
        .addr_i         (addr),
        .wdata_i        (wdata),

        .rdata_o        (rdata),
        .access_fault_o (access_fault)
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
    // Initialization
    // -------------------------------------------------------------------------

    // The memory array has no reset (SRAM-like), so the testbench clears it
    // through a backdoor before the directed tests.
    task automatic init_dut();
        write_en  = 1'b0;
        size      = MEM_WORD;
        load_sign = LOAD_SIGNED;
        addr      = BASE_ADDR;
        wdata     = '0;

        for (int i = 0; i < WORDS; i++) begin
            u_dut.mem[i] = '0;
        end

        #1;
    endtask

    // -------------------------------------------------------------------------
    // Write
    // -------------------------------------------------------------------------

    task automatic write_mem (
        input mem_size_t             write_size,
        input logic [DATA_WIDTH-1:0] write_addr,
        input logic [DATA_WIDTH-1:0] write_data
    );
        @(negedge clk);
        write_en = 1'b1;
        size     = write_size;
        addr     = write_addr;
        wdata    = write_data;
        @(posedge clk);
        #1;
        @(negedge clk);
        write_en = 1'b0;
    endtask

    // -------------------------------------------------------------------------
    // Read check
    // -------------------------------------------------------------------------

    task automatic check_read (
        input mem_size_t             read_size,
        input load_sign_t            read_sign,
        input logic [DATA_WIDTH-1:0] read_addr,
        input logic [DATA_WIDTH-1:0] expected
    );
        write_en  = 1'b0;
        size      = read_size;
        load_sign = read_sign;
        addr      = read_addr;
        #1;

        if (!access_fault && (rdata === expected)) begin
            pass_count++;

            $display("PASS | %-8s | %-13s | Addr = %08h | Data = %08h",
                     read_size.name(), read_sign.name(), read_addr, rdata);
        end
        else begin
            fail_count++;

            $error(
                "FAIL | %-8s | %-13s | Addr = %08h | Expected = %08h | Actual = %08h | Fault = %0b",
                read_size.name(),
                read_sign.name(),
                read_addr,
                expected,
                rdata,
                access_fault
            );
        end
    endtask

    // -------------------------------------------------------------------------
    // Access fault check
    // -------------------------------------------------------------------------

    task automatic check_fault (
        input mem_size_t             test_size,
        input logic [DATA_WIDTH-1:0] test_addr,
        input logic                  expected_fault
    );
        write_en = 1'b0;
        size     = test_size;
        addr     = test_addr;
        #1;

        if (access_fault === expected_fault) begin
            pass_count++;

            $display("PASS | %-8s | Addr = %08h | Fault = %0b",
                     test_size.name(), test_addr, access_fault);
        end
        else begin
            fail_count++;

            $error("FAIL | %-8s | Addr = %08h | Expected Fault = %0b | Actual = %0b",
                   test_size.name(), test_addr, expected_fault, access_fault);
        end
    endtask

    // -------------------------------------------------------------------------
    // Directed tests
    // -------------------------------------------------------------------------

    task automatic directed_tests;
        $display("\n========================================");
        $display("Directed Memory Tests");
        $display("========================================\n");

        // Initialization
        $display("[TEST] Initialization");
        init_dut();

        for (int i = 0; i < WORDS; i++) begin
            check_read(
                MEM_WORD,
                LOAD_SIGNED,
                BASE_ADDR + DATA_WIDTH'(i * WORD_BYTES),
                32'h0000_0000
            );
        end

        // Basic word write/read
        $display("\n[TEST] Word write/read");
        write_mem(MEM_WORD, BASE_ADDR, 32'h1234_5678);
        check_read(MEM_WORD, LOAD_SIGNED, BASE_ADDR, 32'h1234_5678);

        // Little-endian byte reads
        // Memory word = 0x12345678
        // BASE + 0 -> 78
        // BASE + 1 -> 56
        // BASE + 2 -> 34
        // BASE + 3 -> 12
        $display("\n[TEST] Little-endian byte lanes");
        check_read(MEM_BYTE, LOAD_UNSIGNED, BASE_ADDR + 0, 32'h0000_0078);
        check_read(MEM_BYTE, LOAD_UNSIGNED, BASE_ADDR + 1, 32'h0000_0056);
        check_read(MEM_BYTE, LOAD_UNSIGNED, BASE_ADDR + 2, 32'h0000_0034);
        check_read(MEM_BYTE, LOAD_UNSIGNED, BASE_ADDR + 3, 32'h0000_0012);

        // Little-endian halfword reads
        $display("\n[TEST] Little-endian halfword lanes");
        check_read(MEM_HALF, LOAD_UNSIGNED, BASE_ADDR, 32'h0000_5678);
        check_read(MEM_HALF, LOAD_UNSIGNED, BASE_ADDR + 2, 32'h0000_1234);

        // Byte write lane 0
        // 12345678 -> 123456AA
        $display("\n[TEST] Byte write lane 0");
        write_mem(MEM_BYTE, BASE_ADDR, 32'h0000_00AA);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'h1234_56AA);

        // Byte write lane 1
        // 123456AA -> 1234BBAA
        $display("\n[TEST] Byte write lane 1");
        write_mem(MEM_BYTE, BASE_ADDR + 1, 32'h0000_00BB);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'h1234_BBAA);

        // Byte write lane 2
        // 1234BBAA -> 12CCBBAA
        $display("\n[TEST] Byte write lane 2");
        write_mem(MEM_BYTE, BASE_ADDR + 2, 32'h0000_00CC);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'h12CC_BBAA);

        // Byte write lane 3
        // 12CCBBAA -> DDCCBBAA
        $display("\n[TEST] Byte write lane 3");
        write_mem(MEM_BYTE, BASE_ADDR + 3, 32'h0000_00DD);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'hDDCC_BBAA);

        // Halfword write lower lane
        // DDCCBBAA -> DDCC1122
        $display("\n[TEST] Halfword write lower lane");
        write_mem(MEM_HALF, BASE_ADDR, 32'h0000_1122);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'hDDCC_1122);

        // Halfword write upper lane
        // DDCC1122 -> 33441122
        $display("\n[TEST] Halfword write upper lane");
        write_mem(MEM_HALF, BASE_ADDR + 2, 32'h0000_3344);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR, 32'h3344_1122);

        // Signed / unsigned byte load
        $display("\n[TEST] Byte sign extension");
        write_mem(MEM_BYTE, BASE_ADDR + 4, 32'h0000_0080);

        // LB 0x80 -> 0xFFFFFF80
        check_read(MEM_BYTE, LOAD_SIGNED, BASE_ADDR + 4, 32'hFFFF_FF80);

        // LBU 0x80 -> 0x00000080
        check_read(MEM_BYTE, LOAD_UNSIGNED, BASE_ADDR + 4, 32'h0000_0080);

        // Signed / unsigned halfword load
        $display("\n[TEST] Halfword sign extension");
        write_mem(MEM_HALF, BASE_ADDR + 8, 32'h0000_8001);

        // LH 0x8001 -> 0xFFFF8001
        check_read(MEM_HALF, LOAD_SIGNED, BASE_ADDR + 8, 32'hFFFF_8001);

        // LHU 0x8001 -> 0x00008001
        check_read(MEM_HALF, LOAD_UNSIGNED, BASE_ADDR + 8, 32'h0000_8001);

        // Positive sign extension
        $display("\n[TEST] Positive sign extension");
        write_mem(MEM_BYTE, BASE_ADDR + 12, 32'h0000_007F);
        check_read(MEM_BYTE, LOAD_SIGNED, BASE_ADDR + 12, 32'h0000_007F);
        write_mem(MEM_HALF, BASE_ADDR + 12, 32'h0000_7FFF);
        check_read(MEM_HALF, LOAD_SIGNED, BASE_ADDR + 12, 32'h0000_7FFF);

        // Alignment
        $display("\n[TEST] Alignment");

        // Byte: every address is aligned.

        check_fault(MEM_BYTE, BASE_ADDR + 0, 1'b0);
        check_fault(MEM_BYTE, BASE_ADDR + 1, 1'b0);
        check_fault(MEM_BYTE, BASE_ADDR + 2, 1'b0);
        check_fault(MEM_BYTE, BASE_ADDR + 3, 1'b0);

        // Halfword: offset 0/2 valid, 1/3 invalid.

        check_fault(MEM_HALF, BASE_ADDR + 0, 1'b0);
        check_fault(MEM_HALF, BASE_ADDR + 1, 1'b1);
        check_fault(MEM_HALF, BASE_ADDR + 2, 1'b0);
        check_fault(MEM_HALF, BASE_ADDR + 3, 1'b1);

        // Word: only offset 0 valid.

        check_fault(MEM_WORD, BASE_ADDR + 0, 1'b0);
        check_fault(MEM_WORD, BASE_ADDR + 1, 1'b1);
        check_fault(MEM_WORD, BASE_ADDR + 2, 1'b1);
        check_fault(MEM_WORD, BASE_ADDR + 3, 1'b1);

        // Address range
        $display("\n[TEST] Address range");

        // First valid address.
        check_fault(MEM_BYTE, BASE_ADDR, 1'b0);

        // Last valid byte.
        check_fault(MEM_BYTE, BASE_ADDR + DATA_WIDTH'(WORDS * WORD_BYTES - 1), 1'b0);

        // One byte below memory.
        check_fault(MEM_BYTE, BASE_ADDR - 1, 1'b1);

        // First byte above memory.
        check_fault(MEM_BYTE, BASE_ADDR + DATA_WIDTH'(WORDS * WORD_BYTES), 1'b1);

        // Faulted write must not modify memory
        $display("\n[TEST] Faulted write");
        write_mem(MEM_WORD, BASE_ADDR + 16, 32'h1234_5678);

        // Misaligned word store.
        write_mem(MEM_WORD, BASE_ADDR + 17, 32'hDEAD_BEEF);
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR + 16, 32'h1234_5678);

        // Write disabled
        $display("\n[TEST] Write disabled");
        write_mem(MEM_WORD, BASE_ADDR + 20, 32'hAAAA_AAAA);

        @(negedge clk);
        write_en = 1'b0;
        size     = MEM_WORD;
        addr     = BASE_ADDR + 20;
        wdata    = 32'h5555_5555;
        @(posedge clk);
        #1;
        check_read(MEM_WORD, LOAD_UNSIGNED, BASE_ADDR + 20, 32'hAAAA_AAAA);

        // Last word
        $display("\n[TEST] Last memory word");
        write_mem(MEM_WORD, BASE_ADDR + DATA_WIDTH'((WORDS - 1) * WORD_BYTES), 32'hCAFE_BABE);

        check_read(
            MEM_WORD,
            LOAD_UNSIGNED,
            BASE_ADDR + DATA_WIDTH'((WORDS - 1) * WORD_BYTES),
            32'hCAFE_BABE
        );
    endtask

    // -------------------------------------------------------------------------
    // Test sequence
    // -------------------------------------------------------------------------

    initial begin
        write_en  = 1'b0;
        size      = MEM_WORD;
        load_sign = LOAD_SIGNED;
        addr      = BASE_ADDR;
        wdata     = '0;
        directed_tests();

        $display("\n========================================");
        $display("Memory Test Summary");
        $display("========================================");
        $display("PASS  = %0d", pass_count);
        $display("FAIL  = %0d", fail_count);
        $display("TOTAL = %0d", pass_count + fail_count);
        $display("========================================\n");

        if (fail_count == 0) begin
            $display("ALL MEMORY TESTS PASSED");
        end
        else begin
            $error("MEMORY TEST FAILED: %0d failures", fail_count);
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
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_memory.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_memory, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_memory.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_memory);
`endif
        end
    end

endmodule
