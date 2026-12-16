# =============================================================================
# RV32I pipelined core -- Verilator flow (waveform viewer: Surfer)
# Two testbenches, both on hdl/ (../common/rtl.f):
#   UVM  (hvl/uvm,  top tb_top) : constrained-random programs that end with
#                                 a trick-box store, functional coverage
#   unit (hvl/unit, top per TB) : one directed testbench per RTL block
#
#   make help              this text (default target)
#   make check             show tool versions and paths
#
#   UVM testbench
#   make compile           build the UVM simulator (rebuilds when a source changes)
#   make sim               compile if needed + one random program  -> out/seed<SEED>/
#   make regress           one run per seed in SEEDS               -> regress/*.log
#   make cov               merge the functional coverage of every run in out/
#                          (HOLES=1 also lists the bins never hit) -> fcov_report.txt
#   make wave              open out/seed<SEED>/wave.vcd in Surfer
#
#   Unit testbenches
#   make unit              every unit in UNITS                      -> unit/
#   make unit U=<unit>     one unit (alu, branch_comp, imm_gen, instr_decode,
#                          instr_reg, memory, pc, regfile; cpu needs core.sv)
#   make wave_unit U=<u>   open unit/<u>.vcd in Surfer
#
#   make clean             remove everything this flow produced
#
# Variables (make <target> VAR=value):
#   SEED=<n>               random seed (+verilator+seed)      (default 1)
#   SEEDS="1 2 3"          seeds for make regress             (default 1..30)
#   NUM_INSTR=<n>          program body length (default random 200-400)
#   UVM_VERBOSITY=<level>  UVM_LOW / UVM_MEDIUM (prints every retired
#                          instruction)                        (default UVM_LOW)
#   NO_WAVE=1              do not dump a waveform (make regress never dumps)
#   PLUSARGS="+a +b"       extra run-time plusargs
#   DEFINES="+define+X"    extra compile-time defines
#   JOBS=<n>               parallel C++ build jobs            (default 8)
#
# Shared sources: ../common/rtl.f (DUT), ../common/tb_uvm.f.
# ../../hvl/uvm_lib is the UVM packed for Verilator 5.054; use that version.
# The program generator randomizes with constraints, which Verilator solves
# with z3: z3 must be on PATH (brew install z3).
# Waveforms are VCD (+define+VCD). Verilator is 2-state and gives no code
# coverage here; the VCS flow is the reference.
# =============================================================================

.DEFAULT_GOAL := help

# -----------------------------------------------------------------------------
# Test selection
# -----------------------------------------------------------------------------
UVM_TEST      ?= rv_test
UVM_VERBOSITY ?= UVM_LOW
SEED          ?= 1
SEEDS         ?= $(shell seq 1 30)
NUM_INSTR     ?=
NO_WAVE       ?= 0
PLUSARGS      ?=
DEFINES       ?=
JOBS          ?= 8

COMMON   = ../common
RTL_F    = $(COMMON)/rtl.f
TB_F     = $(COMMON)/tb_uvm.f
UNIT_DIR = ../../hvl/unit

TB_TOP   = tb_top

# unit name -> top module
# cpu needs core.sv, which is not in the public version, so it is left out of
# the default list
UNITS ?= alu branch_comp imm_gen instr_decode instr_reg memory pc regfile
U     ?= $(UNITS)
TOP_alu          = tb_alu
TOP_branch_comp  = tb_branch_comp
TOP_imm_gen      = tb_imm_gen
TOP_instr_decode = tb_instr_decode
TOP_instr_reg    = tb_instr_reg
TOP_memory       = tb_memory
TOP_pc           = tb_pc
TOP_regfile      = tb_regfile
TOP_cpu          = tb_cpu

OUT      = out/seed$(SEED)
TB_RUN   = +UVM_TESTNAME=$(UVM_TEST) +UVM_VERBOSITY=$(UVM_VERBOSITY) +UVM_NO_RELNOTES \
           $(if $(NUM_INSTR),+NUM_INSTR=$(NUM_INSTR)) \
           +verilator+error+limit+100000

# a UVM run passes when the trick-box store is seen and nothing reported an error
PASS_STR = TRICKBOX: address
FAIL_RE  = ^%Error|^%Fatal|UVM_(ERROR|FATAL) [^:]
CHECK    = grep -qF "$(PASS_STR)" $(1) && ! grep -qE "$(FAIL_RE)" $(1)

