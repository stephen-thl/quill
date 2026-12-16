# =============================================================================
# Pipelined MIPS -- Verilator flow (waveform viewer: Surfer)
# Two testbenches, both on the merged hdl/mips.sv + hdl/top.sv:
#   UVM  (hvl/uvm, top tb_top) : random program + functional coverage
#   ISS  (hvl/iss, top tb_iss) : directed programs, RTL trace vs. ISS trace
#
#   make help              this text (default target)
#   make check             show tool versions and paths
#
#   UVM testbench
#   make compile           build the UVM simulator (rebuilds when a source changes)
#   make sim               compile if needed + one random program  -> sim.log
#   make regress           one run per seed in SEEDS              -> regress/*.log
#   make cov               merge + annotate coverage (after COV=1 runs),
#                          functional coverage summary -> fcov_report.txt
#   make wave              open tb_top.vcd in Surfer
#
#   ISS testbench
#   make iss_compile       build the ISS-compare simulator
#   make iss               every program in PROGS: ISS, RTL, compare -> out/
#   make iss P=<program>   one program (alu_mem, branch_loop, hazards)
#   make wave_iss P=<prog> open out/<prog>.vcd in Surfer
#
#   make clean             remove everything this flow produced
#
# Variables (make <target> VAR=value):
#   SEED=<n>               random seed (+verilator+seed)     (default 1)
#   SEEDS="1 2 3"          seeds for make regress            (default 1..30)
#   NUM_INSTR=<n>          program body length 30-54 (default random)
#   UVM_VERBOSITY=<level>  UVM_LOW / UVM_MEDIUM (prints every committed
#                          instruction) / UVM_HIGH            (default UVM_LOW)
#   COV=1                  build with --coverage (separate build dir); each
#                          run leaves coverage_<COV_TAG>.dat
#   COV_TAG=<name>         coverage file tag                  (default seed<SEED>)
#   NO_WAVE=1              do not dump a waveform
#   PLUSARGS="+a +b"       extra run-time plusargs
#   DEFINES="+define+X"    extra compile-time defines
#   JOBS=<n>               parallel C++ build jobs            (default 8)
#
# Shared sources: ../common/rtl.f (DUT), ../common/tb_uvm.f, ../common/tb_iss.f.
# ../../hvl/uvm_lib is the UVM packed for Verilator 5.054; use that version.
# The instruction generator randomizes with constraints, which Verilator
# solves with z3: z3 must be on PATH (brew install z3).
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
COV           ?= 0
NO_WAVE       ?= 0
PLUSARGS      ?=
DEFINES       ?=
JOBS          ?= 8

PROGS ?= alu_mem branch_loop hazards
P     ?= $(PROGS)

COMMON   = ../common
RTL_F    = $(COMMON)/rtl.f
TB_F     = $(COMMON)/tb_uvm.f
ISS_F    = $(COMMON)/tb_iss.f
ISS_DIR  = ../../hvl/iss

TB_TOP   = tb_top
ISS_TOP  = tb_iss
PASS_STR = TRICKBOX: address
TB_RUN   = +UVM_TESTNAME=$(UVM_TEST) +UVM_VERBOSITY=$(UVM_VERBOSITY) +UVM_NO_RELNOTES \
           $(if $(NUM_INSTR),+NUM_INSTR=$(NUM_INSTR)) +verilator+error+limit+100000

# a run passes when the trick-box store is seen and nothing reported an error
FAIL_RE  = ^%Error|^%Fatal|UVM_(ERROR|FATAL) [^:]
CHECK    = grep -q "$(PASS_STR)" $(1) && ! grep -qE "$(FAIL_RE)" $(1)

# -----------------------------------------------------------------------------
# UVM library
# -----------------------------------------------------------------------------
# Verilator cannot use a simulator vendor's UVM, so it compiles the packed,
# no-DPI UVM that ships with Verilator 5.054 (copied into ../../hvl/uvm_lib).
# With no DPI only +UVM_TESTNAME and +UVM_VERBOSITY work on the command line.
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

