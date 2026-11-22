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
