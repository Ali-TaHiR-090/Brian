# Traceability matrix (M0)

A requirement is "covered" only when a document and a test/evidence path are
named. This matrix is reviewed at each gate; it is not a claim that tests ran.

| Requirement | Design | Decision | Evidence |
|---|---|---|---|
| Fixed 2-wide fetch | `02` 7.3, `01` axis W | ADR 0001 | M1 alignment test; review |
| 2-wide decode/rename/commit | `02` 7.2-7.8 | ADR 0002 | M5 trace/unit tests |
| 3 execution ports / result policy | `02` 7.5-7.6 | ADR 0003 | M5 counters/unit |
| Unified int IQ + separate LSU IQ | `02` 7.5 | ADR 0004 | M5 IQ unit/occupancy |
| ROB-resident undo recovery | `02` 7.4 | ADR 0005 | M5 recovery/random/soak |
| ROB/PRF/FIB/LQ/SQ sizes | `02` 7.13, `01` 7-8 | ADR 0006 | M0 docs; M5 counters |
| Commit-stage CSR/atomic/device ops | `02` 6.2, 7.9 | ADR 0006 | M3/M4 directed tests; Spike |
| No predictor through M5 | `02` 7.3 | ADR 0007 | M5 redirect/IPC report |
| No caches through M5 | `02` 9.3 | ADR 0008 | M4 boot; M6 A/B tests |
| RV64IMA + Zicsr/Zifencei/Zicntr | `02` 3 | ISA matrix | M1/M3 ISA tests |
| M/S/U, delegation, PMP, CSRs | `02` 4 | ADR 0006 | M2 directed tests |
| Sv39, TLB, walker, page faults | `02` 5 | — | M3 MMU tests; xv6 |
| A extension / LR-SC / AMOs | `02` 3.1, 6.3 | — | M3 rv64ua tests |
| FENCE/FENCE.I/SFENCE.VMA | `02` 6.3, 7.9 | — | M3 fence tests |
| 16550 UART + PLIC console | `02` 8.2-8.3 | Q-04 | M2/M3/M4 transcripts |
| Minimal SBI | `02` 8.5 | Q-15 | M2 SBI tests |
| QEMU virt-compatible map | `02` 8.1-8.7 | Q-16 | M4 QEMU control |
| Linux to BusyBox + commands | `02` 8.6 | M4 | `make test-linux` |
| Commit trace + Spike diff | `02` 7.10, `07` | Q-10 | M1/M5 `make spike-diff` |
| Lint zero-warning | `08`, `07` | — | `make lint` logs |
| No pipeline RTL in M0 | `03` M0 | — | `rtl/core` absence + review |
| Non-pipeline memory/UART/finisher smoke | `07` M0 | — | `make test-unit` log |
| Toolchain, Spike, Linux VM | `03` M0, `04` R-01 | Q-01 | `make bootstrap-check`, `spike-smoke`, `linux-toolchain-smoke` |
