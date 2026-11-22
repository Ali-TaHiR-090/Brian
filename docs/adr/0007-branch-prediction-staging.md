# 0007 — No branch prediction through M5; small predictor in M6

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis B, architecture section 7.3, milestones M5-M6

## Context

Without prediction, every taken conditional branch, JAL, and JALR redirects
when it resolves. That is expected to limit M5 IPC and stress recovery. The
brief says to add a small BTB, 2-bit BHT, and RAS after the first Linux boot;
predictor complexity must not block OS bring-up. The user accepted the staged
default.

## Decision

- M0-M5: no dynamic predictor. Static policy is not-taken; every taken control
  transfer redirects. Branch resolution is in execute; the target is known
  there.
- M5 measures redirect rate, undo depth, recovery cycles, and IPC.
- M6 evaluates a small BTB, 2-bit BHT, and return-address stack. BTB/BHT/RAS
  sizes and RAS speculative-depth recovery are chosen at M6 based on
  measurements, not copied from another core.
- No predictor is allowed to be required for correctness or for the first
  Linux boot.

## Alternatives considered

- **Decode-time backward-taken heuristic:** Cheap direction rule, no target
  cache; JALR still redirects. Could be an intermediate only if M5 performance
  is unusable; adds a direction rule without solving targets. Deferred.
- **BTB/BHT/RAS before M5:** Would improve performance but adds speculative
  target state, training/squash rules, and RAS recovery to the most bug-prone
  phase. Rejected; correctness first.
- **No predictor forever:** Simplest, but leaves obvious control-flow cost.
  Rejected for the final performance milestone, not for v1 correctness.

## Consequences

- Positive: front end and recovery are simple through the first Linux boot;
  recovery tests are not entangled with predictor state.
- Negative: expected high redirect rate and poor IPC; recovery stress is high;
  M5's IPC target may be hard to reach without pulling prediction forward.
- Invariants/tests: redirect target is correct per instruction; only the oldest
  resolving control transfer wins; no stale fetch after a redirect; JAL/JALR
  and conditional branches all resolve before commit.
- M6 tests: predictor state recovery after mispredicts, traps, and returns;
  BTB/BHT/RAS enabled/disabled A/B runs on the pinned benchmarks.

## Evidence

No predictor measurements exist. The decision is sequencing, based on the
brief and the user's Q-07/Q-08 defaults. M5 IPC and redirect counters are the
first evidence.

## Revisit trigger

If M5 performance is unusably slow but correctness is stable, pull a predictor
forward with a new ADR that names the exact structure and tests. If M6
prediction does not improve the agreed metric, disable it and document.

## References

- DSE `docs/01-design-space-exploration.md`, axis B.
- Architecture `docs/02-architecture.md`, section 7.3.
- Milestones `docs/03-milestones.md`, M5-M6.
