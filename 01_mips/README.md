# Pipelined MIPS, UVM functional coverage and ISS trace comparison

A 5-stage pipelined MIPS core with two custom instructions, verified two ways:

- a UVM testbench that runs constrained-random programs and collects
  functional coverage on the instructions that actually execute;
- a trace comparison against an instruction-set simulator (ISS) on
  directed assembly programs.

## Directory layout

```
01_mips/
├── hdl/                          DUT
│   ├── mips.sv                   pipelined core: datapath + control, hazard unit,
│   │                             regfile, alu, aludec, maindec, performance_monitor
│   └── top.sv                    mips + instruction memory (imem) + data memory (dmem)
├── hvl/
│   ├── uvm/                      UVM testbench (top: tb_top)
│   │   ├── instruction.sv        instruction transaction: random fields, encode / decode
│   │   ├── instr_gen.sv          constrained-random program generator
│   │   ├── fetch_if.sv           instruction-fetch interface (pcF, instrF, stallF, pcsrcE)
│   │   ├── mips_monitor.sv       rebuilds the committed instruction stream
│   │   ├── mips_coverage.sv      uvm_subscriber, 4 covergroups
│   │   ├── mips_env.sv           monitor -> coverage
│   │   ├── mips_test.sv
│   │   └── tb_top.sv             generate + load program, trick-box, timeout
│   ├── uvm_lib/                  UVM packed for Verilator 5.054 (Verilator flow only)
│   └── iss/                      ISS trace comparison (top: tb_iss)
│       ├── tb_iss.sv             loads a program, writes the RTL trace
│       ├── model/                MIPS-Simulator (Python ISS, unmodified, GPL-3.0)
│       ├── scripts/              run_iss.py (assemble + ISS trace), compare.py
│       └── programs/             alu_mem.asm, branch_loop.asm, hazards.asm
└── sim/
    ├── common/                   rtl.f, tb_uvm.f, tb_iss.f (filelists), cm_hier.cfg
    ├── verilator/                Makefile, env_verilator.sh, coverage main + report script
    └── vcs/                      Makefile, env_vcs.cshrc
```

## DUT

Classic 5-stage pipeline (F, D, E, M, W), 64-word instruction and data
memories.

| Instructions | Notes |
|--------------|-------|
| `add sub and or slt` | R-type |
| `lw sw addi beq j` | `j` is decoded but not used by either testbench |
| `MULADD rd, rs, rt` | custom R-type, funct `110000`: `rd = rs*rt + rd` (low 32 bits); a third regfile read port reads `rd` |
| `PERFMON rt, flag` | custom, opcode `111111`: `rt` = cycle count (`flag` 0) or completed-instruction count (`flag` 1) from `performance_monitor` |

Hazard handling:

- Only `add` forwards (from M, then W). A load in M never forwards, since
  `aluoutM` is its address.
- Decode stalls: `add` stalls on a load right ahead of it (load-use) or a
  writer in W; every other instruction stalls until all its sources can be
  read from the register file (writer in E, M or W).
- `beq` resolves in E (`pcsrcE`): a taken branch flushes D and F, and
  overrides a Decode stall so the PC still loads the branch target.

## Test plan

### Stimulus (`hvl/uvm/instr_gen.sv`)

Each instruction is an `instruction` object with random fields (`op`, `rs`,
`rt`, `rd`, `imm`); `encode()` turns it into machine code. The generator
builds one program per seed in three parts and writes it into imem before
reset is released:

1. **Setup (8 instructions)**: `addi` loads `$1`-`$4` with random values
   (1-255) and `sw` stores them to 0x40-0x4C, so nothing is read before it
   is written.
2. **Random body (30-54 instructions)** built from three templates picked
   with `randcase`: a single instruction, a dependent pair (0-3 fillers in
   between that never touch the dependent register or address), or a
   branch (taken: `beq $r, $r`; not taken: `beq $a, $b` with `a != b`),
   followed by 4 non-branch instructions so a taken branch always lands
   inside the program.
3. **End (trick-box)**: `addi $1, $0, 0x1234; sw $1, 0xFC($0)`.

| No | Type | Constraint |
|----|------|------------|
| 1 | Opcode | `op inside {ADD, AND, LW, SW, BEQ}` |
| 2 | Register | `rs`, `rt`, `rd` in `$1`-`$4` |
| 3 | Memory address | LW/SW: `rs == 0`, `imm inside {0x40, 0x44, 0x48, 0x4C}` |
| 4 | Branch offset | BEQ: `imm inside {[1:4]}`, target inside the program |

### Coverage (`hvl/uvm/mips_monitor.sv`, `mips_coverage.sv`)

The monitor watches the fetch interface and keeps a two-slot model of D
and E. It posts an instruction when it leaves E, so only instructions that
actually execute are sampled, in program order; instructions flushed by a
taken branch are not. `stallF` and `pcsrcE` are needed because a taken
`beq` with offset 1 holds `pcF` exactly like a stall does.

Only the random body is sampled (setup, `addi` and the trick-box store are
skipped). Gap = distance in committed instructions (1 = back-to-back); a
dependency counts only for the closest older writer.

