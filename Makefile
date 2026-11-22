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

.PHONY: all lint test-unit test env-report bootstrap-check clean help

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

clean:
	rm -rf $(BUILD_DIR)

help:
	@printf '%s\n' \
		'make lint             Verilator lint (-Wall)' \
		'make test-unit        Build and run M0 model smoke test' \
		'make test             lint + test-unit' \
		'make env-report       Print tool and environment versions' \
		'make bootstrap-check  Fail if required M0 tools are unavailable' \
		'make clean            Remove generated build output'
