# 04 — Technical risks and retirement plans

**Status: LIVING.** M0-M3 are accepted; M4 gates are complete pending review.
The register remains active for M5-M6. Observed facts and retirement evidence
are in the milestone reports under `docs/reports/`.

Scoring: Likelihood and impact are H/M/L judgments. "Retirement" means a
concrete action whose result can be shown in a milestone report. Residual risk
is what remains after the action.

## 1. Ranked register

| ID | Risk | Likelihood | Impact | Retire by |
|---|---|---|---|---|
| R-01 | Toolchain/host availability (retired for M0; residual kernel-toolchain compatibility) | L | M | M0 gate; re-check M4 |
| R-02 | Linux requires ISA/platform behavior beyond the plan (C/F/D, Sstc/Svade, misaligned, DT/SBI details) | M | H | M2-M4 |
| R-03 | Rename/free-list/undo bugs corrupt architectural state | H | H | M5 |
| R-04 | Speculative side effects from MMIO, atomics, or CSR writes | M | H | M3-M5 |
| R-05 | Imprecise exceptions or commit ordering with page faults | M | H | M3-M5 |
| R-06 | Memory-ordering or forwarding bugs cause deadlock/wrong data in xv6/Linux | M | H | M3-M5 |
| R-07 | Linux simulation is too slow on the available host; boot budget missed | M | H | M1/M4 |
| R-08 | No branch prediction makes M5 IPC unacceptable; recovery dominates | H | M | M5-M6 |
| R-09 | RTL/lint/synthesis style drift, X-propagation, or unsupported SVA | M | M | Continuous |
| R-10 | Scope creep (caches, predictor, PLIC devices, OpenSBI, SMP, compression) | M | M | Continuous |
| R-11 | Non-reproducible images/tool versions; stale DTB/initrd patching | M | M | M0/M4 |
| R-12 | License or third-party code contamination | L | H | Before RTL |
| R-13 | Unknown synthesis/FPGA target forces memory/reset/timing changes late | M | M | M0 |
| R-14 | Verification-infrastructure drift; false-green tests | M | M | Continuous |
| R-15 | xv6 platform mismatch discovered late (PLIC/UART/timer forwarding) | M | M | M2-M3 |
| R-16 | Undo recovery is slow or hard to make correct; performance target missed | M | M | M5 |

## 2. Detailed retirement plans

### R-01 — Toolchain and Linux build host

**Status: retired for M0.** The host has Verilator 5.054, QEMU 11.1.3,
dtc 1.8.1, Spike 1.1.1-dev, Lima 2.3.0 with a running Debian 13 VM, a
bare-metal `riscv64-elf` GCC 16.2.0, and a verified musl-cross-make
`rv64ima`/`lp64` toolchain (GCC 9.4.0). `make bootstrap-check` and the Linux
static-userspace smoke pass; see `docs/reports/m0/`. Yosys is absent and
optional. The residual risk is GCC 9.4/kernel compatibility at M4, recorded
below; the first-order availability risk is closed.

**Retirement**

1. Install a small Lima Linux VM (no Docker; the user allows Colima too, but
   Lima is simpler for this purpose). 8 GiB RAM and 8 cores are sufficient if
   the VM is sized deliberately; the Verilator build and kernel build should
   not run at the same time.
2. Pin the installed bare-metal `riscv64-elf` GCC 16.2.0 for firmware/ISA
   tests, and build a Linux cross toolchain/libc capable of `rv64ima`/`lp64`
   and static BusyBox in the VM. Verify the ABI and ISA with `readelf`/
   compiler macros, not assumptions.
3. Build/install Spike and confirm a bare-metal ELF runs and logs commits.
   This is done: Spike 1.1.1-dev is built from source and `make spike-smoke`
   passes.
4. Record versions and install commands in `scripts/bootstrap.sh --check` and
   the M0 report.

**Pass signal:** `scripts/bootstrap.sh --check` exits 0; a bare-metal
`rv64ima` hello runs on Spike and in Verilator; a trivial static
`rv64ima`/`lp64` userspace ELF builds. A full kernel build can remain an M4
gate, but the toolchain/ABI check must pass earlier. If no `rv64ima`/`lp64`
toolchain is obtainable, stop and ask: allowing C or changing ABI is a scope
change, not an implementation detail.

