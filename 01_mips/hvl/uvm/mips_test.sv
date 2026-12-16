// -----------------------------------------------------------------------------
// mips_test: UVM test
// -----------------------------------------------------------------------------
// Test: builds the environment. Stimulus is the program the testbench
// generated and loaded into instruction memory before run_test().
//
// The run phase holds an objection for the whole simulation. The
// simulation ends when the testbench's trick-box sees the store of
// 0x1234 to address 0xFC and calls $finish.
// -----------------------------------------------------------------------------

`ifndef MIPS_TEST_SV
`define MIPS_TEST_SV

class mips_test extends uvm_test;
    `uvm_component_utils(mips_test)

    mips_env env;

    function new(string name = "mips_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = mips_env::type_id::create("env", this);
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
