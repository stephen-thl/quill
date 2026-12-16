// -----------------------------------------------------------------------------
// rv_env: UVM environment: monitor -> coverage
// -----------------------------------------------------------------------------
// Environment: monitor -> coverage collector.
// -----------------------------------------------------------------------------

`ifndef RV_ENV_SV
`define RV_ENV_SV

class rv_env extends uvm_env;
    `uvm_component_utils(rv_env)

    rv_monitor  mon;
    rv_coverage cov;

    function new(string name = "rv_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = rv_monitor ::type_id::create("mon", this);
        cov = rv_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        // uvm_analysis_port -> the subscriber's uvm_analysis_imp
        mon.ap.connect(cov.analysis_export);
    endfunction

endclass

`endif
