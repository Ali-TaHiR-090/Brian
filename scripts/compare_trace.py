#!/usr/bin/env python3
"""Compare an M1 commit trace with a Spike --log-commits log.

The core trace stops at the first committed store to the ELF's tohost symbol.
Spike's log is truncated at the first store to that address. Boot-ROM PCs below
0x80000000 are filtered from both sides. The comparison covers PC, instruction
bits, destination register/value when Spike logs one, and committed memory
effect.
"""
import argparse
import re
import sys

TEST_BASE = 0x80000000

TRACE_RE = re.compile(
    r"pc=0x(?P<pc>[0-9a-f]+) instr=0x(?P<instr>[0-9a-f]+) rd=(?P<rd>\d+) "
    r"wdata=0x(?P<wdata>[0-9a-f]+) mem_we=(?P<mw>\d) mem_re=(?P<mr>\d) "
    r"mem_addr=0x(?P<maddr>[0-9a-f]+) mem_wdata=0x(?P<mwdata>[0-9a-f]+) "
    r"mem_rdata=0x(?P<mrdata>[0-9a-f]+) exc=(?P<exc>\d+)"
)
SPIKE_RE = re.compile(
    r"core\s+\d+:\s+\d+\s+0x(?P<pc>[0-9a-f]+)\s+\(0x(?P<instr>[0-9a-f]+)\)"
    r"(?:\s+x(?P<rd>\d+)\s+0x(?P<wdata>[0-9a-f]+))?"
    r"(?:\s+mem\s+0x(?P<maddr>[0-9a-f]+)\s+0x(?P<mdata>[0-9a-f]+))?"
)


def load_trace(path):
    tohost = None
    recs = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            if line.startswith("# tohost=0x"):
                tohost = int(line.split("=", 1)[1], 16)
                continue
            m = TRACE_RE.search(line)
            if not m:
                continue
            r = {k: int(v, 16) if k in ("pc", "instr", "wdata", "maddr",
                                        "mwdata", "mrdata") else int(v)
                 for k, v in m.groupdict().items()}
            if r["pc"] < TEST_BASE:
                continue
            recs.append(r)
            if tohost is not None and r["mw"] and r["maddr"] == tohost:
                break
    return tohost, recs


def load_spike(path, tohost):
    recs = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = SPIKE_RE.search(line)
            if not m:
                continue
            r = m.groupdict()
            pc = int(r["pc"], 16)
            if pc < TEST_BASE:
                continue
            rec = {
                "pc": pc,
                "instr": int(r["instr"], 16),
                "rd": int(r["rd"]) if r["rd"] is not None else None,
                "wdata": int(r["wdata"], 16) if r["wdata"] is not None else None,
                "maddr": int(r["maddr"], 16) if r["maddr"] is not None else None,
                "mdata": int(r["mdata"], 16) if r["mdata"] is not None else None,
            }
            recs.append(rec)
            if tohost is not None and rec["maddr"] == tohost:
                break
    return recs


def compare(spike, core):
    n = min(len(spike), len(core))
    for i in range(n):
        s, c = spike[i], core[i]
        if s["pc"] != c["pc"] or s["instr"] != c["instr"]:
            return i, f"PC/instr: spike {s['pc']:#x}/{s['instr']:#x} " \
                      f"core {c['pc']:#x}/{c['instr']:#x}"
        if s["rd"] is not None:
            if s["rd"] != c["rd"] or s["wdata"] != c["wdata"]:
                return i, f"x{s['rd']}={s['wdata']:#x} " \
                          f"core x{c['rd']}={c['wdata']:#x}"
        if s["maddr"] is not None:
            expected = s["mdata"]
            actual = c["mwdata"] if c["mw"] else c["mrdata"]
            if s["maddr"] != c["maddr"] or expected != actual:
                return i, f"mem {s['maddr']:#x}={expected:#x} " \
                          f"core {c['maddr']:#x}={actual:#x}"
    if len(spike) != len(core):
        return n, f"length: spike {len(spike)} core {len(core)}"
    return None, ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("trace")
    ap.add_argument("spike_log")
    args = ap.parse_args()
    tohost, core = load_trace(args.trace)
    spike = load_spike(args.spike_log, tohost)
    idx, why = compare(spike, core)
    if idx is None:
        print(f"TRACE_MATCH {len(core)} instructions")
        return 0
    print(f"TRACE_MISMATCH at {idx}: {why}")
    for j in range(max(0, idx - 3), min(len(spike), idx + 4)):
        print(f"  spike[{j}] pc={spike[j]['pc']:#x} instr={spike[j]['instr']:#x}")
    for j in range(max(0, idx - 3), min(len(core), idx + 4)):
        print(f"  core [{j}] pc={core[j]['pc']:#x} instr={core[j]['instr']:#x}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
