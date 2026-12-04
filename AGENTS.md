# AGENTS.md — cold-start handoff and operating contract

- **Project:** Brian, a from-scratch single-hart OoO RV64IMA core that boots
  Linux in Verilator.
- **Owner:** Ali Tahir. The human is learning computer architecture and wants
  to read, modify, and debug the RTL personally.
- **Handoff date:** 2026-11-22.
- **Repository state:** planning baseline commit `0ba0359` is what
  `origin/main` currently tracks. M0 scaffolding (license, ADRs, scripts,
  non-pipeline models) is in local commits ahead of `origin/main` (see
  `git log`).
- **Phase:** M0-M4 accepted; **M5 accepted 2026-12-01** under ADR 0013.
  OoO ISA/Spike, recovery soak, xv6, Linux/BusyBox, and all prior regressions
  pass. See `docs/reports/m5/README.md`. **Do not start M6** until the user
  asks; do not push.
- **Working tree:** branch `main`. Do not push without explicit approval.

This file is the entry point for any new agent. Read it fully before acting.
The detailed contract is in the docs linked below; this file records the
current state, the user's resolved decisions, and the next actions.

## 1. Read order

1. This file.
2. [docs/README.md](docs/README.md) — status vocabulary and documentation rules.
3. [docs/reference/project-brief.md](docs/reference/project-brief.md) — the
   original brief, preserved verbatim.
4. [docs/02-architecture.md](docs/02-architecture.md) — ISA, privilege, MMU,
   microarchitecture, platform.
5. [docs/01-design-space-exploration.md](docs/01-design-space-exploration.md) —
   alternatives, sizing derivations, provisional choices.
6. [docs/03-milestones.md](docs/03-milestones.md) — M0-M7 gates and evidence rules.
7. [docs/04-risks.md](docs/04-risks.md) — ranked risks and retirement plans.
8. [docs/05-repository-and-docs.md](docs/05-repository-and-docs.md) — tree,
   conventions, CI, documentation structure.
9. [docs/06-open-questions.md](docs/06-open-questions.md) — original questions
   and the user's answers (resolved 2026-11-22).

**Ground-truth order:** explicit user instructions and the answers in section 4
of this file > accepted ADRs > `docs/02-architecture.md` > `docs/01-design-space-exploration.md`
> `docs/03-milestones.md` > milestone reports. If two sources conflict, stop
and ask; do not silently choose. The architecture document is still marked
provisional because M0 has not formally ratified it in ADR text; the user's
answers below settle the choices.

## 2. Project in one page

Goal: a synthesizable SystemVerilog, single-hart, superscalar out-of-order
RV64IMA processor that boots a minimal Linux to a BusyBox shell in Verilator,
with a 16550 UART console and a reproducible build/run script. An in-order
RV64 reference core is built first to bring up the platform and Linux; the
final deliverable is the OoO core.

Fixed by the user:

- **2-wide instruction fetch. Never change it.** Recorded in
  [ADR 0001](docs/adr/0001-fixed-2-wide-fetch.md).
- RV64IMA + Zicsr + Zifencei + Zicntr; little-endian; single hart; 4-byte
  instructions; no C/F/D/V in the first boot.
- M/S/U privilege; Sv39; precise traps; PMP; QEMU `virt`-compatible platform.
- The final OoO core is 2-wide decode/rename/commit. The in-order reference
  keeps 2-wide fetch but may decode/execute/commit 1 per cycle (user decision,
  Q-11).
- Learning-first: explain decisions, cite specifications, keep docs/tests in
  sync, never fabricate results. No existing core is a template; study
  references conceptually and cite them, never copy code.

Non-goals for v1: production PPA, SMP/coherence, full distributions, C/F/D/Q/V,
hypervisor, formal certification, debug mode, non-minimal device set. See
architecture section 10.

## 3. Current state

What exists:

- `README.md`, `AGENTS.md`, `.gitignore`, `LICENSE`, `LICENSE-APACHE`,
  `docs/` (design docs, ADRs 0001-0012, verification plan, style guide,
  preserved brief).
- `Makefile`, `scripts/` (`bootstrap`, `env_report`, `lint`, `run_unit`,
  `spike_smoke`, `linux_toolchain_smoke`, M1/M2 build and test runners),
  `include/core_pkg.sv`, behavioral memory/UART/finisher/CLINT/PLIC models,
  and the non-pipeline `verif/toy` smoke harness.
