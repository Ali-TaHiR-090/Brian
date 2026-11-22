SHELL := /bin/bash

VERILATOR ?= verilator
BUILD_DIR ?= build
TOP       := toy_top

SV_SRCS := \
	include/core_pkg.sv \
	verif/models/mem_model.sv \
	verif/models/uart_model.sv \
	verif/models/finisher_model.sv \
	verif/toy/toy_controller.sv \
	verif/toy/toy_top.sv

.PHONY: all lint test-unit test env-report bootstrap-check spike-smoke linux-toolchain-smoke m0-gate clean help

all: lint test-unit

lint:
	@scripts/lint.sh

test-unit:
	@scripts/run_unit.sh

test: lint test-unit

env-report:
	@scripts/env_report.sh

bootstrap-check:
	@scripts/bootstrap.sh --check

spike-smoke:
	@scripts/spike_smoke.sh

linux-toolchain-smoke:
	@scripts/linux_toolchain_smoke.sh

m0-gate: lint test-unit spike-smoke linux-toolchain-smoke bootstrap-check
	@printf 'M0 environment/code gates completed; review the M0 report.\n'

clean:
	rm -rf $(BUILD_DIR)

help:
	@printf '%s\n' \
		'make lint             Verilator lint (-Wall)' \
		'make test-unit        Build and run M0 model smoke test' \
		'make test             lint + test-unit' \
		'make env-report       Print tool and environment versions' \
		'make bootstrap-check  Fail if required M0 tools are unavailable' \
		'make spike-smoke      Compile/run a bare-metal ELF on Spike' \
		'make linux-toolchain-smoke  Build/run a static rv64ima/lp64 hello in the VM' \
		'make m0-gate          Run lint, smoke, Spike, VM toolchain, env checks' \
		'make clean            Remove generated build output'
