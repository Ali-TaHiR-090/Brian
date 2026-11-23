#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

RISCV_TESTS_DIR="${RISCV_TESTS_DIR:-$HOME/Miscellaneous/brian-tools/riscv-tests}"
SPIKE="${SPIKE:-spike}"
PINNED_TESTS=3df703cd52d5f0d8224e3c50bf03c6cb70efff98
PINNED_ENV=6de71edb142be36319e380ce782c3d1830c65d68
MANIFEST=verif/isa/rv64ui_p_tests.txt

if [ ! -e "$RISCV_TESTS_DIR/.git" ] || [ ! -e "$RISCV_TESTS_DIR/env/.git" ]; then
  printf 'Missing riscv-tests checkout at %s\n' "$RISCV_TESTS_DIR"
  printf 'Fetch it outside this repository (shallow, Q-19):\n'
  printf '  git clone --depth 1 https://github.com/riscv-software-src/riscv-tests.git %s\n' "$RISCV_TESTS_DIR"
  printf '  git -C %s submodule update --init --depth 1\n' "$RISCV_TESTS_DIR"
  exit 2
fi

actual_tests=$(git -C "$RISCV_TESTS_DIR" rev-parse HEAD)
actual_env=$(git -C "$RISCV_TESTS_DIR/env" rev-parse HEAD)
if [ "$actual_tests" != "$PINNED_TESTS" ] || [ "$actual_env" != "$PINNED_ENV" ]; then
  printf 'Pinned test revision mismatch.\n'
  printf '  riscv-tests: expected %s, got %s\n' "$PINNED_TESTS" "$actual_tests"
  printf '  env:         expected %s, got %s\n' "$PINNED_ENV" "$actual_env"
  printf 'Set the checkout to the pinned revisions or update the manifest deliberately.\n'
  exit 2
fi

if ! command -v "$SPIKE" >/dev/null 2>&1; then
  printf 'Missing Spike: %s\n' "$SPIKE"
  exit 2
fi

scripts/build_m1.sh

BUILD=build/isa
mkdir -p "$BUILD"
rm -rf "$BUILD"/*
cp "$MANIFEST" "$BUILD/manifest.txt"
printf 'riscv-tests=%s\nenv=%s\n' "$actual_tests" "$actual_env" > "$BUILD/revisions.txt"

pass=0
fail=0
failed=""

while IFS= read -r test_name; do
  [ -z "$test_name" ] && continue
  elf="$BUILD/rv64ui-p-$test_name.elf"
  trace="$BUILD/rv64ui-p-$test_name.trace"
  spike_log="$BUILD/rv64ui-p-$test_name.spike.log"
  out="$BUILD/rv64ui-p-$test_name.out"

  printf '%-12s ' "$test_name"

  if ! riscv64-elf-gcc -march=rv64ima_zicsr_zifencei -mabi=lp64 \
      -static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles \
      -I"$RISCV_TESTS_DIR/env/p" -I"$RISCV_TESTS_DIR/isa/macros/scalar" \
      -T"$RISCV_TESTS_DIR/env/p/link.ld" \
      "$RISCV_TESTS_DIR/isa/rv64ui/$test_name.S" -o "$elf" \
      >"$BUILD/rv64ui-p-$test_name.build.log" 2>&1; then
    echo BUILD_FAIL
    fail=$((fail + 1))
    failed="$failed $test_name(build)"
    tail -2 "$BUILD/rv64ui-p-$test_name.build.log" | sed 's/^/    /'
    continue
  fi

  # zicclsm is enabled for Spike only: Spike's misaligned-access support is
  # gated on that extension, while our core's behavioral memory permits
  # misaligned accesses directly. No zicclsm instructions are executed.
  if ! "$SPIKE" --isa=rv64ima_zicsr_zifencei_zicclsm --log-commits \
      --log="$spike_log" "$elf" >"$BUILD/rv64ui-p-$test_name.spike.out" 2>&1; then
    echo SPIKE_FAIL
    fail=$((fail + 1))
    failed="$failed $test_name(spike)"
    tail -2 "$BUILD/rv64ui-p-$test_name.spike.out" | sed 's/^/    /'
    continue
  fi

  if ! ./build/obj_m1/m1_sim "$elf" "$trace" >"$out" 2>&1; then
    echo CORE_FAIL
    fail=$((fail + 1))
    failed="$failed $test_name(core)"
    tail -2 "$out" | sed 's/^/    /'
    continue
  fi

  if ! python3 scripts/compare_trace.py "$trace" "$spike_log" \
      >"$BUILD/rv64ui-p-$test_name.diff" 2>&1; then
    echo DIFF_FAIL
    fail=$((fail + 1))
    failed="$failed $test_name(diff)"
    sed -n '1,8p' "$BUILD/rv64ui-p-$test_name.diff" | sed 's/^/    /'
    continue
  fi

  echo PASS
  pass=$((pass + 1))
done < "$MANIFEST"

printf '\nISA SUMMARY: pass=%d fail=%d\n' "$pass" "$fail"
printf 'revisions: %s / %s\n' "$actual_tests" "$actual_env"
if [ "$fail" -ne 0 ]; then
  printf 'FAILED:%s\n' "$failed"
  exit 1
fi
printf 'ISA suite and Spike trace diff: PASS\n'
