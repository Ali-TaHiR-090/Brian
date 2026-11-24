#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p build/platform

rm -rf build/platform/obj_clint build/platform/obj_plic

verilator --cc --exe --build -O2 -Iinclude --top-module clint_model \
  --Mdir build/platform/obj_clint -o clint_test \
  verif/models/clint_model.sv verif/unit/tb_clint.cpp

verilator --cc --exe --build -O2 -Iinclude --top-module plic_model \
  --Mdir build/platform/obj_plic -o plic_test \
  verif/models/plic_model.sv verif/unit/tb_plic.cpp

./build/platform/obj_clint/clint_test | tee build/platform/clint.log
./build/platform/obj_plic/plic_test | tee build/platform/plic.log
printf 'M2 platform model tests: PASS\n'
