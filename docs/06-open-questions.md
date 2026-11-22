# 06 — Pre-M0 questions and answers

**Status: RESOLVED 2026-11-22.** The user answered Q-01 to Q-19. This document
keeps the original question framing for context; the answer table below and
[AGENTS.md](../AGENTS.md) are authoritative. Formal ADRs 0002-0008 are written
at M0. Do not re-ask these unless a new fact contradicts an answer.

Host re-check on 2026-11-22: Verilator 5.054, QEMU 11.1.3, dtc 1.8.1,
`riscv64-elf-gcc` 16.2.0, Spike 1.1.1-dev, Lima 2.3.0, and a running Debian 13
VM are present. The installed `riscv64-elf` GCC is a **bare-metal ELF**
toolchain; a separate `rv64ima`/`lp64` musl toolchain (GCC 9.4.0) is installed
in the VM and its static userspace smoke passes. Yosys is missing and optional.
The machine is macOS arm64 with 8 cores, 8 GiB RAM, and ~54 GiB free disk.

## Answers

| Q | Answer |
|---|---|
| Q-01 | Lima/Colima allowed; **no Docker**. `riscv64-elf-*` GCC 16.2.0 is installed via Homebrew. May install Spike via brew or source; network allowed; preserve disk. Build the Linux toolchain/VM with Lima. Homebrew's `spike` cask is LEGO SPIKE, so the RISC-V Spike is built from shallow source. |
| Q-02 | Solderpad Hardware License 2.1 with Apache-2.0 base text; **no `brian_` module prefix**; unique unprefixed names. |
| Q-03 | Default: simulation-first, lint gate, optional Yosys synthesis check. |
| Q-04 | Default: 8250 UART + PLIC console; minimal SBI. |
| Q-05 | ROB-resident undo; commit-stage CSR/AMO/LR/SC/fence/device-load effects with targeted flushes. ADRs 0005/0006 accepted. |
| Q-06 | Default: trap-only misaligned policy; revisit only if Linux needs fixup. |
| Q-07 | Default: current Linux LTS, BusyBox 1.36+, static musl, pinned downloads. |
| Q-08 | Default: 30-minute local Linux boot budget; Linux nightly/manual; local commits. |
| Q-09 | Default: local commits only; **no push** until explicit approval. |
| Q-10 | Yes, pinned Spike with normalized commit-log diff. |
| Q-11 | Reference core is 2-wide fetch, 1-wide decode/execute/commit. |
| Q-12 | Default: waveforms only on failures. |
| Q-13 | Functional simulation only. |
| Q-14 | Yes, stock xv6-riscv; minimal documented patches if unavoidable. |
| Q-15 | Minimal SBI acceptable; OpenSBI optional. |
| Q-16 | QEMU default OpenSBI firmware acceptable as the control; future choice may change. |
| Q-17 | Default: no trace-driven sizing model at M0. |
| Q-18 | Default: English docs, guided reading per milestone. |
| Q-19 | May shallow-clone reference cores; no full history; no vendored code. |

Correction to the original Q-01 text below: the installed prefix is
`riscv64-elf-*`, not `riscv64-unknown-elf-*`; the earlier host check looked for
the wrong name. The toolchain is bare-metal only and does not remove the
Linux-capability risk.

## 1. Pre-M0 questions (resolved)

### Q-01 — How do we get a Linux build environment and RISC-V toolchains?

**Why:** The kernel, BusyBox, and libc must be built on Linux. macOS arm64
cannot build this stack natively with the available tools. The host has a
bare-metal `riscv64-elf` GCC but no Linux-capable GCC and no Spike.

**Options:**

1. **Install Lima (no Docker) and a Debian/Ubuntu arm64 VM** (selected).
   The existing `riscv64-elf` GCC covers firmware/ISA tests; build Spike and
   the Linux-capable `rv64ima`/`lp64` musl toolchain, then the kernel and
   BusyBox inside the Linux VM. Budget the VM at ~4 GiB; the host has 8 GiB,
   so builds and simulations should not overlap. Colima is also permitted,
   but Docker is not wanted.
2. Use an existing Linux machine or remote server (none was found on this
   host; a URL/host would be needed).
3. Use QEMU with a Linux VM and SSH into it, without Docker.
4. Build everything on macOS with a custom cross toolchain (not recommended;
   kernel build support is the problem, not GCC alone).

**Also required:** a Linux-capable `rv64ima`/`lp64` toolchain. The common
prebuilt Linux cross toolchains default to `rv64gc`/`lp64d`. The libc and
BusyBox must be built for `rv64ima`/`lp64` (soft-float, no compressed
instructions), or the binaries will not run on the core. A custom
musl-cross-make or crosstool-ng toolchain, pinned and built in the Linux VM,
is the likely path. This must be proven at M0, not assumed at M4.

**Question:** May I install Colima/Docker (or Lima) and the toolchains, and
which option do you prefer? Is network access allowed for downloads?

