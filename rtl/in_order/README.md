# In-order reference cores (M1 and M2)

`core_m1` is the accepted M1 RV64I bring-up core. `core_m2` is the M2
privilege/interrupt reference core. Neither is the final out-of-order core.

## Modules

| File | Purpose |
|---|---|
| `fetch_unit.sv` | 2-wide, 8-byte-block fetch, 8-instruction FIB, redirect, fetch-fault reporting |
| `decoder.sv` | RV64IMA + Zicsr/Zifencei decode, including M extension and privileged system instructions |
| `alu.sv` | 64-bit integer ALU, branch compares, `*W` word operations |
| `mdu.sv` | RV64M multiply/divide, including divide-by-zero and signed-overflow cases |
| `regfile.sv` | 32 x 64 register file; x0 hardwired |
| `csr_file.sv` | M1 minimal M-mode CSR storage and trap CSR writes |
| `core_m1.sv` | M1 5-stage pipeline; M-mode-only bring-up reference |
| `core_m2.sv` | M2 5-stage pipeline with M/S/U, precise traps, interrupts, PMP, and RV64M |
| `../csr/csr_m2.sv` | M2 M/S CSR file, delegation, pending interrupts, `mret`/`sret`, PMP CSRs |
| `../pmp/pmp.sv` | Eight-entry PMP checker (TOR/NA4/NAPOT, M/S/U, lock) |

## Widths and timing

- Fetch: 2-wide per block, into an 8-entry FIB.
- Decode/execute/commit: 1-wide. This is the user-approved reference backend.
- Behavioral memory and device reads are same-cycle; writes are synchronous.
  This is not final memory timing.
- Branch resolution is in EX; younger fetch/decode is flushed. Branch/JAL/JALR
  instructions still commit and produce trace records.
- `FENCE.I` flushes fetch at WB after older stores complete; it is used by the
  self-modifying-code test.
- M2 interrupts are accepted at WB only when no younger memory request or
  CSR/system side effect is in MEM. The interrupted PC is the oldest
  unexecuted instruction. See ADR 0010.
- M2 fetch access faults are latched and taken after the pipeline drains.

## Invariants covered by tests

- x0 never changes and writes to x0 are suppressed.
- No instruction commits after a trap/redirect flush.
- A load-use dependency stalls exactly long enough for WB/MEM forwarding.
- `tohost` is written only by the final store of a passing test (harness
  stops there).
- M2: exceptions are precise; ECALL causes follow M/S/U privilege; delegation
  targets the correct handler; PMP allows/denies the tested ranges; timer STIP
  is visible in S; UART RX reaches the S handler through PLIC claim/complete.

## Known limitations

- M1 has no privilege state, MMU, interrupts, PMP enforcement, A extension, or
  caches.
- M2 adds privilege, traps, PMP, CLINT/PLIC interrupts, RV64M, and minimal SBI,
  but still has no MMU, A extension, caches, or final commit-stage system
  effects. It is the serialized reference path permitted by the milestone.
- M2 has same-cycle behavioral memory/device responses; there is no wait-state
  bus or speculative device access.
- M2 device loads/stores and CSR effects occur in EX/MEM, not at the final
  OoO commit stage; the final core must use ADR 0006.
- No module-level unit benches; the M1 report records the user waiver. M2 uses
  directed system tests and the RV64M Spike diff.

## Tests

```text
make run-hello
make test-isa
make test-m2
make test-um
make lint
```

See `docs/reports/m1/`, `docs/reports/m2/`, and `verif/isa/README.md`.
