#!/usr/bin/env python3
"""Compare the file listing produced by xv6 under QEMU and Brian.

The two kernels are built with different ISA/toolchain flags, so inode sizes
differ. The normalized comparison checks the exercised command's file names
and order.
"""
import re
import sys

ENTRY = re.compile(r"^(\.|\.\.|[A-Za-z0-9_.-]+)\s+\d+\s+\d+\s+\d+$")


def names(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read().replace("\\n", "\n").replace("\\r", "")
    out = []
    for line in text.splitlines():
        line = line.strip()
        if line.startswith("$ "):
            line = line[2:].strip()
        if ENTRY.match(line):
            out.append(line.split()[0])
    return out


def main():
    if len(sys.argv) != 3:
        print("usage: compare_xv6.py <brian.log> <qemu.log>", file=sys.stderr)
        return 2
    brian = names(sys.argv[1])
    qemu = names(sys.argv[2])
    if brian != qemu:
        print("XV6 LISTING MISMATCH")
        print("brian:", " ".join(brian))
        print("qemu :", " ".join(qemu))
        return 1
    print(f"XV6 LISTING MATCH ({len(brian)} entries)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
