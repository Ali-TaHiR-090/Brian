#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build_m5.sh >/dev/null
scripts/build_xv6.sh

mkdir -p build/m5/xv6
M5_MAX_CYCLES="${M5_XV6_MAX_CYCLES:-100000000}" \
timeout "${M5_XV6_TIMEOUT:-900}" build/obj_m5_isa/m5_isa_sim \
  build/xv6/kernel/kernel --xv6 > build/m5/xv6/m5.log 2>&1
grep -Fq 'PASS: xv6 transcript' build/m5/xv6/m5.log
grep -Fq 'README' build/m5/xv6/m5.log
grep -Fq 'init: starting sh' build/m5/xv6/m5.log
cat build/m5/xv6/m5.log | tail -8
printf 'M5 xv6 shell + ls: PASS\n'
