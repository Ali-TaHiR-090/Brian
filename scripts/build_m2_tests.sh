#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

CC="${RISCV_ELF_GCC:-riscv64-elf-gcc}"
BUILD=build/m2_tests
mkdir -p "$BUILD"

FLAGS=(
  -march=rv64ima_zicsr_zifencei
  -mabi=lp64
  -mcmodel=medany
  -nostdlib
  -nostartfiles
  -fno-pic
)

for p in smoke priv timer uart sbi traps; do
  "$CC" "${FLAGS[@]}" -T sw/m2/link.ld \
    -o "$BUILD/m2_$p.elf" sw/m2/firmware.S "sw/m2/payload_$p.S" \
    >"$BUILD/m2_$p.build.log" 2>&1
done

"$CC" "${FLAGS[@]}" -T sw/tests/m1_link.ld \
  -o "$BUILD/m2_pmp.elf" sw/m2/pmp_m.S >"$BUILD/m2_pmp.build.log" 2>&1

cat >"$BUILD/manifest.txt" <<'EOF'
smoke
priv
timer
uart
sbi
traps
pmp
EOF
printf 'M2 directed ELFs built in %s\n' "$BUILD"
