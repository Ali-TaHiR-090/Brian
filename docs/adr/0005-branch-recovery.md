# 0005 — ROB-resident undo log with branch checkpoint pointers

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis R, architecture section 7.4, milestone M5

## Context

A branch mispredict must restore the speculative register map and the free
list, not just flush younger instructions. The brief prefers a history
buffer/undo log with checkpoint pointers and warns against snapshotting the
full RAT and free bitmap for every branch. Alternatives considered were a
separate history buffer, RAT/free-list snapshots, and ROB replay.

## Decision

Each destination-bearing ROB entry stores its architectural destination
number, the previous physical tag, and a has-destination bit. This is the undo
log; there is no separate history array. A branch's checkpoint is its own ROB
index. Any branch in the ROB can be a recovery point.

On a mispredict, a small FSM stops rename/dispatch, flushes younger fetch and
queue entries, walks ROB entries younger than the branch from youngest to
oldest at up to two per cycle, restores the speculative RAT, pushes each
allocated tag back onto the free-list head in reverse order, and clears stale
ready state. Load responses for invalidated entries are discarded. Then fetch
redirects to the correct target.

An unresolved branch may not commit; commit stalls at the head until it
resolves. Commits are in order, so once a branch commits no older branch can
still mispredict.

## Alternatives considered

- **Separate history buffer/log:** Same metadata in a second circular array.
  It duplicates storage and pointers; the log and ROB can drift, adding an
  invariant with no reduction in recovery complexity. Rejected.
- **RAT + free-list snapshots per branch:** A 32 x 8-bit RAT snapshot is cheap,
  but the free list is not. A FIFO's head/tail cannot restore tags allocated
  after the branch. A full 160-bit bitmap per checkpoint changes the allocator
  to a priority-encoder scan and costs about 1.7 kbit for four checkpoints,
  plus wide muxing and overflow logic. Rejected; the brief discourages it.
- **ROB replay/re-rename:** Flush younger, walk surviving entries forward to
  rebuild the map and allocator. Narrower ROB, but longer recovery and a more
  complex allocator reset. Kept as a fallback if undo metadata proves
  intractable.

## Consequences

- Positive: no duplicate log array, no fixed checkpoint slots, no free-bitmap
  snapshot. Storage is about 14 bits per ROB entry.
- Negative: recovery is O(younger window), up to about 48 cycles at two undo
  entries per cycle, plus redirect/refill. The reverse-walk ordering and
  free-list push order are subtle.
- Invariants/tests: after recovery the speculative RAT and free-list count
  equal the state at the branch; no stale ready bit survives; no tag is
  double-freed; a flushed load response changes nothing; a branch cannot commit
  unresolved; recovery from a branch with a destination (JAL/JALR) does not
  undo that destination.
- Performance: branch redirects are expected to dominate without a predictor;
  the average undo depth and recovery cycles are M5 measurements.

## Evidence

Analytic reasoning and the user's Q-05 decision. No RTL exists and no recovery
has been simulated. The brief's "history buffer/undo log" requirement is
satisfied by the ROB-resident form; this ADR records that interpretation.

## Revisit trigger

If average recovery penalty exceeds the M5 budget, or the reverse walk cannot
meet its assertions after reasonable debugging, switch to ROB replay with a
new ADR. Snapshot recovery is not the default fallback.

## References

- DSE `docs/01-design-space-exploration.md`, axis R.
- Architecture `docs/02-architecture.md`, sections 7.4, 7.11.