**Resolved:** Yes. Use Lima (or Colima), no Docker. Network downloads are
allowed. Preserve disk. The installed bare-metal GCC is `riscv64-elf` 16.2.0.

### Q-02 — License and names

**Why:** M0 requires a license, and the repository name/module prefix affect
every file.

**Options:** Solderpad Hardware License 2.1 (Apache-2.0-based, designed for
hardware) or Apache-2.0. For a learning RTL project, Solderpad 2.1 is the
conventional choice; Apache-2.0 is simpler if the project is mostly software.

**Questions:** Which license? Keep the name "Brian" and the directory/remote
as-is? Should modules carry a `brian_` prefix or use unprefixed, unique names?

**Resolved:** Solderpad Hardware License 2.1; keep the name "Brian"; use
unprefixed, unique module names.

### Q-03 — Is synthesis an acceptance gate, and for what target?

**Why:** "Synthesizable SystemVerilog" can mean lint-clean simulation RTL, a
Yosys synthesis check, FPGA implementation, or ASIC flow. The choice affects
memory arrays, reset, multiplier implementation, and whether area/timing is
part of a milestone. The brief says PPA is not a goal, but M0 mentions resource
cost.

**Options:**

1. **Simulation-first with synthesizable style and a lint gate; add a Yosys
   synthesis smoke check when Yosys is available** (recommended).
2. A specific FPGA board/family (which one?) with a synthesis/implementation
   gate.
3. ASIC-style synthesis and timing, which is out of scope unless explicitly
   requested.

**Question:** Which one? Is Yosys allowed/needed on the host?

**Default if unanswered:** option 1; no PPA or FPGA claims.

### Q-04 — Console/SBI path

**Why:** The brief allows 8250+PLIC or an SBI console. xv6 uses the 8250 UART
and PLIC; Linux can use either. The choice changes M2/M3 work.

**Recommendation:** 8250 UART + PLIC as the primary console for both xv6 and
Linux, with a minimal M-mode SBI for timer/IPI/reset. This matches QEMU virt,
exercises external interrupts, and avoids an SBI console dependency. An SBI
DBCN console can be added later for firmware debugging.

**Question:** Approve this path, or require an SBI console for the first boot?

**Default if unanswered:** 8250 + PLIC + minimal SBI.

### Q-05 — Recovery and commit-stage policy approval

**Why:** The DSE proposes two deviations in mechanism (not in external
behavior) from the brief's wording:

1. **ROB-resident undo log** instead of a separate history-buffer array. The
   undo metadata lives in the ROB; a branch checkpoint is its ROB index. It is
   the same history-buffer/undo family and avoids a duplicate array and
   free-bitmap snapshots.
2. **Commit-stage CSR/AMO/LR/SC/FENCE/device-load effects**, with targeted
   younger-instruction flushes for control CSRs. This avoids machine-wide
   drains and fake instructions, but it does not execute CSRs/atomics fully
   speculatively. Pure CSR reads/writes do not flush younger instructions;
   `satp`/`sstatus`/`mstatus`/`pmpcfg`/`sfence.vma`/`fence.i` do.

**Question:** Approve these as the M5 baseline (recorded in ADRs), or require
fully speculative CSR/atomic execution from the start?

**Default if unanswered:** the proposed design; M0 ADRs record it, and it can
be revisited at M5 with measurements.

### Q-06 — Misaligned load/store policy

**Why:** The brief allows hardware support or a documented trap/fixup path.
The choice affects M3/M4 and userland compatibility.

**Recommendation:** precise trap (`load/store address misaligned`) with no
hardware split access. Linux/S-mode software is responsible for fixup; the M4
boot verifies whether the chosen binaries need it. If they do and the kernel
cannot handle it, hardware split access becomes an M4/M5 ADR. Atomics require
natural alignment.

**Question:** Approve trap-only policy for v1?

**Default if unanswered:** trap-only, documented as a limitation.

### Q-07 — Linux, BusyBox, libc, and download policy

**Why:** The image versions determine ISA checks, DT bindings, and build
requirements.

**Questions:** Which Linux version (recommend a current LTS line, pinned at
M0) and BusyBox version? Static BusyBox with musl (recommended for a minimal
initramfs) or glibc? May scripts download kernel/BusyBox/toolchain sources,
and from where? What is the maximum kernel/initramfs size for the fixed memory
map (32 MiB kernel, 64 MiB initramfs)?

**Default if unanswered:** current Linux LTS, BusyBox 1.36+, static musl,
downloads with pinned versions and checksums; stop if the kernel image exceeds
the map.

### Q-08 — Simulation and CI budget

**Why:** A Linux boot can take minutes to hours in Verilator. The acceptance
criteria need a wall-clock budget, and CI needs a policy.

**Questions:** Is a local Linux boot budget of 30 minutes (starting point)
acceptable? How long may CI run? Is GitHub Actions allowed (the repo has a
GitHub remote), and may I push commits/CI config when you approve? Should
Linux boot be a PR gate or nightly/manual?

