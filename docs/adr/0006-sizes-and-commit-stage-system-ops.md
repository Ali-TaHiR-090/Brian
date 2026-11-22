# 0006 — Window/queue sizes and commit-stage system operations

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axes S and F, architecture sections 6.2, 7.9, 7.13, milestone M5

## Context

The pipeline needs concrete capacities and a policy for instructions whose
architectural effects cannot be speculative: CSRs, AMOs, LR/SC, fences, MMIO
loads, and system instructions. The user accepted the DSE defaults. No RTL or
performance measurement exists; the sizes are analytic.

## Decision: sizes

| Structure | Size | Derivation |
|---|---:|---|
| Fetch buffer | 8 instructions | Four cycles of 2-wide decode; one 32-byte line |
| Integer IQ | 16 entries | ~2 x fetch refill (8 cycles) x int dispatch (~1.04/cycle), rounded |
| LSU IQ | 12 entries | ~2 x refill x memory dispatch (~0.6/cycle), rounded |
| ROB | 96 entries | 12-cycle load latency / 22% load mix = 55 minimum; 96 gives 1.75x |
| Physical registers | 160 tags | 96 in-flight destinations + 32 architectural + 32 margin |
| Free list | 128 entries | 160 - 32 initial architectural mappings |
| Sequence/tag width | 8 bits | 96 live entries < 128 (half of 256) |
| Load queue | 24 entries | 96 x 22% = 21.1, plus ~3 margin |
| Store queue | 16 entries | 96 x 8% = 7.7, plus burst margin |

Assumptions: 12-cycle load-to-use latency (capped at 16 for v1), 22% loads, 8%
stores, 18% branches, 2% MUL/DIV, 2-wide dispatch. A larger memory latency or
sustained queue-full stalls trigger a resize ADR. Sizes 64/128 and 128/192 were
the comparison points; 96/160 is the chosen middle.

## Decision: commit-stage system operations

These are real decoded instructions with ROB entries; no fake instructions are
injected and the machine is not drained for every CSR.

- CSR reads/writes, AMO/LR/SC, `fence`, `fence.i`, `sfence.vma`, MMIO (device)
  loads, `ecall`/`ebreak`, and `mret`/`sret` perform their architectural effect
  when they reach the commit head, in order.
- Younger ALU work and independent RAM accesses may execute speculatively, but
  their effects cannot commit past the system operation.
- Device loads are non-speculative because UART/PLIC reads have side effects.
  A fixed PMA classifies RAM as normal/executable and MMIO as device/
  non-executable.
- Pure CSR accesses do not flush younger instructions. Control CSRs that change
  the meaning of already-executed work (`satp`, `mstatus`/`sstatus` for
  privilege/SUM/MXR, PMP configuration, `menvcfg` as applicable) and
  `sfence.vma`/`fence.i` flush younger instructions after commit.
- AMOs and LR/SC perform their memory effect at commit to avoid speculative
  writes/reservations; older stores are visible first. `LR` sets the
  reservation at commit; `SC` checks it at commit; any committed store or trap
  clears it. Spurious SC failure is permitted.
- `fence` waits for older stores to be visible and blocks younger memory issue;
  non-memory work continues. `fence.i` drains stores, flushes fetch/I-cache, and
  flushes younger instructions.

## Alternatives considered

- **Fully speculative CSR/atomic execution:** Better potential throughput but
  requires renamed CSR state, validation, and atomic side-effect management.
  Rejected for v1 learnability and risk; possible M6+ work.
- **Drain the machine or inject helper instructions for each system op:** The
  brief forbids the latter, and the former is excessive. Rejected.
- **Snapshot every CSR write:** Higher area and complexity with no benefit for
  a single-hart academic core.
- **Smaller/larger ROB and queues:** 64/128 has almost no margin at 12-cycle
  memory; 128/192 adds undo walk and PRF cost before measurements justify it.

## Consequences

- Positive: concrete capacities with a documented derivation; no fake
  instructions; MMIO and atomics cannot fire speculatively.
- Negative: commit stalls on every system op; device loads/atomics serialize
  at commit; control-CSR writes flush younger work. This cost is measured at
  M5 and can be optimized later.
- Invariants/tests: no device load before commit; no AMO/CSR effect from a
  squashed instruction; no younger commit past a head system op; trap from a
  CSR/atomic is precise; PMA denies fetch/load from device ranges; tag/free
  list counts remain conserved.
- M5 acceptance includes a trace match and Linux/xv6 boot with this policy.

## Evidence

Analytic sizing and the user's Q-05 default. No simulation exists. The 1.2x
OoO IPC target and all queue occupancy figures are unmeasured.

## Revisit trigger

- M5 queue-full stalls >5%: resize with a new ADR.
- Load latency cannot be held at <=16 cycles: revisit ROB/PRF.
- System-op commit stalls dominate: evaluate more speculative CSR/atomic
  handling with a new ADR.
- A simpler documented policy proves sufficient: do not add complexity.

## References

- DSE `docs/01-design-space-exploration.md`, sections 7-8.
- Architecture `docs/02-architecture.md`, sections 6.2, 7.9, 7.13.
