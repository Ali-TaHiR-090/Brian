# M2 PMP checker

`pmp.sv` is a combinational eight-entry PMP checker used at execute boundaries
by the M2 reference core:

- TOR, NA4, and NAPOT address matching; lowest-numbered matching entry wins.
- M-mode accesses are unrestricted unless a matching entry is locked. S/U
  accesses require a matching entry.
- R/W/X permissions; an access type of load, store, or fetch is supplied by the
  core.
- `pmpcfg0/1` and `pmpaddr0-7` come from `csr_m2`, which keeps locked entries
  sticky until reset.

The core checks instruction fetch at the execute PC and data addresses at
execute, before issuing a memory request. SoC response errors (unmapped
addresses) are handled separately as load/store access faults at MEM.

Tests: `make test-m2` includes an M-mode locked NA4 allow/deny test and the
S-mode exception-path suite. See `docs/reports/m2/README.md`.