**Default if unanswered:** 30-minute local budget; Linux is nightly/manual,
not a PR gate; nothing is pushed without your explicit approval.

### Q-09 — Repository publication and remote

**Why:** `origin` is `git@github.com:Ali-TaHiR-090/Brian.git`. The local repo
has no commits yet. The brief does not say whether work is public.

**Questions:** Keep commits local for now (recommended until M0), or push to
the remote? Should the repository be public or private? Should the license and
docs be visible before the first milestone?

**Default if unanswered:** local commits only; no push.

## 2. Before M1 (not M0-blocking if defaults accepted)

### Q-10 — Spike version and commit-log format

May I build a pinned Spike from source and use its commit-log output as the
golden trace? The diff will compare PC, instruction, rd, wdata, memory effect,
and exceptions, with a small documented normalization. If Spike is unavailable
on the host, a Linux VM build is acceptable.

### Q-11 — Reference-core width

The fixed 2-wide fetch is preserved in the in-order reference, but the
reference decodes/executes/commits 1 per cycle to reduce risk (M1-M4). The
final OoO core is 2-wide throughout. Is that acceptable, or should the
reference also be 2-wide decode/commit?

### Q-12 — Debug and waveform expectations

Should every milestone archive waveforms (`--trace-fst`) or only failures?
Which viewer do you use (GTKWave/Surfer)? Waveforms are large; the default is
to archive only on failing tests and keep FST dumps out of git.

### Q-13 — Clock/frequency target

Is this functional simulation only, or is there a target clock/frequency for
an FPGA/ASIC? If functional only, no timing constraint is claimed. If FPGA,
name the board/family and whether the multiplier should map to DSPs.

## 3. Before M3/M4

### Q-14 — xv6 source and patch policy

Use stock `xv6-riscv` (recommended) linked at 0x8000_0000 with its own M-mode
start, no platform patches if our PLIC/UART/CLINT match QEMU virt. If a patch
is needed, it will be minimal, documented, and license-checked. Approve?

### Q-15 — SBI version and OpenSBI

Minimal SBI is recommended for v1 (BASE/TIME/IPI/SRST/HSM probe). OpenSBI is
an optional M7 path. Confirm that a minimal SBI is acceptable and that OpenSBI
should not block the first Linux boot.

### Q-16 — QEMU control boot

At M4, the same kernel/initramfs will be booted under QEMU as a platform
control, with transcript differences documented. Is QEMU's default OpenSBI
firmware acceptable as the control, or do you want a QEMU run of our firmware
(which requires resolving the firmware loading/DTB handoff details)?

## 4. Optional scope

### Q-17 — Trace-driven sizing model in M0

The sizing in the DSE is analytic. A small trace-driven occupancy model (no
RTL) could compare ROB/IQ sizes using Spike or M1 traces. This is extra M0
work; recommended only if you want quantitative sizing before M5. Default: no;
use analytic sizing and validate with M5 counters.

### Q-18 — Teaching cadence and documentation language

Documents are in English. Should each milestone include a short guided reading
list and a walkthrough (recommended), or code-first notes? Any preferred
textbook chapters or reference order?

### Q-19 — Third-party study material

May I clone reference cores (BOOM/SonicBOOM, CVA6, Ibex, Rocket, XiangShan)
locally for conceptual study, with nothing vendored or copied? Or should
references be limited to specifications, papers, and textbooks?

## 5. Selected answer set (2026-11-22)

```text
Q-01: Lima (no Docker) arm64 Linux VM; existing riscv64-elf bare-metal GCC;
      Spike via brew or shallow source; musl-cross-make rv64ima/lp64 in VM.
      Network downloads allowed; preserve disk.
Q-02: Solderpad 2.1; keep "Brian"; unprefixed unique module names.
Q-03: Simulation-first; lint gate; Yosys synth smoke check optional.
Q-04: 8250 + PLIC console; minimal SBI; no SBI console dependency.
Q-05: Approve ROB-resident undo and commit-stage CSR/atomic effects.
Q-06: Trap-only misaligned policy; revisit if Linux needs fixup.
Q-07: Current Linux LTS + BusyBox 1.36+ + static musl; downloads pinned.
Q-08: 30-minute local Linux boot budget; nightly/manual Linux; local commits.
Q-09: Local commits only; no push until M0 review.
Q-10: Yes, pinned Spike; normalized commit-log diff.
Q-11: Yes, 1-wide in-order reference backend; 2-wide fetch preserved.
Q-12: Waveforms on failures only.
Q-13: Functional simulation only.
Q-14: Stock xv6; minimal documented patches.
Q-15: Minimal SBI; OpenSBI is optional.
Q-16: QEMU default firmware control.
Q-17: No trace-driven model at M0.
Q-18: English; guided reading list per milestone.
Q-19: Local shallow clones allowed; no vendored code.
```

All questions are resolved. M0 can start after the environment actions in
[AGENTS.md](../AGENTS.md) section 7. Q-07 through Q-09 are pinned during M0;
Q-10 through Q-13 are prerequisites for M1.
