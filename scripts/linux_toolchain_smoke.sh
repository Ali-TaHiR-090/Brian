#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v limactl >/dev/null 2>&1; then
  printf 'FAIL: limactl missing\n'
  exit 1
fi

limactl copy sw/tests/linux_hello.c brian:/tmp/brian_linux_hello.c >/dev/null

limactl shell brian bash -lc '
  set -euo pipefail
  CC="$HOME/toolchain/bin/riscv64-linux-musl-gcc"
  if [ ! -x "$CC" ]; then
    echo "FAIL: Linux rv64ima/lp64 toolchain missing at $CC"
    exit 1
  fi
  "$CC" -march=rv64ima -mabi=lp64 -static -O2 \
    -o /tmp/brian_linux_hello /tmp/brian_linux_hello.c
  echo "== file =="
  file /tmp/brian_linux_hello
  echo "== ELF header =="
  "$HOME/toolchain/bin/riscv64-linux-musl-readelf" -h /tmp/brian_linux_hello | sed -n "1,20p"
  echo "== ISA attributes =="
  "$HOME/toolchain/bin/riscv64-linux-musl-readelf" -A /tmp/brian_linux_hello | sed -n "1,10p"
  echo "== qemu-user =="
  qemu-riscv64-static /tmp/brian_linux_hello
'

printf 'Linux toolchain smoke: PASS\n'
