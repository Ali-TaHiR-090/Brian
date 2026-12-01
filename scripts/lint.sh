#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

verilator --lint-only -Wall -Iinclude --top-module toy_top \
  include/core_pkg.sv \
  verif/models/mem_model.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/toy/toy_controller.sv \
  verif/toy/toy_top.sv

verilator --lint-only -Wall -Iinclude --top-module m1_soc \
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
  verif/soc/m1_soc.sv

verilator --lint-only -Wall -Iinclude --top-module clint_model \
  verif/models/clint_model.sv

verilator --lint-only -Wall -Iinclude --top-module plic_model \
  verif/models/plic_model.sv

verilator --lint-only -Wall -Iinclude --top-module m2_soc \
  include/core_pkg.sv \
  rtl/in_order/decoder.sv \
  rtl/in_order/alu.sv \
  rtl/in_order/regfile.sv \
  rtl/in_order/mdu.sv \
  rtl/in_order/fetch_unit.sv \
  rtl/csr/csr_m2.sv \
  rtl/pmp/pmp.sv \
  rtl/in_order/core_m2.sv \
  rtl/platform/boot_rom.sv \
  verif/models/mem_model_dual.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/models/clint_model.sv \
  verif/models/plic_model.sv \
  verif/soc/m2_soc.sv

verilator --lint-only -Wall -Iinclude --top-module m3_soc \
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
  verif/soc/m3_soc.sv

verilator --lint-only -Wall -Iinclude --top-module m4_soc \
  include/core_pkg.sv \
  rtl/in_order/decoder.sv \
  rtl/in_order/alu.sv \
  rtl/in_order/regfile.sv \
  rtl/in_order/fetch_unit_m3.sv \
  rtl/in_order/mdu.sv \
  rtl/csr/csr_m2.sv \
  rtl/pmp/pmp.sv \
  rtl/mmu/mmu.sv \
  rtl/in_order/core_m4.sv \
  rtl/platform/boot_rom.sv \
  verif/models/mem_model_dual.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/models/clint_model.sv \
  verif/models/plic_model.sv \
  verif/soc/m4_soc.sv

verilator --lint-only -Wall -Iinclude -Irtl/ooo --top-module m5_soc \
  include/core_pkg.sv \
  rtl/ooo/ooo_pkg.sv \
  rtl/ooo/fetch_unit_m5.sv \
  rtl/in_order/decoder.sv \
  rtl/in_order/alu.sv \
  rtl/in_order/mdu.sv \
  rtl/csr/csr_m2.sv \
  rtl/pmp/pmp.sv \
  rtl/mmu/mmu.sv \
  rtl/ooo/core_m5.sv \
  rtl/platform/boot_rom.sv \
  verif/models/mem_model_dual.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/models/clint_model.sv \
  verif/models/plic_model.sv \
  verif/soc/m5_soc.sv
