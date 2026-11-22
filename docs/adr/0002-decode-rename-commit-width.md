# 0002 — Decode, rename, and commit width are 2/2/2

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis W, architecture sections 7.2-7.8, milestone M5

## Context

Instruction fetch is fixed at 2-wide by the user (ADR 0001). In this design,
decode, rename, and commit cannot exceed fetch width, so the real choice is
1-wide versus 2-wide throughout. The brief makes 2-wide the baseline; the user
settled the default at M0. The in-order reference core has a separate, simpler
1-wide backend (ADR 0001 and Q-11), but the final OoO core must use the chosen
width.

## Decision

The final OoO core decodes, renames, and commits up to two instructions per
cycle. Fetch supplies up to two. Rename allocates up to two ROB entries, two
physical tags, two free-list entries, and up to two issue-queue slots in an
all-or-nothing bundle. Commit retires up to two in order. If both instructions
cannot be accepted, neither advances. A 2-wide-rename/1-wide-commit hybrid is
not the final configuration.

## Alternatives considered

- **1/1/1:** Simplest control, one write port per structure, fewer invariants.
  It discards half of the fixed fetch bandwidth and caps sustained integer IPC
  near one, which makes the OoO work less useful. Rejected for the final core.
- **2/2/1 hybrid:** Rename two, commit one. Simpler commit and store ordering,
  but the ROB drains more slowly and the extra rename width mostly buys queue
  occupancy. Kept only as a documented fallback if two-lane commit becomes the
  dominant bug source.
- **Wider than 2:** Forbidden by the fixed fetch constraint and out of scope.

## Consequences

- Two rename lanes need same-cycle dependency bypass, two free-list pops, two
  ROB writes, and arbitration for two integer issue slots.
- Two commit lanes must handle an exception in either slot without committing
  younger instructions; an exception stops the bundle at the faulting entry.
- All-or-nothing allocation adds a small throughput loss under queue pressure
  but removes partial-bundle corner cases.
- Invariants: no partial bundle commit, no duplicate allocation, commit in
  order, at most one redirect winner per cycle.
- Tests: two-wide dispatch/commit unit cases, a one-instruction bundle at ROB
  pressure, exceptions in slot 0 and slot 1, and trace comparison at M5.

## Evidence

The fetch constraint is from the brief and ADR 0001. The width comparison is
analytic; no RTL exists and no IPC has been measured. M5 will report actual IPC
and queue pressure before any width change.

## Revisit trigger

If M5 commit-stage congestion or recovery bugs trace to two-lane commit,
evaluate the 2/2/1 hybrid with a new ADR. The 2-wide fetch itself cannot change.

## References

- Project brief, sections 4 and 5.
- DSE `docs/01-design-space-exploration.md`, axis W.
- Architecture `docs/02-architecture.md`, sections 7.2-7.8.
