`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_cpu: whole-CPU directed tests
// -----------------------------------------------------------------------------
// Whole-CPU directed tests. Each test is a short RV32I program built in this
// testbench (a small assembler below, no .dat file), written into
// instruction memory by XMR, and run until the core halts on its ECALL.
// The program stores its results to data memory; the testbench then reads
// data memory and compares every expected word.
//
//   1. ALU          every R-type and I-type ALU instruction
//   2. LOAD/STORE   LB/LH/LW/LBU/LHU sign / zero extension, SB/SH/SW byte
//                   lanes, negative offset, load right after a store
//   3. FORWARDING   MEM->EX, WB->EX, regfile, load-use, load -> store data,
//                   x0 never forwarded, youngest writer wins
//   4. CONTROL      all 6 branches taken / not taken, branch right after an
//                   ALU instruction / a load, flush of 3 instructions, JAL /
//                   JALR link and target (odd JALR target), backward loop
//   5. UPPER        LUI, AUIPC
// -----------------------------------------------------------------------------

module tb_cpu;

    localparam int        IMEM_WORDS = 1024;
    localparam int        DMEM_WORDS = 1024;
    localparam int        MAX_CYCLES = 2000;
    localparam logic [31:0] NOP      = 32'h0000_0013;   // addi x0, x0, 0
    localparam int        BASE       = 31;              // x31 = 0x4000_0000 (data base)

    logic clk, rst_n;
    logic system_trap, exception;

    int pass_count = 0;
    int fail_count = 0;

    // Program and expected data-memory words of the current test
    logic [31:0] prog[$];
    int          exp_off[$];        // byte offset from 0x4000_0000
    logic [31:0] exp_val[$];

    cpu u_dut (
        .clk_i (clk), .rst_ni (rst_n),
        .system_trap_o (system_trap), .exception_o (exception),
        .commit_valid_o (), .commit_pc_o (), .commit_instr_o (), .commit_rd_addr_o (),
        .commit_rd_wdata_o (), .commit_load_o (), .commit_store_o (), .commit_mem_size_o (),
        .commit_mem_addr_o (), .commit_mem_wdata_o (), .commit_trap_o ()
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // -------------------------------------------------------------------------
    // Assembler: one function per instruction, returns the machine code.
    // Register arguments in assembly order; offsets in bytes.
    // -------------------------------------------------------------------------

    function automatic logic [31:0] R(logic [6:0] f7, logic [2:0] f3, int rd, int rs1, int rs2);
        return {f7, 5'(rs2), 5'(rs1), f3, 5'(rd), 7'b0110011};
    endfunction
    function automatic logic [31:0] I(logic [6:0] opc, logic [2:0] f3, int rd, int rs1, int imm);
        return {12'(imm), 5'(rs1), f3, 5'(rd), opc};
    endfunction
    function automatic logic [31:0] S(logic [2:0] f3, int rs2, int imm, int rs1);
        logic [11:0] i = 12'(imm);
        return {i[11:5], 5'(rs2), 5'(rs1), f3, i[4:0], 7'b0100011};
    endfunction
    function automatic logic [31:0] B(logic [2:0] f3, int rs1, int rs2, int off);
        logic [12:0] i = 13'(off);
        return {i[12], i[10:5], 5'(rs2), 5'(rs1), f3, i[4:1], i[11], 7'b1100011};
    endfunction

    function automatic logic [31:0] ADD (int rd, int rs1, int rs2); return R(7'h00, 3'd0, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SUB (int rd, int rs1, int rs2); return R(7'h20, 3'd0, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SLL (int rd, int rs1, int rs2); return R(7'h00, 3'd1, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SLT (int rd, int rs1, int rs2); return R(7'h00, 3'd2, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SLTU(int rd, int rs1, int rs2); return R(7'h00, 3'd3, rd, rs1, rs2); endfunction
    function automatic logic [31:0] XOR (int rd, int rs1, int rs2); return R(7'h00, 3'd4, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SRL (int rd, int rs1, int rs2); return R(7'h00, 3'd5, rd, rs1, rs2); endfunction
    function automatic logic [31:0] SRA (int rd, int rs1, int rs2); return R(7'h20, 3'd5, rd, rs1, rs2); endfunction
    function automatic logic [31:0] OR  (int rd, int rs1, int rs2); return R(7'h00, 3'd6, rd, rs1, rs2); endfunction
    function automatic logic [31:0] AND (int rd, int rs1, int rs2); return R(7'h00, 3'd7, rd, rs1, rs2); endfunction

    function automatic logic [31:0] ADDI (int rd, int rs1, int imm); return I(7'b0010011, 3'd0, rd, rs1, imm); endfunction
    function automatic logic [31:0] SLTI (int rd, int rs1, int imm); return I(7'b0010011, 3'd2, rd, rs1, imm); endfunction
    function automatic logic [31:0] SLTIU(int rd, int rs1, int imm); return I(7'b0010011, 3'd3, rd, rs1, imm); endfunction
    function automatic logic [31:0] XORI (int rd, int rs1, int imm); return I(7'b0010011, 3'd4, rd, rs1, imm); endfunction
    function automatic logic [31:0] ORI  (int rd, int rs1, int imm); return I(7'b0010011, 3'd6, rd, rs1, imm); endfunction
    function automatic logic [31:0] ANDI (int rd, int rs1, int imm); return I(7'b0010011, 3'd7, rd, rs1, imm); endfunction
    function automatic logic [31:0] SLLI (int rd, int rs1, int sh);  return I(7'b0010011, 3'd1, rd, rs1, sh);  endfunction
    function automatic logic [31:0] SRLI (int rd, int rs1, int sh);  return I(7'b0010011, 3'd5, rd, rs1, sh);  endfunction
    function automatic logic [31:0] SRAI (int rd, int rs1, int sh);  return I(7'b0010011, 3'd5, rd, rs1, 'h400 | sh); endfunction

    function automatic logic [31:0] LB (int rd, int off, int rs1); return I(7'b0000011, 3'd0, rd, rs1, off); endfunction
    function automatic logic [31:0] LH (int rd, int off, int rs1); return I(7'b0000011, 3'd1, rd, rs1, off); endfunction
    function automatic logic [31:0] LW (int rd, int off, int rs1); return I(7'b0000011, 3'd2, rd, rs1, off); endfunction
    function automatic logic [31:0] LBU(int rd, int off, int rs1); return I(7'b0000011, 3'd4, rd, rs1, off); endfunction
    function automatic logic [31:0] LHU(int rd, int off, int rs1); return I(7'b0000011, 3'd5, rd, rs1, off); endfunction
    function automatic logic [31:0] SB (int rs2, int off, int rs1); return S(3'd0, rs2, off, rs1); endfunction
    function automatic logic [31:0] SH (int rs2, int off, int rs1); return S(3'd1, rs2, off, rs1); endfunction
    function automatic logic [31:0] SW (int rs2, int off, int rs1); return S(3'd2, rs2, off, rs1); endfunction

    function automatic logic [31:0] BEQ (int rs1, int rs2, int off); return B(3'd0, rs1, rs2, off); endfunction
    function automatic logic [31:0] BNE (int rs1, int rs2, int off); return B(3'd1, rs1, rs2, off); endfunction
    function automatic logic [31:0] BLT (int rs1, int rs2, int off); return B(3'd4, rs1, rs2, off); endfunction
    function automatic logic [31:0] BGE (int rs1, int rs2, int off); return B(3'd5, rs1, rs2, off); endfunction
    function automatic logic [31:0] BLTU(int rs1, int rs2, int off); return B(3'd6, rs1, rs2, off); endfunction
    function automatic logic [31:0] BGEU(int rs1, int rs2, int off); return B(3'd7, rs1, rs2, off); endfunction

    function automatic logic [31:0] JAL(int rd, int off);
        logic [20:0] i = 21'(off);
        return {i[20], i[10:1], i[11], i[19:12], 5'(rd), 7'b1101111};
    endfunction
    function automatic logic [31:0] JALR (int rd, int rs1, int off); return I(7'b1100111, 3'd0, rd, rs1, off); endfunction
    function automatic logic [31:0] LUI  (int rd, int imm20); return {20'(imm20), 5'(rd), 7'b0110111}; endfunction
    function automatic logic [31:0] AUIPC(int rd, int imm20); return {20'(imm20), 5'(rd), 7'b0010111}; endfunction
    function automatic logic [31:0] ECALL(); return 32'h0000_0073; endfunction

    // -------------------------------------------------------------------------
    // Program building
    // -------------------------------------------------------------------------

    function automatic void emit(logic [31:0] w); prog.push_back(w); endfunction

    // Byte address of the next instruction
    function automatic logic [31:0] pc(); return 4 * prog.size(); endfunction

    // Load a 32-bit constant: lui + addi (addi sign-extends, so round the upper part)
    function automatic void li(int rd, logic [31:0] v);
        emit(LUI(rd, (v + 32'h800) >> 12));
        emit(ADDI(rd, rd, int'({{20{v[11]}}, v[11:0]})));
    endfunction

    // Store register rs to data offset off, and expect value v there
    function automatic void store_check(int rs, int off, logic [31:0] v);
        emit(SW(rs, off, BASE));
        expect_word(off, v);
    endfunction

    function automatic void expect_word(int off, logic [31:0] v);
        exp_off.push_back(off);
        exp_val.push_back(v);
    endfunction

    function automatic void start();
        prog.delete(); exp_off.delete(); exp_val.delete();
        emit(LUI(BASE, 'h40000));
    endfunction

    // -------------------------------------------------------------------------
    // Run the current program and compare data memory
    // -------------------------------------------------------------------------

    task automatic run(string name);
        int cycles = 0;
        int errors = 0;
        logic [31:0] got;

        emit(ECALL());

        rst_n = 1'b0;
        for (int i = 0; i < IMEM_WORDS; i++) begin
            u_dut.u_i_memory.mem[i] = (i < prog.size()) ? prog[i] : NOP;
        end
        for (int i = 0; i < DMEM_WORDS; i++) begin
            u_dut.u_d_memory.mem[i] = 32'h0;
        end
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        while (system_trap !== 1'b1 && exception !== 1'b1 && cycles < MAX_CYCLES) begin
            @(negedge clk);
            cycles++;
        end

        if (exception === 1'b1) begin
            $display("FAIL | %-10s | exception after %0d cycles", name, cycles);
            errors++;
        end
        else if (system_trap !== 1'b1) begin
            $display("FAIL | %-10s | no ECALL after %0d cycles", name, cycles);
            errors++;
        end

        foreach (exp_off[k]) begin
            got = u_dut.u_d_memory.mem[exp_off[k] >> 2];
            if (got !== exp_val[k]) begin
                $display("FAIL | %-10s | dmem[0x%h] = %h, expected %h",
                         name, 32'h4000_0000 + exp_off[k], got, exp_val[k]);
                errors++;
            end
        end

        if (errors == 0) begin
            pass_count++;
            $display("PASS | %-10s | %0d instructions, %0d words checked, %0d cycles",
                     name, prog.size(), exp_off.size(), cycles);
        end
        else begin
            fail_count++;
        end
    endtask

    // -------------------------------------------------------------------------
    // Tests
    // -------------------------------------------------------------------------

    task automatic test_alu();
        logic [31:0] a = 32'h1234_5678, b = 32'hFEDC_BA98;
        start();
        li(1, a); li(2, b); emit(ADDI(3, 0, 5));
        emit(ADD (4, 1, 2)); store_check(4, 'h00, a + b);
        emit(SUB (4, 1, 2)); store_check(4, 'h04, a - b);
        emit(SLL (4, 1, 3)); store_check(4, 'h08, a << 5);
        emit(SLT (4, 2, 1)); store_check(4, 'h0C, 1);           // signed: b < a
        emit(SLTU(4, 2, 1)); store_check(4, 'h10, 0);           // unsigned: b > a
        emit(XOR (4, 1, 2)); store_check(4, 'h14, a ^ b);
        emit(SRL (4, 2, 3)); store_check(4, 'h18, b >> 5);
        emit(SRA (4, 2, 3)); store_check(4, 'h1C, $signed(b) >>> 5);
        emit(OR  (4, 1, 2)); store_check(4, 'h20, a | b);
        emit(AND (4, 1, 2)); store_check(4, 'h24, a & b);
        emit(ADDI (4, 1, -1));    store_check(4, 'h28, a - 1);
        emit(SLTI (4, 2, -1));    store_check(4, 'h2C, 1);      // b < -1
        emit(SLTIU(4, 1, -1));    store_check(4, 'h30, 1);      // a < 0xFFFF_FFFF
        emit(XORI (4, 1, -2048)); store_check(4, 'h34, a ^ 32'hFFFF_F800);
        emit(ORI  (4, 2, 'h0F0)); store_check(4, 'h38, b | 32'h0F0);
        emit(ANDI (4, 1, 2047));  store_check(4, 'h3C, a & 32'h7FF);
        emit(SLLI (4, 1, 31));    store_check(4, 'h40, a << 31);
        emit(SRLI (4, 2, 31));    store_check(4, 'h44, b >> 31);
        emit(SRAI (4, 2, 31));    store_check(4, 'h48, $signed(b) >>> 31);
        emit(SRAI (4, 1, 0));     store_check(4, 'h4C, a);
        emit(ADDI (0, 1, 5));     store_check(0, 'h50, 0);      // write to x0 is ignored
        run("ALU");
    endtask

    task automatic test_load_store();
        logic [31:0] v = 32'h80F1_7F82;   // bytes 82 7F F1 80 (little endian)
        start();
        li(1, v);
        emit(SW(1, 'h100, BASE));                     expect_word('h100, v);
        emit(LB (4, 'h100, BASE)); store_check(4, 'h00, 32'hFFFF_FF82);
        emit(LBU(4, 'h100, BASE)); store_check(4, 'h04, 32'h0000_0082);
        emit(LB (4, 'h101, BASE)); store_check(4, 'h08, 32'h0000_007F);
        emit(LBU(4, 'h103, BASE)); store_check(4, 'h0C, 32'h0000_0080);
        emit(LH (4, 'h100, BASE)); store_check(4, 'h10, 32'h0000_7F82);
        emit(LH (4, 'h102, BASE)); store_check(4, 'h14, 32'hFFFF_80F1);
        emit(LHU(4, 'h102, BASE)); store_check(4, 'h18, 32'h0000_80F1);
        emit(LW (4, 'h100, BASE)); store_check(4, 'h1C, v);
        // byte / half lanes into zeroed words
        emit(SB(1, 'h203, BASE)); emit(SB(1, 'h200, BASE)); expect_word('h200, 32'h8200_0082);
        emit(SH(1, 'h206, BASE));                          expect_word('h204, 32'h7F82_0000);
        emit(SH(1, 'h208, BASE));                          expect_word('h208, 32'h0000_7F82);
        // negative offset from another base
        emit(ADDI(30, BASE, 'h300)); emit(SW(1, -4, 30));  expect_word('h2FC, v);
        // load right after the store to the same word
        li(2, 32'h1111_2222);
        emit(SW(2, 'h20C, BASE)); emit(LW(5, 'h20C, BASE)); emit(ADDI(5, 5, 1));
        store_check(5, 'h210, 32'h1111_2223);
        expect_word('h20C, 32'h1111_2222);
        run("LOAD/STORE");
    endtask

    task automatic test_forwarding();
        start();
        emit(ADDI(1, 0, 10)); emit(ADDI(2, 0, 20));
        emit(ADD(3, 1, 2));            // 30
        emit(ADD(4, 3, 1));            // 40: x3 from MEM (rs1)
        emit(ADD(5, 2, 3));            // 50: x3 from WB  (rs2)
        emit(ADD(6, 3, 3));            // 60: x3 three back
        store_check(4, 'h00, 40); store_check(5, 'h04, 50); store_check(6, 'h08, 60);
        emit(SW(3, 'h40, BASE));
        emit(LW(7, 'h40, BASE)); emit(ADD(8, 7, 7));      // load-use: 60
        emit(LW(9, 'h40, BASE)); emit(ADDI(10, 9, 1));    // load-use: 31
        emit(LW(11, 'h40, BASE)); emit(SW(11, 'h0C, BASE)); expect_word('h0C, 30);  // load -> store data
        store_check(8, 'h10, 60); store_check(10, 'h14, 31);
        emit(ADDI(0, 1, 99)); emit(ADD(12, 0, 1));        // x0 is never forwarded: 10
        store_check(12, 'h18, 10);
        emit(ADDI(13, 0, 1)); emit(ADDI(13, 0, 2)); emit(ADD(14, 13, 0));   // youngest wins: 2
        store_check(14, 'h1C, 2);
        emit(ADDI(15, 0, 7)); emit(SW(15, 'h20, BASE));   // store data from MEM: 7
        expect_word('h20, 7);
        expect_word('h40, 30);
        run("FORWARDING");
    endtask

    // Branch k: x21 = 0; branch over "x21 = 1"; store x21 (1 = not taken)
    function automatic void branch_check(logic [31:0] br, int off, bit taken);
        emit(ADDI(21, 0, 0));
        emit(br);
        emit(ADDI(21, 0, 1));
        store_check(21, off, taken ? 0 : 1);
    endfunction

    task automatic test_control();
        logic [31:0] p;
        start();
        emit(ADDI(1, 0, 5)); emit(ADDI(2, 0, -3)); emit(ADDI(3, 0, 5));
        branch_check(BEQ (1, 3, 8), 'h00, 1);
        branch_check(BEQ (1, 2, 8), 'h04, 0);
        branch_check(BNE (1, 2, 8), 'h08, 1);
        branch_check(BNE (1, 3, 8), 'h0C, 0);
        branch_check(BLT (2, 1, 8), 'h10, 1);    // -3 < 5
        branch_check(BLT (1, 2, 8), 'h14, 0);
        branch_check(BGE (1, 2, 8), 'h18, 1);
        branch_check(BGE (2, 1, 8), 'h1C, 0);
        branch_check(BGE (1, 3, 8), 'h20, 1);    // equal
        branch_check(BLTU(1, 2, 8), 'h24, 1);    // 5 < 0xFFFF_FFFD
        branch_check(BLTU(2, 1, 8), 'h28, 0);
        branch_check(BGEU(2, 1, 8), 'h2C, 1);
        branch_check(BGEU(1, 2, 8), 'h30, 0);

        // branch right after the ALU instruction / load that makes its operand
        emit(ADDI(5, 0, 7)); emit(SW(5, 'h80, BASE));
        emit(ADDI(21, 0, 0)); emit(ADDI(4, 0, 7)); emit(BEQ(4, 5, 8)); emit(ADDI(21, 0, 1));
        store_check(21, 'h34, 0);
        emit(ADDI(21, 0, 0)); emit(LW(6, 'h80, BASE)); emit(BNE(6, 5, 8)); emit(ADDI(21, 0, 1));
        store_check(21, 'h38, 1);
        expect_word('h80, 7);

        // taken branch flushes the 3 instructions after it
        emit(ADDI(21, 0, 0)); emit(BEQ(0, 0, 16));
        emit(ADDI(21, 21, 1)); emit(ADDI(21, 21, 2)); emit(ADDI(21, 21, 4));
        store_check(21, 'h3C, 0);

        // JAL: link = pc + 4, skips one instruction
        emit(ADDI(21, 0, 0));
        p = pc(); emit(JAL(7, 8)); emit(ADDI(21, 0, 1));
        store_check(7, 'h40, p + 4); store_check(21, 'h44, 0);

        // JALR: target = (x8 + 17) & ~1 = auipc pc + 16, link = pc + 4
        emit(ADDI(21, 0, 0));
        p = pc(); emit(AUIPC(8, 0)); emit(JALR(9, 8, 17)); emit(ADDI(21, 0, 1)); emit(ADDI(21, 0, 2));
        store_check(9, 'h48, p + 8); store_check(21, 'h4C, 0);

        // backward loop: 5 iterations of x10 += 3
        emit(ADDI(10, 0, 0)); emit(ADDI(11, 0, 5));
        emit(ADDI(10, 10, 3)); emit(ADDI(11, 11, -1)); emit(BNE(11, 0, -8));
        store_check(10, 'h50, 15);
        run("CONTROL");
    endtask

    task automatic test_upper();
        logic [31:0] p;
        start();
        emit(LUI(1, 'hABCDE));   store_check(1, 'h00, 32'hABCD_E000);
        p = pc(); emit(AUIPC(2, 'h12345)); store_check(2, 'h04, p + 32'h1234_5000);
        p = pc(); emit(AUIPC(3, 0));       store_check(3, 'h08, p);
        emit(LUI(4, 'hFFFFF)); emit(ADDI(4, 4, -1)); store_check(4, 'h0C, 32'hFFFF_EFFF);
        run("UPPER");
    endtask

    initial begin
        rst_n = 1'b0;

        test_alu();
        test_load_store();
        test_forwarding();
        test_control();
        test_upper();

        $display("");
        $display("CPU TEST SUMMARY: %0d passed, %0d failed", pass_count, fail_count);
        if (fail_count == 0) begin
            $display("ALL CPU TESTS PASSED");
        end
        else begin
            $display("CPU TESTS FAILED");
        end
        $finish;
    end

    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_cpu.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_cpu, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_cpu.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_cpu);
`endif
        end
    end

endmodule
