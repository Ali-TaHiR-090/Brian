# In-order RV64I reference core (M1)

This is the M1 platform/reference core, not the final out-of-order core.

## Modules

| File | Purpose |
|---|---|
| `fetch_unit.sv` | PC, 8-byte-aligned block fetch, 8-instruction FIB, branch/fence redirect |
| `decoder.sv` | RV64I + Zicsr/Zifencei decode; MRET/SRET/ECALL/EBREAK for the p-test environment |
| `alu.sv` | 64-bit integer ALU, branch compares, `*W` word operations |
| `regfile.sv` | 32 x 64 register file; x0 hardwired |
| `csr_file.sv` | Minimal M-mode CSR storage and trap CSR writes; not the M2 implementation |
| `core_m1.sv` | 5-stage pipeline, forwarding, load-use stall, branch redirect, commit trace |

## Widths and timing

- Fetch: 2-wide per block, into an 8-entry FIB.
- Decode/execute/commit: 1-wide. This is the user-approved reference backend.
- Behavioral memory reads are same-cycle; writes are synchronous. This is not
  final memory timing.
- Branch resolution is in EX; younger fetch/decode is flushed.
- `FENCE.I` flushes fetch at WB after older stores complete; it is used by the
  self-modifying-code test.

## Invariants covered by ISA tests

- x0 never changes and writes to x0 are suppressed.
- No instruction commits after a trap/redirect flush.
- A load-use dependency stalls exactly long enough for WB/MEM forwarding.
- `tohost` is written only by the final store of a passing test (harness
  stops there).
- Fetch alignment works for aligned and 4-mod-8 redirect targets (exercised
  by the suite; a dedicated unit bench is M1 follow-up).

## Known limitations

- No privilege state, MMU, interrupts, PMP enforcement, A extension, or
  caches.
- The behavioral memory permits unaligned accesses; the final core policy
  remains the Q-06 trap-only decision unless changed by ADR.
- The minimal CSR/trap logic exists to run the p-tests, not as the M2
  privileged implementation.
- No module-level unit benches yet; the M1 report lists this as open.

## Tests

```text
make run-hello
make test-isa
make lint
```

See `docs/reports/m1/` and `verif/isa/README.md`.
