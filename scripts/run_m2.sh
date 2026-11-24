#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

if [ ! -x build/obj_m2/m2_sim ]; then
  scripts/build_m2.sh
fi
scripts/build_m2_tests.sh

BUILD=build/m2_tests
pass=0
fail=0
failed=""

run_test() {
  local name="$1"
  local expected_uart="$2"
  shift 2
  local out="$BUILD/$name.out"
  printf '%-8s ' "$name"
  if ! ./build/obj_m2/m2_sim "$BUILD/m2_$name.elf" "$@" >"$out" 2>&1; then
    echo CORE_FAIL
    fail=$((fail + 1))
    failed="$failed $name(core)"
    tail -3 "$out" | sed 's/^/    /'
    return
  fi
  if ! grep -Fq 'PASS: finisher' "$out"; then
    echo NO_PASS
    fail=$((fail + 1))
    failed="$failed $name(no-pass)"
    tail -3 "$out" | sed 's/^/    /'
    return
  fi
  if [ -n "$expected_uart" ] && ! grep -Fq "UART: $expected_uart" "$out"; then
    echo UART_MISMATCH
    fail=$((fail + 1))
    failed="$failed $name(uart)"
    tail -3 "$out" | sed 's/^/    /'
    return
  fi
  echo PASS
  pass=$((pass + 1))
}

run_test smoke "M2 S OK"
run_test priv ""
run_test timer "TTTTT"
run_test uart "A" --uart-rx=0x41 --uart-rx-cycle=10000
run_test sbi ""
run_test traps ""
run_test pmp ""

printf '\nM2 DIRECTED SUMMARY: pass=%d fail=%d\n' "$pass" "$fail"
if [ "$fail" -ne 0 ]; then
  printf 'FAILED:%s\n' "$failed"
  exit 1
fi
printf 'M2 directed suite: PASS\n'
