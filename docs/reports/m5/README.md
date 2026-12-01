# M5 — out-of-order backend

**Status: gates complete 2026-12-01, awaiting user review.** The OoO core
passes the ISA suites and Spike diffs, the recovery soak, xv6, and
Linux/BusyBox. Commit-gated CSR writes are retained as the correct policy.

## Implementation

- `rtl/ooo/ooo_pkg.sv`: ROB 96, integer IQ 16, LSU IQ 12, PRF 160,
  free list 128, LQ 24, SQ 16, FIB 8, 8-bit tags.
- `rtl/ooo/fetch_unit_m5.sv`: 2-wide fetch from 8-byte I blocks, FIB-8,
  fetch-fault entry, 4-byte redirect handling.
- `rtl/ooo/core_m5.sv`: 2-wide decode/rename/commit, two integer ALUs, one
  shared MDU, ordered LSU issue, ROB-resident undo, commit-stage CSR/atomic/
  fence/device operations, precise traps, two-lane commit trace, counters.
- `verif/soc/m5_soc.sv`, `tb_m5_isa.cpp`, `tb_m5_linux.cpp`.
- Shared changes: decoder `uses_rs1`/`uses_rs2`, 2-bit `minstret` retirement
  count, M5-only invalid-PA checks, a load guard that waits for older stores
  to commit, and M5-only SoC/trace plumbing. M1-M4 RTL is otherwise preserved.

## Gates

| Gate | Result | Log |
|---|---|---|
| `make lint` | zero warnings | `lint.log` |
| `make test-m5-isa` | **86/86** (53 RV64I, 13 RV64M, 19 RV64A, 1 recovery soak); zero Spike mismatches; `lrsc` functional | [isa.log](isa.log) |
| `make test-m5-linux` | **PASS**; prompt at **219,255,551 cycles**, poweroff at **316,893,155 cycles**, **524.12 s** wall; `uname -a`, `/proc/cpuinfo`, clean finisher | [linux.log](linux.log) |
| `make test-m5-xv6` | **PASS**; shell prompt and full `ls` listing (24 entries) | [xv6.log](xv6.log), [xv6-sim.log](xv6-sim.log) |
| M5 ISA + xv6 + Linux | all three individual gates PASS | [isa.log](isa.log), [xv6.log](xv6.log), [linux.log](linux.log) |

The M5 Linux prompt-cycle speedup against the accepted M4 in-order result
(271,238,387 cycles) is **1.237×**, above the 1.2× M5 target. Poweroff
cycle speedup is 1.162×. The M5 PERF line for the clean run is:

```text
PERF cycles=316893155 commits=241108363 redirects=56796126 recovery=61816595
     undo=92662957 iqfull=247454 lsufull=4739460 sqfull=9967
     branches=75038211 mispredicts=56795028
```

## Recovery soak

`sw/tests/m5_soak.S` runs 20,000 iterations of branchy accumulation, calls,
stores, and reloads with independent checksums. M5 PERF for the passing run:
`cycles=800082 commits=705076 redirects=145016 recovery=117516 undo=177519
branches=240029 mispredicts=145016`. The M3 in-order core produces the same
`SOAK PASS` transcript.

## xv6 false-start and root cause

The first M5 xv6 run stalled after `$ ls`. The failure was in the **xv6
simulation console patch**, not in commit-gated CSR writes: `uartinit` kept
UART RX interrupts enabled while the patched `consoleread` also polls
`uartgetc`. The RX interrupt handler and the polling reader race for RBR;
whichever runs first consumes the injected characters. Commit-gated CSR
timing exposed the race; early CSR writes happened to let the poller win and
masked it.

The correct fix is to make the simulation console consistently polled:
`sw/xv6/m3-sim.patch` now programs `IER=0` (`WriteReg(IER, 0)`). M2's
directed UART/PLIC test remains the interrupt-path evidence; the QEMU/stock
xv6 control is unchanged and uses the stock interrupt path. With this patch,
commit-gated CSR writes, the load guard, and the IQ/recovery logic pass xv6.

No workload-specific CSR mode or speculative CSR write was added. The
architectural CSR policy remains `csr_write_en = commit0 && ...`.

## Prior regressions

All prior gates were rerun after the M5/shared changes; logs are in
[regressions/](regressions/):

- `make lint`, `make test-unit`, `make test-platform`, `make run-hello`
- `make test-isa` 54/54, `make test-m2` directed, `make test-um` 13/13
- `make test-m3` (MMU/atomic/RV64A), `make test-xv6` (shell + `ls`)
- `make test-m4` (Linux/BusyBox, prompt 271,238,387 cycles), `make test-linux`
  (QEMU/OpenSBI control)

## How to reproduce

```text
make lint
make test-m5-isa
make test-m5-xv6
make test-m5-linux
```

## Next action

M6: BTB/BHT/RAS, optional I/D caches, and performance-counter work. M6 must
preserve the commit-gated CSR policy, the load guard, and the recovery
invariants demonstrated here.
