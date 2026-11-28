# Documentation guide

## Status vocabulary

These words are used precisely throughout the repository:

- **Proposed** — written down, not yet ratified. No implementation is bound by
  it, but changes still need a recorded decision.
- **Ratified** — accepted in an ADR. RTL must match it.
- **Implemented** — RTL exists and lints. This does not mean verified.
- **Verified** — named tests ran, and their logs are committed. Only then may a
  document say a feature works.

The repository is currently in the **M4-review** state: M0-M3 are accepted,
and the M4 Linux/DTB/initramfs/SBI/QEMU gates are complete awaiting user
review. See the [M4 report](reports/m4/README.md) and
[M3 report](reports/m3/README.md).

## Normative documents

| Document | Normative for |
|---|---|
| `01-design-space-exploration.md` | Configuration alternatives and sizing rationale |
| `02-architecture.md` | ISA support, privilege, MMU, microarchitecture, platform contract |
| `03-milestones.md` | What "done" means at each gate |
| `07-verification-plan.md` | Test levels, golden models, evidence rules |
| `08-style-guide.md` | RTL and repository style rules |
| `adr/*.md` | Decisions, their alternatives, and their consequences |

Everything else (risk register, open questions, repository guide) is process
material.

## Reading paths

- New to the project: `02` sections 1-3, then `01` section 2, then `03` M0-M1.
- Implementing a module: the module README, the relevant `02` section, then the
  ADRs it cites.
- Debugging a Linux boot: `02` platform section, `03` M3-M4, and the latest
  report under `reports/`.

## Rules

- One source of truth per fact. Other documents link instead of restating.
- A behavior change updates the spec, the module README, and the tests in the
  same change.
- Documentation must not claim a test passed unless the command and output are
  in the repository.
- Every non-obvious decision has an ADR. `adr/0000-template.md` is the format.

## Planned growth

At M0 this set gains an ISA support matrix, memory map, CSR map, trap table,
verification plan, style guide, and onboarding note. At M4 it gains the Linux
bring-up log. At M5 it gains pipeline and queue diagrams. Numbers are assigned
in reading order; documents are not renumbered once published.
