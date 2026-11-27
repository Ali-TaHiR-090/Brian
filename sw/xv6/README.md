# xv6 M3 platform build

This directory does not vendor xv6. It records the pinned source and the small
simulation-platform patch used for the Brian M3 reference SoC.

- Source: `github.com/mit-pdos/xv6-riscv`
- Pinned commit: `fa2ddcb7ca87a77af579380a6eafd5aff163b44f`
- Reference checkout: `~/Miscellaneous/brian-tools/xv6-riscv`
- Build: `scripts/build_xv6.sh` copies the pinned source outside the repository
  into `build/xv6`, applies `m3-sim.patch`, and builds with
  `riscv64-elf-gcc`.

The patch is deliberately limited to platform/simulation gaps:

- `rv64ima_zicsr_zifencei`/`lp64` build instead of `rv64gc`.
- 128 MiB stock `PHYSTOP` reduced to 16 MiB for Verilator boot time.
- `kfree` junk fill skipped; it is diagnostic only and dominates simulation.
- A linked `fs.img` ramdisk replaces the virtio block device.
- UART TX is polled and console input is polled; RX/PLIC interrupt behavior is
  already covered by the M2 UART test.
- The stock QEMU control still uses the unpatched source and the stock virtio
  disk.

The user programs and shell are xv6's; `ls` is read from the linked fs image.