# -----------------------------------------------------------------------------
# UVM library
# -----------------------------------------------------------------------------
# Verilator cannot use a simulator vendor's UVM, so it compiles the packed,
# no-DPI UVM that ships with Verilator 5.054 (copied into ../../hvl/uvm_lib).
# With no DPI only +UVM_TESTNAME and +UVM_VERBOSITY work on the command line
# as UVM options; the testbench's own plusargs (+SEED, +OUT, ...) still work.
UVM_LIB  ?= $(abspath ../../hvl/uvm_lib)
UVM_VER  ?= v2020_3_1
UVM_PKG   = $(UVM_LIB)/uvm_pkg_all_$(UVM_VER)_nodpi.svh
VL_WANT   = 5.054

UVM_ARGS = +define+UVM_NO_DPI +incdir+$(UVM_LIB) $(UVM_PKG)

# -----------------------------------------------------------------------------
# Build
# -----------------------------------------------------------------------------
VERILATOR = verilator
SURFER    = surfer

# Homebrew (macOS): its headers/libraries are not on the compiler's default
# path, so hand them to the C++ build.
BREW_PREFIX := $(shell brew --prefix 2>/dev/null)
ifneq ($(BREW_PREFIX),)
  VL_CXX_PATHS = -CFLAGS -I$(BREW_PREFIX)/include -LDFLAGS -L$(BREW_PREFIX)/lib
endif

DEF_TAG = $(if $(DEFINES),_$(subst +,,$(subst +define+,_,$(DEFINES))))

# one build dir per testbench / defines combination
BUILD     = obj_dir/uvm$(DEF_TAG)
BIN       = $(BUILD)/V$(TB_TOP)

