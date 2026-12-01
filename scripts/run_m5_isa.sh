#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

RISCV_TESTS_DIR="${RISCV_TESTS_DIR:-$HOME/Miscellaneous/brian-tools/riscv-tests}"
SPIKE="${SPIKE:-spike}"
PINNED_TESTS=3df703cd52d5f0d8224e3c50bf03c6cb70efff98
PINNED_ENV=6de71edb142be36319e380ce782c3d1830c65d68
BUILD=build/m5/isa
SIM=build/obj_m5_isa/m5_isa_sim

if [ ! -e "$RISCV_TESTS_DIR/.git" ] || [ ! -e "$RISCV_TESTS_DIR/env/.git" ]; then
  printf 'Missing riscv-tests checkout at %s\n' "$RISCV_TESTS_DIR"
  exit 2
fi
actual_tests=$(git -C "$RISCV_TESTS_DIR" rev-parse HEAD)
actual_env=$(git -C "$RISCV_TESTS_DIR/env" rev-parse HEAD)
if [ "$actual_tests" != "$PINNED_TESTS" ] || [ "$actual_env" != "$PINNED_ENV" ]; then
  printf 'Pinned test revision mismatch.\n'
  printf '  riscv-tests: expected %s, got %s\n' "$PINNED_TESTS" "$actual_tests"
  printf '  env:         expected %s, got %s\n' "$PINNED_ENV" "$actual_env"
  exit 2
fi
command -v "$SPIKE" >/dev/null 2>&1 || { echo "Missing Spike: $SPIKE"; exit 2; }

scripts/build_m5.sh >/dev/null
mkdir -p "$BUILD"
rm -rf "$BUILD"/*
cp verif/isa/rv64ui_p_tests.txt "$BUILD/rv64ui_manifest.txt"
cp verif/isa/rv64um_p_tests.txt "$BUILD/rv64um_manifest.txt"
cp verif/isa/rv64ua_p_tests.txt "$BUILD/rv64ua_manifest.txt"
printf 'riscv-tests=%s\nenv=%s\n' "$actual_tests" "$actual_env" > "$BUILD/revisions.txt"

compile_test() {
  local suite="$1" name="$2" src="$3" elf="$4"
  riscv64-elf-gcc -march=rv64ima_zicsr_zifencei -mabi=lp64 \
    -static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles \
    -I"$RISCV_TESTS_DIR/env/p" -I"$RISCV_TESTS_DIR/isa/macros/scalar" \
    -T"$RISCV_TESTS_DIR/env/p/link.ld" "$src" -o "$elf" \
    >"$BUILD/$suite-$name.build.log" 2>&1
}

run_one() {
  local suite="$1" name="$2" src="$3" functional="${4:-0}"
  local elf="$BUILD/$suite-$name.elf"
  local trace="$BUILD/$suite-$name.trace"
  local spike_log="$BUILD/$suite-$name.spike.log"
  local out="$BUILD/$suite-$name.out"

  printf '%-16s ' "$name"
  if ! compile_test "$suite" "$name" "$src" "$elf"; then
    echo BUILD_FAIL
    tail -2 "$BUILD/$suite-$name.build.log" | sed 's/^/    /'
    return 1
  fi
  if ! "$SPIKE" --isa=rv64ima_zicsr_zifencei_zicclsm --log-commits \
      --log="$spike_log" "$elf" >"$BUILD/$suite-$name.spike.out" 2>&1; then
    echo SPIKE_FAIL
    return 1
  fi
  if ! timeout 60 "$SIM" "$elf" "$trace" >"$out" 2>&1; then
    echo CORE_FAIL
    tail -2 "$out" | sed 's/^/    /'
    return 1
  fi
  if [ "$functional" = "1" ]; then
    grep -Fq 'PASS' "$out" || { echo FUNCTIONAL_FAIL; tail -2 "$out"; return 1; }
    echo PASS_FUNCTIONAL
    return 0
  fi
  if ! python3 scripts/compare_trace.py "$trace" "$spike_log" \
      >"$BUILD/$suite-$name.diff" 2>&1; then
    echo DIFF_FAIL
    sed -n '1,6p' "$BUILD/$suite-$name.diff" | sed 's/^/    /'
    return 1
  fi
  echo PASS
}

pass=0
fail=0
failed=""

while IFS= read -r name; do
  [ -z "$name" ] && continue
  [ "$name" = ma_data ] && continue  # trap-only misaligned policy
  if run_one rv64ui "$name" "$RISCV_TESTS_DIR/isa/rv64ui/$name.S"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); failed="$failed $name"
  fi
done < verif/isa/rv64ui_p_tests.txt
printf 'RV64I subset: pass=%d fail=%d\n\n' "$pass" "$fail"
pass_i=$pass; fail_i=$fail; pass=0; fail=0

while IFS= read -r name; do
  [ -z "$name" ] && continue
  if run_one rv64um "$name" "$RISCV_TESTS_DIR/isa/rv64um/$name.S"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); failed="$failed $name"
  fi
done < verif/isa/rv64um_p_tests.txt
printf 'RV64M: pass=%d fail=%d\n\n' "$pass" "$fail"
pass_m=$pass; fail_m=$fail; pass=0; fail=0

while IFS= read -r name; do
  [ -z "$name" ] && continue
  fn=0
  [ "$name" = lrsc ] && fn=1
  if run_one rv64ua "$name" "$RISCV_TESTS_DIR/isa/rv64ua/$name.S" "$fn"; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1)); failed="$failed $name"
  fi
done < verif/isa/rv64ua_p_tests.txt
printf 'RV64A: pass=%d fail=%d\n' "$pass" "$fail"
pass_a=$pass; fail_a=$fail

printf '\nRecovery soak: '
riscv64-elf-gcc -march=rv64ima -mabi=lp64 -nostdlib -nostartfiles \
  -T sw/tests/m1_link.ld -o "$BUILD/m5_soak.elf" sw/tests/m5_soak.S \
  >"$BUILD/m5_soak.build.log" 2>&1
if timeout 120 "$SIM" "$BUILD/m5_soak.elf" >"$BUILD/m5_soak.out" 2>&1 &&
   grep -Fq 'PASS: finisher' "$BUILD/m5_soak.out" &&
   grep -Fq 'SOAK PASS' "$BUILD/m5_soak.out"; then
  echo PASS
  pass_i=$((pass_i + 1))
else
  echo FAIL
  tail -4 "$BUILD/m5_soak.out"
  fail_i=$((fail_i + 1)); failed="$failed soak"
fi

total_pass=$((pass_i + pass_m + pass_a))
total_fail=$((fail_i + fail_m + fail_a))
printf '\nM5 ISA SUMMARY: pass=%d fail=%d (ma_data excluded: trap-only policy)\n' "$total_pass" "$total_fail"
if [ "$total_fail" -ne 0 ]; then
  printf 'FAILED:%s\n' "$failed"
  exit 1
fi
printf 'M5 RV64I/RV64M/RV64A suites, Spike trace diffs, and recovery soak: PASS\n'
