#!/usr/bin/env python3
"""Compare an ISS trace with an RTL trace.

Usage: python3 compare.py <iss.trace> <rtl.trace>

Trace lines:
   R  <reg> <value>     register write, in program order
   M  <addr> <data>     store, in program order
   FR <reg> <value>     final register value
   FM <addr> <data>     final data memory value

Register writes and stores are compared as two separate streams: the RTL
writes registers in W and stores in M, so their order relative to each
other differs from the ISS. Final state is compared for every register and
address the ISS wrote. Exit status is 1 on any mismatch.
"""

import sys


def load(path):
    t = {"R": [], "M": [], "FR": {}, "FM": {}}
    with open(path) as f:
        for line in f:
            p = line.split()
            if not p:
                continue
            if p[0] in ("R", "M"):
                t[p[0]].append((p[1], p[2]))
            elif p[0] in ("FR", "FM"):
                t[p[0]][p[1]] = p[2]
    return t


def compare_stream(name, iss, rtl):
    errors = 0
    for i in range(max(len(iss), len(rtl))):
        a = iss[i] if i < len(iss) else ("-", "-")
        b = rtl[i] if i < len(rtl) else ("-", "-")
        if a != b:
            print("MISMATCH %s #%d: ISS %s %s, RTL %s %s" % (name, i + 1, a[0], a[1], b[0], b[1]))
            errors += 1
            if errors == 5:
                print("  (stopping after 5 %s mismatches)" % name)
                break
    if len(iss) != len(rtl):
        print("MISMATCH %s count: ISS %d, RTL %d" % (name, len(iss), len(rtl)))
        errors += 1
    return errors


def main():
    iss, rtl = load(sys.argv[1]), load(sys.argv[2])
    errors = 0
    errors += compare_stream("register write", iss["R"], rtl["R"])
    errors += compare_stream("store", iss["M"], rtl["M"])
    for kind, name in (("FR", "final register"), ("FM", "final memory")):
        for key, val in sorted(iss[kind].items()):
            got = rtl[kind].get(key, "missing")
            if got != val:
                print("MISMATCH %s %s: ISS %s, RTL %s" % (name, key, val, got))
                errors += 1

    if errors == 0:
        print("PASS: %d register writes, %d stores, final state match"
              % (len(iss["R"]), len(iss["M"])))
    else:
        print("FAIL: %d mismatch(es)" % errors)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
