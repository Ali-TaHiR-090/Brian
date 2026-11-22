#!/usr/bin/env bash
set -u

print_help() {
  printf '%s\n' "Usage: scripts/bootstrap.sh --check" \
    "Checks the M0 tool environment. Network installs are not performed."
}

check_cmd() {
  local name="$1"
  if command -v "$name" >/dev/null 2>&1; then
    printf 'OK      %-22s %s\n' "$name" "$(command -v "$name")"
  else
    printf 'MISSING %-22s\n' "$name"
    missing=$((missing + 1))
  fi
}

if [ "${1:-}" != "--check" ]; then
  print_help
  exit 2
fi

missing=0

printf '== Host tools ==\n'
check_cmd verilator
check_cmd qemu-system-riscv64
check_cmd dtc
check_cmd riscv64-elf-gcc
check_cmd spike
check_cmd limactl
check_cmd make
check_cmd git
check_cmd python3

printf '\n== Lima VM ==\n'
if command -v limactl >/dev/null 2>&1; then
  if limactl list 2>/dev/null | awk '$1=="brian" && $2=="Running" {found=1} END {exit !found}'; then
    printf 'OK      Lima VM brian is running\n'
    if limactl shell brian bash -lc 'test -x "$HOME/toolchain/bin/riscv64-linux-musl-gcc"' 2>/dev/null; then
      printf 'OK      Linux rv64ima/lp64 musl toolchain present\n'
    else
      printf 'MISSING Linux rv64ima/lp64 musl toolchain in VM\n'
      missing=$((missing + 1))
    fi
  else
    printf 'MISSING Lima VM brian is not running\n'
    missing=$((missing + 1))
  fi
else
  printf 'SKIP    cannot check VM toolchain without limactl\n'
fi

printf '\n'
if [ "$missing" -ne 0 ]; then
  printf 'Environment incomplete: %d missing item(s).\n' "$missing"
  exit 1
fi

printf 'Environment check passed for the checked M0 prerequisites.\n'
printf 'This does not claim any RTL or simulation result.\n'