# every file named in the filelists (comments and +incdir lines skipped)
# plus the `include'd class files, for rebuilds
RTL_SRCS = $(shell grep -hvE '^[[:space:]]*(//|\+)' $(RTL_F) 2>/dev/null)
SRCS     = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(TB_F) 2>/dev/null) \
           $(wildcard ../../hvl/uvm/*.sv)

# --trace-vcd on newer Verilator, --trace on older ones; +define+VCD makes every
# testbench dump VCD (file from +WAVEFILE, off with +NO_WAVE)
VL_TRACE := $(shell $(VERILATOR) --help 2>/dev/null | grep -q -- '--trace-vcd' && echo --trace-vcd || echo --trace)

VL_COMMON = --binary --timing --assert $(VL_TRACE) +define+VCD -j $(JOBS) --timescale 1ns/1ps \
            -Wno-fatal -Wno-lint -Wno-style $(DEFINES) $(VL_CXX_PATHS)
NOWAVE_ARG = $(if $(filter 1,$(NO_WAVE)),+NO_WAVE)

# --coverage-user: covergroups; each run writes <out>/cov.dat
$(BIN): $(SRCS) $(RTL_F) $(TB_F)
	@mkdir -p $(BUILD)
	$(VERILATOR) $(VL_COMMON) --coverage-user --top-module $(TB_TOP) --Mdir $(BUILD) \
	    $(UVM_ARGS) -f $(RTL_F) -f $(TB_F) > $(BUILD)/compile.log 2>&1 \
	    || (tail -30 $(BUILD)/compile.log; exit 1)
	@echo ">>> built $(BIN) (log: $(BUILD)/compile.log)"

compile: $(BIN)

# -----------------------------------------------------------------------------
# UVM runs. Each run writes <out>/: imem.hex (the program), sim.log (with the
# program listing), cov.dat, wave.vcd
# -----------------------------------------------------------------------------
sim: $(BIN)
	@mkdir -p $(OUT)
	@$(BIN) $(TB_RUN) +verilator+seed+$(SEED) +SEED=$(SEED) +OUT=$(OUT) \
	    +verilator+coverage+file+$(OUT)/cov.dat +WAVEFILE=$(OUT)/wave.vcd $(NOWAVE_ARG) \
	    $(PLUSARGS) > $(OUT)/sim.log 2>&1; \
	grep -E "TRICKBOX:|^%(Error|Fatal)|UVM_(ERROR|FATAL) [^:]" $(OUT)/sim.log; \
	$(call CHECK,$(OUT)/sim.log) && echo ">>> PASS (seed $(SEED), $(OUT))" \
	    || (echo ">>> FAIL (seed $(SEED)), see $(OUT)/sim.log"; exit 1)

regress: $(BIN)
	@mkdir -p regress; fail=0; \
	for s in $(SEEDS); do \
	    mkdir -p out/seed$$s; \
	    $(BIN) $(TB_RUN) +verilator+seed+$$s +SEED=$$s +OUT=out/seed$$s +NO_WAVE \
	        +verilator+coverage+file+out/seed$$s/cov.dat $(PLUSARGS) \
	        > regress/seed_$$s.log 2>&1; \
	    if $(call CHECK,regress/seed_$$s.log); then \
	        echo "seed $$s: PASS  $$(grep -o '[0-9]* instructions retired' regress/seed_$$s.log)"; \
	    else echo "seed $$s: FAIL (regress/seed_$$s.log)"; fail=1; fi; \
	done; exit $$fail

cov:
	@ls out/seed*/cov.dat >/dev/null 2>&1 || (echo "no out/seed*/cov.dat, run 'make sim' or 'make regress' first"; exit 1)
	@python3 cov_report_vl.py $(if $(HOLES),--holes) out/seed*/cov.dat | tee fcov_report.txt

wave:
	@test -f $(OUT)/wave.vcd || (echo "$(OUT)/wave.vcd not found, run 'make sim SEED=$(SEED)' first"; exit 1)
	$(SURFER) $(OUT)/wave.vcd &

# -----------------------------------------------------------------------------
# Unit testbenches: one build per unit (rtl.f + hvl/unit/tb_<unit>.sv);
# a unit passes when its testbench prints "TESTS PASSED". Logs in unit/.
# -----------------------------------------------------------------------------
obj_dir/unit_%/Vunit: $(RTL_SRCS) $(RTL_F) $(UNIT_DIR)/tb_%.sv
	@mkdir -p obj_dir/unit_$* unit
	$(VERILATOR) $(VL_COMMON) --top-module $(TOP_$*) --Mdir obj_dir/unit_$* -o Vunit \
	    -f $(RTL_F) $(UNIT_DIR)/tb_$*.sv > unit/compile_$*.log 2>&1 \
	    || (tail -30 unit/compile_$*.log; exit 1)

unit: $(foreach u,$(U),obj_dir/unit_$(u)/Vunit)
	@fail=0; \
	for u in $(U); do \
	    obj_dir/unit_$$u/Vunit +verilator+error+limit+100000 +WAVEFILE=unit/$$u.vcd \
	        $(NOWAVE_ARG) > unit/$$u.log 2>&1; \
	    if grep -q 'TESTS PASSED' unit/$$u.log; then echo "$$u: PASS"; \
	    else echo "$$u: FAIL (unit/$$u.log)"; fail=1; fi; \
	done; exit $$fail

wave_unit:
	@test -f unit/$(U).vcd || (echo "unit/$(U).vcd not found, run 'make unit U=$(U)' first"; exit 1)
	$(SURFER) unit/$(U).vcd &

# -----------------------------------------------------------------------------
check:
	@echo "verilator : $$($(VERILATOR) --version 2>/dev/null || echo 'NOT FOUND on PATH')"
	@$(VERILATOR) --version 2>/dev/null | grep -q " $(VL_WANT) " \
	    || echo "            warning: ../../hvl/uvm_lib was packed for Verilator $(VL_WANT)"
	@echo "surfer    : $$(command -v $(SURFER) || echo 'NOT FOUND on PATH')"
	@echo "z3        : $$(command -v z3 || echo 'NOT FOUND on PATH (needed for randomize() with constraints)')"
	@echo "python3   : $$(command -v python3 || echo 'NOT FOUND on PATH (needed by make cov)')"
	@echo "UVM_LIB   : $(UVM_LIB)"
	@test -f $(UVM_PKG) && echo "UVM_PKG   : $(UVM_PKG) (ok)" || echo "UVM_PKG   : $(UVM_PKG) (MISSING)"
	@echo "UVM TB    : top $(TB_TOP), $(TB_F)"
	@echo "unit TBs  : $(UNITS)"

clean:
	rm -rf obj_dir regress out unit
	rm -f *.log fcov_report.txt

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim regress cov wave unit wave_unit \
        clean
