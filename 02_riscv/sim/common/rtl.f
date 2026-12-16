// DUT sources (RV32I 5-stage pipeline), shared by sim/vcs and sim/verilator.
// Paths are relative to the simulator directory (sim/vcs or sim/verilator).
// Packages first, in dependency order.
// The public version leaves out core, the hazard unit and instr_decode (see
// README), so the full CPU (cpu.sv, tb_cpu, the UVM testbench) does not build
// from this repository; the unit testbenches of the other blocks do.
../../hdl/pkg/core_pkg.sv
../../hdl/pkg/isa_pkg.sv
../../hdl/pkg/alu_pkg.sv
../../hdl/pkg/ctrl_pkg.sv
../../hdl/rtl/pc.sv
../../hdl/rtl/instr_reg.sv
// not in the public version: ../../hdl/rtl/instr_decode.sv
../../hdl/rtl/regfile.sv
../../hdl/rtl/imm_gen.sv
../../hdl/rtl/branch_comp.sv
../../hdl/rtl/alu.sv
// not in the public version: ../../hdl/rtl/hazard_dependency.sv
// not in the public version: ../../hdl/rtl/hazard_forward.sv
// not in the public version: ../../hdl/rtl/hazard_stall.sv
// not in the public version: ../../hdl/rtl/hazard.sv
../../hdl/rtl/pipe_id_ex.sv
../../hdl/rtl/pipe_ex_mem.sv
../../hdl/rtl/pipe_mem_wb.sv
../../hdl/rtl/memory.sv
// not in the public version: ../../hdl/rtl/core.sv
../../hdl/rtl/cpu.sv
