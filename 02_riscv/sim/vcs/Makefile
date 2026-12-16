# =============================================================================
# RV32I pipelined core -- VCS flow (waveform / coverage viewer: Verdi)
# Two testbenches, both on hdl/ (../common/rtl.f):
#   UVM  (hvl/uvm,  top tb_top) : constrained-random programs that end with
#                                 a trick-box store, functional + code coverage
#   unit (hvl/unit, top per TB) : one directed testbench per RTL block
#
#   make help              this text (default target)
#   make check             show tool paths and the UVM that VCS will use
#
#   UVM testbench
#   make compile           build simv (rebuilds when a source changes)
#   make sim               compile if needed + one random program  -> out/seed<SEED>/
#   make regress           one run per seed in SEEDS               -> regress/*.log
#   make cov               merge coverage with urg                 -> urgReport/
#   make cov_verdi         open the merged coverage in Verdi
#   make wave              open out/seed<SEED>/wave.fsdb in Verdi
#
#   Unit testbenches
#   make unit              every unit in UNITS                      -> unit/
#   make unit U=<unit>     one unit (alu, branch_comp, imm_gen, instr_decode,
#                          instr_reg, memory, pc, regfile; cpu needs core.sv)
#   make wave_unit U=<u>   open unit/<u>.fsdb in Verdi
#
#   make clean             remove everything this flow produced
#
# Variables (make <target> VAR=value):
#   SEED=<n>               random seed (+ntb_random_seed)     (default 1)
#   SEEDS="1 2 3"          seeds for make regress             (default 1..30)
#   NUM_INSTR=<n>          program body length (default random 200-400)
#   UVM_VERBOSITY=<level>  UVM_LOW / UVM_MEDIUM (prints every retired
#                          instruction)                        (default UVM_LOW)
#   VCS_UVM=uvm-1.2        -ntb_opts value: VCS's built-in UVM
#   COV_TAG=<name>         coverage test name                  (default seed<SEED>)
#   COV=1|0                code coverage, line+cond+tgl+fsm+branch, core only
#                          (../common/cm_hier.cfg)             (default 1)
#   NO_WAVE=1              do not dump a waveform (make regress never dumps)
#   PLUSARGS="+a +b"       extra run-time plusargs
#   DEFINES="+define+X"    extra compile-time defines
#
# Shared sources: ../common/rtl.f (DUT), ../common/tb_uvm.f.
# Tool setup (tcsh): edit env_vcs.cshrc for your installation, then source it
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
COV_TAG       ?= seed$(SEED)
COV           ?= 1
NO_WAVE       ?= 0
PLUSARGS      ?=
DEFINES       ?=

COMMON   = ../common
RTL_F    = $(COMMON)/rtl.f
TB_F     = $(COMMON)/tb_uvm.f
CM_HIER  = $(COMMON)/cm_hier.cfg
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
           $(if $(NUM_INSTR),+NUM_INSTR=$(NUM_INSTR))

# a UVM run passes when the trick-box store is seen and nothing reported an error
PASS_STR = TRICKBOX: address
FAIL_RE  = ^Error|^Fatal|UVM_(ERROR|FATAL) [^:]
CHECK    = grep -qF "$(PASS_STR)" $(1) && ! grep -qE "$(FAIL_RE)" $(1)

# -----------------------------------------------------------------------------
# UVM library
# -----------------------------------------------------------------------------
# VCS compiles its own built-in UVM ($(VCS_HOME)/etc/uvm-1.2) when given
# -ntb_opts; ../../hvl/uvm_lib is for Verilator only and is not used here.
VCS_UVM ?= uvm-1.2

UVM_ARGS = -ntb_opts $(VCS_UVM)

# -----------------------------------------------------------------------------
# Build
# -----------------------------------------------------------------------------
VCS   = $(VCS_HOME)/bin/vcs
VERDI = $(VERDI_HOME)/bin/verdi
URG   = $(VCS_HOME)/bin/urg

BIN     = ./simv
COV_DB  = simv.vdb
COV_OPT = -cm line+cond+tgl+fsm+branch -cm_hier $(CM_HIER)

