# ADR 0012 — M4 Linux platform, separate reference core, and SBI firmware

- **Status:** Proposed (M4 gates complete 2026-11-28; awaiting user review)
- **Date:** 2026-11-28
- **Supersedes:** none
- **Related:** ADR 0001 (fixed fetch), ADR 0009 (M1 scope), ADR 0010 (M2
  reference), ADR 0011 (M3 MMU/atomics), `docs/reports/m4/README.md`

## Context

M4 must boot a minimal Linux from a raw `Image`, a DTB, and a BusyBox
initramfs, enter S-mode through an M-mode firmware, and provide a QEMU
control. M3 delivered an accepted in-order Sv39/TLB/atomic reference core.
Linux exercises three paths that the M3 directed suites and xv6 did not need:

1. SBI BASE extensions with the SBI v1.0 FID layout (Linux 6.12 probes FIDs
   2/3/6).
2. CSR-immediate instructions (`csrsi`/`csrci`/`csrrwi`), which Linux uses
   for `sstatus` interrupt enable/disable.
3. Fixmap remapping of page-table pages; an address-specific `sfence.vma`
   must invalidate a global fixmap mapping for the new physical page to be
   visible.
4. An interrupt-driven tty path needs a THRE interrupt from the 16550 model,
   in addition to the polled early console.

Changing the accepted `core_m3` behavior would silently invalidate the M3
evidence and break the accepted xv6 regression. The fixes also must be
recorded rather than hidden.

## Decision

1. **Keep `core_m3`/`m3_soc` as the accepted M3 reference.** Add
   `core_m4`/`m4_soc` for M4. `core_m4` is the M3 pipeline with:
   - the decoder's `CSR_IMMEDIATE` parameter enabled;
   - both `mmu` instances using `FLUSH_GLOBAL_ON_SFENCE=1`;
   - the shared UART's THRE interrupt path available.
   The decoder and MMU parameters default off, so `core_m3` behavior is
   unchanged.
2. **Use Linux 6.12.119 with a deliberately minimal config** (`sw/m4/linux.config`):
   UP, no modules, no networking, no C/F/D/V, 8250 console, initrd, devtmpfs,
   proc/sysfs/tmpfs, Sv39 through `no4lvl`, 100 Hz. BusyBox 1.36.1 is
   static musl.
3. **Use a fixed M4 memory map and a local DTB**:
   firmware `0x8000_0000`; kernel `0x8020_0000`; DTB `0x8220_0000`;
   initramfs `0x8400_0000` with an 8 MiB reserved window; RAM end
   `0x8800_0000`.
4. **Implement a small M-mode SBI firmware** at `0x8000_0000`:
   SBI v1.0 BASE/TIME/IPI/RFENCE/HSM/SRST plus the legacy 0-8 IDs, MTIP to
   STIP forwarding, PMP allow-all for S/U, delegation of the expected
   exceptions, and `mcounteren`/`scounteren` enabled.
5. **Use the initramfs shell as the console without an init daemon.** Since
   the shell is PID 1, `/sbin/poweroff` is a wrapper that calls
   `busybox poweroff -f`; this preserves the user-facing `poweroff` command.
6. **Use stock QEMU/OpenSBI as the control**, with the same kernel, DTB, and
   initramfs, and document CPU-ID differences.

## Consequences

- M4 can boot Linux without changing any accepted M3 evidence. The M3
  regression (`test-m3`, `test-xv6`) remains green; M4 uses its own core/SoC.
- The three M4-only RTL/model fixes are explicit and covered by the M4 log.
  A future change may fold them into a single core once the user accepts the
  M3 superset; that would require a new ADR.
- The kernel is intentionally not a distribution kernel. Network, modules,
  FPU, C, V, SMP, and many drivers are absent. This keeps the image and boot
  time within the simulation budget.
- The `poweroff` wrapper is a platform convenience, not an SBI requirement.
  `poweroff -f` reaches SRST; plain `poweroff` reaches the wrapper.
- The QEMU control is a functional platform check, not a commit-trace or
  cycle comparison.
- Boot time is 271,238,387 cycles to the prompt and 368,283,115 cycles through
  poweroff in the committed M4 log; wall time 252.74 s, within the 30-minute
  budget.

## Rejected alternatives

- **Changing `core_m3` in place.** It would invalidate the accepted M3
  evidence and break the existing xv6 regression unless the interrupt
  behavior was reworked at the same time.
- **Booting Linux with the full defconfig.** It enabled C, FPU, V, SMP,
  modules, and unsupported extensions by default and produced a 29 MiB image
  with a much longer boot.
- **Requiring OpenSBI for Brian.** QEMU uses it as a control; the Brian path
  keeps a local minimal M-mode SBI to exercise the core's trap/CSR/MMIO
  paths.
- **Relying on BusyBox' signal-to-PID-1 poweroff path.** The interactive
  shell is PID 1, so it does not perform the kernel poweroff action; the
  wrapper makes the documented command deterministic.