# --trace-vcd on newer Verilator, --trace on older ones
VL_TRACE = $(shell $(VERILATOR) --help 2>/dev/null | grep -q -- '--trace-vcd' && echo --trace-vcd || echo --trace) +define+VCD

DEF_TAG = $(if $(DEFINES),_$(subst +,,$(subst +define+,_,$(DEFINES))))

# one build dir per testbench / waveform / coverage / defines combination
BUILD     = obj_dir/uvm$(if $(filter 1,$(COV)),_cov)$(DEF_TAG)
BIN       = $(BUILD)/V$(TB_TOP)
WAVE      = $(TB_TOP).vcd
ISS_BUILD = obj_dir/iss$(DEF_TAG)
ISS_BIN   = $(ISS_BUILD)/V$(ISS_TOP)

# every file named in the filelists (comments and +incdir lines skipped)
# plus the `include'd class files, for rebuilds
RTL_SRCS = $(shell grep -hvE '^[[:space:]]*(//|\+)' $(RTL_F) 2>/dev/null)
SRCS     = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(TB_F) 2>/dev/null) \
           $(wildcard ../../hvl/uvm/*.sv)
ISS_SRCS = $(RTL_SRCS) $(shell grep -hvE '^[[:space:]]*(//|\+)' $(ISS_F) 2>/dev/null)

VL_COMMON = --timing --assert $(VL_TRACE) -j $(JOBS) --timescale 1ns/1ps \
            -Wno-fatal -Wno-lint -Wno-style $(DEFINES) $(VL_CXX_PATHS)

# COV=1 builds with our own main (vl_cov_main.cpp), which writes the
# coverage database at the end of the run; otherwise the generated --binary
# main is used.
ifeq ($(COV),1)
  VL_MAIN = --cc --coverage --exe --build $(abspath vl_cov_main.cpp) -CFLAGS -DVL_TOP=V$(TB_TOP)
  COV_RUN = +cov_file=coverage_$(1).dat
else
  VL_MAIN = --binary
endif

$(BIN): $(SRCS) $(RTL_F) $(TB_F)
	@mkdir -p $(BUILD)
	$(VERILATOR) $(VL_COMMON) $(VL_MAIN) --top-module $(TB_TOP) --Mdir $(BUILD) \
	    $(UVM_ARGS) -f $(RTL_F) -f $(TB_F) > $(BUILD)/compile.log 2>&1 \
	    || (tail -30 $(BUILD)/compile.log; exit 1)
	@echo ">>> built $(BIN) (log: $(BUILD)/compile.log)"

$(ISS_BIN): $(ISS_SRCS) $(RTL_F) $(ISS_F)
	@mkdir -p $(ISS_BUILD)
	$(VERILATOR) $(VL_COMMON) --binary --top-module $(ISS_TOP) --Mdir $(ISS_BUILD) \
	    -f $(RTL_F) -f $(ISS_F) > $(ISS_BUILD)/compile.log 2>&1 \
	    || (tail -30 $(ISS_BUILD)/compile.log; exit 1)
	@echo ">>> built $(ISS_BIN) (log: $(ISS_BUILD)/compile.log)"

compile: $(BIN)

iss_compile: $(ISS_BIN)

# -----------------------------------------------------------------------------
# UVM runs
# -----------------------------------------------------------------------------
sim: $(BIN)
	@$(BIN) $(TB_RUN) +verilator+seed+$(SEED) +WAVEFILE=$(WAVE) \
	    $(if $(filter 1,$(NO_WAVE)),+NO_WAVE) $(call COV_RUN,$(COV_TAG)) $(PLUSARGS) > sim.log 2>&1; \
	sed -n '/Functional coverage/,/^---*$$/p' sim.log; \
	$(call CHECK,sim.log) && echo ">>> PASS (seed $(SEED))" \
	    || (echo ">>> FAIL (seed $(SEED)), see sim.log"; exit 1)

regress: $(BIN)
	@mkdir -p regress; fail=0; \
	for s in $(SEEDS); do \
	    $(BIN) $(TB_RUN) +verilator+seed+$$s +NO_WAVE $(call COV_RUN,seed$$s) \
	        $(PLUSARGS) > regress/seed_$$s.log 2>&1; \
	    if $(call CHECK,regress/seed_$$s.log); then echo "seed $$s: PASS"; \
	    else echo "seed $$s: FAIL (regress/seed_$$s.log)"; fail=1; fi; \
	done; exit $$fail

cov:
	@ls coverage_*.dat >/dev/null 2>&1 || (echo "no coverage_*.dat, run with COV=1 first"; exit 1)
	verilator_coverage --write merged.dat coverage_*.dat
	verilator_coverage --annotate cov_annotated merged.dat
	@echo ">>> annotated sources in cov_annotated/"
	@python3 fcov_report.py merged.dat | tee fcov_report.txt

wave:
	@test -f $(WAVE) || (echo "$(WAVE) not found, run 'make sim' first"; exit 1)
	$(SURFER) $(WAVE) &

# -----------------------------------------------------------------------------
# ISS runs: assemble + run on the ISS, run the same machine code on the RTL,
# compare the two traces. Outputs in out/.
# -----------------------------------------------------------------------------
iss: $(ISS_BIN)
	@mkdir -p out; fail=0; \
	for p in $(P); do \
	    python3 $(ISS_DIR)/scripts/run_iss.py $(ISS_DIR)/programs/$$p.asm out/$$p > out/$${p}_iss.log 2>&1 \
	        || { echo "$$p: ISS FAILED (out/$${p}_iss.log)"; fail=1; continue; }; \
	    $(ISS_BIN) +PROG=out/$$p.bin +TRACE=out/$${p}_rtl.trace +WAVEFILE=out/$$p.vcd \
	        +verilator+error+limit+100000 $(if $(filter 1,$(NO_WAVE)),+NO_WAVE) $(PLUSARGS) \
	        > out/$${p}_sim.log 2>&1; \
	    if python3 $(ISS_DIR)/scripts/compare.py out/$${p}_iss.trace out/$${p}_rtl.trace \
	        > out/$${p}_compare.log 2>&1; then echo "$$p: $$(tail -1 out/$${p}_compare.log)"; \
	    else echo "$$p: FAIL (out/$${p}_compare.log)"; fail=1; fi; \
	done; exit $$fail

wave_iss:
	@test -f out/$(P).vcd || (echo "out/$(P).vcd not found, run 'make iss P=$(P)' first"; exit 1)
	$(SURFER) out/$(P).vcd &

# -----------------------------------------------------------------------------
check:
	@echo "verilator : $$($(VERILATOR) --version 2>/dev/null || echo 'NOT FOUND on PATH')"
	@$(VERILATOR) --version 2>/dev/null | grep -q " $(VL_WANT) " \
	    || echo "            warning: ../../hvl/uvm_lib was packed for Verilator $(VL_WANT)"
	@echo "surfer    : $$(command -v $(SURFER) || echo 'NOT FOUND on PATH')"
	@echo "z3        : $$(command -v z3 || echo 'NOT FOUND on PATH (needed for randomize() with constraints)')"
	@echo "python3   : $$(command -v python3 || echo 'NOT FOUND on PATH (needed by make iss)')"
	@echo "UVM_LIB   : $(UVM_LIB)"
	@test -f $(UVM_PKG) && echo "UVM_PKG   : $(UVM_PKG) (ok)" || echo "UVM_PKG   : $(UVM_PKG) (MISSING)"
	@echo "UVM TB    : top $(TB_TOP), $(TB_F)"
	@echo "ISS TB    : top $(ISS_TOP), $(ISS_F)"

clean:
	rm -rf obj_dir regress cov_annotated out
	rm -f *.log *.vcd coverage*.dat merged.dat fcov_report.txt gen_prog.dat

help:
	@awk 'NR > 1 && /^# =====/ { exit } NR > 1 { sub(/^# ?/, ""); print }' Makefile

.PHONY: help check compile iss_compile sim regress cov wave iss wave_iss clean
