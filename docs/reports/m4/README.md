# M4 — Linux, DTB, BusyBox initramfs, SBI, and QEMU control

**Status: gates complete 2026-11-28, awaiting user review.** The M4 platform
boots the pinned Linux 6.12.119 `Image` to a BusyBox 1.36.1 shell, runs
`uname -a` and `cat /proc/cpuinfo`, and exits cleanly through SBI SRST on
`poweroff`.

## Images and sources

| Item | Version / pin | Evidence |
|---|---|---|
| Linux | 6.12.119; minimal config in [sw/m4/linux.config](../../../sw/m4/linux.config) | [artifacts.sha256](artifacts.sha256) |
| BusyBox | 1.36.1; static musl; [sw/m4/busybox.config](../../../sw/m4/busybox.config) | same |
| Linux toolchain | musl-cross-make GCC 9.4.0 in the `brian` Lima VM | kernel/BusyBox build |
| Host tools | Verilator 5.054, QEMU 11.1.3, dtc 1.8.1, riscv64-elf-gcc 16.2.0 | environment / build logs |
| Firmware | [sw/m4/firmware.S](../../../sw/m4/firmware.S), SBI v1.0 BASE subset + legacy | [m4.log](m4.log) |
| DTB | [sw/m4/linux.dts](../../../sw/m4/linux.dts), 128 MiB, Sv39, `no4lvl` | [m4.log](m4.log) |
| Initramfs | 804 KiB gzipped cpio; [sw/m4/rootfs/init](../../../sw/m4/rootfs/init) | same |

The pinned source tarballs and checksums are recorded in
[sw/m4/README.md](../../../sw/m4/README.md). Sources are built outside this
repository; no Linux or BusyBox source is vendored.

## Platform

- RAM: 128 MiB at `0x8000_0000`.
- Firmware at `0x8000_0000`; kernel `Image` at `0x8020_0000`; DTB at
  `0x8220_0000`; initramfs at `0x8400_0000` (8 MiB window reserved).
- UART0 16550 at `0x1000_0000`, IRQ 10; PLIC at `0x0c00_0000`; CLINT at
  `0x0200_0000`; finisher at `0x0010_0000`.
- CPU `riscv,isa = "rv64ima_zicsr_zifencei_zicntr"`, `mmu-type =
  "riscv,sv39"`, timebase 1 GHz. `no4lvl` forces Linux to use Sv39.
- `m4_soc` uses `core_m4`, an M3-compatible in-order reference core with the
  Linux-required fixes recorded in [ADR 0012](../../adr/0012-m4-linux-platform.md).
  The accepted M3 core/RTL behavior is unchanged.

## Gates

All commands below were run from the repository root. The committed logs are
the raw outputs (except that ANSI/control characters may have been normalized
by the terminal).

| Command | Result | Log |
|---|---|---|
| `make m4-images` | Linux `Image`, BusyBox initramfs, DTB, firmware built | [images.log](images.log), [linux-build.log](linux-build.log), [busybox-build.log](busybox-build.log) |
| `make lint` | zero warnings | [lint.log](lint.log) |
| `make test-m4` | banner, `uname -a`, `/proc/cpuinfo`, plain `poweroff`, `FINISHER: pass` | [m4.log](m4.log) |
| `make test-linux` | QEMU/OpenSBI control reaches the same shell and commands | [qemu.log](qemu.log) |
| `make test-m3` | M3 MMU/atomic/RV64A/RV64I regression pass | [m3.log](m3.log) |
| `make test-xv6` | xv6 shell/`ls` pass | [xv6.log](xv6.log) |
| `make test-isa` | 54/54 RV64I Spike diffs | [isa.log](isa.log) |
| `make test-m2` | 7/7 directed | [m2.log](m2.log) |
| `make test-um` | 13/13 RV64M Spike diffs | [rv64um.log](rv64um.log) |
| `make test-platform` | CLINT/PLIC model smoke pass | [platform.log](platform.log) |
| `make run-hello` | M1 hello pass | [hello.log](hello.log) |
| `make test-unit` | M0 toy smoke pass | [unit.log](unit.log) |