- `docs/reports/m0/` with the M0 report, raw logs, source hashes, and toolchain
  build notes. All M0 gate commands pass.
- M1 in-order core RTL (`rtl/in_order/`), boot ROM, M1 SoC (`verif/soc/`),
  hello firmware, ELF loader, commit trace, ISA runner, and
  `docs/reports/m1/` evidence. `make run-hello` and `make test-isa` pass
  (54/54 tests, 54/54 Spike trace matches).
- M2 RTL: `core_m2`, `csr_m2`, `pmp`, `mdu`, M2 SoC (`verif/soc/m2_soc.sv`),
  UART RX/IRQ, CLINT/PLIC integration, firmware/SBI (`sw/m2/`), directed
  tests, and `docs/reports/m2/` evidence. `make test-m2`, `make test-um`, and
  `make test-isa` pass; `make lint` is zero-warning. M2 design is recorded in
  ADR 0010.
- M3 RTL/tests: `core_m3`, `mmu`, 128 MiB M3 SoC, atomic port, directed MMU/
  atomic tests, RV64A/RV64I subsets, xv6 build/run scripts and QEMU control.
  `make test-m3` and `make test-xv6` pass; M1/M2/RV64M regressions remain
  green. M3 design is ADR 0011.
- M4 platform/tests: `sw/m4/` (minimal Linux 6.12.119 config, DTB, BusyBox
  1.36.1 config and rootfs, M-mode firmware/SBI), `core_m4`/`m4_soc`,
  `tb_m4.cpp`, and `docs/reports/m4/` evidence. `make m4-images`, `make
  test-m4`, and `make test-linux` pass; M4 reaches BusyBox at 271,238,387
  cycles and finishes a 368,283,115-cycle poweroff run in 252.74 s. M4 design
  is ADR 0012.
- Planning baseline commit `0ba0359`; it is also what `origin/main` currently
  tracks. M0-M4 work is in local commits ahead of `origin/main` (see `git log`).
- M5 RTL/tests: `rtl/ooo/`, `m5_soc`, `tb_m5_isa.cpp`, `tb_m5_linux.cpp`,
  `scripts/*m5*`, M5 Makefile targets, the recovery soak, and
  `docs/reports/m5/`. ISA is 86/86 with zero Spike mismatches; Linux reaches
  BusyBox at 219,255,551 cycles and powers off at 316,893,155 cycles. xv6
  reaches the shell and completes `ls`; the earlier stall was a race in the
  xv6 simulation console patch (RX interrupts plus polled `consoleread`),
  fixed by `IER=0`. The original `Project_brief.txt` was moved unchanged to
  `docs/reference/project-brief.md`.

What does not exist yet: M6 prediction/caches, selected riscv-arch-test
(waived), and module-level M1 unit benches (waived). M3 uses a combinational
PTW/TLB and serialized RAM atomics, not final memory/cache/commit-stage
behavior; see its report for the exact limitations. M4 uses the in-order
`core_m4` reference plus the Linux-only fixes in ADR 0012, not the final OoO
backend. M1-M4 are accepted; M5 gates are complete pending review.

Host snapshot (macOS arm64, Darwin, 8 cores, 8 GiB RAM, ~55 GiB free disk
after installing build tools, Spike, Lima, and the VM):

| Tool | Observed | Notes |
|---|---|---|
| Verilator | 5.054 | present |
| QEMU system-riscv64 | 11.1.3 | present; Linux platform reference |
| dtc | 1.8.1 | present |
| `riscv64-elf-gcc` | 16.2.0 | **present** at `/opt/homebrew/bin`; bare-metal ELF toolchain, not Linux |
| `riscv64-elf-*` binutils | present | objcopy/readelf/objdump/etc. |
| Spike | **1.1.1-dev**, built from shallow source | `/opt/homebrew/bin/spike` symlink to `~/Miscellaneous/brian-tools/spike-install/bin/spike` |
| Lima / limactl | **2.3.0**, Debian 13 aarch64 VM `brian` running | 2 CPUs, 4 GiB, 20 GiB disk; no Docker |
| Docker / Podman | deliberately absent | user does not want Docker |
| `qemu-riscv64` user-mode | missing on host | optional; `qemu-user-static` is installed in the VM |
| Yosys | missing | optional; synthesis is not a v1 gate (Q-03 default) |
| `riscv64-linux-gnu-gcc` | not used | the musl-cross-make toolchain is the Linux build toolchain |
| Linux rv64ima/lp64 musl toolchain | **GCC 9.4.0**, installed | `~/toolchain` in the `brian` Lima VM; static userspace smoke passes |

