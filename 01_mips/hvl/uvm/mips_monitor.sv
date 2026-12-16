// -----------------------------------------------------------------------------
// mips_monitor: posts every executed instruction
// -----------------------------------------------------------------------------
// Watches the instruction-fetch interface and posts one `instruction`
// transaction for every instruction that actually executes, in program
// order, on its analysis port.
//
// The monitor keeps a two-slot shadow of the D and E pipeline stages:
//   * At each rising edge the instruction in E leaves the pipeline. Nothing
//     younger can flush it any more, so it is posted here. For a BEQ the
//     taken bit is br_taken in that same cycle.
//   * br_taken : the D-stage instruction and the F-stage fetch are squashed.
//   * stall    : D holds, a bubble goes into E.
//   * otherwise: D moves to E and the fetched word moves into D.
// A zero word (bubble/NOP or empty memory) is not an instruction.
// -----------------------------------------------------------------------------

`ifndef MIPS_MONITOR_SV
`define MIPS_MONITOR_SV

class mips_monitor extends uvm_monitor;
    `uvm_component_utils(mips_monitor)

    virtual fetch_if vif;
    uvm_analysis_port #(instruction) ap;

    int unsigned n_posted;

    function new(string name = "mips_monitor", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        if (!uvm_config_db#(virtual fetch_if)::get(this, "", "vif", vif)) begin
            `uvm_fatal("NOVIF", "virtual fetch_if not set for the monitor")
        end
    endfunction

    task run_phase(uvm_phase phase);
        instruction d_slot;   // instruction in Decode  (null = bubble)
        instruction e_slot;   // instruction in Execute (null = bubble)

        forever begin
            @(vif.cb);

            if (vif.cb.reset !== 1'b0) begin
                d_slot = null;
                e_slot = null;
                continue;
            end

            if ($isunknown({vif.cb.stall, vif.cb.br_taken})) begin
                `uvm_error("MON", "stall or br_taken is X")
            end

            // A taken branch must come from a BEQ in Execute.
            if (vif.cb.br_taken === 1'b1 &&
                (e_slot == null || e_slot.op != instruction::OP_BEQ))
                `uvm_error("MON", $sformatf("branch taken but Execute holds %s",
                           (e_slot == null) ? "a bubble" : e_slot.convert2string()))

            // 1. The instruction in E commits at this edge.
            if (e_slot != null) begin
                if (e_slot.op == instruction::OP_BEQ) begin
                    e_slot.taken = (vif.cb.br_taken === 1'b1);
                end
                `uvm_info("MON", $sformatf("commit pc=0x%02h  %s%s", e_slot.pc,
                          e_slot.convert2string(),
                          (e_slot.op == instruction::OP_BEQ) ?
                              (e_slot.taken ? "  (taken)" : "  (not taken)") : ""),
                          UVM_MEDIUM)
                ap.write(e_slot);
                n_posted++;
            end

            // 2. Advance the shadow pipeline.
            if (vif.cb.br_taken === 1'b1) begin
                e_slot = null;
                d_slot = null;
            end
            else if (vif.cb.stall === 1'b1) begin
                e_slot = null;
            end
            else begin
                e_slot = d_slot;
                d_slot = make_instr(vif.cb.pc, vif.cb.instr);
            end
        end
    endtask

    // Fetched word -> transaction (null for a zero word or unknown opcode).
    function instruction make_instr(bit [31:0] pc, bit [31:0] word);
        instruction t;
        if (word == 32'd0) begin
            return null;
        end
        t = instruction::type_id::create("fetched");
        if (!t.decode(word)) begin
            `uvm_warning("MON", $sformatf("unknown instruction 0x%08h at pc 0x%02h", word, pc))
            return null;
        end
        t.pc = pc;
        return t;
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("MON", $sformatf("%0d instructions committed", n_posted), UVM_LOW)
    endfunction

endclass

`endif
