`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// tb_iss: RTL trace for the ISS comparison
// -----------------------------------------------------------------------------
// Runs one program and writes an RTL trace in the same format as the ISS
// trace (scripts/run_iss.py):
//   R  <reg> <value>    register write (W stage)
//   M  <addr> <data>    store (M stage)
//   FR / FM             final registers and data memory
// Plusargs: +PROG=<machine code, binary>  +TRACE=<trace file>
//           +NO_WAVE  +WAVEFILE=<waveform file>
// The simulation ends on the trick-box store (0x1234 to 0xFC).
// -----------------------------------------------------------------------------

module tb_iss;

    logic        clk;
    logic        reset;
    logic [31:0] writedata;
    logic [31:0] dataadr;
    logic        memwrite;

    localparam int MAX_CYCLES = 2000;

    `define DP u_dut.u_mips

    string prog, tracefile;
    int    fd;
    bit    done;

    top u_dut (
        .clk       (clk),
        .reset     (reset),
        .writedata (writedata),
        .dataadr   (dataadr),
        .memwrite  (memwrite)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // -------------------------------------------------------------------------
    // Waveform (off with +NO_WAVE). The Makefile picks the format:
    //   VCS: +define+FSDB   Verilator: +define+VCD
    // File name: +WAVEFILE=<name> (default tb_iss.fsdb/.vcd)
    // -------------------------------------------------------------------------
    initial begin
        string wavefile;
        if (!$test$plusargs("NO_WAVE")) begin
`ifdef FSDB
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_iss.fsdb"; end
            $fsdbDumpfile(wavefile);
            $fsdbDumpvars("+mda");
`elsif VCD
            if (!$value$plusargs("WAVEFILE=%s", wavefile)) begin wavefile = "tb_iss.vcd"; end
            $dumpfile(wavefile);
            $dumpvars(0, tb_iss);
`endif
        end
    end

    initial begin
        if (!$value$plusargs("PROG=%s", prog)) begin
            $fatal(1, "missing +PROG=<file>");
        end
        if (!$value$plusargs("TRACE=%s", tracefile)) begin
            tracefile = "rtl.trace";
        end
        fd = $fopen(tracefile, "w");

        reset = 1'b1;

        // Load after imem's own time-0 initial block in hdl/top.sv
        #1;
        // Unused words stay 0 (nop) so nothing past the program is X
        for (int i = 0; i < 64; i++) begin
            u_dut.u_imem.RAM[i] = 32'h0;
        end
        $readmemb(prog, u_dut.u_imem.RAM);

        repeat (2) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        repeat (MAX_CYCLES) @(posedge clk);
        $error("Timeout: no trick-box store after %0d cycles", MAX_CYCLES);
        $fclose(fd);
        $finish;
    end

    // -------------------------------------------------------------------------
    // Trace, sampled on the falling edge
    // -------------------------------------------------------------------------
    always @(negedge clk) begin
        if (!reset) begin
            if (done) begin
                // One clock after the trick-box store: the last register
                // write and the store are now in the register file and dmem
                for (int r = 1; r < 32; r++) begin
                    $fdisplay(fd, "FR %0d %08h", r, `DP.u_regfile.rf[r]);
                end
                for (int a = 0; a < 64; a++) begin
                    $fdisplay(fd, "FM %08h %08h", 4 * a, u_dut.u_dmem.RAM[a]);
                end
                $fclose(fd);
                $display("Trace written to %s", tracefile);
                $finish;
            end

            if (`DP.regwriteW && `DP.destW != 5'd0) begin
                $fdisplay(fd, "R %0d %08h", `DP.destW, `DP.resultW);
            end

            if (memwrite) begin
                $fdisplay(fd, "M %08h %08h", dataadr, writedata);
                if (dataadr == 32'hFC && writedata == 32'h1234) begin
                    $display("Address 0x%0h was written with data 0x%0h. Simulation ending.",
                             dataadr, writedata);
                    done = 1'b1;
                end
            end
        end
    end

endmodule
