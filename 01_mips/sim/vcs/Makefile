# =============================================================================
# Pipelined MIPS -- VCS flow (waveform / coverage viewer: Verdi)
# Two testbenches, both on the merged hdl/mips.sv + hdl/top.sv:
#   UVM  (hvl/uvm, top tb_top) : random program + functional coverage
#   ISS  (hvl/iss, top tb_iss) : directed programs, RTL trace vs. ISS trace
#
#   make help              this text (default target)
#   make check             show tool paths and the UVM that VCS will use
#
#   UVM testbench
#   make compile           build simv (rebuilds when a source changes)
#   make sim               compile if needed + one random program  -> sim.log
#   make regress           one run per seed in SEEDS              -> regress/*.log
#   make cov               merge coverage with urg                -> urgReport/
#   make cov_verdi         open the merged coverage in Verdi
#   make wave              open tb_top.fsdb in Verdi
#
#   ISS testbench
#   make iss_compile       build simv_iss
#   make iss               every program in PROGS: ISS, RTL, compare -> out/
#   make iss P=<program>   one program (alu_mem, branch_loop, hazards)
#   make wave_iss P=<prog> open out/<prog>.fsdb in Verdi
#
#   make clean             remove everything this flow produced
#
# Variables (make <target> VAR=value):
#   SEED=<n>               random seed (+ntb_random_seed)     (default 1)
#   SEEDS="1 2 3"          seeds for make regress             (default 1..30)
#   NUM_INSTR=<n>          program body length 30-54 (default random)
#   UVM_VERBOSITY=<level>  UVM_LOW / UVM_MEDIUM (prints every committed
#                          instruction) / UVM_HIGH             (default UVM_LOW)
#   VCS_UVM=uvm-1.2        -ntb_opts value: VCS's built-in UVM
#   COV_TAG=<name>         coverage test name                  (default seed<SEED>)
#   COV=1|0                code coverage, line+cond+tgl+fsm+branch, DUT only
#                          (../common/cm_hier.cfg)             (default 1)
#   NO_WAVE=1              do not dump a waveform
#   PLUSARGS="+a +b"       extra run-time plusargs
#   DEFINES="+define+X"    extra compile-time defines
#
# Shared sources: ../common/rtl.f (DUT), ../common/tb_uvm.f, ../common/tb_iss.f.
# Tool setup (school server, tcsh): source env_vcs.cshrc
# =============================================================================

.DEFAULT_GOAL := help

# -----------------------------------------------------------------------------
# Test selection
# -----------------------------------------------------------------------------
UVM_TEST      ?= mips_test
UVM_VERBOSITY ?= UVM_LOW
SEED          ?= 1
SEEDS         ?= $(shell seq 1 30)
NUM_INSTR     ?=
COV_TAG       ?= seed$(SEED)
COV           ?= 1
NO_WAVE       ?= 0
PLUSARGS      ?=
DEFINES       ?=

PROGS ?= alu_mem branch_loop hazards
P     ?= $(PROGS)

COMMON   = ../common
RTL_F    = $(COMMON)/rtl.f
TB_F     = $(COMMON)/tb_uvm.f
ISS_F    = $(COMMON)/tb_iss.f
CM_HIER  = $(COMMON)/cm_hier.cfg
ISS_DIR  = ../../hvl/iss

TB_TOP   = tb_top
ISS_TOP  = tb_iss
PASS_STR = TRICKBOX: address
TB_RUN   = +UVM_TESTNAME=$(UVM_TEST) +UVM_VERBOSITY=$(UVM_VERBOSITY) +UVM_NO_RELNOTES \
           $(if $(NUM_INSTR),+NUM_INSTR=$(NUM_INSTR))

# a run passes when the trick-box store is seen and nothing reported an error
FAIL_RE  = ^Error|^Fatal|UVM_(ERROR|FATAL) [^:]
CHECK    = grep -q "$(PASS_STR)" $(1) && ! grep -qE "$(FAIL_RE)" $(1)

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
ISS_BIN = ./simv_iss
COV_DB  = simv.vdb
COV_OPT = -cm line+cond+tgl+fsm+branch -cm_hier $(CM_HIER)
WAVE    = $(TB_TOP).fsdb

