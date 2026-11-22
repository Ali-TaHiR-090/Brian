# 0003 — Three execution ports: two ALUs plus one LSU

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis P, architecture section 7.6, milestone M5

## Context

With 2-wide rename, at most two new instructions enter the backend per cycle,
but the issue queues can drain backlog at three per cycle. The port mix
determines integer throughput, memory issue, MUL/DIV placement, and result-bus
arbitration. The alternatives considered were 2, 3, and 4 ports.

## Decision

The OoO core has three issue ports:

- ALU0: integer ALU.
- ALU1: integer ALU plus the MUL/DIV unit attached to the same port.
- LSU: one memory/address-generation port.

There are three execute result buses (ALU0, ALU1/MUL/DIV, load) and one
commit-stage write port for CSR/AMO/LR results. ALU1 has priority on its
result bus; a completing MUL/DIV result is held in a one-entry register until a
free write cycle, and its tag is marked ready only when written. The MUL/DIV
unit has a shared accept/busy for the attached unit: a division blocks new
MUL/DIV issue, but ordinary ALU operations may still use ALU1. A ready but
resource-blocked MUL/DIV may be bypassed by younger ALU work.

## Alternatives considered

- **2 ports (one ALU/MUL/DIV + LSU):** Simplest issue and wakeup; integer
  throughput caps at one per cycle and can be blocked by a long division.
  Rejected as unrepresentative of a superscalar OoO machine.
- **4 ports (2 ALU + dedicated MUL/DIV + LSU):** Removes ALU1/MUL/DIV
  contention, but 2-wide rename rarely sustains four issues; it adds a read
  port, result bus, and wakeup fanout for a 2% instruction class. Rejected for
  v1; revisit at M5 only with measurements.
- **3 ports (chosen):** Balances sustained width, memory issue, and complexity.
  The shared result bus needs the documented hold policy.

## Consequences

- Positive: two integer results per cycle plus memory; MUL/DIV does not stop
  ordinary ALU work when its unit is busy.
- Negative: ALU1 result arbitration and a holding register; a long division
  blocks new MUL/DIV ops; one LSU port limits memory-level parallelism.
- Invariants/tests: only one write per result bus per cycle; a held result
  cannot wake a consumer early; a bypassed MUL/DIV remains in the IQ; ALU1
  selection respects the busy signal; commit-stage write port arbitration.
- Performance: no claim yet. M5 counters measure MUL/DIV stalls and result-bus
  holds.

## Evidence

Analytic DSE only. No RTL exists and no port contention has been simulated. The
choice is the user-settled default; M5 is the first measurement point.

## Revisit trigger

If M5 counters show MUL/DIV unit blocking or result-bus holds above 5% of
cycles, or if the ALU1 result path is the critical path, evaluate the 4-port
configuration with a new ADR.

## References

- DSE `docs/01-design-space-exploration.md`, axis P and section 4.1.
- Architecture `docs/02-architecture.md`, sections 7.5-7.6.
