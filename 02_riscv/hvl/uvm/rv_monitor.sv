// -----------------------------------------------------------------------------
// rv_monitor: posts every retired instruction
// -----------------------------------------------------------------------------
// Watches the commit port and posts one `instruction` transaction for
// every retired instruction, in program order, on its analysis port.
//
// Each instruction is posted when the next one retires: for a branch the
// taken bit is (next pc != pc + 4). After any other instruction except a
// jump the next pc must be pc + 4.
// -----------------------------------------------------------------------------

`ifndef RV_MONITOR_SV
`define RV_MONITOR_SV

class rv_monitor extends uvm_monitor;
    `uvm_component_utils(rv_monitor)

    virtual commit_if vif;
    uvm_analysis_port #(instruction) ap;

    int unsigned n_posted;

    function new(string name = "rv_monitor", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        if (!uvm_config_db#(virtual commit_if)::get(this, "", "vif", vif)) begin
            `uvm_fatal("NOVIF", "virtual commit_if not set for the monitor")
        end
    endfunction

    task run_phase(uvm_phase phase);
        instruction prev;     // retired, not yet posted (null = none)
        instruction t;

        forever begin
            @(vif.cb);

            if (vif.cb.rst_n !== 1'b1) begin
                prev = null;
                continue;
            end

            if ($isunknown(vif.cb.valid)) begin
                `uvm_error("MON", "commit valid is X")
            end
            if (vif.cb.valid !== 1'b1) begin
                continue;
            end
            if ($isunknown({vif.cb.pc, vif.cb.instr})) begin
                `uvm_error("MON", $sformatf("commit with X: pc %h instr %h", vif.cb.pc, vif.cb.instr))
            end

            t = instruction::type_id::create("retired");
            if (!t.decode(vif.cb.instr)) begin
                `uvm_warning("MON", $sformatf("unknown instruction 0x%08h at pc 0x%0h",
                                              vif.cb.instr, vif.cb.pc))
                t = null;
            end
            else begin
                t.pc = vif.cb.pc;
            end

            if (prev != null) begin
                post(prev, vif.cb.pc);
            end
            prev = t;
        end
    endtask

    function void post(instruction t, bit [31:0] next_pc);
        case (t.get_class())
            instruction::CL_BRANCH: t.taken = (next_pc != t.pc + 4);
            instruction::CL_JUMP:   t.taken = 1;
            default:
                if (next_pc != t.pc + 4) begin
                    `uvm_error("MON", $sformatf("pc 0x%0h -> 0x%0h after %s", t.pc, next_pc,
                                                t.convert2string()))
                end
        endcase
        `uvm_info("MON", $sformatf("commit pc=0x%04h  %s%s", t.pc, t.convert2string(),
                  (t.get_class() == instruction::CL_BRANCH) ?
                      (t.taken ? "  (taken)" : "  (not taken)") : ""),
                  UVM_MEDIUM)
        ap.write(t);
        n_posted++;
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("MON", $sformatf("%0d instructions committed", n_posted), UVM_LOW)
    endfunction

endclass

`endif
