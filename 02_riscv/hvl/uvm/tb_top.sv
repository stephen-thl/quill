`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_top: UVM top: random program, trick-box end
// -----------------------------------------------------------------------------
// UVM testbench for the RV32I core.
//
//   1. Generate a random program (instr_gen), write <OUT>/imem.hex and
//      load it into instruction memory by XMR.
//   2. Release reset and call run_test(): the monitor watches the commit
//      port and the coverage collector samples every retired instruction,
//      and the hazard unit every clock (hazard_if, white box).
//   3. Trick-box: data address 0x4000_00FC is reserved. Every program
//      ends with
//            lui  x1, 0x1
//            addi x1, x1, 0x234
//            sw   x1, 0xFC(x5)        (x5 = 0x4000_0000)
//      When the testbench sees a data-memory write of 0x1234 to
//      0x4000_00FC it prints a message and calls $finish.
//   Checks on every cycle: no X on the data-memory write signals or the
//   commit valid, no exception (illegal instruction / access fault), no
//   ECALL/EBREAK, and the trick-box is reached within MAX_CYCLES.
//
// Plusargs
//   +ntb_random_seed=<n>  seed (VCS); Verilator: +verilator+seed+<n>
//   +SEED=<n>             seed number, only printed
//   +NUM_INSTR=<n>        body length, 30-1008 (default: random in 200-400)
//   +OUT=<dir>            directory for imem.hex (default: .)
//   +NO_WAVE              no waveform
//   +WAVEFILE=<name>      waveform file (default tb_top.fsdb / .vcd)
// -----------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "commit_if.sv"
`include "hazard_if.sv"
`include "instruction.sv"
`include "instr_gen.sv"
`include "rv_monitor.sv"
`include "rv_coverage.sv"
`include "rv_env.sv"
`include "rv_test.sv"

