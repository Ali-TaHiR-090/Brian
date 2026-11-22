# M0 toy smoke harness

This directory proves the simulation harness and the behavioral models. It is
**not a CPU, not a pipeline, and not a template for the core**. M0 explicitly
forbids pipeline RTL.

- `toy_top.sv`: address decode and model wiring, plus pass/done/UART outputs.
- `toy_controller.sv`: a small ordered FSM that writes and reads RAM, tests a
  byte-mask write, emits `M0 hello\n` through the UART model, and writes the
  finisher pass value.
- `tb_toy.cpp`: Verilator C++ harness. It resets the toy, clocks it, captures
  UART bytes, checks `done`, `pass`, and the exact transcript, and exits
  nonzero on failure.

## Test

```text
make lint
make test-unit
```

Expected output includes:

```text
M0 UART transcript: M0 hello\n
PASS: M0 toy smoke (memory, UART, finisher)
```

## Invariants

- The controller never issues a new request before the previous response.
- The address stays stable through the response cycle for the response mux.
- The harness has a fixed cycle limit; a timeout is a failure, not a pass.
- The toy has no instruction fetch, decode, rename, execute, or commit logic.
