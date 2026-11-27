# M3 report — Sv39, atomics, fences, and xv6

**Status: COMPLETE — awaiting user review.** M3 gates pass in the working tree;
M4 has not started. M3 is not marked accepted until the user reviews this report.

- Date: 2026-11-27
- Owner: Ali Tahir
- Entry baseline: M2 accepted 2026-11-27; M2 evidence commit `6f94006` and
  report commit `d6be35d`
- M3 implementation/evidence commit: `5cb8b80`
- Design record: [ADR 0011](../../adr/0011-m3-mmu-atomics-and-xv6.md)
- xv6 source pin: `fa2ddcb7ca87a77af579380a6eafd5aff163b44f`
- Tests: riscv-tests `3df703cd52d5f0d8224e3c50bf03c6cb70efff98`,
  env `6de71edb142be36319e380ce782c3d1830c65d68`
- Reviewer: user (pending)

## 1. Gate evidence

| Gate | Result | Log |
|---|---|---|
| `make lint` | PASS — zero warnings including M3 MMU/SoC | [lint.log](lint.log) |
| `make test-m3` | PASS — directed MMU + atomic, RV64I subset, RV64A | [m3.log](m3.log) |
| `make test-xv6` | PASS — xv6 shell + `ls`, QEMU listing match | [xv6.log](xv6.log) |
| MMU directed | 4K/2M/1G, A/D, SUM, MXR, non-canonical, TLB invalidation | [m3_mmu.log](m3_mmu.log) |
| Atomic directed | SC reservation rules, AMO, misaligned atomic trap | [m3_atomic.log](m3_atomic.log) |
| RV64A | 18 AMO Spike diffs; `lrsc` functional pass | [rv64ua-trace-summary.log](rv64ua-trace-summary.log), [rv64ua-manifest.txt](rv64ua-manifest.txt) |
| RV64I M3 subset | 53/53 Spike diffs; `ma_data` excluded by trap-only policy | [m3ui-trace-summary.log](m3ui-trace-summary.log) |
| xv6 | Shell prompt and `ls` file listing | [xv6-m3.log](xv6-m3.log) |
| QEMU control | Stock xv6 + virtio `ls` | [xv6-qemu.log](xv6-qemu.log) |
| M1 regression | 54/54 RV64I and 54/54 Spike diffs | [m1-regression.log](m1-regression.log) |
| M2 regression | 7/7 directed, RV64M 13/13 | [m2-regression.log](m2-regression.log), [rv64um.log](rv64um.log) |
| M2 firmware on M3 core | 7/7 directed pass | [m2-on-m3.log](m2-on-m3.log) |
| Platform/hello/unit | CLINT/PLIC, hello, M0 smoke | [platform.log](platform.log), [hello.log](hello.log), [unit.log](unit.log) |

The MMU test executes in S-mode from a hand-built page table. It checks 4K,
2M, and 1G mappings, a status/PTE A/D update, S-mode SUM and MXR faults,
non-canonical VA faults, and remapping plus `SFENCE.VMA` TLB invalidation. The
atomic test checks SC-without-reservation failure, LR/SC success, invalidation
by an intervening store, AMO read-modify-write, and misaligned AMO trapping.

## 2. What was built

- **MMU** (`rtl/mmu/mmu.sv`): two-channel Sv39 walker with 4K/2M/1G leaves,
  TLB tags for ASID/global, R/W/X/U checks plus SUM/MXR, non-canonical faults,
  PMP checks on PTE accesses, and A/D updates. A store hitting a TLB entry
  updates D through the PTW write port.
- **`core_m3`**: the M3 in-order reference core. It retains the M2 privilege/
  precise-trap/interrupt behavior and adds virtual fetch/data translation,
  `satp`/`sfence.vma` flushes, A extensions, and the serialized atomic port.
- **M3 SoC** (`verif/soc/m3_soc.sv`): 128 MiB RAM, two PTW read/write channels,
  the atomic RMW port, CLINT/PLIC/UART, and the M3 harness.
- **Atomics**: AMO RAM read-modify-write, LR/SC reservation state, and precise
  misaligned-atomic traps.
- **Fences/CSRs**: `fence` no-op, `fence.i` fetch flush, `sfence.vma` TLB/fetch
  flush, `satp`, `menvcfg`, and `stimecmp` for xv6's timer path.
- **xv6**: pinned source, reproducible build patch, linked ramdisk, and a
  scripted shell `ls`; QEMU control with stock xv6 and virtio.

## 3. Platform and test nuances

- **M3 memory is 128 MiB.** The xv6 build uses a documented 16 MiB `PHYSTOP`
  simulation patch to keep Verilator boot time practical.
- **xv6 device patches:** the linked `fs.img` replaces virtio; UART TX and
  console input are polled for the simulation harness; the `kfree` junk fill is
  skipped. The M2 UART/PLIC interrupt test remains the interrupt-path evidence.
  QEMU uses unpatched stock xv6 and virtio.
- **`ma_data` is excluded** from the M3 RV64I Spike subset because Q-06 chooses
  precise traps for misaligned accesses. The M2 exception-path test covers
  misaligned load/store traps.
- **`lrsc` trace diff is skipped** because Spike can legally fail an SC
  spuriously; the test still passes functionally and [m3_atomic.log](m3_atomic.log)
  covers deterministic reservation rules. All 18 AMO tests match Spike exactly.
- The UART TX IRQ model is not fully faithful; xv6 TX polling is a documented
  platform patch. RX interrupt behavior is exercised by the M2 UART test.

## 4. Known limitations

- The MMU walker is combinational and the TLB is a reference/behavioral design,
  not final memory timing. No page-crossing instruction-fetch split is claimed;
  xv6 and directed tests use non-crossing code blocks.
- No caches, no OoO backend, no commit-stage system effects. AMOs use a
  serialized RAM port; device atomics are not supported.
- The M3 instruction PMP check currently uses the virtual PC while page-table
  walks use physical PTEs; PMP-all platform tests hide this. M4 should check
  fetch permissions on the translated physical address.
- TLB ASID/global tags and SFENCE variants are implemented; the directed TLB
  test exercises zero/zero invalidation. ASID/global-specific invalidation is
  not separately covered by a directed test.
- ACT4/riscv-arch-test remains waived under ADR 0009. `ma_data` and exact
  `lrsc` SC event timing are excluded as explained above.
- xv6 uses the documented simulation patches; it is not an unmodified stock
  binary on the Brian platform. The QEMU control is stock.
- Linux/xv6 bring-up is not a performance measurement; no IPC or boot-time
  target is claimed here.

## 5. Reproduce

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

`scripts/build_xv6.sh` copies the pinned source outside the repository into
`build/xv6` and applies [m3-sim.patch](../../../sw/xv6/m3-sim.patch). The QEMU
control is built from the unpatched pinned source; see
[sw/xv6/README.md](../../../sw/xv6/README.md).

## 6. What to read next

- RISC-V Privileged Architecture Sv39, TLB/SFENCE.VMA, A extension, PMP, and
  Sstc.
- xv6-riscv `vm.c`, `trap.c`, `trampoline.S`, `uart.c`, and `virtio_disk.c`.
- ADR 0011 and ADR 0006 for the final OoO memory/commit-stage boundary.

M4 is the next milestone: Linux, DTB, BusyBox initramfs, and the QEMU control.
