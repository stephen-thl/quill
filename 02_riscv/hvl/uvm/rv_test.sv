// -----------------------------------------------------------------------------
// rv_test: UVM test
// -----------------------------------------------------------------------------
// Test: builds the environment. Stimulus is the program the testbench
// generated and loaded into instruction memory before run_test().
//
// The run phase holds an objection for the whole simulation. The
// simulation ends when the testbench's trick-box sees the store of
// 0x1234 to address 0x4000_00FC and calls $finish.
// -----------------------------------------------------------------------------

`ifndef RV_TEST_SV
`define RV_TEST_SV

class rv_test extends uvm_test;
    `uvm_component_utils(rv_test)

    rv_env env;

    function new(string name = "rv_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = rv_env::type_id::create("env", this);
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
        uvm_top.print_topology();
    endfunction

    task run_phase(uvm_phase phase);
        // Never dropped: the trick-box in tb_top ends the simulation.
        phase.raise_objection(this, "wait for trick-box store");
    endtask

endclass

`endif
