// -----------------------------------------------------------------------------
// mips_env: UVM environment: monitor -> coverage
// -----------------------------------------------------------------------------
// Environment: monitor -> coverage collector.
// -----------------------------------------------------------------------------

`ifndef MIPS_ENV_SV
`define MIPS_ENV_SV

class mips_env extends uvm_env;
    `uvm_component_utils(mips_env)

    mips_monitor  mon;
    mips_coverage cov;

    function new(string name = "mips_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = mips_monitor ::type_id::create("mon", this);
        cov = mips_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        // uvm_analysis_port -> the subscriber's uvm_analysis_imp
        mon.ap.connect(cov.analysis_export);
    endfunction

endclass

`endif
