# 0011 — M3 Sv39, atomics, fences, and xv6 reference mechanics

- Status: Accepted for M3 implementation; M3 report review pending
- Date: 2026-11-27
- Owners: assistant (implementation and record), user (milestone direction)
- Related: ADR 0010, M3 report, `rtl/mmu/mmu.sv`, `rtl/in_order/core_m3.sv`,
  `verif/soc/m3_soc.sv`, `sw/m3/`

## Context

M3 must add Sv39, TLB invalidation, atomics, fences, and an xv6 boot while
preserving the accepted M1 and M2 regressions. The M2 core is intentionally a
small physical-address reference. M3 therefore adds a separate `core_m3`
rather than changing `core_m2`, and keeps the M2 serialized system-effect
model as the baseline for the final OoO commit-stage work.

The behavioral platform has same-cycle reads. A sequential page-table walker
would therefore require a new stall protocol around fetch and LSU; a
combinational walker with separate page-table read ports is a more direct
reference implementation.

## Decision

- Add `core_m3` with separate instruction and data `mmu` instances, each with a
  fully-associative TLB (16 I / 16 D entries), 4K/2M/1G leaves, ASID/global
  tags, SUM/MXR checks, non-canonical faults, hardware A/D updates, PMP checks
  on page-table accesses, and `SFENCE.VMA` invalidation. The walker uses three
  combinational page-table read ports per channel; no pipeline stall is needed.
- Page-table A/D updates are writes through dedicated PTW write ports. A store
  that hits a TLB entry fills/updates its D bit before the access is committed.
- Add A-extension LR/SC/AMOs. AMOs use a serialized RAM read-modify-write port;
  LR/SC keep a single-hart reservation that is set by LR and cleared by stores,
  AMOs, SC, traps, or interrupts. A misaligned atomic remains a precise trap.
- Add `fence` as a no-op on this single-hart in-order reference, `fence.i` as a
  fetch flush, and `sfence.vma` as a fetch/TLB flush. `satp` writes also flush
  fetch and TLB.
- Add Sstc support (`stimecmp`, `menvcfg.STCE`) for xv6's timer path, plus
  `menvcfg.ADUE` storage; the M2 firmware timer/STIP path remains supported.
- M3 SoC RAM is 128 MiB; xv6 is reduced to a 16 MiB `PHYSTOP` for Verilator
  boot time. xv6 uses a linked `fs.img` ramdisk instead of virtio, with polled
  UART TX/RX for the simulation harness. The QEMU control remains stock xv6
  with virtio and 128 MiB.

## Alternatives considered

- **Evolve `core_m2` in place.** Rejected: it mixes the accepted physical M2
  path with M3 and risks the M2 regression.
- **Sequential PTW state machine.** More realistic timing, but requires a
  fetch/LSU stall protocol and much more control logic. The combinational
  reference walker is simpler and sufficient for functional M3/xv6; M4/M5
  should revisit memory timing.
- **No TLB; walk every access.** Functionally simpler but does not exercise a
  TLB or invalidation. The chosen TLB is functionally transparent.
- **Implement a virtio block device.** Closer to QEMU, but a DMA-capable device
  model is disproportionate for M3's MMU/atomic gate. The ramdisk patch is
  documented and the QEMU control uses the stock virtio path.
- **Patch xv6 to use SBI TIME instead of Sstc.** Possible, but Sstc is small,
  useful for the reference platform, and lets stock xv6's timer code run.

## Consequences

- Positive: M1/M2 remain independently runnable; M3 exercises 4K/2M/1G,
  permissions, A/D, non-canonical faults, TLB invalidation, atomics, and a real
  supervisor OS. xv6 reaches its shell and `ls` matches QEMU's file list.
- Negative: the walker is combinational and the TLB is behavioral timing, not a
  final MMU. The xv6 image requires documented simulation-platform patches
  (16 MiB, ramdisk, polled UART, skipped kfree junk fill, rv64ima build).
  `ma_data` is excluded from the M3 Spike subset because Q-06 deliberately traps
  misaligned accesses; the M2 trap suite covers the policy. `lrsc` is a
  functional pass but its exact SC success/failure sequence in Spike is not
  compared because SC may legally fail spuriously. ACT4/riscv-arch-test remains
  waived under ADR 0009.
- Invariants: no translation in M-mode; S/U translations require valid PTEs and
  permissions; page-table walks are PMP-checked; A/D updates precede TLB reuse;
  sfence/satp writes flush translation-derived state; AMOs are serialized and
  atomics/MMU faults are precise.
- Tests required: directed MMU/atomic suites, RV64A and RV64I Spike subsets,
  M1/M2 regressions, xv6 shell+ls, QEMU control. These are in the M3 report.

## Evidence

`docs/reports/m3/README.md`, `m3_mmu.log`, `m3_atomic.log`,
`rv64ua-trace-summary.log`, `m3ui-trace-summary.log`, `xv6-m3.log`,
`xv6-qemu.log`, and the prior regression logs.

## Revisit trigger

Revisit at M4/M5 when real memory/device timing, caches, atomics ordering, or a
Linux boot require a pipelined PTW/TLB, virtio, or different xv6 platform
patches. Any change to the misaligned policy or xv6 patch set needs a new ADR.

## References

- RISC-V Privileged Architecture Sv39, TLB/SFENCE.VMA, A extension, PMP.
- xv6-riscv pinned commit `fa2ddcb7ca87a77af579380a6eafd5aff163b44f`.
- QEMU `virt` xv6 reference run and transcript.
