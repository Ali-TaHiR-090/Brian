# 0010 — M2 reference-core privilege and interrupt mechanics

- Status: Accepted for M2 implementation; M2 report review pending
- Date: 2026-11-24
- Owners: assistant (implementation and record), user (milestone direction)
- Related: ADRs 0005/0006, M2 report, `docs/03-milestones.md` M2,
  `rtl/in_order/core_m2.sv`, `rtl/csr/csr_m2.sv`, `rtl/pmp/pmp.sv`

## Context

M2 must add M/S/U privilege, precise exceptions, delegation, interrupts, PMP,
and a minimal SBI while keeping the accepted M1 regression green. The M1 core
is deliberately a small bring-up reference and does not model privilege. The
final out-of-order core must still use the ADR 0005/0006 recovery and
commit-stage system-effect policies; M2 is not a substitute for that design.

The behavioral platform has same-cycle RAM and device responses. The M2
pipeline therefore needs a simple, reviewable way to keep exceptions and
interrupts precise without introducing a wait-state bus or speculative system
effects.

## Decision

- Keep `core_m1` frozen as the M1 regression core. Add `core_m2` as the M2
  reference core, sharing the fetch, decoder, ALU, and register file but using
  `csr_m2`, `pmp`, and `mdu`.
- Detect instruction exceptions at EX: illegal instruction, CSR privilege,
  ECALL/EBREAK, misaligned instruction/data addresses, and PMP failures.
  Load/store response errors are detected at MEM. Fetch access errors are
  latched and taken when the pipeline is empty, so older instructions commit
  first.
- Accept interrupts only at a WB boundary when no younger memory request is in
  MEM, no younger CSR/system side effect is in MEM, and no exception is being
  taken. The interrupt PC is the oldest unexecuted instruction (pipeline
  register or fetch PC), not necessarily the committing instruction's `pc+4`.
  Younger instructions are flushed and replayed after `mret`/`sret`.
- Execute CSR reads/writes and `mret`/`sret` in EX in this one-wide reference
  core. CSR writes are suppressed on the cycle an older trap or an interrupt
  is taken. Pure CSR accesses do not flush younger instructions; the reference
  core is in-order and non-speculative. This is the serialized reference path
  permitted by the milestone; the OoO core will implement commit-stage system
  effects per ADR 0006.
- Implement eight PMP entries with TOR/NA4/NAPOT, M/S/U checks, and the lock
  bit. M-mode is unrestricted unless a locked matching entry denies access.
  Locked PMP config/address CSRs are sticky until reset.
- Use same-cycle memory/device responses in the M2 SoC. Device loads and
  stores execute in the MEM stage only after all older instructions; they are
  not speculative. The M2 PLIC claim read has its documented side effect at
  that request.
- Boot firmware installs an all-address PMP entry, delegates the S-visible
  exceptions and S interrupts, configures CLINT/PLIC/UART, and enters S-mode.
  The minimal SBI implements legacy BASE, TIME, IPI, SRST, and HSM calls. Timer
  delivery is MTIP to M firmware, STIP injection to the delegated S handler,
  and TIME reprogramming of `mtimecmp`; the S handler clears STIP through the
  TIME call.

## Alternatives considered

- **Evolve `core_m1` in place.** Rejected: it would put the accepted M1
  regression at risk and mix two different privilege contracts. Separate files
  keep both regressions independently runnable.
- **Take interrupts at the next instruction boundary using the committing
  instruction's `pc+4`.** Rejected: it is wrong when an older instruction
  commits while a younger branch/jump/mret has already redirected fetch. The
  M2 tests exposed this with timer delivery inside a trap handler.
- **Drain the whole pipeline before every interrupt.** Simpler, but it would
  stall on ordinary in-flight work and hide the precise-boundary logic. The
  chosen rule drains only memory/CSR system effects and uses the oldest
  unexecuted PC.
- **Add a wait-state bus and stall the core in MEM.** Deferred: it is more
  realistic, but the M2 behavioral models and milestone do not require it. M3
  memory/MMU work is the natural place to revisit bus timing.
- **Commit CSR and device effects at WB immediately.** Deferred to the OoO
  commit-stage design; the in-order reference may serialize them.

## Consequences

- Positive: M1 remains an independent 54/54 regression; M2 adds privilege and
  interrupts with explicit precision rules and reuses the existing decoder and
  ALU. PMP lock behavior is enforced.
- Negative: the M2 core is not the final machine. Interrupt acceptance can be
  delayed by younger CSR/memory/system instructions, and there are no wait
  states. The reference core has no MMU, atomics, or caches.
- Invariants: an exception never lets its own instruction or younger
  instructions commit; a fetch-fault trap waits for the pipeline to empty; an
  interrupt never overtakes an older instruction and never requires a younger
  side effect to be replayed; `mepc`/`sepc` point at the oldest unexecuted
  instruction.
- Tests before implementation is considered verified: directed mode/CSR/
  delegation, PMP allow/deny, timer/STIP, UART/PLIC claim-complete, SBI,
  exception-path, RV64M Spike diff, and the full M1 regression. These are in
  the M2 report.

## Evidence

`docs/reports/m2/README.md`, `directed.log`, `rv64um.log`, `m1-regression.log`,
`lint.log`, and the directed transcripts. The M2 report records the exact
commands and observed results.

## Revisit trigger

Revisit at M3 when Sv39, atomics, and real memory timing arrive; at M5 when
the OoO commit stage replaces the serialized CSR path; or immediately if a
directed test shows an interrupt/exception boundary violating the oldest-
unexecuted-instruction rule.

## References

- RISC-V Unprivileged ISA, Zicsr and Zifencei chapters.
- RISC-V Privileged Architecture, machine/supervisor CSRs, traps, PMP
  (TOR/NA4/NAPOT), and interrupt delegation.
- RISC-V SBI specification, legacy BASE/TIME/IPI/SRST/HSM calls.
- QEMU `virt` platform conventions for CLINT, PLIC, and 16550 UART.
- ADRs 0005 and 0006 for the eventual OoO recovery/system-effect policy.
