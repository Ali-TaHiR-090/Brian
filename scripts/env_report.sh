#!/usr/bin/env bash
set -u

cd "$(dirname "$0")/.."

printf '== Git ==\n'
git log -1 --oneline 2>/dev/null || true
git status --short --branch 2>/dev/null || true

printf '\n== Host ==\n'
uname -sm
sysctl -n hw.ncpu hw.memsize 2>/dev/null || true
df -h . | tail -1

printf '\n== Tools ==\n'
for t in verilator qemu-system-riscv64 dtc riscv64-elf-gcc spike limactl; do
  if command -v "$t" >/dev/null 2>&1; then
    printf '%-22s %s\n' "$t" "$(command -v "$t")"
  else
    printf '%-22s MISSING\n' "$t"
  fi
done

printf '\n== Versions ==\n'
verilator --version 2>&1 | head -1 || true
qemu-system-riscv64 --version 2>&1 | head -1 || true
dtc --version 2>&1 | head -1 || true
riscv64-elf-gcc --version 2>&1 | head -1 || true
spike --help 2>&1 | head -1 || true

printf '\n== Lima VM ==\n'
if command -v limactl >/dev/null 2>&1; then
  limactl list 2>/dev/null || true
  if limactl list 2>/dev/null | awk '$1=="brian" && $2=="Running" {found=1} END {exit !found}'; then
    limactl shell brian bash -lc 'printf "guest: "; uname -sm; printf "cpus: "; nproc; printf "toolchain: "; if [ -x "$HOME/toolchain/bin/riscv64-linux-musl-gcc" ]; then "$HOME/toolchain/bin/riscv64-linux-musl-gcc" --version | head -1; else echo MISSING; fi' 2>&1 || true
  fi
else
  printf 'limactl MISSING\n'
fi

printf '\n== Build output ==\n'
if [ -d build ]; then
  du -sh build 2>/dev/null || true
else
  printf 'build/ absent\n'
fi
