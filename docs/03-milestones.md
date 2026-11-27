# 03 — Milestone plan and acceptance criteria

**Status: M0, M1, and M2 ACCEPTED; M3 gates COMPLETE awaiting user review.**
M4-M7 remain planned. The M0 evidence is in
[docs/reports/m0/README.md](reports/m0/README.md), M1 in
[docs/reports/m1/README.md](reports/m1/README.md), and M2 in
[docs/reports/m2/README.md](reports/m2/README.md). Everything below defines
what evidence will be required; a milestone is not passed without its exact
commands and raw logs.

## 1. How a milestone passes

A milestone passes only when all of the following are true:

1. The code, firmware, and scripts for the milestone are committed.
2. The gate commands were run from a clean tree and their outputs were saved
   under `docs/reports/mN/`.
3. The report lists exact tool versions, the git commit, and every command.
4. Every required test passed; skipped tests have a written reason and an
   explicit user decision.
5. Lint is clean (`verilator --lint-only -Wall`, zero warnings, no unreviewed
   waivers).
6. Documentation matches the code; the module READMEs and spec sections
   touched by the milestone are updated.
7. A short "what we built, why, what to read next" note is written for the
   human.

A green compile, a lint-only pass, a partial test run, a timeout, or a
simulation crash is not a pass. Warnings may not be hidden with flags. Tests
may not be weakened to fit the implementation.

## 2. Gate command set (proposed)

These targets are the intended public interface. They are implemented at M0.

| Command | Meaning |
|---|---|
| `scripts/bootstrap.sh --check` | Report tool versions and environment readiness; nonzero if a required tool is missing |
| `make lint` | Verilator lint over all synthesizable RTL and models |
| `make test-unit` | Module-level self-checking benches |
| `make test-isa` | RISC-V ISA/architecture tests with Spike comparison |
| `make test-soc` | Platform, xv6, and system-level smoke tests |
| `make test-linux` | Scripted Linux boot to BusyBox and commands |
| `make test` | lint + unit + ISA + SoC (and Linux when available) |
| `make spike-diff` | Compare commit traces against Spike |
| `make run-hello` | Bare-metal UART hello |
| `make run-linux` | Alias for the Linux boot script |

The targets may be added incrementally, but the milestone gate must name the
exact command that was run. Nothing relies on a developer's shell history.

## 3. Milestone dependency

```mermaid
flowchart LR
  M0 --> M1 --> M2 --> M3 --> M4 --> M5 --> M6
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M5 --> M6
  M6 -. optional .-> M7
```

M7 is optional and cannot be used to excuse a missing M0-M6 gate.

## 4. M0 — Contracts, DSE, and scaffolding

### 4.1 Build

- Repository tree, README, Solderpad 2.1 license text (selected by the user;
  official text added at M0), `.gitignore`, style guide, module/README template,
  ADR index, CI skeleton.
- DSE with alternatives and sizing derivation; ADRs 0002-0008 ratified with
  the user's decisions. The fixed 2-wide fetch is already recorded.
- ISA support matrix, memory map, CSR map, trap/interrupt table, verification
  plan, boot protocol, and test catalog consistent with this document set.
- Toolchain/environment script that pins and reports versions. It must cover
  Verilator, a bare-metal RISC-V GCC, Spike, QEMU, dtc, Python, and the
  Linux/BusyBox build environment. The current host has the bare-metal
  `riscv64-elf` GCC 16.2.0, Spike 1.1.1-dev, Lima, and a running Debian VM.
  Yosys is absent and optional. The Linux-capable `rv64ima`/`lp64` musl
  toolchain is installed in the VM and its static userspace smoke passes; all
  M0 gate commands have been run and logged.
- Behavioral simulation models: sparse memory (read/write, error response),
  UART (THR/LSR/IER/LCR/MCR/SCR basics), and test finisher. A toy non-pipeline
  top exercises them. CLINT and PLIC behavioral models are part of the M2
  platform work, not the M0 gate; the brief's M0 minimum is memory and UART.
- **No pipeline RTL.** The reference core starts at M1.

