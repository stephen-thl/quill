// UVM testbench, top: tb_top
// Paths are relative to the simulator directory (sim/vcs or sim/verilator).
// The UVM library itself is added by each Makefile (VCS: built-in,
// sim/verilator: ../../hvl/uvm_lib).
// tb_top `includes every class file in hvl/uvm.
+incdir+../../hvl/uvm
../../hvl/uvm/tb_top.sv
