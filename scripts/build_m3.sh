#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

rm -rf build/obj_m3
verilator --cc --exe --build -O2 -Iinclude --top-module m3_soc \
  --Mdir build/obj_m3 -o m3_sim \
  include/core_pkg.sv \
  rtl/in_order/decoder.sv \
  rtl/in_order/alu.sv \
  rtl/in_order/regfile.sv \
  rtl/in_order/fetch_unit_m3.sv \
  rtl/in_order/mdu.sv \
  rtl/csr/csr_m2.sv \
  rtl/pmp/pmp.sv \
  rtl/mmu/mmu.sv \
  rtl/in_order/core_m3.sv \
  rtl/platform/boot_rom.sv \
  verif/models/mem_model_dual.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/models/clint_model.sv \
  verif/models/plic_model.sv \
  verif/soc/m3_soc.sv \
  verif/soc/tb_m3.cpp
