#!/usr/bin/env python3
"""Merge Verilator functional-coverage files and report covergroups.

Usage: cov_report_vl.py [--holes] <cov.dat> [<cov.dat> ...]

For the Verilator flow only (sim/verilator/Makefile). With VCS, use urg
(sim/vcs/Makefile: make cov / make cov_verdi).

Each run writes the hit count of every covergroup bin to its cov.dat
(+verilator+coverage+file+<file>). This script adds the counts of all
files, ignores ignore_bins / illegal_bins, and prints for every
covergroup: bins hit / bins total, per coverpoint and cross. With --holes
it also lists every bin that was never hit.

Note: the percentage here is bins hit / bins, per coverpoint or cross.
The tool percentages (get_inst_coverage, urg) average the coverpoints and
crosses of a group instead, so the numbers differ slightly.
"""

import argparse
import collections
import sys


def parse(path, counts):
    with open(path, "rb") as f:
        for raw in f:
            if not raw.startswith(b"C '"):
                continue
            key, _, n = raw.rstrip(b"\n").rpartition(b"' ")
            fields = {}
            for item in key[3:].split(b"\x01"):
                if b"\x02" in item:
                    k, v = item.split(b"\x02", 1)
                    fields[k.decode()] = v.decode()
            if fields.get("t") != "covergroup":
                continue
            if fields.get("Bt") in ("ignore", "illegal"):
                continue
            name = fields.get("h", "")
            counts[name] += int(n)


def main():
    ap = argparse.ArgumentParser(description="Merge Verilator covergroup coverage.")
    ap.add_argument("files", nargs="+")
    ap.add_argument("--holes", action="store_true", help="list bins never hit")
    args = ap.parse_args()

    counts = collections.Counter()
    for p in args.files:
        parse(p, counts)
    if not counts:
        sys.exit("no covergroup data in the given files")

    # name = <pkg>::<class>::<group>.<point>.<bin>
    groups = collections.OrderedDict()
    for name in sorted(counts):
        full_point, _, bin_name = name.rpartition(".")
        group, _, point = full_point.rpartition(".")
        group = group.split("::")[-1]
        groups.setdefault(group, collections.OrderedDict()).setdefault(point, []).append(
            (bin_name, counts[name]))

    total_hit = total_bins = 0
    print("Functional coverage, %d run(s) merged (bins hit / bins)" % len(args.files))
    for group, points in groups.items():
        g_hit = sum(1 for bins in points.values() for _, n in bins if n > 0)
        g_all = sum(len(bins) for bins in points.values())
        total_hit += g_hit
        total_bins += g_all
        print("  %-12s %4d / %-4d %6.2f%%" % (group, g_hit, g_all, 100.0 * g_hit / g_all))
        for point, bins in points.items():
            hit = sum(1 for _, n in bins if n > 0)
            print("      %-18s %4d / %-4d %6.2f%%" % (point, hit, len(bins), 100.0 * hit / len(bins)))
            if args.holes:
                for b, n in bins:
                    if n == 0:
                        print("          hole: %s" % b)
    print("  %-12s %4d / %-4d %6.2f%%" % ("TOTAL", total_hit, total_bins, 100.0 * total_hit / total_bins))


if __name__ == "__main__":
    main()