# every file named in the filelists (comments and +incdir lines skipped)
# plus the `include'd class files, for rebuilds
RTL_SRCS = $(shell grep -hvE '^[[:space:]]*(//|\+)' $(RTL_F) 2>/dev/null)
SRCS     = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(TB_F) 2>/dev/null) \
           $(wildcard ../../hvl/uvm/*.sv)
ISS_SRCS = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(ISS_F) 2>/dev/null)

VCS_COMMON = -full64 -sverilog -timescale=1ns/1ps \
             -debug_access+all -kdb -lca +vcs+lic+wait \
             +define+FSDB $(DEFINES)

$(BIN): $(SRCS) $(RTL_F) $(TB_F) $(CM_HIER)
	$(VCS) $(VCS_COMMON) $(UVM_ARGS) -top $(TB_TOP) -o $(BIN) \
	    $(if $(filter 1,$(COV)),$(COV_OPT) -cm_dir $(COV_DB)) \
	    -f $(RTL_F) -f $(TB_F) -l compile.log

$(ISS_BIN): $(ISS_SRCS) $(RTL_F) $(ISS_F)
	$(VCS) $(VCS_COMMON) -top $(ISS_TOP) -o $(ISS_BIN) \
	    -f $(RTL_F) -f $(ISS_F) -l compile_iss.log

compile: $(BIN)

iss_compile: $(ISS_BIN)

# -----------------------------------------------------------------------------
# UVM runs
# -----------------------------------------------------------------------------
COV_RUN = $(if $(filter 1,$(COV)),$(COV_OPT) -cm_dir $(COV_DB) -cm_name $(1))

sim: $(BIN)
	$(BIN) $(TB_RUN) +ntb_random_seed=$(SEED) +WAVEFILE=$(WAVE) \
	    $(if $(filter 1,$(NO_WAVE)),+NO_WAVE) $(call COV_RUN,$(COV_TAG)) $(PLUSARGS) -l sim.log
	@$(call CHECK,sim.log) && echo ">>> PASS (seed $(SEED))" \
	    || (echo ">>> FAIL (seed $(SEED)), see sim.log"; exit 1)

regress: $(BIN)
	@mkdir -p regress; fail=0; \
	for s in $(SEEDS); do \
	    $(BIN) $(TB_RUN) +ntb_random_seed=$$s +NO_WAVE $(call COV_RUN,seed$$s) \
	        $(PLUSARGS) -l regress/seed_$$s.log > /dev/null; \
	    if $(call CHECK,regress/seed_$$s.log); then echo "seed $$s: PASS"; \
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
	@test -f $(WAVE) || (echo "$(WAVE) not found, run 'make sim' first"; exit 1)
	$(VERDI) -sv -dbdir $(BIN).daidir -ssf $(WAVE) -nologo &

# -----------------------------------------------------------------------------
# ISS runs: assemble + run on the ISS, run the same machine code on the RTL,
# compare the two traces. Outputs in out/.
# -----------------------------------------------------------------------------
iss: $(ISS_BIN)
	@mkdir -p out; fail=0; \
	for p in $(P); do \
	    python3 $(ISS_DIR)/scripts/run_iss.py $(ISS_DIR)/programs/$$p.asm out/$$p > out/$${p}_iss.log 2>&1 \
	        || { echo "$$p: ISS FAILED (out/$${p}_iss.log)"; fail=1; continue; }; \
	    $(ISS_BIN) +PROG=out/$$p.bin +TRACE=out/$${p}_rtl.trace +WAVEFILE=out/$$p.fsdb \
	        $(if $(filter 1,$(NO_WAVE)),+NO_WAVE) $(PLUSARGS) -l out/$${p}_sim.log > /dev/null; \
	    if python3 $(ISS_DIR)/scripts/compare.py out/$${p}_iss.trace out/$${p}_rtl.trace \
	        > out/$${p}_compare.log 2>&1; then echo "$$p: $$(tail -1 out/$${p}_compare.log)"; \
	    else echo "$$p: FAIL (out/$${p}_compare.log)"; fail=1; fi; \
	done; exit $$fail

wave_iss:
	@test -f out/$(P).fsdb || (echo "out/$(P).fsdb not found, run 'make iss P=$(P)' first"; exit 1)
	$(VERDI) -sv -dbdir $(ISS_BIN).daidir -ssf out/$(P).fsdb -nologo &

# -----------------------------------------------------------------------------
check:
	@echo "VCS_HOME   : $${VCS_HOME:-NOT SET (source env_vcs.cshrc)}"
	@echo "VERDI_HOME : $${VERDI_HOME:-NOT SET (source env_vcs.cshrc)}"
	@test -x $(VCS) && $(VCS) -ID 2>/dev/null | head -3 || echo "vcs        : NOT FOUND at $(VCS)"
	@echo "UVM        : -ntb_opts $(VCS_UVM) (built-in, $${VCS_HOME}/etc/$(VCS_UVM))"
	@test -d "$${VCS_HOME}/etc/$(VCS_UVM)" && echo "             found" || echo "             not found, check VCS_UVM"
	@echo "python3    : $$(command -v python3 || echo 'NOT FOUND on PATH (needed by make iss)')"
	@echo "UVM TB     : top $(TB_TOP), $(TB_F)"
	@echo "ISS TB     : top $(ISS_TOP), $(ISS_F)"

clean:
	rm -rf simv simv_iss simv*.daidir simv*.vdb merged.vdb urgReport csrc DVEfiles regress out \
	       verdiLog vdCovLog
	rm -f ucli.key vc_hdrs.h tr_db.log *.log *.fsdb novas.conf novas.rc \
	      verdi_config_file gen_prog.dat

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile iss_compile sim regress cov cov_verdi wave iss wave_iss clean
