# 0001 — Fixed 2-wide instruction fetch

- Status: Accepted
- Date: 2026-11-19
- Owners: user (constraint), assistant (record)
- Related: DSE axis W, architecture section 7.3, README fixed contract

## Context

The project brief fixes instruction fetch at 2-wide and explicitly forbids
changing it. Decode, rename, and commit cannot exceed fetch width in this
design. The constraint is a starting point chosen by the user, not a
conclusion of this project's exploration. No performance or area evidence is
claimed for it.

## Decision

The fetch unit must supply at most two 4-byte instructions per cycle. Fetch
requests return an 8-byte-aligned block. Redirects can target any 4-byte
address because compressed instructions are not supported. The FIB and decode
width are sized around this constraint; the final OoO core uses 2-wide
fetch/decode/rename/commit. The in-order reference core preserves 2-wide fetch
but may decode/execute/commit one instruction per cycle (see open question
Q-11).

## Alternatives considered

- 1-wide fetch: rejected because it violates the user's fixed constraint. It
  would simplify the front end and FIB but halve instruction supply and make
  the 2-wide decode/rename baseline pointless.
- Wider than 2-wide fetch: rejected because it violates the constraint and
  because decode/rename/commit would need to grow to exploit it, expanding
  scope beyond the brief.
- 2-wide fetch with compressed-instruction unpacking: rejected because C is a
  v1 non-goal; instruction alignment and fetch pairing assume 4-byte
  instructions.

## Consequences

- Positive: one documented, stable front-end width for both cores; FIB and
  decode sizing have a clear bound; the ISA subset stays simple (no C).
- Negative: a redirect to `pc[2]=1` yields one usable instruction in the first
  fetch cycle; there is no instruction-pair reuse across a misaligned target.
  Sustained throughput cannot exceed 2 instructions per cycle; three issue
  ports only drain backlog.
- Invariants: fetch never delivers more than two instructions per cycle; the
  FIB is flushed on every redirect/trap/serializing fetch effect; a fetch page
  fault stops younger fetch until the trap redirects.
- Tests required: fetch alignment at PC offsets 0 and 4 mod 8; FIB flush on
  redirect; 2-wide delivery count; trace check that no instruction is fetched
  twice or skipped across a redirect.
- Linux impact: none architecturally; performance will be measured later. The
  in-order reference keeps the same fetch width so its traces are comparable.

## Evidence

The constraint is stated in the project brief, section 4, and in the user's
instruction for this planning task. No RTL or performance evidence exists yet.
The fetch-alignment behavior is a consequence of 4-byte instructions, not a
measured result.

## Revisit trigger

None for fetch width: it is fixed by the user. A future project that removes
the constraint must supersede this ADR. Changes to FIB depth or fetch latency
are separate ADRs.

## References

- Project brief, sections 4 and 5 (fixed constraint).
- RISC-V Unprivileged Architecture specification: instruction alignment and
  the C extension's effect on alignment (conceptual).
