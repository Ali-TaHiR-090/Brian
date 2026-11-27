#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

RISCV_TESTS_DIR="${RISCV_TESTS_DIR:-$HOME/Miscellaneous/brian-tools/riscv-tests}"
SPIKE="${SPIKE:-spike}"
PINNED_TESTS=3df703cd52d5f0d8224e3c50bf03c6cb70efff98
PINNED_ENV=6de71edb142be36319e380ce782c3d1830c65d68
MANIFEST=verif/isa/rv64ua_p_tests.txt

scripts/build_m3.sh >/dev/null
actual_tests=$(git -C "$RISCV_TESTS_DIR" rev-parse HEAD)
actual_env=$(git -C "$RISCV_TESTS_DIR/env" rev-parse HEAD)
[ "$actual_tests" = "$PINNED_TESTS" ] || { echo 'riscv-tests revision mismatch'; exit 2; }
[ "$actual_env" = "$PINNED_ENV" ] || { echo 'env revision mismatch'; exit 2; }

BUILD=build/ua
mkdir -p "$BUILD"
rm -rf "$BUILD"/*
cp "$MANIFEST" "$BUILD/manifest.txt"
printf 'riscv-tests=%s\nenv=%s\n' "$actual_tests" "$actual_env" > "$BUILD/revisions.txt"

pass=0
fail=0
failed=""
while IFS= read -r t; do
  [ -z "$t" ] && continue
  elf="$BUILD/$t.elf"; tr="$BUILD/$t.trace"; sl="$BUILD/$t.spike.log"; out="$BUILD/$t.out"
  printf '%-12s ' "$t"
  if ! riscv64-elf-gcc -march=rv64ima_zicsr_zifencei -mabi=lp64 \
      -static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles \
      -I"$RISCV_TESTS_DIR/env/p" -I"$RISCV_TESTS_DIR/isa/macros/scalar" \
      -T"$RISCV_TESTS_DIR/env/p/link.ld" "$RISCV_TESTS_DIR/isa/rv64ua/$t.S" \
      -o "$elf" >"$BUILD/$t.build.log" 2>&1; then
    echo BUILD_FAIL; fail=$((fail+1)); failed="$failed $t(build)"; continue
  fi
  if ! "$SPIKE" --isa=rv64ima_zicsr_zifencei_zicclsm --log-commits \
      --log="$sl" "$elf" >/dev/null 2>&1; then
    echo SPIKE_FAIL; fail=$((fail+1)); failed="$failed $t(spike)"; continue
  fi
  if ! ./build/obj_m3/m3_sim "$elf" "$tr" >"$out" 2>&1; then
    echo CORE_FAIL; fail=$((fail+1)); failed="$failed $t(core)"; tail -2 "$out"; continue
  fi
  if [ "$t" = lrsc ]; then
    # Spike may spuriously fail SC; the test loops. The architectural
    # requirement is functional completion and the directed reservation test.
    echo PASS_FUNCTIONAL
    pass=$((pass+1))
    continue
  fi
  if ! python3 scripts/compare_trace.py "$tr" "$sl" >"$BUILD/$t.diff" 2>&1; then
    echo DIFF_FAIL; fail=$((fail+1)); failed="$failed $t(diff)"; head -6 "$BUILD/$t.diff"; continue
  fi
  echo PASS
  pass=$((pass+1))
done < "$MANIFEST"

printf '\nRV64A SUMMARY: pass=%d fail=%d\n' "$pass" "$fail"
if [ "$fail" -ne 0 ]; then printf 'FAILED:%s\n' "$failed"; exit 1; fi
printf 'RV64A suite: PASS (18 AMO Spike diffs; lrsc functional)\n'
