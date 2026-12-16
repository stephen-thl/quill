# Pipelined RV32I, UVM functional coverage

A 5-stage pipelined MIPS core rewritten for
RISC-V, with the instruction set completed to the 38 RV32I base
instructions (plus ECALL / EBREAK to halt), verified two ways:

- `tb_cpu`: short directed programs on the whole CPU, built inside the
  testbench, whose results are read back from data memory and compared;
- a UVM testbench that runs constrained-random programs and collects
  functional coverage on the instructions that actually execute.

Checking the result of every instruction, and running the riscv-tests
rv32ui suite against Spike, are ongoing.

**Note on this public version.** Four parts of the RTL are left out:
`hdl/rtl/core.sv` (the pipeline itself), the hazard unit (`hazard.sv`,
`hazard_dependency.sv`, `hazard_forward.sv`, `hazard_stall.sv`), the decoder
`hdl/rtl/instr_decode.sv`, and its unit testbench `hvl/unit/tb_instr_decode.sv`.
They are described below. The other blocks and their unit testbenches build
and pass (`make unit`); the whole-CPU tests (`tb_cpu`, the UVM testbench) need
the full core, and their results below were recorded with it. The full sources
are available on request.

## Directory layout

```
02_riscv/
├── hdl/                          DUT
│   ├── pkg/                      core_pkg (configuration, memory map), isa_pkg (encodings),
│   │                             alu_pkg (alu_op_t), ctrl_pkg (control types + bundles)
│   └── rtl/
│       ├── cpu.sv                core + instruction / data memory (testbench top)
│       ├── core.sv               the pipeline, memory ports out (synthesis top) [not public]
│       ├── pc.sv, instr_reg.sv   IF, IF/ID
│       ├── instr_decode.sv [not public], imm_gen.sv, regfile.sv, branch_comp.sv     ID
│       ├── alu.sv                EX
│       ├── memory.sv             byte-lane load / store, access faults
│       ├── pipe_id_ex.sv, pipe_ex_mem.sv, pipe_mem_wb.sv
│       └── hazard.sv             hazard unit: hazard_dependency (register compares),
│                                 hazard_forward (bypass selects), hazard_stall (stalls) [not public]
├── hvl/
│   ├── uvm/                      UVM testbench (top: tb_top)
│   │   ├── instruction.sv        one RV32I instruction: fields, constraints, encode / decode
│   │   ├── instr_gen.sv          program generator: setup, random templates, trick-box end
│   │   ├── commit_if.sv          commit port (valid, pc, instr)
│   │   ├── hazard_if.sv          white-box view of the hazard unit (stalls, bypass selects)
│   │   ├── rv_monitor.sv         commit port -> one transaction per retired instruction
│   │   ├── rv_coverage.sv        7 covergroups (uvm_subscriber)
│   │   ├── rv_env.sv, rv_test.sv monitor -> coverage; test
│   │   └── tb_top.sv             generate + load program, run_test, trick-box, checks
│   ├── uvm_lib/                  UVM packed for Verilator 5.054 (Verilator flow only)
│   └── unit/                     tb_alu, tb_branch_comp, tb_imm_gen, tb_instr_decode [not public],
│                                 tb_instr_reg, tb_memory, tb_pc, tb_regfile;
│                                 tb_cpu (directed programs on the whole CPU)
└── sim/
    ├── common/                   rtl.f, tb_uvm.f (filelists), cm_hier.cfg
    ├── verilator/                Makefile, env_verilator.sh, cov_report_vl.py
    └── vcs/                      Makefile, env_vcs.cshrc
```

## DUT

| Item | Value |
|------|-------|
| ISA | RV32I: the 37 computational / memory / control instructions, FENCE (NOP), ECALL / EBREAK (halt) |
| Memories | Harvard: instructions at `0x0000_0000`, data at `0x4000_0000`, 1024 words (4 KiB) each (`core_pkg`) |
| Branches, JAL, JALR | resolved in ID: 1-cycle penalty when taken |
| Forwarding | MEM -> EX, WB -> EX, WB -> ID -> EX (the register file does not bypass itself); MEM -> ID and WB -> ID for branch / JALR operands |
| Stalls | load-use 1 cycle; branch / JALR after an ALU instruction 1 cycle, right after a load 2 cycles |

- **ECALL / EBREAK** halt the core. When one reaches ID, fetch stops and the
  instruction behind it is squashed; `system_trap_o` rises (and stays high)
  when it reaches WB, so every older instruction has written back.
- **FENCE** is a NOP (memory accesses are already in order). FENCE.I is not
  implemented and is illegal.
- **`exception_o`** flags an illegal instruction in ID, an instruction-fetch
  fault (only for an instruction that reaches ID), or a load / store access
  fault (out of range or misaligned) in MEM. It is a status signal, not a
  RISC-V trap: there are no CSRs.
- The memories are not reset; the testbenches load them.
- **Commit port**: `cpu` reports every retired instruction (pc, instruction,
  register write, load / store address, store data and size, trap). The
  UVM monitor reads it.

