#!/usr/bin/env python3
# ----------------------------------------------------
# Project : Pipelined MIPS
# File    : fcov_report.py
# ----------------------------------------------------
# Functional coverage summary from a Verilator coverage file: covergroup
# bins (the UVM coverage component) and SVA
# cover properties. It also prints the code coverage of the DUT alone
# (files under hdl/), since verilator_coverage's own summary includes the
# testbench and the UVM library. Line-by-line detail: cov_annotated/.
#
#   python3 fcov_report.py merged.dat            summary + holes
#   python3 fcov_report.py merged.dat --hits     also list covered points
#
# Called by "make cov"; the report is also written to fcov_report.txt.
# ----------------------------------------------------

import re
import sys
from collections import OrderedDict

KV = re.compile(r"\x01([^\x02]+)\x02([^\x01]*)")


def load_rtl(path):
    # code coverage points of the DUT sources, by kind (line/branch/...)
    kinds = OrderedDict()
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.match(r"C '(.*)' (\d+)\s*$", line.rstrip("\n"))
            if not m:
                continue
            d = dict(KV.findall(m.group(1)))
            if "/hdl/" not in d.get("f", ""):
                continue
            page = d.get("page", "")
            if not page.startswith("v_") or page.startswith("v_user") or page.startswith("v_covergroup"):
                continue
            kind = page[2:].split("/")[0]
            h, t = kinds.get(kind, (0, 0))
            kinds[kind] = (h + (int(m.group(2)) > 0), t + 1)
    return kinds


def load(path):
    points = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.match(r"C '(.*)' (\d+)\s*$", line.rstrip("\n"))
            if not m:
                continue
            d = dict(KV.findall(m.group(1)))
            t = d.get("t", "")
            if t not in ("covergroup", "user"):
                continue
            points.append((t, d.get("h", ""), int(m.group(2))))
    return points


def group_of(kind, name):
    if kind == "user":
        # tb_top.u_dut.u_axis_fifo_sva.C_S_FULL -> cover property group = instance
        inst, _, prop = name.rpartition(".")
        return "cover property  " + inst, prop
    # pkg::class::cg.cp.bin  or  module#(params).cg.cp.bin
    parts = name.split(".")
    cg = parts[0]
    return "covergroup      " + cg, ".".join(parts[1:])


def main():
    if len(sys.argv) < 2:
        print(__doc__ or "usage: fcov_report.py <coverage.dat> [--hits]")
        return 1
    show_hits = "--hits" in sys.argv
    points = load(sys.argv[1])
    if not points:
        print("no functional coverage points in", sys.argv[1])
        return 0

    groups = OrderedDict()
    for kind, name, cnt in points:
        g, item = group_of(kind, name)
        groups.setdefault(g, []).append((item, cnt))

    total = sum(len(v) for v in groups.values())
    hit = sum(1 for v in groups.values() for _, c in v if c > 0)

    print("Functional coverage: %d/%d points hit (%.1f%%)" % (hit, total, 100.0 * hit / total))
    print()
    width = max(len(g) for g in groups)
    for g, items in groups.items():
        h = sum(1 for _, c in items if c > 0)
        print("  %-*s %4d/%-4d %6.1f%%" % (width, g, h, len(items), 100.0 * h / len(items)))
    print()
    print("Holes (never hit):")
    any_hole = False
    for g, items in groups.items():
        holes = [i for i, c in items if c == 0]
        if holes:
            any_hole = True
            print("  " + g)
            for i in holes:
                print("      " + i)
    if not any_hole:
        print("  none")
    rtl = load_rtl(sys.argv[1])
    if rtl:
        print()
        print("DUT code coverage (hdl/ only):")
        for kind, (h, t) in rtl.items():
            print("  %-8s %5d/%-5d %6.1f%%" % (kind, h, t, 100.0 * h / t))
    if show_hits:
        print()
        print("Hit counts:")
        for g, items in groups.items():
            print("  " + g)
            for i, c in items:
                print("      %-50s %d" % (i, c))
    return 0


if __name__ == "__main__":
    sys.exit(main())