**Toolchain nuance:** `riscv64-elf-gcc` is a bare-metal toolchain. Its multilib
list contains `rv64imac/lp64` and `rv64imafdc/lp64d`, not `rv64ima/lp64`. It is
intended for firmware/ISA-test code with `-march=rv64ima -mabi=lp64 -nostdlib`;
because its libc multilibs contain C, linking its C library may pull compressed
instructions. Verify every linked artifact with `objdump` before relying on it.
It is **not a proven substitute** for a Linux-capable toolchain targeting
`rv64ima`/`lp64`; the kernel/BusyBox/musl build must happen in a Linux
environment with a matching libc/toolchain. This distinction must be proven in
M0, not assumed.

Disk and memory are constrained: keep VMs small (Lima recommended over
Colima because no Docker is wanted), use shallow clones (`--depth 1`) or
release tarballs, delete build trees, and do not archive waveforms except for
failing tests. A 4 GiB VM alongside Verilator is safer than a large VM.

## 4. User decisions (resolved Q-01 to Q-19)

These answers are binding. `docs/06-open-questions.md` keeps the original
question framing; this table is authoritative. ADRs 0002-0008 are written and
accepted; M0 gates and the report are complete and awaiting user review.

| Q | Answer | Implication / action |
|---|---|---|
| Q-01 | May use **Colima and Lima, not Docker**; `riscv64-elf-*` toolchain is already installed via Homebrew; may install Spike via brew or source; may install other packages; network downloads allowed; preserve disk. | Completed: bare-metal GCC, real Spike, Lima VM, and a musl-cross-make Linux `rv64ima`/`lp64` toolchain are installed. **Homebrew's `spike` formula is the LEGO SPIKE cask**; real Spike is a shallow source build. Keep disk use low. |
| Q-02 | Use **Solderpad Hardware License 2.1**; **no `brian_` module prefix**; module names unprefixed (unique). | `LICENSE` and `LICENSE-APACHE` are present; `third_party/THIRD_PARTY.md` is the manifest. Choose unique module names without a prefix. |
| Q-03 | Default: **simulation-first**, lint gate, optional Yosys synthesis smoke check when available. | No FPGA/ASIC timing or PPA gate; no Yosys requirement for M0. |
| Q-04 | Default: **8250 UART + PLIC console**, minimal SBI. | Do not make an SBI console a boot dependency; SBI DBCN optional. |
| Q-05 | Default: **ROB-resident undo** with branch-ROB-index checkpoints, and **commit-stage CSR/AMO/LR/SC/fence/device-load effects** with targeted flushes. | ADRs 0005/0006 are accepted; do not silently switch to fully speculative CSRs/atomics. |
| Q-06 | Default: **trap-only misaligned policy**; revisit only if Linux needs hardware fixup. | Document as a limitation; verify at M3/M4. |
| Q-07 | Default: **current Linux LTS, BusyBox 1.36+, static musl**, pinned downloads/checksums. | Final exact versions pinned in M0/M4; stop if the image exceeds the memory map. |
| Q-08 | Default: **30-minute local Linux boot budget**; Linux nightly/manual, not a PR gate; local commits. | Record measured boot time; no silent test shortening. |
| Q-09 | Default: **local commits only; no push until M0 review**. | **Do not push** without explicit user approval. Remote is `git@github.com:Ali-TaHiR-090/Brian.git`. |
| Q-10 | **Yes**, use a pinned Spike and a normalized commit-log diff. | Spike 1.1.1-dev is installed; the full ISA runner/commit diff is M1 work. Compare PC, instruction, rd, wdata, memory, traps. |
| Q-11 | Reference core **decodes/executes/commits 1 per cycle**; 2-wide fetch preserved. | In-order reference is a platform/reference brick, not the final microarchitecture. |
| Q-12 | Default: **waveforms only on failures**, no waveform archive in git. | Use FST/VCD only when debugging; keep the repo lean. |
| Q-13 | **Functional simulation only.** | No timing, frequency, PPA, or FPGA claims. |
| Q-14 | **Yes, stock xv6-riscv**; minimal documented patches if unavoidable. | Boot it directly at 0x8000_0000 with its own M-mode start; QEMU xv6 is the reference. |
| Q-15 | **Minimal SBI is acceptable**; OpenSBI optional. | v1 SBI: BASE/TIME/IPI/SRST/HSM probe; DBCN optional. |
| Q-16 | **QEMU default OpenSBI firmware is acceptable as the control**; future choice may change. | Archive the QEMU control transcript; platform deviations documented. |
| Q-17 | Default: **no trace-driven sizing model at M0**. | Use analytic sizing; validate with M5 counters. |
| Q-18 | Default: English docs, guided reading list per milestone. | Keep the teaching notes; cite specs/textbooks. |
| Q-19 | **May clone reference cores, but not full history**; no vendored code. | Use `git clone --depth 1`; keep clones outside the repo; cite; never copy code. |