## Test plan

### Stimulus (`hvl/uvm/instr_gen.sv`)

Register and address conventions, as in 01_mips:

- x1-x4 are the data registers: every random instruction reads and writes
  only these, so dependencies are frequent.
- x5 = `0x4000_0000` is the data base; loads and stores use offsets
  `0x40-0x4F` from it (4 data words, every byte / half / word offset).
- x6 is the JALR base, written only by the `auipc x6, 0` in front of a
  JALR.
- Branches and JAL jump forward by 8-20 bytes (skip 1-4 instructions).

One program per seed, in three parts:

1. **Setup** (13): `lui x5, 0x40000`; `lui` + `addi` give x1-x4 random
   32-bit values; `sw` x1-x4 to the 4 data words.
2. **Body** (200-400 instructions, `NUM_INSTR` fixes it), random templates:
   - single instructions: any RV32I instruction except branches and jumps,
     opcode picked uniformly;
   - dependent pairs with 0-3 instructions between them (filler never
     writes the register / touches the word): ALU -> ALU, load -> ALU,
     store -> load, store -> store, load -> store (any access size mix on
     the same word);
   - control flow, then 4 instructions: a branch on the same register
     (BEQ / BGE / BGEU taken, BNE / BLT / BLTU not taken), a branch on two
     registers (outcome from the data), JAL, or `auipc x6, 0` + JALR. A
     branch that may fall through can be followed by a second one.
3. **End** (3): `lui x1, 0x1; addi x1, x1, 0x234; sw x1, 0xFC(x5)`, the
   trick-box store of `0x1234` to `0x4000_00FC`.

The rest of instruction memory is NOP (`addi x0, x0, 0`), because the core
reports an all-zero word as an illegal instruction. All control flow is
forward and lands inside the program, so every program reaches the end.

### Checking

UVM testbench (`tb_top.sv`), as in 01_mips:

- **Trick-box**: when data memory is written with `0x1234` at
  `0x4000_00FC`, the testbench prints `TRICKBOX: address ...`, the
  coverage of this run, and calls `$finish`. Another value at that address
  is an error.
- Every cycle: no X on the data-memory write signals or the commit valid,
  no `exception_o` (illegal instruction / access fault), no ECALL / EBREAK.
- After any instruction other than a branch or jump, the next retired pc
  must be pc + 4 (monitor).
- Timeout: no trick-box store within 10000 cycles is fatal.

A run passes when the log has `TRICKBOX: address` and no error. The result
of each instruction is not compared yet.

Unit testbenches (`hvl/unit`): directed and random checks of one block
against a small reference; each prints `ALL ... TESTS PASSED`.

Whole-CPU directed tests (`hvl/unit/tb_cpu.sv`): a small assembler in
the testbench (one function per instruction, `ADD(rd, rs1, rs2)`, ...)
builds each program, the testbench writes it into instruction memory by
XMR and clears data memory, and the program runs until its ECALL. The
program stores its results with `sw`; the testbench then reads data
memory and compares every expected word (expected values are written as
SV expressions, e.g. `a + b`). No exception and an ECALL within 2000
cycles are also required.

| Test | What it checks |
|------|----------------|
| ALU | every R-type and I-type ALU instruction, immediate edges (-1, -2048, 2047, shift 0 / 31), write to x0 |
| LOAD/STORE | LB / LH / LW / LBU / LHU sign and zero extension, SB / SH byte lanes, negative offset, load right after a store |
| FORWARDING | MEM -> EX, WB -> EX, three back, load-use, load -> store data, x0 not forwarded, youngest writer wins |
| CONTROL | all 6 branches taken / not taken, branch right after an ALU instruction / a load, 3-instruction flush, JAL / JALR link and target (odd JALR target), backward loop |
| UPPER | LUI, AUIPC |

### Coverage (`hvl/uvm/rv_coverage.sv`)

The monitor posts every retired instruction in program order (each one
when the next retires, so a branch carries its taken bit). Only the random
body is sampled: setup and the 3 end instructions are skipped by pc.
Gap = distance in retired instructions (1 = back-to-back); for each source
register only the closest older writer within 4 counts. The last three
groups are white box: `hazard_if` reads the hazard unit's stall and bypass
signals inside `u_dut.u_core` every clock, so they show the hardware really
took each forwarding path and stall, not only that the instruction
sequence for it occurred. They depend on those internal signal names.