### 4.2 Simulate

- A toy program (not an ISA core) writes and reads the memory model and emits
  a known byte sequence through the UART model. This proves the harness,
  transcript capture, and model interfaces.
- Verilator lint runs over packages, models, and the toy top.

### 4.3 Pass means

| Gate | Pass condition |
|---|---|
| `scripts/bootstrap.sh --check` | All required tools present with pinned versions; missing Linux build host is explicitly resolved or waived by the user |
| `make spike-smoke` | Bare-metal ELF executes on Spike; no Spike diagnostics; startup PC appears in the commit log |
| `make linux-toolchain-smoke` | Static `rv64ima`/`lp64` hello builds in the VM and runs under qemu-user; ELF attributes show no C/F/D |
| `make lint` | Zero warnings with `verilator --lint-only -Wall`; no undocumented waivers |
| `make test-unit` | Memory, UART, and finisher model self-tests pass; the toy smoke test prints the exact expected transcript. CLINT/PLIC are explicit M2 work |
| Docs/ADRs | All listed documents exist; DSE alternatives cover width, ports, queues, recovery, sizing, prediction, caches; ADRs accepted; `docs/verification/traceability.md` has no uncovered M0 requirement |
| Repo | `git status` clean after commit; no generated artifacts tracked |
| No pipeline RTL | `rtl/core` contains no fetch/decode/rename/execute/commit implementation |

The M0 report includes the tool versions actually observed. Claiming "lint
clean" requires the saved lint log.

## 5. M1 — In-order RV64I bring-up core

### 5.1 Build

- 5-stage in-order core: 2-wide fetch into FIB 8, 1-wide decode/execute/commit,
  physical addressing, M-mode only, RV64I subset per the ISA matrix.
- Boot ROM trampoline, linker scripts, startup code, UART polling driver.
- Commit trace port from day one, with PC, instruction, rd, wdata, memory
  effect, exceptions, privilege.
- Spike runner and commit-log diff script.
- Module benches: ALU, decoder, regfile, branch unit, FIB, fetch alignment
  (especially `PC[2]=1`), UART model.

### 5.2 Simulate

- Bare-metal ELFs loaded into the memory model; UART transcript captured.
- Spike runs the same ELFs from the same reset convention where possible.
- `rv64ui-p-*` tests (the full set pinned in the test manifest), selected
  `riscv-arch-test` RV64I cases, and a hello program.
- No MMU, no S-mode, no A extension at this milestone.

### 5.3 Pass means

| Gate | Pass condition |
|---|---|
| `make run-hello` | Transcript contains exactly `Brian M1 hello` followed by newline; simulator exits 0 |
| `make test-isa` | Every pinned RV64I test in both riscv-tests and the selected riscv-arch-test set self-passes and makes no unsupported-address access |
| `make spike-diff` | Zero mismatches in PC, instruction bits, destination register, written value, memory effect, and trap cause/tval across the pinned tests |
| Unit tests | All module benches pass; fetch alignment tests cover PC offsets 0 and 4 mod 8 |
| Lint | Zero warnings |
| Report | Command log, tool versions, test manifest, and known exclusions (none expected) committed |

An ISA test that passes by writing `tohost` but diverges from Spike is a
failure, not a pass. A test excluded for a documented reason requires user
approval and is recorded in the manifest.

## 6. M2 — Privilege, interrupts, and platform firmware

### 6.1 Build

- M/S/U modes; trap entry/return; delegation; all CSRs in the map that are
  needed for M2; PMP with 8 entries; `ecall`, `ebreak`, illegal, misaligned,
  and access-fault paths.
- CLINT timer and software interrupts; PLIC with UART source; 16550 UART with
  interrupts; test finisher.
- Boot firmware: PMP, delegation, trap vector, CLINT, UART, jump to S-mode.
- Minimal SBI: BASE, TIME, IPI, SRST, HSM probe; timer interrupt forwarding to
  STIP; polling UART firmware driver; optional console.
