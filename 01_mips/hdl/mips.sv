`timescale 1ns/1ps

// -----------------------------------------------------------------------------
// mips: 5-stage pipelined MIPS core
// -----------------------------------------------------------------------------
// Pipelined MIPS core.
// Custom instructions: MULADD (R-type, funct 110000) and PERFMON
// (opcode 111111). Submodules (regfile, alu, performance_monitor,
// maindec, aludec) are defined at the bottom of this file.
// -----------------------------------------------------------------------------

module mips (
    input  logic        clk,
    input  logic        reset,

    output logic [31:0] pcF,          // F-stage PC -> instruction memory
    input  logic [31:0] instrF,       // instruction returned by imem

    output logic        memwriteM,    // M-stage data-memory write enable
    output logic [31:0] aluoutM,      // M-stage data-memory address
    output logic [31:0] writedataM,   // M-stage SW data
    input  logic [31:0] readdataM     // M-stage data-memory read data
);

    // -------------------------------------------------------------------------
    // LOGIC DECLARATION
    // -------------------------------------------------------------------------

    // F: FETCH LOGIC
    logic [31:0] pcplus4F, pcnextF, pcnextbrF;
    logic        stallF;

    // F -> D: IF/ID REGISTERS
    logic [31:0] instrD;
    logic [31:0] pcplus4D, pcjumpD;

    // D: CONTROL PATH
    logic [5:0]  opD, functD;
    logic [1:0]  aluopD;
    logic        memtoregD;    // LW writes memory data in W stage
    logic        memwriteD;    // SW writes data memory in M stage
    logic        branchD;      // BEQ; branch decision is made in E stage
    logic        alusrcD;      // 1 selects immediate as ALU B operand
    logic        regdstD;      // 1 selects rd; 0 selects rt
    logic        regwriteD;    // instruction eventually writes RF
    logic        jumpD;        // J instruction
    logic [2:0]  alucontrolD;  // ALU operation, used later in E stage
    logic        muladdD;      // MULADD (R-type, funct 110000)
    logic        perfmonD;     // PERFMON (opcode 111111)

    // D: DECODE / REGISTER-FILE LOGIC
    logic [4:0]  rsD, rtD, rdD;
    logic [4:0]  destD;
    logic [31:0] rd1D, rd2D;
    logic [31:0] srccD;          // MULADD operand c (value of rd)
    logic [31:0] signimmD;
    logic        usesRsD, usesRtD;
    logic        usesRdD;        // rd is a source (MULADD)
    logic        isAddD;
    logic        hazardFromE, hazardFromM, hazardFromW;
    logic        stallD;

    // D -> E: ID/EX REGISTERS
    logic [31:0] rd1E, rd2E, signimmE, pcplus4E;
    logic [4:0]  rsE, rtE;
    logic [4:0]  destE;
    logic        memtoregE, memwriteE, branchE, alusrcE, regwriteE;
    logic        isAddE;
    logic        muladdE;        // E-stage instruction is MULADD
    logic [31:0] srccE;          // MULADD operand c
    logic        perfmonE;       // E-stage instruction is PERFMON
    logic        perfmonselE;    // PERFMON flag: 0 = cycle count, 1 = instruction count
    logic [2:0]  alucontrolE;

    // E: EXECUTE LOGIC
    logic [31:0] srcaForwardE, srcbForwardE;
    logic [31:0] srcbE, aluoutE;
    logic        zeroE;
    logic [31:0] muladdresE;     // rs*rt + rd
    logic [31:0] pmcountE;       // counter value selected by PERFMON
    logic [31:0] resultE;        // E-stage result: MULADD, PERFMON or ALU
    logic [31:0] pcbranchE;
    logic        pcsrcE, brflushE;

    // Valid bit per stage: 1 = program instruction (nop included),
    // 0 = bubble, flushed instruction, or reset. Counted by perfmon in W.
    logic        validD, validE, validM, validW;

    // E -> M: EX/MEM REGISTERS
    logic       memtoregM, regwriteM;
    logic [4:0] destM;

    // M: MEMORY LOGIC
    // The actual dmem is instantiated in top.sv.

    // M -> W: MEM/WB PIPELINE REGISTERS
    logic        memtoregW;
    logic [31:0] aluoutW, readdataW;

    // W: WRITEBACK LOGIC
    logic        regwriteW;
    logic [4:0]  destW;
    logic [31:0] resultW;

    // -------------------------------------------------------------------------
    // F: FETCH PATH
    // -------------------------------------------------------------------------

    assign pcplus4F = pcF + 32'd4;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            pcF <= '0;
        end
        else if (!stallF) begin
            pcF <= pcnextF;
        end
    end

    assign pcnextbrF = pcsrcE ? pcbranchE : pcplus4F;
    assign pcnextF   = jumpD ? pcjumpD : pcnextbrF;

    // -------------------------------------------------------------------------
    // F -> D: IF/ID PIPELINE
    // -------------------------------------------------------------------------

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            instrD   <= 32'd0;
            pcplus4D <= 32'd0;
            validD   <= 1'b0;
        end
        else if (brflushE) begin
            instrD   <= 32'd0;
            pcplus4D <= 32'd0;
            validD   <= 1'b0;      // flushed
        end
        else if (!stallD) begin
            instrD   <= instrF;
            pcplus4D <= pcplus4F;
            validD   <= 1'b1;
        end
    end

    // -------------------------------------------------------------------------
    // D: CONTROL PATH
    // -------------------------------------------------------------------------

    assign opD    = instrD[31:26];
    assign functD = instrD[5:0];

    maindec u_maindec (
        .op(opD),
        .memtoreg(memtoregD),
        .memwrite(memwriteD),
        .branch(branchD),
        .alusrc(alusrcD),
        .regdst(regdstD),
        .regwrite(regwriteD),
        .jump(jumpD),
        .aluop(aluopD)
    );

    aludec u_aludec (
        .funct(functD),
        .aluop(aluopD),
        .alucontrol(alucontrolD)
    );

    // MULADD rd, rs, rt: rd = rs*rt + rd. R-type, so maindec's R-type row
    // already sets regwrite and regdst.
    assign muladdD = (opD == 6'b000000) && (functD == 6'b110000);

    // PERFMON rt, flag: rt = cycle count (flag 0) or instruction count
    // (flag 1). I-type, flag = imm[0].
    assign perfmonD = (opD == 6'b111111);

    // -------------------------------------------------------------------------
    // D: DECODE / REGISTER-FILE PATH
    // -------------------------------------------------------------------------

    assign rsD   = instrD[25:21];
    assign rtD   = instrD[20:16];
    assign rdD   = instrD[15:11];

    assign destD = regdstD ? rdD : rtD;

    regfile u_regfile (
        .clk(clk),
        .we3(regwriteW),
        .ra1(rsD),
        .ra2(rtD),
        .wa3(destW),
        .wd3(resultW),
        .rd1(rd1D),
        .rd2(rd2D),
        // Port 4: MULADD's third source, rd
        .ra4(rdD),
        .rd4(srccD)
    );

    assign signimmD = {{16{instrD[15]}}, instrD[15:0]};
    assign pcjumpD  = {pcplus4D[31:28], instrD[25:0], 2'b00};

    always_comb begin
        usesRsD = 1'b0;
        usesRtD = 1'b0;

        if (instrD != 32'd0) begin
            case (instrD[31:26])
                // R-type, SW, BEQ use both rs and rt.
                6'b000000, 6'b101011, 6'b000100: begin
                    usesRsD = 1'b1;
                    usesRtD = 1'b1;
                end

                // LW and ADDI use only rs as a source.
                6'b100011, 6'b001000: begin
                    usesRsD = 1'b1;
                    usesRtD = 1'b0;
                end

                // PERFMON reads no registers (rt is the destination).
                6'b111111: begin
                    usesRsD = 1'b0;
                    usesRtD = 1'b0;
                end

                default: begin
                    usesRsD = 1'b0;
                    usesRtD = 1'b0;
                end
            endcase
        end
    end

    // MULADD also reads rd.
    assign usesRdD = muladdD;

    // ADD is allowed to resolve ALU dependencies through forwarding.
    assign isAddD = (instrD[31:26] == 6'b000000) &&
                    (instrD[5:0]   == 6'b100000);

    // Check whether the Decode-stage instruction needs a register that an
    // older instruction in E, M, or W will write.
    assign hazardFromE = regwriteE && (destE != 5'd0) &&
                         ((usesRsD && (rsD == destE)) || (usesRtD && (rtD == destE)) ||
                          (usesRdD && (rdD == destE)));

    assign hazardFromM = regwriteM && (destM != 5'd0) &&
                         ((usesRsD && (rsD == destM)) || (usesRtD && (rtD == destM)) ||
                          (usesRdD && (rdD == destM)));

    assign hazardFromW = regwriteW && (destW != 5'd0) &&
                         ((usesRsD && (rsD == destW)) || (usesRtD && (rtD == destW)) ||
                          (usesRdD && (rdD == destW)));


    // ADD can receive ALU results through forwarding. A load immediately
    // ahead of ADD must still stall because its data is not ready in E.
    //
    // Other instructions wait until all required register values can be
    // safely read from the register file.
    always_comb begin
        stallD = 1'b0;

        if (instrD != 32'd0) begin
            if (isAddD) begin
                if ((hazardFromE && memtoregE) || hazardFromW) begin
                    stallD = 1'b1;
                end
            end
            else begin
                if (hazardFromE || hazardFromM || hazardFromW) begin
                    stallD = 1'b1;
                end
            end
        end
    end

    // A taken branch in E overrides a Decode stall: the PC must still load
    // pcbranchE, otherwise fetch continues down the wrong path.
    assign stallF = stallD & ~brflushE;

    // -------------------------------------------------------------------------
    // D -> E: ID/EX PIPELINE
    // -------------------------------------------------------------------------

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            rd1E        <= '0;
            rd2E        <= '0;
            signimmE    <= '0;
            pcplus4E    <= '0;
            rsE         <= '0;
            rtE         <= '0;
            destE       <= '0;
            memtoregE   <= 1'b0;
            memwriteE   <= 1'b0;
            branchE     <= 1'b0;
            alusrcE     <= 1'b0;
            regwriteE   <= 1'b0;
            isAddE      <= 1'b0;
            alucontrolE <= 3'b010;
            muladdE     <= 1'b0;
            srccE       <= '0;
            perfmonE    <= 1'b0;
            perfmonselE <= 1'b0;
            validE      <= 1'b0;
        end
        else if (brflushE || stallD) begin
            // Insert a bubble into Execute.
            rd1E        <= '0;
            rd2E        <= '0;
            signimmE    <= '0;
            pcplus4E    <= '0;
            rsE         <= '0;
            rtE         <= '0;
            destE       <= '0;
            memtoregE   <= 1'b0;
            memwriteE   <= 1'b0;
            branchE     <= 1'b0;
            alusrcE     <= 1'b0;
            regwriteE   <= 1'b0;
            isAddE      <= 1'b0;
            alucontrolE <= 3'b010;
            muladdE     <= 1'b0;
            srccE       <= '0;
            perfmonE    <= 1'b0;
            perfmonselE <= 1'b0;
            validE      <= 1'b0;
        end
        else begin
            rd1E        <= rd1D;
            rd2E        <= rd2D;
            signimmE    <= signimmD;
            pcplus4E    <= pcplus4D;
            rsE         <= rsD;
            rtE         <= rtD;
            destE       <= destD;
            memtoregE   <= memtoregD;
            memwriteE   <= memwriteD;
            branchE     <= branchD;
            alusrcE     <= alusrcD;
            regwriteE   <= regwriteD;
            isAddE      <= isAddD;
            alucontrolE <= alucontrolD;
            muladdE     <= muladdD;
            srccE       <= srccD;
            perfmonE    <= perfmonD;
            perfmonselE <= perfmonD & instrD[0];   // flag = imm[0]
            validE      <= validD;
        end
    end

    // -------------------------------------------------------------------------
    // E: EXECUTE / Forward PATH
    // -------------------------------------------------------------------------

    always_comb begin
        srcaForwardE = rd1E;
        srcbForwardE = rd2E;

        // Only ADD uses the forwarding path in this design.
        if (isAddE) begin

            // EX/MEM forwarding has higher priority.
            // A load in M cannot forward aluoutM because aluoutM is its
            // memory address rather than the loaded value.
            if (regwriteM && !memtoregM && (destM != 5'd0) && (destM == rsE)) begin
                srcaForwardE = aluoutM;
            end
            else if (regwriteW && (destW != 5'd0) && (destW == rsE)) begin
                srcaForwardE = resultW;
            end

            if (regwriteM && !memtoregM && (destM != 5'd0) && (destM == rtE)) begin
                srcbForwardE = aluoutM;
            end
            else if (regwriteW && (destW != 5'd0) && (destW == rtE)) begin
                srcbForwardE = resultW;
            end
        end
    end

    assign srcbE = alusrcE ? signimmE : srcbForwardE;

    alu u_alu (
        .a(srcaForwardE),
        .b(srcbE),
        .control(alucontrolE),
        .result(aluoutE),
        .zero(zeroE)
    );

    // MULADD: rs*rt + rd, low 32 bits. Operands come from the register file
    // (only ADD forwards); hazards are handled by the D-stage stall.
    assign muladdresE = srcaForwardE * srcbForwardE + srccE;

    // Performance monitor. PERFMON reads the selected counter in E.
    performance_monitor u_perfmon (
        .clk(clk),
        .reset(reset),
        .instdone(validW),
        .sel(perfmonselE),
        .count(pmcountE)
    );

    assign resultE = muladdE  ? muladdresE :
                     perfmonE ? pmcountE   :
                                aluoutE;

    assign pcbranchE = pcplus4E + (signimmE << 2);
    assign pcsrcE    = branchE & zeroE;
    assign brflushE  = pcsrcE;

    // -------------------------------------------------------------------------
    // E -> M: EX/MEM PIPELINE
    // -------------------------------------------------------------------------

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            aluoutM    <= '0;
            writedataM <= '0;
            destM      <= '0;
            memtoregM  <= 1'b0;
            memwriteM  <= 1'b0;
            regwriteM  <= 1'b0;
            validM     <= 1'b0;
        end
        else begin
            aluoutM    <= resultE;

            // SW carries the original rt value rather than the
            // ALU-selected srcbE.
            writedataM <= srcbForwardE;

            destM      <= destE;
            memtoregM  <= memtoregE;
            memwriteM  <= memwriteE;
            regwriteM  <= regwriteE;
            validM     <= validE;
        end
    end

    // -------------------------------------------------------------------------
    // M: MEMORY PATH
    // -------------------------------------------------------------------------
    // The actual dmem is instantiated in top.sv.

    // -------------------------------------------------------------------------
    // M -> W: MEM/WB PIPELINE
    // -------------------------------------------------------------------------

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            aluoutW   <= '0;
            readdataW <= '0;
            destW     <= '0;
            memtoregW <= 1'b0;
            regwriteW <= 1'b0;
            validW    <= 1'b0;
        end
        else begin
            aluoutW   <= aluoutM;
            readdataW <= readdataM;
            destW     <= destM;
            memtoregW <= memtoregM;
            regwriteW <= regwriteM;
            validW    <= validM;
        end
    end

    // -------------------------------------------------------------------------
    // W: WRITEBACK PATH
    // -------------------------------------------------------------------------

    assign resultW = memtoregW ? readdataW : aluoutW;

endmodule

module regfile (
    input  logic clk, we3,
    input  logic [4:0] ra1, ra2, wa3,
    input  logic [31:0] wd3,
    output logic [31:0] rd1, rd2,

    // Port 4: third read port (MULADD). Ports 1-2 read, port 3 writes.
    input  logic [4:0]  ra4,
    output logic [31:0] rd4
);

    logic [31:0] rf [0:31];

    always_ff @(posedge clk) begin
        if (we3 && (wa3 != 5'd0)) begin
            rf[wa3] <= wd3;
        end
    end

    always_comb begin
        rd1 = (ra1 != 5'd0) ? rf[ra1] : 32'd0;
        rd2 = (ra2 != 5'd0) ? rf[ra2] : 32'd0;
        rd4 = (ra4 != 5'd0) ? rf[ra4] : 32'd0;
    end

endmodule

module alu (
    input  logic [31:0] a, b,
    input  logic [2:0] control,
    output logic [31:0] result,
    output logic zero
);

    always_comb begin
        unique case (control)
            3'b000: result = a & b;
            3'b001: result = a | b;
            3'b010: result = a + b;
            3'b110: result = a - b;
            3'b111: result = {31'd0, ($signed(a) < $signed(b))};
            default: result = 32'd0;
        endcase
    end

    assign zero = (result == 32'd0);

endmodule

// Performance monitor
//   cyclecnt: cycles since reset
//   instcnt:  instructions completed since reset (instdone = valid instruction in W)
//   sel:      0 = cyclecnt, 1 = instcnt
module performance_monitor (
    input  logic        clk, reset,
    input  logic        instdone,
    input  logic        sel,
    output logic [31:0] count
);
    logic [31:0] cyclecnt, instcnt;

    always_ff @(posedge clk or posedge reset) begin
        if (reset) begin
            cyclecnt <= 32'd0;
            instcnt  <= 32'd0;
        end
        else begin
            cyclecnt <= cyclecnt + 32'd1;
            if (instdone) begin
                instcnt <= instcnt + 32'd1;
            end
        end
    end

    assign count = sel ? instcnt : cyclecnt;

endmodule

module maindec (
    input  logic [5:0] op,
    output logic memtoreg, memwrite, branch, alusrc, regdst, regwrite, jump,
    output logic [1:0] aluop
);
    logic [8:0] controls;
    assign {regwrite, regdst, alusrc, branch, memwrite, memtoreg, jump, aluop} = controls;

    always_comb begin
        unique case (op)
            6'b000000: controls = 9'b110000010; // R-type
            6'b100011: controls = 9'b101001000; // LW
            6'b101011: controls = 9'b001010000; // SW
            6'b000100: controls = 9'b000100001; // BEQ
            6'b001000: controls = 9'b101000000; // ADDI (starter code also supports it)
            6'b000010: controls = 9'b000000100; // J    (starter code also supports it)
            6'b111111: controls = 9'b100000000; // PERFMON: regwrite only
            default:   controls = 9'b000000000; // Treat unknown/zero instruction as NOP
        endcase
    end
endmodule

module aludec (
    input  logic [5:0] funct,
    input  logic [1:0] aluop,
    output logic [2:0] alucontrol
);
    always_comb begin
        unique case (aluop)
            2'b00: alucontrol = 3'b010; // ADD: LW/SW address and ADDI
            2'b01: alucontrol = 3'b110; // SUB: BEQ comparison
            default: begin
                unique case (funct)
                    6'b100000: alucontrol = 3'b010; // ADD
                    6'b100010: alucontrol = 3'b110; // SUB
                    6'b100100: alucontrol = 3'b000; // AND
                    6'b100101: alucontrol = 3'b001; // OR
                    6'b101010: alucontrol = 3'b111; // SLT
                    default:   alucontrol = 3'b010; // benign value for NOP/unsupported funct
                endcase
            end
        endcase
    end
endmodule
