# M2 report — Privilege, interrupts, and platform firmware

**Status: IN PROGRESS — NOT ACCEPTED.**

- Date: 2026-11-24
- Owner: Ali Tahir
- Entry state: M1 accepted under ADR 0009

## Completed so far

| Item | Result | Evidence |
|---|---|---|
| CLINT model | PASS — mtime, MTIP, MSIP | [clint-model.log](clint-model.log) |
| PLIC model | PASS — priority/enable/threshold/claim/complete, source 10 | [plic-model.log](plic-model.log) |
| Lint | PASS, zero warnings | `make lint` |
| M1 regression | PASS before M2 core changes | M1 logs |

The CLINT and PLIC models are platform-level behavioral models. They are not
yet wired into the core, and no privilege/trap behavior is implemented yet.
No M2 acceptance claim is made.

## Open M2 work

1. Commit-stage precise stores, CSR access checks, M/S/U privilege, trap
   entry/return, delegation, interrupts, and PMP enforcement in the in-order
   core.
2. UART RX/IRQ and timer/PLIC interrupt wiring into the core.
3. Minimal M-mode firmware/SBI and an S-mode payload.
4. Directed M2 tests for modes, CSRs, traps, PMP, timer, UART IRQ, and SBI.
5. Full M1 regression rerun and M2 report review.

## Reproduce current platform evidence

```text
make test-platform
make lint
```