# every file named in the filelists (comments and +incdir lines skipped)
# plus the `include'd class files, for rebuilds
RTL_SRCS = $(shell grep -hvE '^[[:space:]]*(//|\+)' $(RTL_F) 2>/dev/null)
SRCS     = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(TB_F) 2>/dev/null) \
           $(wildcard ../../hvl/uvm/*.sv)

# +define+FSDB: every testbench dumps FSDB (file from +WAVEFILE, off with +NO_WAVE)
VCS_COMMON = -full64 -sverilog -timescale=1ns/1ps \
             -debug_access+all -kdb -lca +vcs+lic+wait +define+FSDB $(DEFINES)
NOWAVE_ARG = $(if $(filter 1,$(NO_WAVE)),+NO_WAVE)

$(BIN): $(SRCS) $(RTL_F) $(TB_F) $(CM_HIER)
	$(VCS) $(VCS_COMMON) $(UVM_ARGS) -top $(TB_TOP) -o $(BIN) \
	    $(if $(filter 1,$(COV)),$(COV_OPT) -cm_dir $(COV_DB)) \
	    -f $(RTL_F) -f $(TB_F) -l compile.log

compile: $(BIN)

# -----------------------------------------------------------------------------
# UVM runs. Each run writes <out>/: imem.hex (the program), sim.log (with the
# program listing), wave.fsdb
# -----------------------------------------------------------------------------
COV_RUN = $(if $(filter 1,$(COV)),$(COV_OPT) -cm_dir $(COV_DB) -cm_name $(1))

sim: $(BIN)
	@mkdir -p $(OUT)
	$(BIN) $(TB_RUN) +ntb_random_seed=$(SEED) +SEED=$(SEED) +OUT=$(OUT) \
	    +WAVEFILE=$(OUT)/wave.fsdb $(NOWAVE_ARG) $(call COV_RUN,$(COV_TAG)) $(PLUSARGS) \
	    -l $(OUT)/sim.log
	@$(call CHECK,$(OUT)/sim.log) && echo ">>> PASS (seed $(SEED), $(OUT))" \
	    || (echo ">>> FAIL (seed $(SEED)), see $(OUT)/sim.log"; exit 1)

regress: $(BIN)
	@mkdir -p regress; fail=0; \
	for s in $(SEEDS); do \
	    mkdir -p out/seed$$s; \
	    $(BIN) $(TB_RUN) +ntb_random_seed=$$s +SEED=$$s +OUT=out/seed$$s +NO_WAVE \
	        $(call COV_RUN,seed$$s) $(PLUSARGS) -l regress/seed_$$s.log > /dev/null; \
	    if $(call CHECK,regress/seed_$$s.log); then \
	        echo "seed $$s: PASS  $$(grep -o '[0-9]* instructions retired' regress/seed_$$s.log)"; \
	    else echo "seed $$s: FAIL (regress/seed_$$s.log)"; fail=1; fi; \
	done; exit $$fail

cov:
	@test -d $(COV_DB) || (echo "$(COV_DB) not found, run with COV=1 first"; exit 1)
	$(URG) -full64 -dir $(COV_DB) -dbname merged.vdb -report urgReport -format both
	@echo ">>> report: urgReport/dashboard.html, urgReport/groups.txt"

cov_verdi:
	@test -d merged.vdb || (echo "merged.vdb not found, run 'make cov' first"; exit 1)
	$(VERDI) -cov -covdir merged.vdb &

wave:
	@test -f $(OUT)/wave.fsdb || (echo "$(OUT)/wave.fsdb not found, run 'make sim SEED=$(SEED)' first"; exit 1)
	$(VERDI) -sv -dbdir $(BIN).daidir -ssf $(OUT)/wave.fsdb -nologo &

# -----------------------------------------------------------------------------
# Unit testbenches: one simv per unit (rtl.f + hvl/unit/tb_<unit>.sv);
# a unit passes when its testbench prints "TESTS PASSED". Outputs in unit/.
# -----------------------------------------------------------------------------
unit/simv_%: $(RTL_SRCS) $(RTL_F) $(UNIT_DIR)/tb_%.sv
	@mkdir -p unit
	$(VCS) $(VCS_COMMON) -top $(TOP_$*) -o $@ -f $(RTL_F) $(UNIT_DIR)/tb_$*.sv \
	    -l unit/compile_$*.log > /dev/null

unit: $(addprefix unit/simv_,$(U))
	@fail=0; \
	for u in $(U); do \
	    ./unit/simv_$$u +WAVEFILE=unit/$$u.fsdb $(NOWAVE_ARG) -l unit/$$u.log > /dev/null; \
	    if grep -q 'TESTS PASSED' unit/$$u.log; then echo "$$u: PASS"; \
	    else echo "$$u: FAIL (unit/$$u.log)"; fail=1; fi; \
	done; exit $$fail

wave_unit:
	@test -f unit/$(U).fsdb || (echo "unit/$(U).fsdb not found, run 'make unit U=$(U)' first"; exit 1)
	$(VERDI) -sv -dbdir unit/simv_$(U).daidir -ssf unit/$(U).fsdb -nologo &

# -----------------------------------------------------------------------------
check:
	@echo "VCS_HOME   : $${VCS_HOME:-NOT SET (source env_vcs.cshrc)}"
	@echo "VERDI_HOME : $${VERDI_HOME:-NOT SET (source env_vcs.cshrc)}"
	@test -x $(VCS) && $(VCS) -ID 2>/dev/null | head -3 || echo "vcs        : NOT FOUND at $(VCS)"
	@echo "UVM        : -ntb_opts $(VCS_UVM) (built-in, $${VCS_HOME}/etc/$(VCS_UVM))"
	@test -d "$${VCS_HOME}/etc/$(VCS_UVM)" && echo "             found" || echo "             not found, check VCS_UVM"
	@echo "UVM TB     : top $(TB_TOP), $(TB_F)"
	@echo "unit TBs   : $(UNITS)"

clean:
	rm -rf simv simv*.daidir simv*.vdb merged.vdb urgReport csrc DVEfiles \
	       regress out unit verdiLog vdCovLog
	rm -f ucli.key vc_hdrs.h tr_db.log *.log *.fsdb novas.conf novas.rc verdi_config_file

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile sim regress cov cov_verdi wave \
        unit wave_unit clean
