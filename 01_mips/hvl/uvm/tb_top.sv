`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_top: UVM top: random program, trick-box end
// -----------------------------------------------------------------------------
//   1. Generate a random program (instr_gen) and load it into imem by XMR.
//   2. Release reset and call run_test(): the monitor watches instruction
//      fetch and the coverage collector samples every committed instruction.
//   3. Trick-box: data-memory address 0xFC is reserved. Every program ends
//      with
//            addi $1, $0, 0x1234
//            sw   $1, 0xFC($0)
//      When the testbench sees memwrite with address 0xFC and data
//      0x1234 it prints a message and calls $finish.
//
// Plusargs
//   +ntb_random_seed=<n>  seed (VCS); Verilator: +verilator+seed+<n>
//   +NUM_INSTR=<n>        body length, 30-54 (default: random in 30-54)
//   +NO_WAVE              no waveform
//   +WAVEFILE=<name>      waveform file (default tb_top.fsdb / .vcd)
// -----------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "fetch_if.sv"
`include "instruction.sv"
`include "instr_gen.sv"
`include "mips_monitor.sv"
`include "mips_coverage.sv"
`include "mips_env.sv"
`include "mips_test.sv"

module tb_top;

    localparam bit [31:0] TRICKBOX_ADDR = 32'h0000_00FC;
    localparam bit [31:0] TRICKBOX_DATA = 32'h0000_1234;
    localparam int        MAX_CYCLES    = 2000;

    logic        clk;
    logic        reset;
    logic [31:0] writedata;
    logic [31:0] dataadr;
    logic        memwrite;

    int          cycles;
    instruction_generator gen;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    top u_dut (
        .clk       (clk),
        .reset     (reset),
        .writedata (writedata),
        .dataadr   (dataadr),
        .memwrite  (memwrite)
    );

    // -------------------------------------------------------------------------
    // Instruction-fetch interface (XMRs into the DUT)
    // -------------------------------------------------------------------------
    fetch_if fif (clk);

    assign fif.reset    = reset;
    assign fif.pc       = u_dut.pcF;
    assign fif.instr    = u_dut.instrF;
    assign fif.stall    = u_dut.u_mips.stallF;
    assign fif.br_taken = u_dut.u_mips.pcsrcE;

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
            $fsdbDumpvars("+mda");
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

        reset = 1'b1;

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
        gen.generate_machine_code("gen_prog.dat");   // also fills machine_code[]
        gen.display_all();

        // Load after imem's own time-0 initial block ($readmemh)
        #1;
        for (int i = 0; i < 64; i++) begin
            u_dut.u_imem.RAM[i] = (i < gen.machine_code.size()) ? gen.machine_code[i] : 32'd0;
        end

        // Hold reset for two rising edges, release on a falling edge
        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;
    end

    // -------------------------------------------------------------------------
    // UVM: run_test() must be called at time 0.
    // The monitor waits for reset to drop on its own.
    // -------------------------------------------------------------------------
    initial begin
        uvm_config_db#(virtual fetch_if)::set(null, "uvm_test_top.env.mon", "vif", fif);
        uvm_config_db#(int unsigned)::set(null, "uvm_test_top.env.cov", "skip_first",
                                          instruction_generator::SETUP_LEN);
        run_test("mips_test");
    end

    // -------------------------------------------------------------------------
    // Trick-box, store checks, timeout (falling edge)
    // -------------------------------------------------------------------------
    always @(negedge clk) begin
        if (reset === 1'b0) begin
            cycles++;

            if ($isunknown(memwrite)) begin
                $error("Cycle %0d: memwrite is X", cycles);
            end
            else if (memwrite && $isunknown({dataadr, writedata})) begin
                $error("Cycle %0d: store with X: wrote %h to address %h",
                       cycles, writedata, dataadr);
            end

            if (memwrite === 1'b1 && dataadr === TRICKBOX_ADDR) begin
                if (writedata === TRICKBOX_DATA) begin
                    $display("==========================================================");
                    $display("TRICKBOX: address 0x%08h was written with data 0x%08h",
                             dataadr, writedata);
                    $display("          at cycle %0d (time %0t). Simulation ending.",
                             cycles, $time);
                    $display("==========================================================");
                    if (mips_coverage::inst != null) begin
                        mips_coverage::inst.print_summary();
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