module tb_top;

    localparam bit [31:0] TRICKBOX_ADDR = instruction::TRICKBOX_ADDR;
    localparam bit [31:0] TRICKBOX_DATA = instruction::TRICKBOX_DATA;
    localparam int        MAX_CYCLES    = 10000;

    logic        clk;
    logic        rst_n;

    int          cycles;
    int          retired;
    instruction_generator gen;

    // -------------------------------------------------------------------------
    // DUT and commit interface
    // -------------------------------------------------------------------------
    commit_if cif (clk);

    logic system_trap, exception;

    assign cif.rst_n = rst_n;

    cpu u_dut (
        .clk_i              (clk),
        .rst_ni             (rst_n),
        .system_trap_o      (system_trap),
        .exception_o        (exception),
        .commit_valid_o     (cif.valid),
        .commit_pc_o        (cif.pc),
        .commit_instr_o     (cif.instr),
        .commit_rd_addr_o   (),
        .commit_rd_wdata_o  (),
        .commit_load_o      (),
        .commit_store_o     (),
        .commit_mem_size_o  (),
        .commit_mem_addr_o  (),
        .commit_mem_wdata_o (),
        .commit_trap_o      ()
    );

    // Hazard unit (white box, for coverage)
    hazard_if hif (clk);

    assign hif.rst_n            = rst_n;
    assign hif.valid_id         = u_dut.u_core.valid_id;
    assign hif.instr_id         = u_dut.u_core.instr_id;
    assign hif.valid_ex         = u_dut.u_core.valid_ex;
    assign hif.instr_ex         = u_dut.u_core.instr_ex;
    assign hif.stall_load_use   = u_dut.u_core.u_hazard.u_stall.stall_load_use;
    assign hif.stall_ctrl_ex    = u_dut.u_core.u_hazard.u_stall.stall_ctrl_ex;
    assign hif.stall_ctrl_load  = u_dut.u_core.u_hazard.u_stall.stall_ctrl_load;
    assign hif.rs1_fwd_mem      = u_dut.u_core.rs1_fwd_mem;
    assign hif.rs2_fwd_mem      = u_dut.u_core.rs2_fwd_mem;
    assign hif.rs1_fwd_wb       = u_dut.u_core.rs1_fwd_wb_ex;
    assign hif.rs2_fwd_wb       = u_dut.u_core.rs2_fwd_wb_ex;
    assign hif.rs1_fwd_wb_q     = u_dut.u_core.rs1_fwd_wb_ex_q;
    assign hif.rs2_fwd_wb_q     = u_dut.u_core.rs2_fwd_wb_ex_q;
    assign hif.ctrl_rs1_fwd_mem = u_dut.u_core.ctrl_rs1_fwd_mem;
    assign hif.ctrl_rs2_fwd_mem = u_dut.u_core.ctrl_rs2_fwd_mem;
    assign hif.ctrl_rs1_fwd_wb  = u_dut.u_core.ctrl_rs1_fwd_wb;
    assign hif.ctrl_rs2_fwd_wb  = u_dut.u_core.ctrl_rs2_fwd_wb;

    // Data-memory write port (XMRs into the DUT)
    logic        memwrite;
    logic [31:0] dataadr;
    logic [31:0] writedata;

    assign memwrite  = u_dut.dmem_write_en;
    assign dataadr   = u_dut.dmem_addr;
    assign writedata = u_dut.dmem_wdata;

    // -------------------------------------------------------------------------
    // Clock: 10 ns
    // -------------------------------------------------------------------------
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // -------------------------------------------------------------------------
    // Waveform (off with +NO_WAVE). The Makefile picks the format:
    //   VCS: +define+FSDB   Verilator: +define+VCD
    // File name: +WAVEFILE=<name> (default tb_top.fsdb/.vcd)
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_top.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars(0, tb_top, "+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_top.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_top);
`endif
        end
    end

    // -------------------------------------------------------------------------
    // Generate, load, reset, run
    // -------------------------------------------------------------------------
    initial begin
        int unsigned val;
        string       out_dir;

        rst_n = 1'b0;

        if (!$value$plusargs("OUT=%s", out_dir)) out_dir = ".";
        if ($value$plusargs("SEED=%d", val))     $display("Seed: %0d", val);

        gen = new();
        if ($value$plusargs("NUM_INSTR=%d", val)) begin
            if (val < 30 || val > instruction_generator::MAX_BODY) begin
                $fatal(1, "+NUM_INSTR=%0d out of range (30-%0d)", val,
                       instruction_generator::MAX_BODY);
            end
            gen.body_len.rand_mode(0);   // keep this value through randomize()
            gen.body_len = val;
        end
        gen.generate_sequence();
        gen.generate_machine_code({out_dir, "/imem.hex"});   // also fills machine_code[]
        gen.display_all();

        // Coverage samples only the random body
        uvm_config_db#(bit [31:0])::set(null, "uvm_test_top.env.cov", "body_start_pc",
                                        gen.body_start_pc());
        uvm_config_db#(bit [31:0])::set(null, "uvm_test_top.env.cov", "body_end_pc",
                                        gen.body_end_pc());

        // Load instruction memory (data memory is written by the program's setup)
        #1;
        for (int i = 0; i < instruction_generator::IMEM_WORDS; i++) begin
            u_dut.u_i_memory.mem[i] = (i < gen.machine_code.size()) ? gen.machine_code[i]
                                                              : instruction_generator::NOP;
        end

        // Hold reset for two rising edges, release on a falling edge
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
    end

    // -------------------------------------------------------------------------
    // UVM: run_test() must be called at time 0.
    // The monitor waits for reset to drop on its own.
    // -------------------------------------------------------------------------
    initial begin
        uvm_config_db#(virtual commit_if)::set(null, "uvm_test_top.env.mon", "vif", cif);
        uvm_config_db#(virtual hazard_if)::set(null, "uvm_test_top.env.cov", "hvif", hif);
        #0;     // let the program be generated first (still time 0)
        run_test("rv_test");
    end

    // -------------------------------------------------------------------------
    // Trick-box, checks, timeout (falling edge)
    // -------------------------------------------------------------------------
    always @(negedge clk) begin
        if (rst_n === 1'b1) begin
            cycles++;
            if (cif.valid === 1'b1) retired++;

            if ($isunknown(memwrite)) begin
                $error("Cycle %0d: memwrite is X", cycles);
            end
            else if (memwrite && $isunknown({dataadr, writedata})) begin
                $error("Cycle %0d: store with X: wrote %h to address %h",
                       cycles, writedata, dataadr);
            end

            if (exception !== 1'b0) begin
                $fatal(1, "Cycle %0d: exception (illegal instruction or access fault)", cycles);
            end
            if (system_trap !== 1'b0) begin
                $fatal(1, "Cycle %0d: ECALL/EBREAK retired, but programs end with the trick-box",
                       cycles);
            end

            if (memwrite === 1'b1 && dataadr === TRICKBOX_ADDR) begin
                if (writedata === TRICKBOX_DATA) begin
                    $display("==========================================================");
                    $display("TRICKBOX: address 0x%08h was written with data 0x%08h",
                             dataadr, writedata);
                    $display("          at cycle %0d (time %0t), %0d instructions retired.",
                             cycles, $time, retired);
                    $display("          Simulation ending.");
                    $display("==========================================================");
                    if (rv_coverage::inst != null) begin
                        rv_coverage::inst.print_summary();
                    end
                    $finish;
                end
                else begin
                    $error("Trick-box address 0x%08h written with 0x%08h, expected 0x%08h",
                           dataadr, writedata, TRICKBOX_DATA);
                end
            end

            if (cycles >= MAX_CYCLES) begin
                $fatal(1, "Timeout: no trick-box store after %0d cycles", cycles);
            end
        end
    end

endmodule