The recommended defaults in `docs/06-open-questions.md` are now accepted
answers. Do not re-ask them unless a new fact contradicts one.

## 5. Design snapshot

Provisional but user-settled configuration:

| Item | Value |
|---|---|
| Fetch | 2-wide, 8-byte-aligned block per request; 4-byte redirects; FIB 8 |
| Final core widths | decode/rename/commit 2/2/2 |
| Reference core | 2-wide fetch, 1-wide decode/execute/commit, 5-stage |
| Issue ports | 3: ALU0, ALU1 + MUL/DIV, LSU |
| Result buses | 3 execute + 1 commit-stage write port |
| Integer IQ / LSU IQ | 16 / 12, circular, age matrix |
| ROB / PRF / free list | 96 / 160 tags / 128 entries; 8-bit tags and sequence |
| Branch recovery | ROB-resident undo; checkpoint = branch ROB index; 2 undo entries/cycle target |
| LQ / SQ | 24 / 16 |
| Branch prediction | none through M5; BTB/BHT/RAS in M6 |
| Caches | none through M5; I-cache then I+D write-through in M6 |
| MMU | Bare + Sv39, 4K/2M/1G, ASID, hardware A/D, ITLB 16, DTLB 32, shared walker |
| PMP | 8 entries, TOR/NA4/NAPOT |
| Memory | one LSU port; separate I/D simulation channels; fixed latency; byte-mask stores |
| PMA | RAM normal/executable; MMIO device/non-executable; **device loads execute only at commit** |
| System ops | CSRs, AMOs, LR/SC, fences, MMIO loads, ecall/ebreak, mret/sret at commit with targeted flushes; no fake instructions |
| Misaligned | precise trap; no hardware split access in v1 |
| Platform | QEMU virt map; RAM 128 MiB at 0x8000_0000; UART 0x1000_0000 IRQ 10; PLIC 0x0c00_0000; CLINT 0x0200_0000; test finisher 0x0010_0000; boot ROM 0x1000 |
| Console/SBI | 8250 + PLIC; minimal M-mode SBI for timer/IPI/reset; console via UART |
| Images | kernel 0x8020_0000, DTB 0x8220_0000, initramfs 0x8400_0000 |

Sizing is analytic, not measured: 12-cycle load latency, 22% loads, 96-entry
ROB covers about 21 loads in flight; PRF = 96 + 32 + 32 = 160; 8-bit tags keep
96 live entries below half of 256. M5 counters are the first validation. Do not
claim IPC, frequency, area, or boot time before it is measured.

Key policy reminders:

- The core is stronger than RVWMO: stores visible in program order, no
  speculative disambiguation, conservative load issue.
- UART/PLIC reads are side-effecting; speculative device reads are forbidden.
- CSR/AMO commit-stage execution is a deliberate v1 tradeoff; only control
  CSRs cause targeted younger flushes.
- The in-order core may use a serialized CSR/atomic path; the OoO core must not.
- `satp`/`sfence`/`fence.i`/control CSR writes flush younger instructions so
  no stale translation or fetched instruction commits.

## 6. Milestone gates (summary)

Full detail: [docs/03-milestones.md](docs/03-milestones.md).

