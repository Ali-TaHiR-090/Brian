# 07 — Verification plan (M0 baseline)

**Status: PROPOSED/INITIAL.** This is the M0 plan. It will grow at each
milestone. No CPU RTL exists yet; the only executed test is the M0 non-pipeline
toy smoke, recorded in the M0 report when the gate is run.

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

## 3. M0 scope

Simulated at M0:

- Behavioral sparse RAM (byte-mask writes, 8-byte reads, error response).
- 16550-lite UART (THR/LSR/IER/LCR/MCR/SCR subset), with a TX character
  stream captured by the harness.
- Test finisher (pass/fail writes).
- A non-pipeline toy controller that writes/reads RAM, emits `M0 hello\n`
  through the UART model, and requests the finisher. It is not a CPU.

Not yet present: CLINT and PLIC behavioral models (M2 platform work), any
pipeline RTL, Spike runner, Linux/xv6 images. The M0 brief requires memory and
UART models; CLINT/PLIC are scheduled with the M2 platform.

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

## 9. Current M0 test commands

```text
make lint
make test-unit
make env-report
make bootstrap-check
```

The M0 report must contain the raw output and the git commit. If a command is
not available (for example, the Linux toolchain is still building), M0 does not
pass; the report states exactly what is missing.
