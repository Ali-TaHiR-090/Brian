#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

CC="${RISCV_ELF_GCC:-riscv64-elf-gcc}"
BUILD=build/m3_tests
mkdir -p "$BUILD"
FLAGS=(-march=rv64ima_zicsr_zifencei -mabi=lp64 -mcmodel=medany
       -nostdlib -nostartfiles -fno-pic)

"$CC" "${FLAGS[@]}" -T sw/tests/m1_link.ld \
  -o "$BUILD/m3_mmu.elf" sw/m3/mmu_test.S >"$BUILD/m3_mmu.build.log" 2>&1
"$CC" "${FLAGS[@]}" -T sw/tests/m1_link.ld \
  -o "$BUILD/m3_atomic.elf" sw/m3/atomic_test.S >"$BUILD/m3_atomic.build.log" 2>&1
printf 'M3 directed ELFs built in %s\n' "$BUILD"
