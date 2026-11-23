#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

rm -rf build/obj_m1
verilator --cc --exe --build -O2 -Iinclude --top-module m1_soc \
  --Mdir build/obj_m1 -o m1_sim \
  include/core_pkg.sv \
  rtl/in_order/decoder.sv \
  rtl/in_order/alu.sv \
  rtl/in_order/regfile.sv \
  rtl/in_order/csr_file.sv \
  rtl/in_order/fetch_unit.sv \
  rtl/in_order/core_m1.sv \
  rtl/platform/boot_rom.sv \
  verif/models/mem_model_dual.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/soc/m1_soc.sv \
  verif/soc/tb_m1.cpp
