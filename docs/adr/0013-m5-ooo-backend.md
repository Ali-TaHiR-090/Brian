# ADR 0013 — M5 out-of-order backend and conservative memory policy

- **Status:** Proposed (M5 gates complete 2026-12-01; awaiting user review)
- **Date:** 2026-11-30
- **Supersedes:** none
- **Related:** ADR 0001 (fixed 2-wide fetch), ADR 0005 (branch recovery),
  ADR 0006 (sizes and commit-stage system operations), ADR 0012 (M4 Linux
  platform), `docs/reports/m5/README.md`

## Context

M5 replaces the accepted in-order reference backend with the final
out-of-order integer core while preserving the fixed 2-wide fetch and every
prior milestone's behavior. The implementation must:

- rename and commit up to two instructions per cycle;
- issue integer operations out of order from a 16-entry IQ through two ALU
  ports and a shared MUL/DIV unit;
- keep a single LSU port with an ordered load/store queue and store-to-load
  forwarding;
- execute CSRs, atomics, fences, device loads, and trap returns at commit;
- recover branches with ROB-resident undo and no predictor through M5;
- retain precise traps and the M2–M4 platform (CLINT/PLIC/UART/MMIO);
- keep the M1–M4 in-order cores and their evidence untouched.

The implementation exposed several architectural corner cases that the
in-order reference never faced: non-power-of-two ROB/LQ depths, tag ownership
during undo, two-lane commit accounting, unused source operands, and the
architectural PC of an interrupt taken while the ROB is empty.

## Decision

1. **Separate implementation.** Add `rtl/ooo/core_m5.sv`, `ooo_pkg.sv`,
   `fetch_unit_m5.sv`, `verif/soc/m5_soc.sv`, and M5 harnesses. M1–M4 RTL is
   unchanged except for shared decoder/package fields and the common CSR
   retirement counter described below. The accepted M3/M4 regressions remain
   the reference for platform behavior.
2. **Baseline widths.** ROB 96, integer IQ 16, LSU IQ 12, PRF 160 tags
   (p0–p159; p0 is the zero register), free list 128, LQ 24, SQ 16, FIB 8,
   and 2-wide decode/rename/commit. Tags are 8 bits. ROB/LQ indices use
   explicit modulo helpers because 96 and 24 are not powers of two.
3. **Integer execution.** Up to two ready integer operations issue per cycle,
   oldest first by ROB age; port 0 is ALU-only and port 1 accepts ALU or MDU.
   Branches resolve at integer execute. A taken branch launches ROB-resident
   undo and redirects fetch; no predictor exists through M5.
4. **Ordered memory issue with a commit-store guard.** The single LSU IQ
   issues the oldest ready memory operation only. A younger normal load or
   store cannot bypass an older memory operation, and a committed system
   operation acts as a barrier for younger normal memory. In addition, a load
   cannot issue while **any older store is still uncommitted in the ROB**; it
   reads memory only after all older stores have committed. This is stronger
   than RVWMO and avoids speculative disambiguation and load/store forwarding
   hazards in v1. Stores write memory at commit. Device loads, AMOs, LR/SC,
   fences, `sfence.vma`, and `fence.i` execute at commit.
5. **Commit-stage system effects.** CSR writes, MMIO loads, atomics, trap
   returns, and fences do not execute speculatively. CSR write-enable is
   qualified by `commit0`, so a CSR cannot be updated while its instruction
   is merely at the ROB head or is later squashed. Control CSR writes,
   `fence.i`, and `sfence.vma` flush younger instructions. All younger
   entries are removed by the same undo walk used for branches; the system
   operation itself retires normally. Stores and device loads to a physical
   address outside RAM/UART/CLINT/PLIC/finisher raise access faults instead
   of silently retiring.
6. **Undo restores mappings but frees destination tags.** For each undone
   ROB entry, recovery restores the speculative RAT mapping to the entry's
   `old_tag`, clears readiness of the entry's `dest_tag`, and returns the
   **destination** tag to the free list. Returning `old_tag` would put a tag
   that is still architectural back into the free list and permit a double
   allocation. Undo starts at the youngest ROB entry (`tail-1`) and walks
   toward the surviving branch/system instruction.
7. **Two-lane commit accounting.** Lane-1 commit is allowed only when the ROB
   holds at least two valid entries and lane 0 commits a normal instruction.
   `minstret` consumes a 2-bit retirement count; `csr_m2` now takes
   `commit_count_i` and the in-order cores drive `{1'b0, valid}`.
8. **Source-use flags.** The shared decoder now marks whether each instruction
   actually reads `rs1` and `rs2`. Rename ignores unused source fields, so an
   immediate operand's bits cannot create a false dependency on an
   unrelated register.
9. **Interrupt PC when the ROB is empty.** An interrupt may be taken with an
   empty ROB while the FIB already holds prefetched instructions. The saved
   PC is the FIB head PC, not the next fetch PC, so `sepc` names the oldest
   unretired instruction. Using `fetch_pc` skipped the entry stub and broke
   xv6 init.
10. **Trace and counters.** Commit trace is emitted on two ports (lane 0 and
    lane 1); trap-only records are not committed-trace records. Store trace
    data is zero-extended to the access width, matching Spike. Performance
    counters expose cycles, retirements, redirects, recovery cycles, undo
    entries, queue-full stalls, branches, and mispredicts.

## Consequences

- The OoO core passes the M5 ISA suites and Spike diffs, the recovery soak,
  xv6, and Linux/BusyBox. The earlier xv6 failure was a race in the xv6
  simulation console patch (enabled RX interrupts plus polled `consoleread`),
  not in commit-gated CSR writes; the patch now uses `IER=0`, while the M2
  directed test still covers the UART/PLIC interrupt path. The prior in-order
  regressions remain the correctness reference and were rerun green.
- Ordered memory issue plus the uncommitted-store load guard is a
  performance limiter but keeps the first OoO backend reviewable and avoids
  speculative forwarding hazards. M6 can revisit disambiguation or caches
  only through a new ADR; it does not change architectural behavior.
- The guard also covers recovery that may remove a still-uncommitted store
  from the SQ: such a load waits for the store to commit and the memory write
  to become visible.
- No predictor means every taken branch pays recovery. M5's measured Linux
  boot time and IPC determine whether the M5 gate's 1.2× target is met or an
  ADR remedy is required.
- Two-lane commit and the 2-bit `minstret` counter make `rdinstret`/`rdcycle`
  consistent with retirement, not cycles.
- The FIB-head interrupt rule is required for precise restart when fetch has
  run ahead of an empty ROB. It is covered by xv6 user return and should be
  retained by M6.

## Rejected alternatives

- **Speculative disambiguation in M5.** It adds replay and ordering machinery
  before the first OoO correctness baseline is accepted.
- **Fully speculative CSRs/atomics.** The M5 baseline deliberately keeps
  system effects at commit (ADR 0005/0006).
- **A single 1-wide commit trace with lane serialization.** It would hide the
  two-wide commit behavior needed to verify M5; two trace ports preserve
  program order without adding a queue.
- **Letting the ROB stay empty and interrupting at `fetch_pc`.** This is not
  restartable: prefetched instructions are skipped.
