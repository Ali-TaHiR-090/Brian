# In-order reference cores (M1-M4)

`core_m1` is the accepted M1 RV64I bring-up core. `core_m2` is the accepted M2
privilege/interrupt reference core. `core_m3` adds Sv39, TLB, atomics, fences,
and xv6 for the accepted M3 reference. `core_m4` adds the Linux-required CSR
immediate decode and address-specific global TLB invalidation while preserving
the M3 core behavior. None is the final out-of-order core.

## Modules

| File | Purpose |
|---|---|
| `fetch_unit.sv` | M1/M2 2-wide fetch, FIB, redirect, fetch-fault reporting |
| `fetch_unit_m3.sv` | M3 virtual-PC fetch through translated physical blocks |
| `decoder.sv` | RV64IMA + Zicsr/Zifencei decode, including M extension and privileged system instructions |
| `alu.sv` | 64-bit integer ALU, branch compares, `*W` word operations |
| `mdu.sv` | RV64M multiply/divide, including divide-by-zero and signed-overflow cases |
| `regfile.sv` | 32 x 64 register file; x0 hardwired |
| `csr_file.sv` | M1 minimal M-mode CSR storage and trap CSR writes |
| `core_m1.sv` | M1 5-stage pipeline; M-mode-only bring-up reference |
| `core_m2.sv` | M2 5-stage pipeline with M/S/U, precise traps, interrupts, PMP, and RV64M |
| `core_m3.sv` | M3 M2-compatible pipeline with Sv39, atomics, and fences |
| `core_m4.sv` | M4 in-order reference: M3 pipeline with CSR-immediate decode and Linux fixmap TLB flush |
| `../csr/csr_m2.sv` | M2 M/S CSR file, delegation, pending interrupts, `mret`/`sret`, PMP CSRs |
| `../pmp/pmp.sv` | Eight-entry PMP checker (TOR/NA4/NAPOT, M/S/U, lock) |
| `../mmu/mmu.sv` | Sv39 walker/TLB, A/D, SUM/MXR, PMP-checked walks; M4-only global-flush parameter |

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
- M3 adds Sv39/PTW/TLB, A extension, fences, and an atomic port. The walker/TLB
  are functional reference mechanisms, not final memory timing; no caches or
  OoO backend yet.
- M4 adds `core_m4`: the M3 pipeline plus CSR-immediate decode and
  address-specific global TLB invalidation for Linux fixmap. The M3 core keeps
  its accepted behavior; see ADR 0012. M4 also adds the 16550 THRE interrupt
  model path and the Linux platform in `sw/m4/`.
- M3 xv6 uses documented simulation-platform patches (16 MiB, ramdisk, polled
  UART, skipped junk fill); QEMU control uses stock xv6.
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
make test-m3
make test-xv6
make test-m4
make test-linux
make lint
```

See `docs/reports/m1/`, `docs/reports/m2/`, `docs/reports/m3/`, `docs/reports/m4/`, and `verif/isa/README.md`.