- M extension (MUL/DIV) with the pinned rv64um tests.
- Directed tests: mode transitions, CSR privilege, delegation, PMP allow/deny,
  timer to a handler, UART RX interrupt, SBI calls, trap nesting/precision.
- Reference core may use a serialized CSR/atomic path (allowed); the OoO
  replacement is tracked for M5.

### 6.2 Simulate

- The full M2 platform with behavioral devices and real firmware.
- Directed bare-metal tests in M-mode, S-mode, and U-mode.
- Spike comparison where the test uses the same platform assumptions; device
  behavior checked against QEMU traces where applicable.

### 6.3 Pass means

| Gate | Pass condition |
|---|---|
| Directed suite | All M/S/U, CSR, delegation, PMP, timer, UART-IRQ, and SBI tests pass; no test hangs |
| M extension | All pinned rv64um tests pass and match Spike, including signed/unsigned divide edge cases |
| Timer | A handler observes exactly the programmed number of timer interrupts; STIP injection is visible in S-mode; `mtimecmp` is reprogrammed |
| UART/PLIC | A scripted RX byte reaches a handler through PLIC claim/complete; output matches expected transcript |
| SBI | BASE probe returns the pinned version; TIME/IPI/SRST behave per test; shutdown exits 0 |
| Spike diff | M-mode ISA results still match; M2 directed tests either match Spike or have a documented platform-reason exclusion |
| Lint/assertions | Zero warnings; no assertion failures in the suite |
| Report | Platform requirements discovered so far are documented |

## 7. M3 — Memory management and atomics

### 7.1 Build

- Sv39: walker, I/D TLBs, 4K/2M/1G pages, ASID/global, hardware A/D, PMP
  checks on walks, page faults recorded in the ROB and precise.
- `satp`, `SFENCE.VMA` variants, SUM/MXR permission checks, non-canonical VA
  faults.
- A extension: LR/SC and AMOs; reservation semantics; commit-stage atomic
  execution or the reference-core equivalent.
- `FENCE`, `FENCE.I`; self-modifying-code test; misaligned trap path.
- xv6-riscv image built with the pinned toolchain and booted directly (xv6 has
  its own M-mode start), using our PLIC/UART/CLINT platform.
- Directed MMU tests with hand-built page tables; TLB invalidation tests;
  rv64ua ISA tests and selected riscv-arch-test A cases.

### 7.2 Simulate

- Bare-metal page-table tests, atomic tests, fence tests, xv6 under the full
  platform model.
- QEMU xv6 boot as the platform reference; transcripts normalized for boot
  noise.

### 7.3 Pass means

| Gate | Pass condition |
|---|---|
| MMU suite | 4K/2M/1G mapping, permissions, U/S/SUM/MXR, A/D updates, invalid/non-canonical PTEs, page faults with correct cause/tval, ASID and global invalidation all pass |
| Atomics | All pinned rv64ua tests and selected riscv-arch-test A cases pass; LR/SC reservation tests; AMO read-modify-write values match Spike; misaligned atomics trap |
| Fences | `FENCE.I` self-modifying-code test observes new instructions after the fence; `FENCE` ordering test passes; TLB invalidation test passes |
| xv6 | xv6 boots to its shell; a scripted `ls` (or equivalent) produces the expected output; transcript archived |
| QEMU reference | Normalized xv6 transcript matches the QEMU run for the exercised commands, or differences are explained by the documented platform deviations |
| Spike diff | ISA test subset still zero mismatches; directed MMU/atomic results match Spike where Spike models the same platform |
| Lint/assertions | Zero warnings; no assertion failures |

## 8. M4 — Linux on the in-order core

### 8.1 Build

- Pinned cross-toolchain and Linux build environment (container or Linux VM),
  with a reproducible Lima/VM build script and checksums (no Docker).
- Linux kernel (minimal config, no modules, no F/D/C), DTB source, BusyBox
  static initramfs, init script.
- Firmware/SBI per section 8.5 of the architecture; bootargs, console, irqchip,
  timer, PMP, MMU requirements.
- `scripts/build_linux.sh`, `scripts/run_linux.sh`, artifact cache outside git.
- QEMU control boot script using the same kernel/initramfs where possible.