**Residual:** version drift between the bare-metal and Linux toolchains;
pinned by R-11.

### R-02 — Linux requirements beyond the planned ISA/platform

**Why:** Linux's minimum RISC-V requirements change across versions. Possible
surprises: ISA extension checks in the device tree, Svade/Svadu expectations,
Sstc, misaligned-access behavior, Zicbo*, PLIC/DT bindings, SBI extension
requirements, or a libc/BusyBox built with F/D/C. The brief forbids silently
expanding ISA scope.

**Retirement**

- Pin one kernel version and read its RISC-V requirements before M2; record
  them in the Linux bring-up log.
- Build with a configuration that explicitly disables F/D, modules, and
  compressed instructions; verify the resulting Image/DTB ISA strings.
- Boot the same kernel/initramfs under QEMU as a control at M4.
- At the first mismatch, classify it: configuration, platform bug, or missing
  ISA. Configuration/platform bugs are fixed; missing ISA features stop the
  milestone for a user decision (ADR), per the brief.

**Pass signal:** M4 transcript plus QEMU control; documented list of every
kernel-required feature and where it is implemented. No undeclared ISA
expansion.

**M4 result:** Linux 6.12.119 boots to BusyBox with `rv64ima`/`lp64`, no C/F/D,
Sv39 through `no4lvl`, and the same kernel/DTB/initramfs reach the shell under
QEMU/OpenSBI. The only L RTL changes found were CSR-immediate decoding and a
Linux-fixmap global TLB flush; they are isolated in `core_m4` by ADR 0012.

**Residual:** kernel behavior may differ from QEMU; mitigated by the boot log
and the reference.

### R-03 — Rename/free-list/undo correctness

**Why:** The OoO backend's state is the most bug-prone part of the project.
Double allocation, leaked tags, stale RAT entries, wrong undo order, or a lost
ready bit can pass short tests and fail under long boots.

**Retirement**

1. Build unit benches for free list, RAT, undo walk, ROB allocation/commit,
   and recovery before integrating them.
2. Assert the invariants in architecture section 7.11: tag conservation,
   no duplicate commit/allocation, no free while referenced, no issue of
   invalid entries, RAT/free-list equivalence after recovery.
3. Add randomized branch/exception/recovery tests with fixed seeds; compare
   full architectural state against Spike and the in-order core.
4. Bring up the OoO backend on ISA tests before xv6/Linux; every bug becomes a
   regression test.
5. Run a long assertion soak on Linux/benchmarks, not just short tests.

**Pass signal:** zero assertion failures and zero Spike mismatches for the
pinned ISA/random suites and the soak; the M5 report records seed lists and
cycle counts. If undo remains unfixable, activate R-16 fallback (ROB replay)
via ADR.

### R-04 — Speculative side effects

**Why:** A normal OoO core may execute loads speculatively. UART RBR and PLIC
claim reads have side effects; AMO writes and CSR writes must not occur before
commit. Violating this can lose console characters or corrupt device state in
ways that are hard to trace back.

**Retirement**

- Fixed PMA decode classifies RAM as normal and all device ranges as
  non-executable and side-effecting.
- Device loads issue only at commit; device stores and AMOs perform memory
  effects at commit; CSR effects are commit-stage.
- Directed tests: speculative path with a mispredicted branch around a UART
  read and a PLIC claim; verify no extra reads. AMO/CSR mispredict tests; verify
  no side effect before commit.
- Long Linux boot with console integrity checks.

**Pass signal:** tests show no device access from a squashed instruction and no
AMO/CSR effect from an uncommitted instruction; xv6/Linux console transcripts
are byte-exact.

### R-05 — Precise exceptions and commit ordering

**Why:** Page faults can be detected in the walker, load faults at execute,
store faults at commit, and interrupts at commit boundaries. A single
out-of-order path that lets a younger instruction commit or writes a faulting
load's destination breaks the OS.

**Retirement**

- Record faults in ROB entries, take them only at the head, suppress faulting
  writebacks and dependents.
- Directed fault tests for every cause in the architecture table, including
  fetch page faults and a fault after a mispredicted branch.
- Spike comparison of `mepc/scause/mtval` and architectural registers for
  directed tests.
- xv6/Linux boot as integration coverage.

**Pass signal:** all directed exception tests and the exception priorities
match Spike; no younger commit after a trap; the M3/M5 reports list the tests.