| Milestone | Must produce | Pass means |
|---|---|---|
| M0 | Docs/ADRs, license, toolchain/env check, lint/unit harness, behavioral memory/UART/finisher models, toy non-pipeline top | `make lint` zero warnings; `make test-unit` passes; environment check passes; **no pipeline RTL**; report with logs. CLINT/PLIC are M2 |
| M1 | In-order RV64I, boot ROM, UART hello, commit trace, Spike diff | Exact hello; 54/54 riscv-tests; zero Spike mismatches; ACT4/unit benches waived by ADR 0009 (accepted) |
| M2 | M/S/U, CSRs, traps, PMP, CLINT, PLIC, UART IRQ, minimal SBI, firmware | Directed tests pass; timer/UART interrupts; SBI works; no hangs |
| M3 | Sv39/PTW/TLB, A extension, fences, misaligned traps, xv6 | MMU/atomic/fence tests; xv6 shell and scripted command; QEMU comparison |
| M4 | Linux Image, DTB, BusyBox initramfs, firmware, build/run scripts | Kernel banner to BusyBox shell; `uname -a`, `cat /proc/cpuinfo`, `poweroff`; QEMU control; boot budget |
| M5 | OoO backend per baseline, recovery, tracing, counters, docs | All prior gates pass; zero trace mismatches; recovery soak; Linux/xv6 still boot; IPC measured vs in-order (target ≥1.2x or ADR remedy) |
| M6 | BTB/BHT/RAS, optional I/D caches, performance counters, final docs | Correctness with features; FENCE.I/FENCE tests; measured improvement or feature disabled/documented |

M7 is optional. Do not skip gates or mark a milestone passed without the exact
commands and raw logs under `docs/reports/mN/`.

## 7. M0-M5 accepted; M6 not started

**M4 is accepted. M5 is accepted 2026-12-01. Do not start M6.**

Accepted and verified:

- **M0 (accepted 2026-11-22):** environment, license/naming, ADRs 0001-0008,
  scaffolding, behavioral memory/UART/finisher, non-pipeline toy, reports.
- **M1 (accepted 2026-11-24 under ADR 0009):** in-order RV64I core, boot ROM,
  hello, ELF loader, commit trace, 54/54 `rv64ui`, 54/54 Spike trace matches.
- **M2 (accepted 2026-11-27):** M/S/U, precise traps, delegation, PMP,
  CLINT/PLIC/UART interrupts, RV64M, firmware, minimal SBI; 7/7 directed,
  13/13 RV64M, M1 regression green. Design: ADR 0010.
- **M3 (accepted 2026-11-27):** Sv39/PTW/TLB, 4K/2M/1G, A/D, SUM/MXR,
  non-canonical/TLB faults, A extension, fences, xv6 shell/`ls`. Evidence:
  `docs/reports/m3/README.md`, `m3.log`, `xv6.log`, `m1-regression.log`,
  `m2-regression.log`, `lint.log`. Design: ADR 0011.
- **M4 (accepted):** minimal Linux 6.12.119,
  DTB, BusyBox 1.36.1 static-musl initramfs, M-mode SBI firmware
  (BASE/TIME/IPI/RFENCE/HSM/SRST plus legacy), QEMU/OpenSBI control. Evidence:
  `docs/reports/m4/README.md`, `m4.log`, `qemu.log`, build/regression logs.
  Design: ADR 0012.
- **M5 (accepted 2026-12-01):** OoO backend, ROB-resident undo, ordered
  memory issue, commit-stage system effects, two-lane trace, recovery soak,
  ISA 86/86, xv6, Linux/BusyBox, and prior regressions. Design: ADR 0013.

Final M3 commands (all pass; logs committed):

```text
make lint
make test-m3
make test-xv6
make test-isa
make test-m2
make test-um
make test-platform
make run-hello
make test-unit
```

M3 limitations are listed in the report; the important ones for M4/M5 are:
combinational PTW/TLB, serialized RAM-only atomics, no caches, documented xv6
simulation patches (16 MiB, ramdisk, polled UART, skipped junk fill), `ma_data`
excluded by the trap-only policy, and `lrsc` keeping functional evidence while
its exact SC failure timing is not diffed. The QEMU control is stock xv6.

Final M4 commands (all pass; logs committed):

```text
make lint
make m4-images
make test-m4
make test-linux
make test-m3
make test-xv6
make test-isa
make test-m2
make test-um
make test-platform
make run-hello
make test-unit
```

Next actions:

1. M5 is accepted; preserve its regression and use ADR 0013 as the baseline.
2. Do **not** start M6 until the user explicitly requests it.
3. Do not push; commit locally and report.

The M1 unit-bench/ACT4 waiver does not change the evidence rules: every new
mechanism needs directed tests and logs.

## 8. Operating rules

- Never claim a result without running the command and committing the log.
  "It should work" is not evidence. Missing tools are stated exactly.
- Read the relevant spec chapter before implementing; cite it in the module
  README/ADR/report. Use the RISC-V unprivileged/privileged specs, SBI spec,
  Linux RISC-V docs, xv6, Spike, QEMU, Hennessy & Patterson, Shen & Lipasti,
  and published core descriptions as references.
- No existing core is a template. No code copy. Shallow clone references only
  (Q-19); keep them out of the repo and cite ideas.
- Every non-obvious choice gets an ADR; a changed decision needs a new ADR.
  Update docs, module READMEs, and tests in the same change.
- SystemVerilog rules: one module per file; `always_ff`/`always_comb`; explicit
  widths; no latches/loops/negative edges; synchronous reset for control; no
  reset on large arrays; no `initial` in synthesizable RTL; valid/ready or
  valid/busy interfaces; comments explain why/invariants, not syntax.
- No testbench hierarchy references. Observe the SoC via trace ports and bound
  assertions. Every test has a timeout; a timeout is a failure.
- Keep generated artifacts, waveforms, images, and toolchain trees out of git.
  Small milestone transcripts and reports are committed.
- **Do not push** and do not create/delete remote branches without explicit
  approval. Local commits are expected at milestones.
- Be a mentor: explain tradeoffs, keep changes reviewable, avoid dumping a
  whole core in one response, and work milestone by milestone.
- Stop and ask before expanding scope: C/F/D/V, SMP, OpenSBI as a requirement,
  external devices, ABI/ISA changes, or weakening a test.

## 9. Known risks and current mitigations

See [docs/04-risks.md](docs/04-risks.md) for the full register. Highest:

1. **Linux-capable `rv64ima`/`lp64` toolchain and VM** — bare-metal GCC is
   present but not enough; prove the Linux toolchain/libc early.
2. **Linux platform/ISA requirements** — pin kernel, build without F/D/C, use
   QEMU control, stop for scope decisions.
3. **Rename/free-list/undo correctness** — invariants, unit benches,
   fixed-seed random tests, Spike state diffs, long soak.
4. **Speculative side effects** — PMA + commit-stage device/atomic/CSR effects.
5. **Precise exceptions/page faults** — directed cause tests and Spike CSRs.
6. **Simulation speed** — 30-minute boot budget, measure early, optional
   I-cache/BTB pull-forward by ADR.
7. **Disk/memory** — 8 GiB RAM, 67 GiB free; small Lima VM, no Docker, shallow
   clones, clean build dirs, no waveform archives.
8. **Recovery/performance under no prediction** — measure, M6 predictor, ADR
   for any threshold change.

## 10. Handoff checklist

- [ ] Read this file and the docs in section 1.
- [ ] Confirm `git status` is clean and inspect `git log` for the baseline.
- [ ] Do not re-ask Q-01..Q-19; they are resolved in section 4.
- [ ] Do not push; commit locally and report.
- [ ] Verify the environment with the commands in section 3/7 before installing
      anything; report versions and disk use.
- [ ] M0/M1 are accepted; review `docs/reports/m0/` and `docs/reports/m1/`.
- [ ] M2 is accepted; preserve its regression and use ADR 0010 as the baseline.
- [ ] Preserve the fixed 2-wide fetch and the learning-first rules.
- [ ] M3 is accepted; preserve its regression and use ADR 0011 as the baseline.
- [ ] M4 is accepted; use ADR 0012 as the baseline.
- [ ] M5 is accepted; use ADR 0013 as the baseline. Do not start M6 unprompted.

## 11. Useful commands

```text
git status --short --branch
git log --oneline -5
command -v verilator qemu-system-riscv64 dtc riscv64-elf-gcc spike limactl
riscv64-elf-gcc --version
riscv64-elf-gcc -print-multi-lib
df -h .
```

Remote: `git@github.com:Ali-TaHiR-090/Brian.git`. `origin/main` is
`0ba0359` unless the user has pushed since; local `main` is ahead with the
M0/M1/M2 commits. Do not push without explicit approval.
