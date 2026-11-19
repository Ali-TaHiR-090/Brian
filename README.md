# Brian

A from-scratch, single-hart, superscalar, out-of-order RV64IMA processor that
boots a minimal Linux to a BusyBox shell in Verilator simulation.

This repository is **learning-first**. The RTL is meant to be read, traced, and
modified by a human. That constrains the design as much as the ISA does.

## Status

**Planning only. No RTL has been written. No RTL has been simulated.** The
documents below are proposals, not results. Milestone gates and evidence rules
are defined in [docs/03-milestones.md](docs/03-milestones.md).

Host check performed on 2026-11-19 (macOS arm64, 8 cores, 8 GiB):

| Tool | Observed | Needed for |
|---|---|---|
| Verilator | 5.054 | lint, simulation |
| QEMU | 11.1.3 (system-riscv64) | platform reference |
| dtc | 1.8.1 | device-tree build |
| RISC-V GCC | **missing** | ISA tests, firmware, userspace |
| Spike | **missing** | architectural golden model |
| Yosys | **missing** | optional synthesis check |
| Container runtime / Linux VM | **missing** | Linux kernel and BusyBox build |

Toolchain and Linux-build-host availability is the top pre-M0 risk. See
[docs/04-risks.md](docs/04-risks.md) and
[docs/06-open-questions.md](docs/06-open-questions.md).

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
| [docs/reference/project-brief.md](docs/reference/project-brief.md) | The original brief, preserved verbatim |
| [docs/01-design-space-exploration.md](docs/01-design-space-exploration.md) | Alternatives, sizing derivations, provisional baseline |
| [docs/02-architecture.md](docs/02-architecture.md) | ISA, privilege, MMU, microarchitecture, platform specification |
| [docs/03-milestones.md](docs/03-milestones.md) | M0-M7 deliverables and pass/fail evidence |
| [docs/04-risks.md](docs/04-risks.md) | Ranked risks and retirement plans |
| [docs/05-repository-and-docs.md](docs/05-repository-and-docs.md) | Proposed tree, conventions, CI, documentation rules |
| [docs/06-open-questions.md](docs/06-open-questions.md) | Decisions required before M0 |
| [docs/adr/](docs/adr/) | Architecture Decision Records |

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

## License

Not chosen yet. This is a blocking M0 question; do not add third-party code
before it is resolved.