### 8.2 Simulate

- Full SoC RTL plus behavioral devices, firmware, DTB, Linux Image, initramfs.
- UART transcript; scripted console input (`uname -a`, `cat /proc/cpuinfo`,
  `poweroff`) after the shell prompt.
- QEMU reference boot of the same userspace/kernel, archived.
- A wall-clock budget is agreed before the run (suggested starting point:
  30 minutes on the development host; it becomes a measured milestone
  parameter, not a claim now).

### 8.3 Pass means

| Gate | Pass condition |
|---|---|
| `make test-linux` | Simulator exits 0; transcript contains the kernel banner, initramfs unpacking, BusyBox init, a shell prompt, the exact outputs of `uname -a`, `cat /proc/cpuinfo`, and `poweroff`; no kernel oops/panic in the transcript |
| Console | Interactive input from the harness reaches Linux and output is captured exactly; no lost characters under the test script |
| MMU/atomics | Linux completes boot with Sv39 enabled, uses the UART via PLIC, and uses SBI timer; no page-fault storm |
| Reproducibility | A clean build rerun produces the same image hashes (or documented nondeterminism) and boots |
| QEMU control | The same kernel/initramfs boots under QEMU; transcript differences are platform-explained and documented |
| Performance | Wall-clock boot time is measured and within the agreed budget; if not, an ADR records the plan (I-cache/BTB pulled forward or budget changed) |
| Documentation | Every platform requirement discovered is added to the Linux bring-up log; limitations are updated |
| Lint/assertions | Zero warnings; no assertion failures during boot |

A serial console that prints a banner but never reaches a shell is not a pass.
A boot that requires disabling the MMU or bypassing PMP is not a pass.

## 9. M5 — Out-of-order backend

### 9.1 Build

- Rename, architectural/speculative RATs, 160-tag PRF, free list, ROB 96,
  ROB-resident undo, commit-stage CSR/atomic/fence unit, integer IQ 16, LSU IQ
  12, LQ 24, SQ 16, result-bus wakeup, precise commit, interrupts.
- Branch recovery per ADR 0005; unresolved-branch commit stall; redirect
  priority; flush/discard of younger memory responses.
- Unit benches for free list, RAT/undo, ROB, age matrix, issue selection,
  wakeup, forwarding, recovery, and serializing CSR effects.
- Performance counters for IPC, IQ/LQ/SQ full, undo depth, recovery cycles,
  result-bus holds, load-use stalls, device-load stalls.
- Replace the reference backend behind the same platform/trace interface.
- Microarchitecture documentation with pipeline and queue diagrams; a
  one-instruction trace walkthrough.

### 9.2 Simulate

- All M1-M4 test suites on the OoO core.
- xv6 and Linux boots.
- Branch-heavy randomized tests with a pinned seed list, including recovery
  under load and store pressure.
- Benchmarks: CoreMark, Dhrystone, memcpy, pointer-chase (exact versions
  pinned).
- A long assertion soak (duration defined and recorded).

### 9.3 Pass means

| Gate | Pass condition |
|---|---|
| Functional regressions | All unit, ISA, SoC, xv6, and Linux gates from M1-M4 pass on the OoO core |
| Commit trace | Zero mismatches against Spike and the in-order core for the pinned ISA tests (PC, instruction, rd, wdata, memory effect, trap cause/tval) |
| Recovery | Randomized branch/recovery tests pass with correct architectural state for every seed; recovery invariants (section 7.11 of the architecture) never fail |
| Assertions | Long soak with assertions enabled: zero failures; exact cycle count and workload recorded |
| xv6/Linux | Both still boot; normalized transcripts match M3/M4 within documented timing/output differences |
| Performance | IPC is measured against the in-order core on the pinned benchmarks. Target: geometric mean >= 1.2x. If below, the milestone cannot be marked "performance met"; the result is reported and an ADR with the chosen remedy is required for user acceptance |
| Documentation | Pipeline/queue diagrams, recovery timing, parameter rationale, and a trace walkthrough are complete |
| Lint | Zero warnings |

