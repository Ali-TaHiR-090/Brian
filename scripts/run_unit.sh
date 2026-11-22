#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

mkdir -p build
rm -rf build/obj_toy

verilator --cc --exe --build -O2 -Iinclude --top-module toy_top \
  --Mdir build/obj_toy -o toy_sim \
  include/core_pkg.sv \
  verif/models/mem_model.sv \
  verif/models/uart_model.sv \
  verif/models/finisher_model.sv \
  verif/toy/toy_controller.sv \
  verif/toy/toy_top.sv \
  verif/toy/tb_toy.cpp

./build/obj_toy/toy_sim
