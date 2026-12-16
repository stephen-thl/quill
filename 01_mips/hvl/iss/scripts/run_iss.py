#!/usr/bin/env python3
"""Run one program on the ISS (model/Mips_Simulator.py, unmodified) and write
   <out>.bin         machine code, one binary word per line (loaded by the RTL)
   <out>_iss.trace   register writes, stores and final state

Usage: python3 run_iss.py <program.asm> <out prefix>

The ISS only accepts ABI register names, decimal immediates, labels on their
own line and a .text directive, so the program is first rewritten into that
form (<out>_iss.asm).

The ISS computes a load/store address as 0x10010000 - offset and ignores the
base register, so programs must use $0 as the base. The trace reports the
address the RTL uses (base $0 + offset).
"""

import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "model"))
import Mips_Simulator as iss

MASK = 0xFFFFFFFF
TEXT_BASE = 0x00400000
DATA_BASE = 0x10010000

ABI = ["$zero", "$at", "$v0", "$v1", "$a0", "$a1", "$a2", "$a3",
       "$t0", "$t1", "$t2", "$t3", "$t4", "$t5", "$t6", "$t7",
       "$s0", "$s1", "$s2", "$s3", "$s4", "$s5", "$s6", "$s7",
       "$t8", "$t9", "$k0", "$k1", "$gp", "$sp", "$fp", "$ra"]


def to_iss_syntax(src_lines):
    out = [".text"]
    for line in src_lines:
        line = line.split("#")[0].strip()
        if not line:
            continue
        if ":" in line:                          # "label: instr" -> two lines
            label, rest = line.split(":", 1)
            out.append(label.strip() + ":")
            line = rest.strip()
            if not line:
                continue
        line = re.sub(r"\$(\d+)\b", lambda m: ABI[int(m.group(1))], line)
        line = re.sub(r"\b0x[0-9a-fA-F]+\b", lambda m: str(int(m.group(0), 16)), line)
        # negative immediates as 16-bit two's complement (the ISS sign-extends)
        line = re.sub(r"(?<![\w$])-(\d+)\b", lambda m: str((-int(m.group(1))) & 0xFFFF), line)
        out.append(line)
    return out


def main():
    asm, prefix = sys.argv[1], sys.argv[2]
    iss_asm = prefix + "_iss.asm"
    bin_file = prefix + ".bin"

    with open(asm) as f:
        lines = to_iss_syntax(f.readlines())
    with open(iss_asm, "w") as f:
        f.write("\n".join(lines) + "\n")

    iss.translate_mips_to_binary(iss_asm, bin_file)

    cpu = iss.MIPSProcessor(iss.memory_map, iss.memory, iss.label_map, DATA_BASE, TEXT_BASE)
    cpu.load_instructions(bin_file)

    trace = []
    reg_written = set()
    mem_written = set()

    # Same loop as MIPSProcessor.run(), recording each register write and store
    while cpu.pc in cpu.memory:
        word = cpu.memory[cpu.pc]
        op, rs = word[0:6], int(word[6:11], 2)
        rt, rd = int(word[11:16], 2), int(word[16:21], 2)
        offset = cpu.sign_extend(word[16:])

        cpu.pc += 4
        cpu.execute_instruction(word)

        if op == "000000" and word != "0" * 32:        # R-type
            dest = rd
        elif op in ("100011", "001000"):               # lw, addi
            dest = rt
        else:
            dest = 0
        if dest != 0:
            trace.append("R %d %08x" % (dest, cpu.registers[dest] & MASK))
            reg_written.add(dest)

        if op == "101011":                             # sw
            if rs != 0:
                sys.exit("%s: lw/sw must use $0 as the base register" % asm)
            addr = offset & MASK
            trace.append("M %08x %08x" % (addr, cpu.memory[DATA_BASE - offset] & MASK))
            mem_written.add(addr)
        elif op == "100011" and rs != 0:
            sys.exit("%s: lw/sw must use $0 as the base register" % asm)

    for r in sorted(reg_written):
        trace.append("FR %d %08x" % (r, cpu.registers[r] & MASK))
    for a in sorted(mem_written):
        trace.append("FM %08x %08x" % (a, cpu.memory[DATA_BASE - a] & MASK))

    with open(prefix + "_iss.trace", "w") as f:
        f.write("\n".join(trace) + "\n")
    print("ISS: %s -> %s, %s_iss.trace (%d register writes, %d stores)"
          % (asm, bin_file, prefix,
             sum(t.startswith("R ") for t in trace), sum(t.startswith("M ") for t in trace)))


if __name__ == "__main__":
    main()
