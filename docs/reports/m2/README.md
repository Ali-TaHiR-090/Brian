# M2 report — Privilege, interrupts, and platform firmware

**Status: COMPLETE — awaiting user review.** All M2 gate commands pass in the
working tree; no M3 work has started. M2 is not marked accepted until the user
reviews this report and its logs.

- Date: 2026-11-24
- Owner: Ali Tahir
- Entry baseline: M1 accepted under ADR 0009; last accepted code commit
  `4bda374` (M1 acceptance + M2 platform models)
- M2 implementation/evidence commit: `6f94006`
- M2 design record: [ADR 0010](../../adr/0010-m2-reference-privilege-mechanics.md)
- Test sources:
  - riscv-tests commit `3df703cd52d5f0d8224e3c50bf03c6cb70efff98`
  - env submodule `6de71edb142be36319e380ce782c3d1830c65d68`
  - checkout outside the repository, shallow (Q-19)
- Reviewer: user (pending)

## 1. Gate evidence

Run from the M2 working tree; logs are committed in this directory.

| Gate | Result | Log |
|---|---|---|
| `make lint` | PASS — Verilator 5.054, zero warnings across M0, M1, platform models, and M2 | [lint.log](lint.log) |
| `make test-m2` | PASS — 7/7 directed tests | [directed.log](directed.log) |
| `make test-um` | PASS — 13/13 RV64M tests and 13/13 Spike trace matches | [rv64um.log](rv64um.log) |
| `make test-isa` | PASS — 54/54 M1 RV64I tests and 54/54 Spike trace matches | [m1-regression.log](m1-regression.log) |
| `make test-platform` | PASS — CLINT and PLIC model tests | [platform.log](platform.log) |
| `make run-hello` | PASS — `Brian M1 hello` and finisher | [hello.log](hello.log) |
| `make test-unit` | PASS — M0 toy memory/UART/finisher smoke | [unit.log](unit.log) |
| Directed manifest | 7 payloads | [directed-manifest.txt](directed-manifest.txt) |
| RV64M revisions | pinned | [rv64um-revisions.txt](rv64um-revisions.txt) |
| RV64M trace summary | 13 `TRACE_MATCH` results | [rv64um-trace-summary.log](rv64um-trace-summary.log) |

Directed transcripts:

| Test | Observed evidence | Transcript |
|---|---|---|
| smoke | SBI BASE + `M2 S OK` | [directed-smoke.log](directed-smoke.log) |
| priv | S CSR privilege trap, SBI, U-mode ECALL delegation | [directed-priv.log](directed-priv.log) |
| timer | `UART: TTTTT`, five timer interrupts, finisher pass | [directed-timer.log](directed-timer.log) |
| uart | `UART: A`, PLIC source 10 claim/complete in S | [directed-uart.log](directed-uart.log) |
| sbi | BASE/HSM/IPI/unknown/SRST | [directed-sbi.log](directed-sbi.log) |
| traps | EBREAK, illegal, misaligned L/S, access faults, fetch fault | [directed-traps.log](directed-traps.log) |
| pmp | M-mode locked NA4 load allow/store deny; lock write ignored | [directed-pmp.log](directed-pmp.log) |

Environment used for these logs:

| Tool | Version |
|---|---|
| Host | macOS arm64, 8 cores, 8 GiB RAM |
| Verilator | 5.054 (2026-11-01 build) |
| `riscv64-elf-gcc` | GCC 16.2.0 (bare-metal, `-nostdlib`) |
| Spike | 1.1.1-dev, built from shallow source |
| Python | 3.14.4 |

The timer test observes exactly five interrupts (`TTTTT`), reprograms
`mtimecmp` through SBI TIME, and clears STIP on the final interrupt before
returning to the S main loop. The UART test injects `A` at cycle 10000, enters
the S handler through SEIP, claims source 10, reads RBR, echoes `A`, and
completes the source.

## 2. What was built

