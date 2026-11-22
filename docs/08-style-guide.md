# 08 — RTL and repository style guide

**Status: INITIAL.** Applies from M0 onward.

## SystemVerilog

- One module per file; the file name equals the module name. Module names are
  unprefixed and unique (user decision Q-02).
- Shared types and constants live in `include/core_pkg.sv`. No macro soup.
- `always_ff` for sequential logic, `always_comb` for combinational logic.
- Nonblocking assignments in sequential logic; blocking assignments in
  combinational logic.
- Explicit widths on declarations and literals. No implicit truncation or
  expansion; let Verilator's width warnings stay enabled.
- No latches, combinational loops, negative-edge logic, or undriven ports.
  Every output is assigned on every path or held intentionally with a comment.
- No `initial` state in synthesizable RTL. Control state has synchronous reset;
  large datapath arrays do not. One documented reset convention (active-low
  reset, asynchronous assertion, synchronous deassertion in the SoC top).
- Valid/ready or valid/busy interfaces. Backpressure is documented, not
  inferred.
- Parameters are documented and used; do not over-generalize for hypothetical
  futures.
- Comments explain why, invariants, and timing assumptions, not literal syntax.
- No dead declarations, unused signals, or testbench hierarchy references.
- Every module has a README using `docs/templates/module-readme.md`.

## Verification artifacts

- Tests are self-checking and have a timeout.
- Lint is clean under `verilator --lint-only -Wall`. A waiver is a last resort
  and must include a reason and a link to the design constraint.
- Behavioral models under `verif/models/` are simulation-only and are labeled
  as such in the file header. They are not synthesis targets.
- Generated output goes to `build/`; no waveforms or images are committed.
- Milestone logs live under `docs/reports/mN/` and are committed when small.

## Commits and docs

- Small commits with an imperative message and the milestone or ADR reference.
- A behavior change updates spec, module README, and tests in the same change.
- No result is claimed without the exact command and log.
- Commit locally at verified milestones. Do not push without explicit approval.
- Reference cores may be shallow-cloned outside the repo for study; no code
  copying and no full-history clones.

## Naming

- Signals: lowercase with underscores; `_i`, `_o`, `_q`, `_d`, `_n` suffixes
  for ports, registered state, next-state, and active-low signals.
- Tests: `tb_<module>` for unit benches; `<suite>_<test>` for ISA tests;
  `<soc>_<scenario>` for system tests.
- ADRs: `NNNN-short-title.md`; never renumber.
