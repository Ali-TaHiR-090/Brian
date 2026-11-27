# 07 — Verification plan (M0 baseline)

**Status: LIVING; M0-M3 executed.** M0-M2 are accepted, and the M3 MMU/atomic/
fence/xv6 gates pass pending review. The plan grows at each milestone; M4 adds
Linux, DTB, and initramfs coverage.

## 1. Principles

- A result exists only as an exact command plus an archived log.
- The architectural golden model is Spike for ISA tests. QEMU is the platform
  and Linux reference. The in-order core is a second architectural reference
  once it exists.
- Every test has a timeout; a timeout is a failure.
- The testbench observes the SoC through trace/status ports and bound
  assertions. It does not reach into RTL hierarchy.
- Every bug found during bring-up becomes a regression test.
- Warnings are not suppressed to make a gate pass. Lint waivers, if ever
  needed, are reviewed and explained in the file.

## 2. Levels

| Level | Scope | Evidence |
|---|---|---|
| Unit | One module, self-checking | Directed and random cases; invariants as immediate/concurrent assertions |
| ISA | Instruction semantics and traps | riscv-tests, selected riscv-arch-test, Spike commit-log diff |
| SoC | Platform, firmware, devices | Directed firmware tests, UART/PLIC/timer tests, xv6 |
| Linux | End-to-end OS/userspace | Boot transcript, shell commands, QEMU control |
| Performance | Counters and IPC | Pinned benchmarks, boot time, configuration reported |

## 3. Current simulated scope (M0-M3)

- Behavioral sparse/dual-port RAM, 16550-lite UART with RX/IRQ, finisher,
  CLINT, and PLIC models.
- M0 non-pipeline toy smoke; M1 RV64I in-order core and Spike diff.
- M2 in-order privilege/interrupt core, M2 SoC, M/S/U firmware, minimal SBI,
  directed exception/timer/UART/PMP/SBI tests, and RV64M Spike diff.
- M3 Sv39/PTW/TLB, A extension, fences, M3 SoC, directed MMU/atomic tests,
  RV64A/RV64I Spike subsets, and xv6 shell/`ls`.
- M0-M3 logs are under `docs/reports/`.

Not yet present: the Linux/DTB/initramfs image (M4), the OoO backend (M5),
and selected riscv-arch-test (waived; ADR 0009).

## 4. Commit trace

The ISA/SoC core must expose a commit-trace port from the first pipeline
milestone. The trace record contains: privilege, PC, instruction bits,
architectural rd, write data, committed memory access (valid/write/address/
size/data), exception/trap indication, cause, and tval. The harness writes a
normalized file for comparison with Spike. Trace comparison checks PC,
instruction, destination, value, memory effect, and exception behavior.

## 5. Assertions and invariants

The core milestones add assertions for the invariants in
`docs/02-architecture.md` section 7.11. They are bound at the SoC top, not
referenced hierarchically from the testbench. Testbenches use the trace and
status ports only.

## 6. Golden-model workflow

1. Build the same bare-metal ELF with the pinned toolchain.
2. Run it on Spike with the ISA string and memory map that match the platform
   assumptions, producing a commit log.
3. Run it on Verilator with the same reset convention and trace format.
4. Diff the normalized traces; any difference is a bug or a documented
   platform difference. Exclusions require a written reason and user review.
5. Save the log and diff summary in the milestone report.

## 7. Timeouts and repeatability

- `make test-unit`: 20,000 toy cycles is the smoke limit; a hang is a failure.
- ISA suites: per-test timeout, exact list pinned in the manifest.
- Linux: a wall-clock budget agreed before M4 (initial target 30 minutes on the
  development host). A timeout is a failure, not a pass.
- Tool versions, image hashes, and the git commit are recorded in each report.

## 8. CI policy

- Lint and unit tests run on every push/PR when CI is enabled.
- ISA tests run when the RISC-V toolchain and Spike are available in CI.
- Linux boot is nightly/manual where practical, not a PR gate initially.
- A skipped environment-gated job does not count as milestone evidence.

## 9. Current gate commands

```text
make lint
make test-unit
make test-platform
make test-m2
make test-um
make test-m3
make test-xv6
make test-isa
make run-hello
make env-report
make bootstrap-check
```

Each milestone report must contain the raw output and the code baseline. If a
required command is not available, the milestone does not pass; the report
states exactly what is missing.
