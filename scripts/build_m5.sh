#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

COMMON=(
  include/core_pkg.sv
  rtl/ooo/ooo_pkg.sv
  rtl/ooo/fetch_unit_m5.sv
  rtl/in_order/decoder.sv
  rtl/in_order/alu.sv
  rtl/in_order/mdu.sv
  rtl/csr/csr_m2.sv
  rtl/pmp/pmp.sv
  rtl/mmu/mmu.sv
  rtl/ooo/core_m5.sv
  rtl/platform/boot_rom.sv
  verif/models/mem_model_dual.sv
  verif/models/uart_model.sv
  verif/models/finisher_model.sv
  verif/models/clint_model.sv
  verif/models/plic_model.sv
  verif/soc/m5_soc.sv
)

rm -rf build/obj_m5_isa build/obj_m5_linux
verilator --cc --exe --build -O2 -Iinclude -Irtl/ooo --top-module m5_soc \
  --Mdir build/obj_m5_isa -o m5_isa_sim "${COMMON[@]}" \
  verif/soc/tb_m5_isa.cpp
verilator --cc --exe --build -O2 -Iinclude -Irtl/ooo --top-module m5_soc \
  --Mdir build/obj_m5_linux -o m5_linux_sim "${COMMON[@]}" \
  verif/soc/tb_m5_linux.cpp