### R-06 — Memory ordering, forwarding, and atomics

**Why:** xv6 and Linux rely on AMOs for locks. Byte-granular forwarding,
partial overlaps, conservative load issue, and commit-stage atomics interact.
A forwarding bug or a lost wakeup can hang rather than fail visibly.

**Retirement**

- Unit tests for forwarding (all alignments and partial overlaps), unknown
  store address stalls, and store buffer backpressure.
- ISA/atomic tests plus directed LR/SC reservation tests; AMO values compared
  with Spike.
- xv6 boots and runs its shell; Linux boots; both exercise locks and device
  access.
- Add a timeout to every test so a hang is a failure, not a pass.

**Pass signal:** forwarding/atomic suites pass; xv6 and Linux boot; no test
timeouts; console and shell output correct.

### R-07 — Simulation speed and boot budget

**Why:** Verilator on an 8 GiB host, a full Linux boot, and a no-cache/no-
predictor core can be slow. The brief requires a Linux boot, not a time
target, but an unbounded boot makes iteration impossible. A container VM also
competes for RAM.

**Retirement**

- At M1, measure instructions/cycle and simulated cycles/second on the
  in-order core; record the host and Verilator flags.
- Keep memory latency a parameter; use a small initramfs and a minimal kernel
  config; avoid debug waveforms in the boot run.
- Set the M4 wall-clock budget before the first boot. If missed, evaluate
  pulling the I-cache or a small BTB forward with an ADR; do not quietly
  shorten tests.
- For CI, run a Linux smoke test only where the runtime budget is available;
  otherwise run it locally and archive the log.

**Pass signal:** an M1/M4 timing report with exact commands; M4 boot inside the
agreed budget or an ADR for the remedy.

**M4 result:** the M4 run reaches the shell at 271,238,387 cycles and
finishes with poweroff at 368,283,115 cycles in 252.74 s wall time, inside the
30-minute budget; see `docs/reports/m4/README.md`.

### R-08 — Performance without prediction

**Why:** With static not-taken prediction, every taken branch, JAL, and JALR
redirects. That is expected to dominate M5 CPI. The OoO backend may show only
modest gains over the in-order core, and recovery cost may be high.

**Retirement**

- Measure branch mix, redirect rate, undo depth, and recovery cycles from M1
  onward.
- Keep the recovery engine's undo width and front-end redirect latency
  measurable; use the DSE revisit triggers.
- Evaluate a BTB/BHT earlier than M6 only by ADR if M5 performance is
  unusable; otherwise keep correctness-first sequencing.
- Report the measured IPC rather than assuming a speedup.

**Pass signal:** M5 performance report with per-benchmark IPC and recovery
counters; an ADR if the 1.2x target is missed.

### R-09 — RTL, lint, X, and assertion style

**Why:** Verilator lint is necessary but not sufficient; synthesis semantics,
uninitialized arrays, SVA support, and testbench visibility rules can drift.

**Retirement**

- Lint CI with `-Wall` from M0; every waiver is reviewed and documented.
- Style guide and module README template at M0; no `initial`, no latches, no
  unsupported constructs.
- Use assertions in the Verilator-supported subset; bind them at the SoC top.
- Add a synthesis check (Yosys or vendor tool) when available; the current
  host lacks Yosys, so this is an M0 tool decision, not a claim.
- Reset audit and X-assign test configuration; no reliance on uninitialized
  state.

**Pass signal:** lint zero warnings; a synthesis check runs or is explicitly
waived by the user; no assertion is compiled out silently.

### R-10 — Scope creep

**Why:** Caches, predictors, PLIC devices, OpenSBI, SMP, compressed
instructions, and virtualization are all tempting and all can consume the
project.

**Retirement**

- Non-goals and milestone gates are explicit. M7 is optional.
- Every expansion needs an ADR with a scope/cost statement and user approval.
- The first Linux boot has no caches/predictor; performance features come after
  correctness.
- "Stop and ask" points: required C/F/D, toolchain/ABI change, multi-hart,
  external devices beyond the UART.

**Pass signal:** M0-M6 reports show no unapproved scope; ADR index is current.

### R-11 — Reproducibility

**Why:** Linux images, BusyBox, dtc, Spike, QEMU, and Verilator versions
interact. A DTB with stale initrd pointers is a silent boot failure.

