#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

BUILD=build/spike_smoke
mkdir -p "$BUILD"
rm -f "$BUILD/smoke.elf" "$BUILD/smoke.dis"

riscv64-elf-gcc \
  -march=rv64ima -mabi=lp64 \
  -nostdlib -nostartfiles -Wl,-Ttext-segment=0x80000000 \
  -o "$BUILD/smoke.elf" sw/tests/spike_smoke.S

riscv64-elf-objdump -d "$BUILD/smoke.elf" > "$BUILD/smoke.dis"
printf '== Disassembly ==\n'
cat "$BUILD/smoke.dis"

# Run with an instruction limit. This proves Spike executes the ELF even if a
# future toolchain changes the HTIF discovery rules. Any Spike diagnostic is a
# failure; Spike has returned 0 after a load error in the past.
printf '== Spike ==\n'
set +e
spike --isa=rv64ima --instructions=20 --log-commits \
  --log="$BUILD/spike.log" "$BUILD/smoke.elf" > "$BUILD/spike.out" 2>&1
spike_rc=$?
set -e
cat "$BUILD/spike.out"
if [ "$spike_rc" -ne 0 ] || grep -qiE 'exception|invalid|error' "$BUILD/spike.out"; then
  printf 'Spike smoke: FAIL (rc=%d)\n' "$spike_rc"
  exit 1
fi
if ! grep -q '800000e8' "$BUILD/spike.log"; then
  printf 'Spike smoke: FAIL (startup PC missing from commit log)\n'
  exit 1
fi
printf 'Spike smoke: PASS (execution reached the bare-metal start PC)\n'
