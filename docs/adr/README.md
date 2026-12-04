# Architecture Decision Records

An ADR records one non-obvious decision: the context, the choice, the rejected
alternatives, the consequences, and what evidence would cause a revisit. ADRs
are not tutorials; the teaching explanation lives in the architecture and
microarchitecture documents.

## Process

1. Copy `0000-template.md` to `NNNN-short-title.md`.
2. Write it before the RTL that depends on it, or in the same change for small
   decisions.
3. Status is `Proposed`, `Accepted`, `Rejected`, `Superseded by NNNN`, or
   `Deprecated`.
4. Do not renumber or delete an ADR. Supersede it with a new one.
5. Link the ADR from the module README and the milestone report that relied on
   it.

## Planned decisions

The DSE outline maps each axis to an ADR. The user settled the choices on
2026-11-22; M0 records them as accepted ADR text.

| ADR | Decision | Status |
|---|---|---|
| 0001 | Fixed 2-wide fetch | Accepted (user constraint) |
| 0002 | Decode/rename/commit width 2/2/2 | Accepted 2026-11-22 |
| 0003 | Execution-port mix (3 ports, MUL/DIV on ALU1) | Accepted 2026-11-22 |
| 0004 | Issue-queue organization (unified integer + separate LSU) | Accepted 2026-11-22 |
| 0005 | Branch recovery (ROB-resident undo, checkpoint = ROB index) | Accepted 2026-11-22 |
| 0006 | ROB/PRF/queue sizing and CSR/atomic commit policy | Accepted 2026-11-22 |
| 0007 | Branch prediction staging (none through M5; BTB/BHT/RAS in M6) | Accepted 2026-11-22 |
| 0008 | Cache staging (none through M5; I then I+D write-through in M6) | Accepted 2026-11-22 |
| 0009 | M1 acceptance without ACT4 or separate unit benches | Accepted 2026-11-24 |
| 0010 | M2 reference-core privilege/interrupt mechanics | Accepted 2026-11-27 |
| 0011 | M3 Sv39, atomics, fences, and xv6 mechanics | Accepted for M3 implementation 2026-11-27 |
| 0012 | M4 Linux platform, SBI firmware, and QEMU control | Accepted |
| 0013 | M5 out-of-order backend and conservative memory policy | Accepted 2026-12-01 |

The numbering in the DSE table is indicative. If a decision splits or merges,
the DSE and this index are updated together; existing ADR numbers never move.

## Existing records

- [0001 — Fixed 2-wide fetch](0001-fixed-2-wide-fetch.md)
- [0002 — Decode/rename/commit width 2/2/2](0002-decode-rename-commit-width.md)
- [0003 — Three execution ports](0003-execution-port-mix.md)
- [0004 — Unified integer queue plus separate LSU queue](0004-issue-queue-organization.md)
- [0005 — ROB-resident undo recovery](0005-branch-recovery.md)
- [0006 — Sizes and commit-stage system operations](0006-sizes-and-commit-stage-system-ops.md)
- [0007 — Prediction staging](0007-branch-prediction-staging.md)
- [0008 — Cache staging](0008-cache-staging.md)
- [0009 — M1 acceptance scope](0009-m1-acceptance-scope.md)
- [0010 — M2 reference privilege/interrupt mechanics](0010-m2-reference-privilege-mechanics.md)
- [0011 — M3 Sv39, atomics, fences, and xv6](0011-m3-mmu-atomics-and-xv6.md)
- [0012 — M4 Linux platform](0012-m4-linux-platform.md)
- [0013 — M5 out-of-order backend](0013-m5-ooo-backend.md)