Correctness gates are mandatory. The performance target is a goal with a
recorded remedy path; it is not allowed to be hidden or estimated.

## 10. M6 — Prediction, caches, and performance

### 10.1 Build

- Small BTB, 2-bit BHT, RAS with speculative-depth recovery.
- Optional I-cache and D-cache per ADR 0008: physically indexed/tagged,
  direct-mapped, write-through, 4 KiB starting point; FENCE.I/FENCE/TLB rules.
- Performance counters mapped to `mhpmcounter*` and documented; CPI/IPC report
  tooling.
- Final onboarding document: trace one instruction through fetch, decode,
  rename, issue, execute, memory, commit.

### 10.2 Simulate

- M1-M5 suites with prediction/caches enabled and disabled.
- FENCE.I self-modifying code with an I-cache; store/load aliasing with a
  D-cache; sfence/TLB tests; UART/PLIC MMIO with caches (device accesses must
  bypass/never cache).
- Linux boot and benchmarks under both configurations.

### 10.3 Pass means

| Gate | Pass condition |
|---|---|
| Correctness | All previous gates pass with features enabled; cache/fence tests pass; no stale instruction after FENCE.I; MMIO is uncached |
| Performance | On the pinned benchmark set, the enabled configuration improves IPC or boot time by an agreed threshold (candidate: >= 25% IPC over M5; final threshold set at M6 start). If not, the feature is disabled by default and the result is documented |
| Prediction recovery | RAS/BTB/BHT state is correct after mispredicts, traps, and returns; random branch tests still match Spike |
| Counters | Performance counter values match a directed microbenchmark expectation |
| Documentation | Final microarchitecture, ISA support, known limitations, platform map, and Linux bring-up are complete; `make test` and `make test-linux` pass from clean |
| Lint | Zero warnings |

## 11. M7 — Optional stretch goals

Not part of the v1 definition of done. Each item needs a scope ADR, tests, and
a statement of impact on M0-M6 gates: compressed instructions, F/D, OpenSBI,
PLIC external devices, virtio, SMP, a second hart. None may regress the v1
boot.

## 12. Test catalog and traceability

Each test is registered with: ID, level (unit/ISA/SoC/Linux), milestone,
requirements covered, command, expected result, and report path. Every bug
found during bring-up becomes a regression test and is linked from the report.
The catalog lives in `docs/verification/test-catalog.md` once M0 starts.

Minimum levels:

| Level | What it proves | Examples |
|---|---|---|
| Unit | One module's local behavior and invariants | Free-list conservation, age-matrix selection, TLB invalidation, UART register behavior |
| ISA | Instruction semantics and traps vs a golden model | `rv64ui-p-*`, `rv64ua-p-*`, directed MMU/CSR tests, Spike diff |
| SoC | Platform integration and firmware | UART/PLIC/timer, PMP, SBI, xv6 |
| Linux | End-to-end OS boot and userspace | Boot to BusyBox, commands, shutdown |
| Performance | Counters and IPC claims | Benchmarks, boot-time measurement |

## 13. Report template (per milestone)

```text
Milestone: Mx
Commit: <hash>
Date:
Tools: Verilator <version>, GCC <version>, Spike <version>, QEMU <version>,
       Linux <version>, BusyBox <version>
Commands run: <exact commands>
Results: <pass/fail per gate, links to logs>
Failures and fixes: <what failed, what changed, new regression test>
Deviations: <documented platform or test deviations>
What we built: <short prose>
Why: <decisions and ADRs>
What to read next: <spec chapters, references>
Known limitations: <updated list>
```

## 14. Non-acceptable evidence

- "It should work" or a design argument with no run.
- Lint or compile only, when the gate requires simulation.
- A test that is skipped, commented out, or weakened without a recorded user
  decision.
- A warning suppression added to make lint pass.
- A timeout treated as success.
- A transcript edited after capture; transcripts are archived raw and
  normalized only by a documented, reversible script.
- A performance number without the command, workload, and configuration.
