# Brian

A from-scratch, single-hart, superscalar, out-of-order RV64IMA processor that
boots a minimal Linux to a BusyBox shell in Verilator simulation.

This repository is **learning-first**. The RTL is meant to be read, traced, and
modified by a human. That constrains the design as much as the ISA does.

## Status

**M0, M1, M2, and M3 are accepted. M4 gates are complete awaiting user
review.** The in-order RV64I reference core boots hello, passes all 54 pinned
`rv64ui` tests, and matches Spike on all 54 commit traces. ACT4 and separate
unit benches are waived by [ADR 0009](docs/adr/0009-m1-acceptance-scope.md);
M1 was accepted 2026-11-24. M2 adds M/S/U privilege, precise traps and
delegation, PMP, CLINT/PLIC and UART interrupts, RV64M, boot firmware, and
minimal SBI; it was accepted on 2026-11-27. M3 adds Sv39/PTW/TLB, atomics,
fences, and xv6; the directed MMU/atomic suite, RV64A/RV64I Spike subsets,
xv6 shell/`ls`, and QEMU listing comparison pass.
M4 adds a minimal Linux 6.12.119 `Image`, DTB, BusyBox 1.36.1 initramfs,
M-mode SBI firmware, and QEMU/OpenSBI control. It reaches the BusyBox shell,
runs `uname -a` and `cat /proc/cpuinfo`, and exits through `poweroff` inside
the 30-minute budget. See the [M4 report](docs/reports/m4/README.md),
[M3 report](docs/reports/m3/README.md), [M2 report](docs/reports/m2/README.md),
[M1 report](docs/reports/m1/README.md), and [M0 evidence](docs/reports/m0/README.md).
Milestone gates and evidence rules are in
[docs/03-milestones.md](docs/03-milestones.md). M5 is not started.

Start here for a cold handoff: [AGENTS.md](AGENTS.md).

Host re-check performed on 2026-11-22 (macOS arm64, 8 cores, 8 GiB, 67 GiB
free disk):

| Tool | Observed | Needed for |
|---|---|---|
| Verilator | 5.054 | lint, simulation |
| QEMU | 11.1.3 (system-riscv64) | platform reference |
| dtc | 1.8.1 | device-tree build |
| `riscv64-elf-gcc` | **16.2.0** (bare-metal; not Linux) | firmware, bare-metal/ISA tests |
| Spike | **1.1.1-dev** (built from source) | architectural golden model |
| Lima | **2.3.0**, Debian 13 VM running | Linux kernel/BusyBox build |
| Linux-capable `rv64ima`/`lp64` toolchain | **GCC 9.4.0 musl toolchain**, static smoke verified | kernel, BusyBox, musl |
| Yosys | **missing** | optional synthesis check |

The installed `riscv64-elf-*` toolchain is a bare-metal ELF toolchain used for
firmware/ISA tests with `-nostdlib`. The Linux build uses a separate
musl-cross-make `rv64ima`/`lp64` toolchain in the Lima VM; its static userspace
smoke passes. Spike is built from source because Homebrew's `spike` formula is
the LEGO SPIKE cask, not the RISC-V ISA simulator. See the
[M0 report](docs/reports/m0/README.md),
[docs/04-risks.md](docs/04-risks.md), and [AGENTS.md](AGENTS.md).

## Fixed contract

- Two-wide instruction fetch. This is a user constraint and is not a design
  variable.
- RV64IMA + Zicsr + Zifencei + Zicntr; little-endian; single hart; 4-byte
  instructions.
- M, S, U privilege; Sv39; precise traps and interrupts; PMP.
- No C, F, D, or V for the first Linux boot.
- QEMU `virt`-compatible platform (documented deviations only).
- Final deliverable is the out-of-order core; an in-order core is built first
  as a platform/Linux reference.

## Reading order

| Document | Purpose |
|---|---|
| [AGENTS.md](AGENTS.md) | Cold-start handoff: state, resolved decisions, current gates |
| [docs/reference/project-brief.md](docs/reference/project-brief.md) | The original brief, preserved verbatim |
| [docs/01-design-space-exploration.md](docs/01-design-space-exploration.md) | Alternatives, sizing derivations, accepted baseline |
| [docs/02-architecture.md](docs/02-architecture.md) | ISA, privilege, MMU, microarchitecture, platform specification |
| [docs/03-milestones.md](docs/03-milestones.md) | M0-M7 deliverables and pass/fail evidence |
| [docs/04-risks.md](docs/04-risks.md) | Ranked risks and retirement plans |
| [docs/05-repository-and-docs.md](docs/05-repository-and-docs.md) | Repository tree, conventions, CI, documentation rules |
| [docs/06-open-questions.md](docs/06-open-questions.md) | Resolved pre-M0 questions and answers |
| [docs/reports/m0/README.md](docs/reports/m0/README.md) | M0 gate evidence and logs |
| [docs/reports/m1/README.md](docs/reports/m1/README.md) | M1 in-order core evidence and open items |
| [docs/reports/m2/README.md](docs/reports/m2/README.md) | M2 privilege/interrupt/firmware evidence |
| [docs/reports/m3/README.md](docs/reports/m3/README.md) | M3 Sv39/atomics/fences/xv6 evidence |
| [docs/reports/m4/README.md](docs/reports/m4/README.md) | M4 Linux/DTB/initramfs/SBI/QEMU evidence |
| [docs/07-verification-plan.md](docs/07-verification-plan.md) | Verification levels, golden models, evidence rules |
| [docs/08-style-guide.md](docs/08-style-guide.md) | RTL/repository style rules |
| [docs/adr/](docs/adr/) | Architecture Decision Records (0001-0012) |

## Working rules

- No result is claimed without the command and its log.
- The architectural golden model is Spike for ISA tests; QEMU is the platform
  and Linux reference.
- Existing cores (BOOM/SonicBOOM, CVA6, Ibex, Rocket, XiangShan) may be studied
  conceptually and cited. No code is copied. No existing core is a template.
- Every non-obvious choice gets an ADR. A change to the chosen configuration
  needs a new ADR.
- Generated outputs (`build/`, object directories, waveforms, images) do not
  belong in git. Small milestone reports and logs do.
- Commits are local by default. Do not push or change remote branches without
  explicit user approval.

## License

**Solderpad Hardware License 2.1**, with the Apache License 2.0 base text.
See [LICENSE](LICENSE) and [LICENSE-APACHE](LICENSE-APACHE). Module names are
unprefixed and must be unique. See
[docs/06-open-questions.md](docs/06-open-questions.md) for the resolved
decisions.
