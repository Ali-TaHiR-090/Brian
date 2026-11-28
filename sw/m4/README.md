# M4 Linux platform and SBI

M4 boots a minimal Linux 6.12.119 kernel from a raw `Image`, a device tree,
and a BusyBox 1.36.1 initramfs on the `m4_soc` simulation platform. The
supervisor is entered by the M-mode firmware in `firmware.S`; there is no
OpenSBI dependency in the Brian path.

## Memory map

| Start | End | Use |
|---|---|---|
| `0x8000_0000` | | M-mode firmware entry and stack |
| `0x8020_0000` | | Linux `Image` entry |
| `0x8220_0000` | | DTB |
| `0x8400_0000` | `0x8480_0000` | initramfs window (8 MiB reserved, 804 KiB used) |
| RAM end | | `0x8800_0000` (128 MiB) |

The DTB sets `bootargs` to `console=ttyS0,115200 earlycon=uart8250,mmio,0x10000000 rdinit=/init no4lvl`.
`no4lvl` is required because `core_m4` implements Sv39, not Sv48/Sv57.

## SBI firmware

`firmware.S` runs in M-mode at `0x8000_0000` and provides:

- SBI v1.0 BASE FIDs: spec version, implementation ID/version, probe,
  mvendorid, marchid, mimpid.
- TIME (`set_timer`), IPI (`send_ipi`), RFENCE (`fence.i`/`sfence.vma`),
  HSM (single-hart start/stop/status/suspend), and SRST (`shutdown`/reboot).
- SBI v0.1 legacy IDs (0-8) as a fallback.
- MTIP-to-STIP forwarding; `set_timer` clears STIP and re-arms MTIE.
- PMP allow-all for S/U RAM and MMIO, delegation of the expected S/U
  exceptions, `mcounteren`/`scounteren` enabled for the `zicntr` counters,
  and `a0=0`, `a1=DTB` at the kernel entry.

`poweroff` writes `FINISHER_PASS` to `0x0010_0000` and parks in a WFI loop, so
the Verilator harness can stop cleanly.

## Pinned sources and checksums

Sources are built outside this repository; nothing is vendored.

| Source | Pin | SHA-256 |
|---|---|---|
| Linux | 6.12.119 tarball | `143b287965acb9e270095b95894e59e2eba306d7e1f6b260d4ba74fca70c0333` |
| BusyBox | 1.36.1 tarball | `b8cc24c9574d809e7279c3be349795c5d5ceb6fdf19ca709f80cde50e47de314` |
| musl toolchain | `riscv64-linux-musl-gcc` GCC 9.4.0 | in the `brian` Lima VM |

Example preparation in the VM:

```text
mkdir -p ~/m4-src && cd ~/m4-src
curl -LO https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-6.12.119.tar.xz
curl -LO https://busybox.net/downloads/busybox-1.36.1.tar.bz2
sha256sum linux-6.12.119.tar.xz busybox-1.36.1.tar.bz2
tar -xf linux-6.12.119.tar.xz
tar -xf busybox-1.36.1.tar.bz2
```

The exact kernel and BusyBox configurations used for the accepted build are
[linux.config](linux.config) and [busybox.config](busybox.config).

## Build and run

On the host, with the `brian` Lima VM running and the pinned sources extracted:

```text
make m4-images      # Linux Image, BusyBox/initramfs, DTB, firmware
make m4-sim         # Verilator m4_sim
make test-m4        # boot to BusyBox; uname -a; cat /proc/cpuinfo; poweroff
make test-linux     # same kernel/initramfs/DTB under stock QEMU/OpenSBI
```

`make m4-images` uses `limactl copy` to pass the repository configs into the
VM, builds with `riscv64-linux-musl-`, installs BusyBox into the rootfs, makes
`initramfs.cpio.gz`, and copies the Image/initramfs back into `build/m4/`.
It also builds `firmware.elf` with `riscv64-elf-gcc` and `linux.dtb` with
`dtc`. Override `BRIAN_M4_LINUX_SRC`, `BRIAN_M4_BUSYBOX_SRC`, or
`BRIAN_M4_VM` if the sources or VM name differ.

The simulator reads the DTB's fixed initramfs window. The current initramfs
is 804 KiB; the window is deliberately larger than the image.

## Rootfs

`rootfs/init` mounts proc/sys/devtmpfs, prints the banner and `/proc/cpuinfo`,
and starts an interactive BusyBox shell. `/sbin/poweroff` is a small wrapper
that invokes `busybox poweroff -f`: the shell is PID 1, so BusyBox' normal
signal-to-init path would otherwise return to the prompt.

## Limits

- `core_m4` is the M3 in-order reference core plus the Linux-required fixes
  described in ADR 0012. It is not the OoO pipeline.
- The kernel is deliberately minimal: UP, no modules, no networking, no
  C/F/D/V, no initramfs source built into the image.
- The QEMU control uses stock OpenSBI and therefore reports different
  `marchid`/`mimpid` values than the Brian firmware.
- No real-time pacing: Linux timestamps are based on the simulated 1 GHz
  `timebase-frequency`; wall-clock boot time is not a hardware estimate.