- **`core_m2`**: the M2 in-order reference pipeline. It keeps the 2-wide fetch
  and 1-wide backend, adds M/S/U, precise exception entry, delegation,
  interrupt acceptance at WB boundaries, `mret`/`sret`, PMP checks, fetch
  access-fault handling, RV64M, and a privilege-aware commit trace.
- **`csr_m2`**: M/S CSRs, privilege/legality checks, delegation, interrupt
  pending/enable/priority, delegation-aware trap vectors, sticky PMP lock bits,
  counters, and platform interrupt inputs.
- **`pmp`**: eight-entry TOR/NA4/NAPOT checker with M/S/U and lock semantics.
- **`mdu`**: RV64M multiply/divide including divide-by-zero and signed
  overflow, used by `core_m2`.
- **M2 SoC**: RAM, boot ROM, UART with RX/IRQ, CLINT, PLIC, and finisher. The
  PLIC source 10 is wired to UART; UART RX is driven by the testbench.
- **Firmware/SBI**: M-mode boot firmware with PMP/delegation/CLINT/PLIC/UART
  setup and minimal SBI 0.2 legacy calls, plus S-mode payloads.
- **Harness/scripts**: `m2_sim`, ELF loader, UART RX injection, directed-test
  runner, RV64M Spike-diff runner, and Makefile targets `m2-sim`, `test-m2`,
  `test-um`, and `test-m2-all`.

## 3. Precision and platform decisions

These are recorded in ADR 0010:

- Instruction exceptions are detected at EX; load/store response errors are
  detected at MEM; fetch access faults are latched and taken after the pipeline
  drains.
- Interrupts are accepted at WB only when no younger memory request or
  CSR/system side effect is in MEM, and no exception is being taken. The
  interrupted PC is the oldest unexecuted instruction, not blindly `pc+4`.
- This one-wide reference core executes CSR and system effects in EX, with
  writes suppressed on trap/interrupt cycles. The final OoO core must use the
  ADR 0006 commit-stage policy.
- The platform has same-cycle behavioral memory/device responses. There is no
  wait-state bus, and device accesses are not speculative.

The timer path deliberately uses M-mode firmware and S-mode delegation:
MTIP traps to M, firmware disables MTIP and injects STIP, and the S handler
calls SBI TIME to clear STIP and program the next `mtimecmp`. U-mode ECALL
cause 8 is delegated to S; S-mode ECALL cause 9 stays in M for SBI.

## 4. Known limitations

- No MMU (`satp` is storage only), A extension, caches, or final OoO backend.
- Same-cycle memory/device timing; no bus wait states, cache, or memory
  ordering model beyond program-order single-issue execution.
- CSR/device effects are EX/MEM reference behavior, not commit-stage OoO
  behavior.
- Misaligned accesses trap; there is no hardware split access (Q-06).
- Minimal SBI has no console extension; IPI is acknowledged but has no peer on
  a single-hart platform.
- No ACT4/riscv-arch-test run and no separate module-level unit benches; the
  M1 waiver/ADR 0009 remains in force. M2 uses directed system tests plus the
  RV64M Spike diff.
- No Linux/xv6 boot yet; that starts at M3/M4.
- No formal property checking or coverage metric is claimed.

## 5. Reproduce

```text
make lint
make test-m2
make test-um
make test-isa
make test-platform
make run-hello
make test-unit
make test-m2-all
```

The directed runner writes transient ELFs and transcripts under
`build/m2_tests/`; the RV64M runner uses `build/um/`. Generated artifacts are
not committed; the logs above are.

## 6. What to read next

- RISC-V Privileged Architecture: trap entry/return, delegation, `mstatus`,
  `mip`/`mie`, and PMP (TOR/NA4/NAPOT, lock).
- RISC-V SBI specification: legacy TIME/IPI/SRST and HSM.
- QEMU `virt` CLINT/PLIC/16550 behavior for the next platform step.
- ADR 0010 and ADR 0006 for the boundary between this reference core and the
  final out-of-order commit-stage design.

M3 is the next milestone: Sv39, TLB/PTW, atomics, fences, and xv6.
