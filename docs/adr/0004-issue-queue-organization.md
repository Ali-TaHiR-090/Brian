# 0004 — Unified integer queue plus a separate LSU queue

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis Q, architecture section 7.5, milestone M5

## Context

Issue queues hold decoded, renamed operations until they can issue. The
organization determines capacity sharing, wakeup/selection cost, memory
ordering, and how much debugging a student faces. Three credible options were
considered: one unified integer queue plus a separate LSU queue, per-pipe
queues, and one fully unified queue for all instruction types.

## Decision

- One unified integer issue queue (ALU + MUL/DIV), 16 entries.
- One separate LSU issue queue, 12 entries.
- Both are circular storage with age matrices. Entries are invalidated on
  issue, never shifted or collapsed.
- Ready state is a bitmap indexed by physical tag. IQ entries check their two
  operand ready bits; there is no ROB-wide tag CAM.
- The integer queue selects up to two operations: ALU0 and ALU1. The LSU queue
  selects one. Selection is oldest-ready with port/resource eligibility.
- Sizes are justified in ADR 0006.

## Alternatives considered

- **Per-pipe queues (ALU0, ALU1, LSU):** One consumer per queue simplifies
  selection, but capacity fragments; an idle ALU0 queue cannot hold work for
  ALU1, and dispatch must steer or steal. More queues and age comparisons for
  less effective capacity. Rejected for v1.
- **Fully unified queue for all types:** Best packing and latency hiding, but
  entries must carry memory payloads, three selectors scan one array, and mixed
  memory ordering is harder to debug. Rejected for v1; possible M6 comparison.
- **Shift/collapse queue:** Simple in a textbook but causes wide muxing and
  power/area cost on every issue. Rejected in favor of circular storage with an
  age matrix.

## Consequences

- Positive: all integer work shares one age-ordered pool, so a blocked divider
  does not starve ordinary ALU work; memory ordering has a dedicated queue.
- Negative: two age matrices and two full/empty checks; a load cannot occupy
  unused integer capacity. Queue-full backpressure is explicit.
- Invariants/tests: no issue of an invalid entry; no issue with an unready
  operand; age order is respected among eligible entries; an entry is
  invalidated exactly once; a wakeup sets exactly the intended ready bit; no
  shift on issue.
- Performance: analytic only until M5 occupancy counters.

## Evidence

No RTL and no simulation. Sizes and organization are the user-settled DSE
defaults; M5 counters validate the capacity split. The brief disallows copying
queue sizes from another core; the derivation is in ADR 0006.

## Revisit trigger

If M5 IQ-full or LSU-IQ-full stalls exceed 5% of cycles, or the selector is the
critical path, evaluate a fully unified queue or a resize with a new ADR.

## References

- DSE `docs/01-design-space-exploration.md`, axis Q and section 8.
- Architecture `docs/02-architecture.md`, section 7.5.