**Retirement**

- Pin versions in `scripts/bootstrap.sh --check`, the Linux container, and
  the image manifest.
- Build scripts are non-interactive, use checksums, and keep sources/artifacts
  outside git.
- The M4 DTB uses a fixed 8 MiB initramfs window (804 KiB currently used) and
  records the SHA-256 of every image/config in the report. Regenerate the DTB
  if the reserved window ever changes.
- Rebuild from clean at least once per milestone.

**Pass signal:** clean rebuild produces the recorded hashes (or documented
nondeterminism) and boots; the report lists all versions.

**M4 result:** pinned Linux/BusyBox versions, configs, source checksums, and
image hashes are in `sw/m4/README.md` and
`docs/reports/m4/artifacts.sha256`; `make m4-images` rebuilds the image set.

### R-12 — License and third-party contamination

**Why:** RTL licenses differ; copying GPL/vendor code into a permissive repo is
a legal problem and violates the clean-room rule.

**Retirement**

- Choose the license before any RTL is written.
- Maintain `third_party/THIRD_PARTY.md`; no vendored code without a license
  review.
- Reference existing cores conceptually; write our own RTL from specs and
  papers; cite sources.
- Do not patch GPL kernel sources into the repository without compliance; keep
  patches minimal and documented.

**Pass signal:** license file present, ADR/decision recorded, third-party
manifest reviewed at M0/M4.

### R-13 — Synthesis/FPGA target

**Why:** "Synthesizable" can mean lint-clean only or must map to an FPGA. If a
real board or ASIC flow is required, memory arrays, reset, DSP use for the
multiplier, and timing constraints change the design.

**Retirement**

- Answer the synthesis-target question at M0. If simulation-only, say so and
  still follow synthesizable style.
- If FPGA, pick the family and memory style (BRAM inference vs registers) and
  add a synthesis smoke test.
- Keep caches/queues parameterized but not over-generalized.

**Pass signal:** M0 records the target; lint/synth evidence matches it.

### R-14 — Verification infrastructure drift

**Why:** Tests that pass for the wrong reason, stale logs, hierarchical
testbench references, or untracked exclusions create false confidence.

**Retirement**

- Commit trace port from M1; no DUT hierarchy references; assertions via bind.
- Every test has a timeout and a self-checking result; no "looks right" tests.
- Reports archive raw logs and a normalized diff, with the diff script in the
  repo.
- CI runs lint/unit/ISA; Linux smoke is scheduled where practical.
- A failing test stops the milestone.

**Pass signal:** reproducible gate run from a clean checkout; report references
only committed scripts and logs.

### R-15 — xv6 platform mismatch

**Why:** xv6-riscv uses the 8250 UART, PLIC, CLINT, Sv39, and its own M-mode
start. A subtle PLIC context/IRQ mismatch can hang before the shell.

**Retirement**

- Implement the QEMU-virt PLIC/CLINT/UART layout (source 10, S-context) and
  test each device independently at M2.
- Boot stock xv6 with no platform patches if possible; if a patch is required,
  document why and keep it minimal.
- Use QEMU xv6 as the reference transcript.

**Pass signal:** M3 xv6 shell + command transcript; QEMU comparison; no hang.

### R-16 — Recovery performance/correctness fallback

**Why:** ROB-resident undo is compact but recovery is O(window) and depends on
reverse-walk ordering. A late discovery can threaten M5.

**Retirement**

- Recovery engine unit bench and invariants before integration.
- Measure average/worst undo depth and cycles at M5.
- If correctness is unattainable or recovery dominates, switch to ROB replay
  (DSE option R4) via ADR; it removes undo metadata but has longer recovery.

**Pass signal:** recovery tests pass and the measured penalty is reported; any
switch is an accepted ADR with regression evidence.

## 3. Stop conditions

The project stops and asks for a decision if:

- No `rv64ima`/`lp64` toolchain can be obtained without changing ISA/ABI scope.
- Linux requires C/F/D or another excluded extension.
- The chosen kernel cannot boot without a feature that is a v1 non-goal.
- A milestone gate cannot be met without weakening tests or hiding warnings.
- A third-party license conflicts with the chosen repository license.

Stopping is a successful outcome of risk management; silently expanding scope
is not.
