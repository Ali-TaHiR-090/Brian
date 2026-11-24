# Test catalog

Status: M0 initial. A test is evidence only when its command and log are in the
corresponding milestone report. This catalog is the index, not the evidence.

| ID | Level | Milestone | Test | Command | Expected |
|---|---|---|---|---|---|
| M0-LINT | lint | M0 | Verilator `-Wall` over M0 models/toy | `make lint` | Exit 0, zero warnings |
| M0-SMOKE | unit | M0 | Toy memory/UART/finisher transaction sequence | `make test-unit` | `PASS`, transcript `M0 hello\n`, exit 0 |
| M0-ENV | environment | M0 | Tool and VM check | `make bootstrap-check` | Exit 0 with all required tools and Linux toolchain |
| M0-SPIKE | environment | M0 | Bare-metal ELF executes on Spike and HTIF is usable | `make spike-smoke` | Exit 0; startup PC in commit log; no Spike diagnostics |
| M0-LINUX-CC | environment | M0 | Static `rv64ima`/`lp64` userspace ELF builds and runs | `make linux-toolchain-smoke` | `linux hello`, `rv64...` ELF, no C/F/D in attributes |
| M0-DOCS | process | M0 | Required docs/ADRs/traceability present | manual/review | Every M0 row present, no stale claims |
| M1-ALIGN | unit | M1 | Fetch alignment at PC offsets 0/4 mod 8 | TBD | Correct 1/2-instruction delivery |
| M1-HELLO | soc | M1 | Bare-metal UART hello | `make run-hello` | Exact transcript, exit 0 |
| M1-ISA-I | ISA | M1 | Pinned RV64I riscv-tests + selected riscv-arch-test | `make test-isa` | All pass, zero Spike mismatches |
| M2-CLINT | unit | M2 | CLINT mtime/mtimecmp/msip behavior | `make test-platform` | MTIP/MSIP checks pass |
| M2-PLIC | unit | M2 | PLIC source 10 claim/complete | `make test-platform` | SEIP/claim 10/complete pass |
| M2-PRIV | ISA | M2 | M/S/U, CSR, delegation, PMP, traps | TBD | Directed tests pass |
| M2-TIMER | soc | M2 | CLINT timer to trap handler | TBD | Expected interrupt count |
| M2-UART-IRQ | soc | M2 | UART RX through PLIC | TBD | Expected transcript and claim/complete |
| M2-SBI | soc | M2 | BASE/TIME/IPI/SRST | TBD | Expected SBI results |
| M3-MMU | ISA | M3 | Sv39 4K/2M/1G, ASID, A/D, faults | TBD | Cause/tval and state match Spike |
| M3-ATOMIC | ISA | M3 | rv64ua + reservation tests | TBD | Match Spike |
| M3-FENCE | ISA | M3 | FENCE.I self-modifying code, FENCE | TBD | New instruction visible |
| M3-XV6 | soc | M3 | Stock xv6 boot and command | `make test-soc` | Shell prompt and expected output |
| M4-LINUX | linux | M4 | Minimal Linux to BusyBox | `make test-linux` | Banner, shell, commands, poweroff |
| M5-TRACE | ISA | M5 | OoO vs Spike/in-order trace | `make spike-diff` | Zero mismatches |
| M5-SOAK | unit/soc | M5 | Assertion soak and random branches | TBD | Zero failures, recorded cycles |
| M6-PRED | performance | M6 | Predictor A/B | TBD | Correctness; measured improvement |
| M6-CACHE | ISA/soc | M6 | I/D cache + fences | TBD | Correctness; measured improvement |

Rules:

- A test may be added only with a command, expected result, and owner.
- A test is not removed or weakened to make a milestone pass; a scope change
  needs an explicit decision and a report entry.
- Every bug found during bring-up gets a new row and a regression run.