| Covergroup | Coverpoints | Crosses |
|------------|-------------|---------|
| `cg_instr` (single-instruction fields) | op (5), rs (ADD/AND/BEQ), rt, rd (ADD/AND), addr (LW/SW), BEQ offset, BEQ taken | op x rs / rt / rd / addr, offset x taken |
| `cg_order` (instruction order) | previous op, current op, previous BEQ taken | prev x cur (25), BEQ outcome x next op |
| `cg_reg_dep` (RAW dependencies) | producer (ADD/AND/LW), consumer (ADD/AND/SW/BEQ), gap 1-4, register, consumer operand rs / rt | producer x consumer x gap, producer x consumer x operand, register x gap |
| `cg_mem_dep` (memory dependencies) | kind (SW->LW, SW->SW, LW->SW), gap 1-4, address | kind x gap, SW->LW x address x gap |

The producer x consumer x gap cross maps onto the hazard paths: ADD->ADD
at gaps 1-2 uses forwarding from M and W, LW->ADD at gap 1 the load-use
stall, every non-ADD consumer at gaps 1-3 a Decode stall, and the branch
crosses cover the flush path.

### Checking

UVM testbench (`tb_top.sv`), on each falling edge:

- **Trick-box**: data address 0xFC is reserved (the body only uses
  0x40-0x4C). A store of 0x1234 there prints a message and this run's
  coverage summary and ends the test; any other data at 0xFC is an error.
- **Timeout**: no trick-box store within 2000 cycles is fatal, so a branch
  that jumps to the wrong place is caught.
- `memwrite` X, or a store with X address / data, is an error. The monitor
  also flags X on stall / branch and a taken branch while E holds no `beq`.

ISS comparison (`hvl/iss`): each program is assembled once and run on the
ISS ([MIPS-Simulator](https://github.com/viggu3sd/MIPS-Simulator)) and on
the RTL from the same machine code. Both write a trace
(`R reg value`, `M addr data`, final `FR` / `FM` state); `compare.py`
checks:

1. register writes: same register and value, same order;
2. stores: same address and data, same order;
3. same number of register writes and stores;
4. final register file and data memory match.

| Program | What it exercises |
|---------|-------------------|
| `alu_mem` | ALU, loads and stores, forwarding, load-use |
| `branch_loop` | backward BEQ loop, forward BEQ taken and not taken |
| `hazards` | back-to-back dependencies, store then load, branch on a load |

The ISS only takes ABI register names, decimal immediates and labels on
their own line (`run_iss.py` rewrites the program), and it ignores the
base register of `lw` / `sw`, so the programs use `$0` as the base.

### Not covered yet

- `MULADD`, `PERFMON`, `sub`, `or`, `slt` and `j`: the generator does not
  produce them and the ISS does not know the custom instructions. They
  show up as the main code-coverage holes in `hdl/mips.sv`.
- Reset is applied once, so its 0->1 toggle is never seen.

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
make sim SEED=3              # one random program                 -> sim.log
make sim NUM_INSTR=54        # fixed body length (30-54)
make regress                 # seeds 1-30                         -> regress/
make regress COV=1           # Verilator: coverage build (VCS: COV=1 is the default)
make cov                     # merged coverage report
make wave                    # Surfer (tb_top.vcd) / Verdi (tb_top.fsdb)

# ISS comparison
make iss                     # alu_mem, branch_loop, hazards      -> out/
make iss P=hazards           # one program
make wave_iss P=hazards

make clean
```

| Variable | Default | Notes |
|----------|---------|-------|
| `SEED` / `SEEDS` | `1` / `1..30` | `+ntb_random_seed` (VCS), `+verilator+seed` (Verilator) |
| `NUM_INSTR` | random | program body length, 30-54 |
| `UVM_VERBOSITY` | `UVM_LOW` | `UVM_MEDIUM` prints every committed instruction |
| `COV` | `1` VCS, `0` Verilator | code coverage of the DUT only (VCS: `cm_hier.cfg`) |
| `NO_WAVE` | `0` | `1` skips the waveform dump |
| `PLUSARGS` / `DEFINES` | empty | extra run-time plusargs / compile-time defines |

Example output (Verilator 5.054, `make regress COV=1`, `make cov`,
`make iss`):

```
seed 1: PASS
...
seed 30: PASS

Functional coverage: 270/276 points hit (97.8%)
  covergroup      $unit::mips_coverage::cg_instr     83/86     96.5%
  covergroup      $unit::mips_coverage::cg_mem_dep   40/40    100.0%
  covergroup      $unit::mips_coverage::cg_order     47/47    100.0%
  covergroup      $unit::mips_coverage::cg_reg_dep  100/103    97.1%
DUT code coverage (hdl/ only):
  toggle    1871/3564    52.5%
  line        41/52      78.8%
  branch      50/54      92.6%
  expr       102/110     92.7%

alu_mem: PASS: 10 register writes, 5 stores, final state match
branch_loop: PASS: 16 register writes, 3 stores, final state match
hazards: PASS: 11 register writes, 4 stores, final state match
```

- Verilator's report lists `ignore_bins` (`x_op_rd.not_alu`,
  `x_op_addr.not_mem`, `x_op_rs.mem`, `x_prod_cons_src.sw_rs`) as holes,
  so 4 of the 6 "holes" are not real; the two real ones are AND->BEQ and
  AND->SW at gap 4. URG excludes ignore bins, so VCS reports differ.
- Verilator 5.054 skips `assert (obj.randomize() with {...})` inside an
  if / else or case branch, so the generator uses
  `if (!obj.randomize() with {...}) $fatal(...)` instead.
- `hdl/top.sv`'s imem reads `../rtl/memfile.dat` at time 0 (a missing-file
  warning in these flows); both testbenches overwrite imem at `#1`.
- VCS builds with `+define+FSDB` and dumps FSDB for Verdi.
