# M0 report — Contracts, DSE, and scaffolding

**Status: IN PROGRESS — NOT YET ACCEPTED.** Do not treat this as an M0 pass.

- Date: 2026-11-22
- Baseline commit: `0ba0359`
- Current M0 work commit: `d504c51` (report commit to be added at the gate)
- Owner: Ali Tahir
- Reviewer: user (pending)

## Evidence

| Gate | Result | Log |
|---|---|---|
| `make lint` | PASS, zero warnings | [lint.log](lint.log) |
| `make test-unit` | PASS, `M0 hello\n`, 41 toy cycles | [unit.log](unit.log) |
| `make spike-smoke` | PASS, startup + HTIF exit | [spike-smoke.log](spike-smoke.log) |
| `make bootstrap-check` | PENDING (Linux toolchain build) | — |
| `make linux-toolchain-smoke` | PENDING (Linux toolchain build) | — |
| `make env-report` | captured; toolchain pending | [env-report.log](env-report.log) |
| Docs, DSE, ADRs, license | present | `docs/`, `LICENSE`, `LICENSE-APACHE` |
| No pipeline RTL | confirmed at review: no `rtl/core` implementation | — |

Environment observed:

- Verilator 5.054
- QEMU system-riscv64 11.1.3
- dtc 1.8.1
- `riscv64-elf-gcc` 16.2.0 (bare-metal; `-nostdlib` smoke)
- Spike 1.1.1-dev, built from a shallow source clone because Homebrew's
  `spike` formula is the LEGO SPIKE cask
- Lima 2.3.0, Debian 13 aarch64 VM, 2 CPUs, 4 GiB, 20 GiB disk, no Docker
- Linux `rv64ima`/`lp64` musl toolchain: building in the VM (GCC 9.4,
  musl 1.2.6, binutils 2.44, Linux headers 4.19.88)

## What was built

- Planning baseline: DSE, architecture/platform spec, milestones, risks,
  repository guide, resolved questions, license, accepted ADRs 0001-0008.
- M0 non-pipeline harness: behavioral RAM, 16550-lite UART, finisher, toy
  controller, Verilator C++ self-checking smoke.
- Toolchain checks: bare-metal Spike smoke and Linux static-userspace smoke
  (the latter pending).
- Verification/style/traceability documents and a minimal CI skeleton.

The only simulation is the non-pipeline toy smoke. No CPU/pipeline RTL exists.

## Why

The harness proves the model interfaces and transcript capture before any
pipeline work. The fixed 2-wide fetch and OoO baseline are recorded in ADRs so
later work does not drift. The Linux toolchain is proven early because it is
the top integration risk.

## Deviations and limitations

- CLINT and PLIC behavioral models are scheduled with M2 platform work. The
  project brief's M0 minimum is memory and UART; the M0 gate was adjusted
  accordingly and the test catalog records it.
- The Linux toolchain is GCC 9.4 from musl-cross-make, chosen for build time.
  Kernel compatibility is validated at M4; a newer GCC can replace it by ADR
  if needed.
- Spike is a source build; its exact revision must be pinned in the M1 report.
- No full Spike ISA runner/commit diff exists yet (M1).
- No pipeline RTL, caches, predictor, xv6, or Linux images yet.

## To close M0

1. Finish and verify the Linux `rv64ima`/`lp64` toolchain build.
2. Run `make bootstrap-check` and `make linux-toolchain-smoke`; save logs.
3. Rerun all gate commands from clean and update this report.
4. Commit the report and logs; stop for user review before M1.

## What to read next

- `docs/01-design-space-exploration.md` for why the sizes and policies were
  chosen.
- `docs/02-architecture.md` for the contract.
- `docs/03-milestones.md` M1 for the in-order core tests.
- `verif/toy/README.md` for what the only executed simulation actually proves.
