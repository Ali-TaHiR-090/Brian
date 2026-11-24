# 0009 — M1 acceptance without ACT4 or separate unit benches

- Status: Accepted
- Date: 2026-11-24
- Owners: user (decision), assistant (record)
- Related: M1 report, `docs/03-milestones.md` M1, `docs/07-verification-plan.md`

## Context

M1's functional evidence is complete:

- `make run-hello` prints `Brian M1 hello` and exits through the finisher;
- 54/54 pinned `rv64ui` tests pass;
- 54/54 commit traces match Spike;
- lint is zero-warning.

Two items in the original M1 acceptance list remain unimplemented:

1. selected `riscv-arch-test` cases via ACT4, which needs mise/uv, Ruby/UDB,
   and Sail — none installed on this host;
2. separate module-level unit benches for ALU/decoder/regfile/branch/FIB and
   explicit fetch alignment.

The user instructed on 2026-11-24 to skip both and rely on the Spike commit
diff to catch functional design errors.

## Decision

M1 is accepted with the following recorded exceptions:

- No ACT4/riscv-arch-test run and no architectural-certification claim.
- No separate module-level unit benches. The ISA suite and Spike diff are the
  M1 functional gate.
- The fetched test sources and exact revisions remain pinned in the M1
  report; the regression suite will be rerun at every later milestone.

## Alternatives considered

- Install ACT4 prerequisites and generate selected RV64I tests: deferred by
  the user because of time/toolchain cost.
- Add the module benches: deferred by the user; the functional ISA suite is
  the chosen gate.
- Mark M1 unaccepted until both are done: rejected by the user's explicit
  instruction.

## Consequences

- Positive: M2 can begin without a heavy Ruby/Sail/UDB environment; the
  functional core is well covered for RV64I.
- Negative: there is no certification-style coverage or per-module unit
  isolation; a bug that only appears in an untested corner could escape the
  M1 suite. The Spike diff catches architectural divergence on the pinned
  programs, not arbitrary behavior.
- Mitigation: every M2/M3 directed test and every new feature must be added
  to the regression suite; a defect found later gets a targeted regression
  (and a unit test if it is module-local).
- No M1 claim of ACT4 certification is made anywhere in the docs.

## Evidence

`docs/reports/m1/README.md`, `isa.log`, `hello.log`, `lint.log`,
`trace-diff-summary.log`.

## Revisit trigger

If a functional defect escapes the pinned ISA/Spike suite, add the smallest
regression that reproduces it and, for module-local defects, add the deferred
unit bench. If certification or broader ISA coverage becomes a goal, install
ACT4 and re-open this decision.

## References

- User instruction, 2026-11-24.
- M1 report and pinned test revisions.
- M1 acceptance table in `docs/03-milestones.md`.
