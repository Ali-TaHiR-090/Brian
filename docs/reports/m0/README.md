# M0 report — Contracts, DSE, and scaffolding

**Status: PASSED and accepted by the user on 2026-11-22; M1 authorized.**
At the time of this report no CPU/pipeline RTL existed; the only simulation was
the non-pipeline toy smoke.

- Date: 2026-11-22
- Planning baseline: `0ba0359`
- Gate run from code commit: `16f782f`
- Evidence is committed with this report (latest HEAD)
- Owner: Ali Tahir
- Reviewer: user (pending)

## 1. Gate commands and results

Run from a clean build (`make clean` first). Logs are in this directory.

| Command | Result | Evidence |
|---|---|---|
| `make lint` | PASS — Verilator 5.054, zero warnings | [lint.log](lint.log) |
| `make test-unit` | PASS — 41 cycles, transcript `M0 hello\n` | [unit.log](unit.log) |
| `make spike-smoke` | PASS — startup PC + HTIF exit | [spike-smoke.log](spike-smoke.log) |
| `make bootstrap-check` | PASS — all checked host/VM prerequisites | [bootstrap-check.log](bootstrap-check.log) |
| `make linux-toolchain-smoke` | PASS — static `rv64ima`/`lp64` ELF runs | [linux-toolchain-smoke.log](linux-toolchain-smoke.log) |
| `make env-report` | captured | [env-report.log](env-report.log) |
| `make m0-gate` | PASS — combined lint/unit/Spike/VM-toolchain/env gate | [m0-gate.log](m0-gate.log) |
| No pipeline RTL | PASS — `rtl/core` absent | [no-pipeline-rtl.log](no-pipeline-rtl.log) |
| Docs/ADRs/license | PASS by review — DSE, ADRs 0001-0008, architecture, milestones, risks, repository guide, verification/style, license texts | `docs/`, `LICENSE`, `LICENSE-APACHE` |

The Linux userspace smoke produced:

```text
ELF 64-bit LSB executable, UCB RISC-V, soft-float ABI, statically linked
Tag_RISCV_arch: "rv64i2p1_m2p0_a2p1_zmmul1p0_zaamo1p0_zalrsc1p0"
linux hello
```

The `rv64ima` core target is represented by the I/M/A subsets; no C, F, or D
attribute is present.

## 2. Environment

| Item | Version / state |
|---|---|
| Host | macOS arm64, 8 cores, 8 GiB RAM, ~54 GiB free |
| Verilator | 5.054 |
| QEMU system | 11.1.3 |
| dtc | 1.8.1 |
| Bare-metal GCC | `riscv64-elf-gcc` 16.2.0; `-nostdlib` smoke verified |
| Spike | 1.1.1-dev, built from shallow source; `/opt/homebrew/bin/spike` |
| Lima | 2.3.0; Debian 13 aarch64 VM `brian`; 2 CPUs, 4 GiB, 20 GiB; no Docker |
| Linux toolchain | musl-cross-make: GCC 9.4.0, binutils 2.44, musl 1.2.6, headers 4.19.88; static/shared musl; static libgcc |
| Yosys | absent; optional under Q-03 |

Toolchain build notes and source hashes: [toolchain-build.md](toolchain-build.md).

## 3. What was built and why

- **Contracts and decisions:** DSE with alternatives and analytic sizing,
  accepted ADRs 0001-0008, architecture/platform spec, milestone/risk docs,
  resolved questions, Solderpad 2.1 license, third-party manifest.
- **Harness:** behavioral RAM, 16550-lite UART, finisher, and a
  non-pipeline toy controller. The toy proves model handshakes, transcript
  capture, and a self-checking Verilator run before any CPU work.
- **Toolchain confidence:** the bare-metal ELF proves Spike and the ELF/HTIF
  path; the Linux static hello proves a `rv64ima`/`lp64` libc/toolchain can be
  produced and run. This retires the top M0 environment risk.
- **Guardrails:** Makefile gate targets, bootstrap/env checks, CI skeleton,
  style guide, module README template, test catalog, traceability matrix, and
  M0 logs.

## 4. Scope notes and limitations

- **CLINT/PLIC behavioral models are M2 work.** The brief's M0 minimum is
  memory and UART; the M0 gate was adjusted accordingly. The architecture and
  milestone docs state this explicitly.
- The toy controller is simulation scaffolding, not a CPU and not a template
  for the core. No fetch/decode/rename/execute/commit logic exists.
- The Linux toolchain uses GCC 9.4 because it was the musl-cross-make default.
  Kernel compatibility with the pinned Linux LTS is validated at M4; if needed,
  a newer GCC is a new ADR. No kernel build has been attempted yet.
- Homebrew's `spike` formula is the LEGO SPIKE cask; the RISC-V Spike was built
  from a shallow source clone. The exact revision is recorded by the build
  directory; pin it formally when the M1 runner is written.
- No full Spike ISA runner/commit diff, xv6, Linux images, or caches/predictor.
- No frequency/area/IPC claim: functional simulation only (Q-13).

## 5. What to read next

- `docs/01-design-space-exploration.md` — sizing rationale and alternatives.
- `docs/02-architecture.md` — the contract for M1-M6.
- `docs/03-milestones.md` M1 — the in-order core gate.
- `verif/toy/README.md` — exactly what the only executed simulation proves.
- `AGENTS.md` — current handoff state.

M1 must not start until the user reviews this report.