### Boot transcript and budget

`make test-m4` ran `build/obj_m4/m4_sim` with `--max-cycles=500000000`:
the shell prompt was reached at **271,238,387 cycles** and the full command
sequence completed at **368,283,115 cycles** in **252.74 s wall time**. This is
inside the 30-minute local boot budget. The guest timestamps are simulation
timebase, not hardware time.

The essential transcript:

```text
SBI specification v1.0 detected
SBI implementation ID=0x0 Version=0x0
SBI TIME extension detected
SBI IPI extension detected
SBI RFENCE extension detected
SBI SRST extension detected
...
Run /init as init process

Brian M4 Linux: initramfs ready
Linux (none) 6.12.119 ... riscv64 GNU/Linux
processor       : 0
...
M4 shell ready. Type poweroff to exit.
brian# uname -a
...
brian# cat /proc/cpuinfo
...
brian# poweroff
reboot: Power down
FINISHER: pass
PASS: M4 Linux initramfs, uname/cpuinfo, and poweroff
```

### QEMU control

`make test-linux` runs stock QEMU `virt` with the default OpenSBI firmware and
the same `Image`, DTB, and initramfs. It reaches the same BusyBox prompt and
runs the same three commands; `qemu.log` is the control transcript. QEMU's
OpenSBI banner and `marchid`/`mimpid` values differ from the Brian firmware;
the shell, `/proc/cpuinfo` layout, and poweroff behavior match.

## M4-specific implementation notes

1. **SBI BASE FIDs follow SBI v1.0.** Linux 6.12 probes with BASE FID 3 and
   reads implementation version/mimpid from FIDs 2/6. The firmware reports
   v1.0 and implements TIME/IPI/RFENCE/SRST/HSM probes; the boot log shows all
   four standard extensions detected.
2. **Linux fixmap requires global TLB invalidation on address-specific
   `sfence.vma`.** The M3 core intentionally honored the architectural
   global-bit rule. `core_m4` uses `FLUSH_GLOBAL_ON_SFENCE=1` so Linux's
   fixmap remapping is visible; `core_m3` keeps the accepted behavior.
3. **CSR immediate forms are decoded for `core_m4`.** Linux uses
   `csrsi/csrci/csrrwi`; the M3 decoder parameter is off by default to keep
   the accepted M3 core unchanged. `core_m4` enables it.
4. **The 16550 model now provides the THRE interrupt** (IIR 0x02) as well as
   the RX interrupt. Polled early console and the interrupt-driven tty path
   both work. The M3/M2 tests remain green.
5. **`poweroff` is wrapped.** The initramfs shell is PID 1; BusyBox' normal
   `poweroff` signals PID 1 and returns. `/sbin/poweroff` invokes
   `busybox poweroff -f`, so the typed command reaches the kernel's SRST path.
6. **The firmware link has an RWX LOAD segment warning** from the default
   linker layout. It is a simulation firmware, not a synthesis target; the
   warning is recorded but is not a gate failure.

## Limitations

- `core_m4` is the in-order M3-class reference core, not the M5 OoO backend.
- The kernel is a minimal UP build: no modules, networking, C/F/D/V, SMP, or
  hardware acceleration. `/proc/cpuinfo` reports `isa: rv64` because the
  minimal config does not enable extension probing output; this is a kernel
  configuration limitation, not an ISA claim.
- QEMU control uses OpenSBI and a different `marchid`/`mimpid`; it is a
  platform reference, not a cycle or trace comparison.
- No real-time pacing; timestamps and boot wall time are simulation-only.
- The initramfs window is reserved for 8 MiB while the current image is
  804 KiB; changing the rootfs requires keeping it within the window.

## Artifacts

[artifacts.sha256](artifacts.sha256) records hashes of the generated
`Image`, initramfs, DTB, firmware, and the two build configs. Generated
artifacts remain under `build/m4/` and are not committed.