| Covergroup | What it covers |
|------------|----------------|
| `cg_instr` | every opcode x rd / rs1 / rs2 (x1-x4), immediates (0, -1, min, max, +/-), shift amounts, data word x opcode, byte / half offsets, branch taken / not taken per opcode, JAL / JALR with and without a link register |
| `cg_order` | previous x current class (ALU-R, ALU-I, LUI / AUIPC, load, store, branch, jump), and what follows a taken / not-taken branch |
| `cg_reg_dep` | producer (ALU-R, ALU-I, LUI / AUIPC, load, jump link) x consumer (ALU-R, ALU-I, store data, branch) x gap 1-4, rs1 / rs2, register x gap |
| `cg_mem_dep` | store -> load, store -> store, load -> store on the same word x gap 1-4, store -> load per word x gap, access sizes of both |
| `cg_fwd_ex` | (white box) EX bypass source per operand: none / MEM / WB / WB captured in ID, rs1 x rs2 |
| `cg_fwd_id` | (white box) ID bypass source for branch / JALR operands: none / MEM / WB, rs1 x rs2 |
| `cg_stall` | (white box) stall cause: load-use, branch after an ALU instruction, branch right after a load (2 cycles in a row) |

Code coverage (VCS only): line, toggle, condition, FSM and branch on
`tb_top.u_dut.u_core` (`sim/common/cm_hier.cfg`).

### Not covered yet

- Checking the result of each retired instruction in the random UVM
  programs (register writes, memory accesses, control flow): ongoing.
  (Instruction results are only checked by the directed `tb_cpu` programs.)
- riscv-tests rv32ui (RISCV official) + directed programs compared with Spike reference logs: ongoing.
- In the random programs: backward branches and loops, x0 as an operand
  or destination, FENCE / ECALL / EBREAK, misaligned accesses and illegal
  instructions (the generator does not make them; `tb_cpu` covers the
  first two).
- `tb_hazard` and the pipeline-register testbenches (`tb_pipe_*`) are not
  written; those blocks are only checked through the full core.

## Running

Two flows with the same targets: `sim/vcs` (VCS + Verdi) and
`sim/verilator` (Verilator + Surfer). Both read the DUT from
`sim/common/rtl.f`.

```bash
# VCS (tcsh): edit the paths and license server in env_vcs.cshrc first
cd sim/vcs
source env_vcs.cshrc

# Verilator (bash / zsh): only if verilator is not already on PATH.
# The generator needs z3 for constrained randomization (brew install z3).
cd sim/verilator
source env_verilator.sh
```

```bash
make help                    # targets and variables
make check                   # tool paths / versions

# UVM testbench
make sim SEED=3              # one random program                  -> out/seed3/
make sim NUM_INSTR=300       # fixed body length
make regress                 # seeds 1-30                          -> regress/
make cov                     # merged coverage (VCS: urgReport/, Verilator: fcov_report.txt)
make wave SEED=3             # Surfer (wave.vcd) / Verdi (wave.fsdb)

# Unit testbenches
make unit                    # the 7 blocks in this repository     -> unit/
make unit U=alu
make wave_unit U=alu

make clean
```

Each UVM run writes `out/seed<n>/`: `imem.hex` (the program), `sim.log`
(with the program listing and the coverage of the run), the waveform and,
on Verilator, `cov.dat`.

| Variable | Default | Notes |
|----------|---------|-------|
| `SEED` / `SEEDS` | `1` / `1..30` | `+ntb_random_seed` (VCS), `+verilator+seed` (Verilator) |
| `NUM_INSTR` | random | program body length (200-400 by default) |
| `UVM_VERBOSITY` | `UVM_LOW` | `UVM_MEDIUM` prints every retired instruction |
| `U` | all | unit for `unit` / `wave_unit` |
| `COV` | `1` | VCS only: code coverage of the core |
| `NO_WAVE` | `0` | `1` skips the waveform dump (`make regress` never dumps) |
| `PLUSARGS` / `DEFINES` | empty | extra run-time plusargs / compile-time defines |

Waveforms: every testbench dumps FSDB when compiled with `+define+FSDB`
(VCS) and VCD with `+define+VCD` (Verilator); `+WAVEFILE=<file>` names
it and `+NO_WAVE` turns it off.

Example output (Verilator 5.054, `make unit`, `make regress`, `make cov`; recorded with the full sources):

```
alu: PASS
...
regfile: PASS
cpu: PASS

seed 1: PASS  204 instructions retired
...
seed 30: PASS  189 instructions retired

Functional coverage, 30 run(s) merged (bins hit / bins)
  cg_fwd_ex      24 / 24   100.00%
  cg_fwd_id      15 / 15   100.00%
  cg_instr      420 / 420  100.00%
  cg_mem_dep     72 / 72   100.00%
  cg_order       79 / 79   100.00%
  cg_reg_dep    145 / 145  100.00%
  cg_stall        6 / 6    100.00%
```

- `cov_report_vl.py` counts bins hit / bins per coverpoint and cross and
  skips `ignore_bins`; urg averages coverpoints and crosses instead, so the
  VCS percentages differ slightly.
- Verilator is 2-state, so X problems only show up on VCS; VCS is the
  reference flow.
- With no DPI in the Verilator UVM build, only `+UVM_TESTNAME` and
  `+UVM_VERBOSITY` work as UVM command-line options; the testbench's own
  plusargs (`+NUM_INSTR`, `+OUT`, ...) still work.
