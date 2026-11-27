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

.PHONY: all lint test-unit test env-report bootstrap-check spike-smoke linux-toolchain-smoke m0-gate m1-sim run-hello test-isa spike-diff test-platform m2-sim test-m2 test-um test-m2-all m3-sim test-m3 test-xv6 test-m3-all clean help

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

m1-sim:
	@scripts/build_m1.sh

run-hello:
	@scripts/run_hello.sh

test-isa: m1-sim
	@scripts/run_isa.sh

spike-diff: test-isa
	@printf 'Spike diff completed by test-isa.\n'

test-platform:
	@scripts/test_platform.sh

m2-sim:
	@scripts/build_m2.sh

test-m2: m2-sim
	@scripts/run_m2.sh

test-um: m2-sim
	@scripts/run_um.sh

test-m2-all: lint test-unit test-platform test-isa test-m2 test-um
	@printf 'M2 directed, platform, RV64M, and M1 regression gates completed.\n'

m3-sim:
	@scripts/build_m3.sh

test-m3: m3-sim
	@scripts/run_m3.sh
	@scripts/run_m3_ui.sh
	@scripts/run_ua.sh

test-xv6: m3-sim
	@scripts/run_xv6.sh

test-m3-all: lint test-unit test-platform test-isa test-m2 test-um test-m3 test-xv6
	@printf 'M3 MMU/atomic/fence/xv6 gates and prior regressions completed.\n'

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
		'make m1-sim           Build the M1 in-order simulator' \
		'make run-hello        Build/run the M1 UART hello' \
		'make test-isa         Build/run RV64I tests and Spike trace diff' \
		'make spike-diff       Alias for test-isa' \
		'make test-platform    M2 CLINT/PLIC model smoke tests' \
		'make m2-sim           Build the M2 privilege/interrupt simulator' \
		'make test-m2          Build/run M2 directed privilege/PMP/timer/UART/SBI tests' \
		'make test-um          Run RV64M tests with Spike trace diff' \
		'make test-m2-all      lint + unit + platform + M1 + directed + RV64M gates' \
		'make m3-sim           Build the M3 Sv39/atomic simulator' \
		'make test-m3          M3 MMU, atomics, RV64A, and RV64I subset' \
		'make test-xv6         Build/boot xv6 and compare ls with QEMU' \
		'make test-m3-all      lint + prior regressions + M3 + xv6 gates' \
		'make clean            Remove generated build output'
