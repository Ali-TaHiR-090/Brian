#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

scripts/build_m1.sh >/dev/null
mkdir -p build/m1_hello

riscv64-elf-gcc -march=rv64ima -mabi=lp64 -nostdlib -nostartfiles \
  -T sw/tests/m1_link.ld \
  -o build/m1_hello/m1_hello.elf sw/tests/m1_hello.S

./build/obj_m1/m1_sim build/m1_hello/m1_hello.elf > build/m1_hello/run.log 2>&1

cat build/m1_hello/run.log
grep -Fq 'UART: Brian M1 hello\n' build/m1_hello/run.log
grep -Fq 'PASS: finisher' build/m1_hello/run.log
printf 'M1 hello: PASS\n'
