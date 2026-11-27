#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build_m3.sh >/dev/null
scripts/build_m3_tests.sh
mkdir -p build/m3_tests
for t in m3_mmu m3_atomic; do
  printf '%-12s ' "$t"
  if ./build/obj_m3/m3_sim "build/m3_tests/$t.elf" >"build/m3_tests/$t.out" 2>&1 &&
     grep -Fq 'PASS: finisher' "build/m3_tests/$t.out"; then
    echo PASS
  else
    echo FAIL
    tail -5 "build/m3_tests/$t.out"
    exit 1
  fi
done

printf 'M3 directed MMU/atomic suite: PASS\n'
