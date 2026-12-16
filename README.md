# Pipelined processor: design and verification

Two stages of one project, each in its own folder and each runnable on its
own.

**Note on this public version.** A few files of the RV32I core are left out
(`02_riscv/hdl/rtl/core.sv`, the four `hazard*.sv` files, `instr_decode.sv` and
`hvl/unit/tb_instr_decode.sv`), so `02_riscv` shows the design and its
verification but does not build a complete CPU. See
[`02_riscv/README.md`](02_riscv/README.md); the full sources are available on
request.

| Folder | What it is |
|--------|------------|
| [`01_mips/`](01_mips/) | A 5-stage pipelined MIPS core with the instructions `add`, `sub`, `and`, `or`, `slt`, `lw`, `sw`, `addi`, `beq`, `j` and two custom ones, `MULADD` and `PERFMON`. Verified by a UVM testbench that runs constrained-random programs and collects functional coverage on the instructions that actually execute (4 covergroups, plus code coverage on VCS), and by a trace comparison against a Python instruction-set simulator on directed assembly programs. |
| [`02_riscv/`](02_riscv/) | My upgrade of 01 to RV32I: a rewritten 5-stage core with the full 38 RV32I base instructions. Verified by a UVM testbench built like 01's (constrained-random programs that end with a trick-box store, 4 covergroups on the instructions that retire, plus 3 white-box ones on the hazard unit), and by directed testbenches: one per RTL block, plus `tb_cpu`, which builds short programs in the testbench and compares data memory after they run. Checking each instruction's result in the random programs and a comparison with Spike on riscv-tests are ongoing. |

What changed from 01 to 02:

| | 01_mips | 02_riscv |
|---|---------|----------|
| ISA | MIPS subset + 2 custom instructions | RV32I (37 instructions + FENCE, ECALL / EBREAK) |
| RTL | one file (`mips.sv`) | one module per block, packages for configuration / encodings / control |
| Branch resolve | EX (flush D and F) | ID (1-cycle penalty), forwarding into ID |
| Random programs | 30-54 instructions, 4 registers, 5 opcodes | 200-400 instructions, 4 registers, the 37 RV32I instructions, dependency / branch / JAL / JALR templates |
| Checking | trick-box end + ISS trace on 3 directed programs | trick-box end, no exception / timeout / X (per-instruction checking ongoing) |
| Coverage | 4 covergroups | the same 4 for RV32I + 3 white-box on the hazard unit (forwarding, stalls) |

Both folders have a Verilator + Surfer flow (`sim/verilator`) and a VCS +
Verdi flow (`sim/vcs`) with the same targets. For VCS, edit the paths and
license server in `sim/vcs/env_vcs.cshrc` and source it first;
`sim/verilator/env_verilator.sh` is only needed when verilator is not
already on PATH. The program generators randomize with constraints, so
Verilator needs z3 on PATH. Waveforms are FSDB on VCS and VCD on
Verilator. Everything was last run on Verilator 5.054; the VCS flows have
not been run on this version.

```bash
cd 01_mips/sim/verilator  && make regress COV=1 && make cov && make iss
cd 02_riscv/sim/verilator && make unit && make regress && make cov
```

## Status

| Item | State |
|------|-------|
| MIPS pipeline, UVM random programs + functional coverage, ISS trace comparison | done |
| RV32I pipeline, unit testbenches, whole-CPU directed tests (tb_cpu) | done |
| RV32I UVM testbench: random programs, functional coverage, 30-seed regression | done |
| RV32I per-instruction result checking | ongoing |
| RV32I riscv-tests rv32ui (RISCV official) + directed programs compared with Spike | ongoing |

## Third-party code

- `01_mips/hdl`: the pipelined MIPS core is adapted from
  [LambdaMamba/FPGAprojects PIPELINE_CPU](https://github.com/LambdaMamba/FPGAprojects/tree/main/PIPELINE_CPU).
- `01_mips/hvl/uvm_lib`, `02_riscv/hvl/uvm_lib`: Accellera UVM, packed for
  Verilator (taken from the Verilator v5.054 source tree; see its README).
