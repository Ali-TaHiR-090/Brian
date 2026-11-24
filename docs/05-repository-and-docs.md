# 05 — Repository and documentation structure

**Status: LIVING.** The M0-M2 tree exists (docs, RTL reference cores, models,
firmware, tests, scripts, reports). Future directories are created as their
first real content arrives; empty scaffolding is not committed.

## 1. Repository tree

```text
Brian/
├── AGENTS.md                       # cold-start/new-agent handoff
├── README.md
├── LICENSE                         # Solderpad 2.1 text
├── LICENSE-APACHE                  # Apache 2.0 base text
├── Makefile                        # M0: stable gate targets
├── .gitignore                      # build/, obj_dir/, waveforms, images
├── .github/workflows/              # M0: lint, unit, ISA, optional Linux
├── docs/
│   ├── README.md                   # status vocabulary, reading paths
│   ├── 01-design-space-exploration.md
│   ├── 02-architecture.md
│   ├── 03-milestones.md
│   ├── 04-risks.md
│   ├── 05-repository-and-docs.md
│   ├── 06-open-questions.md
│   ├── 07-verification-plan.md
│   ├── 08-style-guide.md
│   ├── templates/
│   │   └── module-readme.md
│   ├── verification/
│   │   ├── test-catalog.md
│   │   └── traceability.md
│   ├── reference/
│   │   └── project-brief.md        # preserved verbatim
│   ├── spec/                       # normative-table index; tables stay in 02
│   │   └── README.md
│   ├── verification/               # M0+
│   │   ├── plan.md
│   │   ├── test-catalog.md
│   │   └── commit-trace.md
│   ├── linux/                      # M4
│   │   └── bringup.md
│   ├── microarchitecture/          # M5
│   │   ├── pipeline.md
│   │   ├── queues.md
│   │   └── trace-walkthrough.md
│   ├── adr/
│   │   ├── README.md
│   │   ├── 0000-template.md
│   │   └── 0001-fixed-2-wide-fetch.md
│   ├── diagrams/                   # Mermaid sources for complex diagrams
│   └── reports/                    # m0/ ... m6/ raw logs + summaries
├── include/                        # shared SystemVerilog package/types
│   └── core_pkg.sv
├── rtl/
│   ├── core/
│   │   ├── frontend/               # PC, fetch, FIB, decode
│   │   ├── rename/                 # RAT, free list, undo, checkpoints
│   │   ├── backend/                # ROB, IQ, wakeup, commit, recovery
│   │   ├── execute/                # ALU, MUL/DIV, branch, CSR unit
│   │   └── lsu/                    # AGU, LQ, SQ, forwarding, atomics
│   ├── mmu/                        # TLB, page-table walker
│   ├── csr/                        # CSR file, traps, counters
│   ├── platform/                   # CLINT, PLIC, UART, boot ROM, SoC top
│   └── in_order/                   # reference core only (M1-M4)
├── verif/
│   ├── models/                     # M0 memory/UART/finisher; CLINT/PLIC at M2
│   ├── toy/                        # M0 non-pipeline smoke harness
│   ├── unit/                       # module self-checking benches
│   ├── isa/                        # riscv-tests/arch-test runners, Spike diff
│   ├── soc/                        # platform, xv6, Linux harnesses
│   ├── assertions/                 # bind files and invariant checkers
│   └── common/                     # harness utilities; no DUT hierarchy refs
├── sw/
│   ├── bootrom/
│   ├── firmware/                   # M-mode init + minimal SBI
│   ├── tests/                      # directed bare-metal tests
│   └── common/                     # crt0, linker scripts
├── linux/
│   ├── configs/                    # pinned kernel/BusyBox configs
│   ├── dts/                        # brian-virt.dts and includes
│   ├── initramfs/                  # init script and build
│   ├── vm/                         # Lima VM build environment (no Docker)
│   └── patches/                    # minimal, documented, license-checked
├── scripts/
│   ├── bootstrap.sh                # tool checks; no secrets
│   ├── env_report.sh
│   ├── lint.sh
│   ├── run_unit.sh
│   ├── run_isa.sh
│   ├── spike_diff.py
│   ├── spike_smoke.sh
│   ├── linux_toolchain_smoke.sh
│   ├── run_xv6.sh
│   ├── build_linux.sh
│   ├── run_linux.sh
│   └── compare_transcript.py
├── third_party/
│   └── THIRD_PARTY.md              # manifest; nothing vendored by default
└── build/                          # ignored generated artifacts
```

Rationale:

- `rtl/` is split by pipeline responsibility, not by file type. A reader can
  find fetch, rename, issue, and commit without a global search.
- The in-order core lives separately so its temporary serialization choices
  cannot leak into the final backend, and so it can be deleted or archived
  after M5.
- Behavioral device models live under `verif/models` until a synthesizable
  peripheral exists; the synthesizable platform RTL lives under
  `rtl/platform`. A model and its RTL replacement share the same interface and
  tests.
- No empty directories are committed. `.gitkeep` is not used.

## 2. Naming

| Item | Rule |
|---|---|
| Module files | One module per file; file name equals module name |
| Module names | Lowercase with underscores; unprefixed and unique (user decision, Q-02) |
| Packages | One shared package (`core_pkg.sv`) under `include/`; no macro soup |
| Parameters | Uppercase localparams/parameters; every one documented |
| Tests | `tb_<module>` for units; `<suite>_<test>` for ISA; `<soc>_<scenario>` for system tests |
| Reports | `docs/reports/mN/README.md` plus raw logs with timestamps |
| ADRs | `NNNN-short-title.md`, never renumbered |
| Branches | Trunk-based `main`; short-lived feature branches; tags `m0` ... `m6` at accepted gates |
| Commits | Small, imperative, one concern; generated files excluded |

## 3. Documentation architecture

### 3.1 Layers

1. **Contract:** `docs/02-architecture.md` and, from M0, `docs/spec/*`. These
   are normative. They contain tables, not tutorials.
2. **Decisions:** `docs/adr/*`. Why a choice was made, what was rejected, and
   what would trigger a revisit.
3. **Evidence:** `docs/reports/mN/*` and `docs/verification/test-catalog.md`.
   Commands, dates, versions, logs. Evidence never overrides the contract
   silently; a mismatch is a bug or an ADR.
4. **Teaching:** `docs/microarchitecture/*`, module READMEs, and the
   trace walkthrough. Explanations and diagrams, linked to the contract.
5. **Process:** `docs/03-milestones.md`, `docs/04-risks.md`,
   `docs/06-open-questions.md`, this file.

### 3.2 Module READMEs

Every RTL module gets a README next to it (or in `docs/microarchitecture/` if
the directory would be cluttered) with exactly these sections:

```text
Purpose
Interface (ports, valid/ready or valid/busy semantics)
Timing (latency, throughput, backpressure)
Invariants (assertion IDs)
State and reset behavior
Tests
Known limitations
References (spec sections, ADRs)
```

### 3.3 ADR process

- One decision per ADR. Required fields: status, context, decision,
  alternatives, consequences, evidence, revisit trigger, references.
- ADRs are written before the RTL that depends on them, or in the same change
  for small decisions.
- Changing a ratified decision requires a new ADR that supersedes it; old ADRs
  are not edited except for typo fixes and status.
- M0 must ratify the DSE axes. The ADR index is the list of planned decisions;
  the DSE table in `01-design-space-exploration.md` maps axes to ADR numbers.

### 3.4 Reports and truth

- A milestone report is the only place that asserts a result. It links the
  raw log and the exact command.
- Logs are archived raw; normalization scripts are committed and reversible.
- Generated build products are not committed. Small transcripts and diff
  summaries are.
- Documentation is updated in the same commit as the code it describes.

## 4. Build and test interface

The Makefile is the stable entry point. It delegates to `scripts/`; scripts are
non-interactive and take explicit configuration variables.

| Target | Contract |
|---|---|
| `make lint` | `verilator --lint-only -Wall` over all RTL/models; nonzero on warnings |
| `make test-unit` | All unit benches; nonzero on failure or timeout |
| `make test-isa` | ISA suite with Spike comparison; nonzero on mismatch |
| `make test-soc` | Platform/xv6 smoke |
| `make test-linux` | Linux boot script |
| `make test` | lint + unit + ISA + SoC; Linux included when the environment provides it |
| `make run-hello` | Bare-metal hello |
| `make spike-diff` | Trace comparison |
| `make env-report` | Versions and environment |

Every test has a timeout. A timeout is a failure. No target silently skips a
missing tool: it fails with an actionable message.

## 5. CI

Proposed GitHub Actions workflows (created at M0; the remote exists but
nothing is pushed without approval):

| Workflow | Trigger | Content |
|---|---|---|
| `lint.yml` | push/PR | Verilator version pin, lint, style checks |
| `unit.yml` | push/PR | Unit benches (small) |
| `isa.yml` | push/PR or nightly | ISA suite, Spike diff; cache toolchain |
| `linux-nightly.yml` | scheduled/manual | Linux boot; archive transcript; fail on timeout |

CI must not report green when a required tool is unavailable. If a job is
environment-gated, it is marked skipped with a visible reason and does not
count as evidence for a milestone.

Tool installation in CI is pinned by version and checksum. Secrets are never
needed for these jobs.

## 6. Generated artifacts and data

Ignored: `build/`, `obj_dir/`, Verilator output, waveforms (`.vcd`, `.fst`,
`.saif`), object files, ELF/Image/DTB/initramfs build products, kernel/BusyBox
source trees, package caches, downloaded tarballs.

Committed: source, configs, DTS, small transcripts, trace-diff summaries, image
hashes, milestone reports, diagrams. Large binaries require an explicit
decision and are not part of the normal flow.

## 7. Style and review checklist

SystemVerilog rules (from the brief, enforced at review):

- `always_ff` for sequential, `always_comb` for combinational; nonblocking in
  sequential, blocking in combinational.
- Explicit widths; no implicit truncation/expansion.
- No latches, no combinational loops, no negative-edge logic, no undriven
  ports, no dead code.
- Synchronous reset for control, none for large datapath arrays; no `initial`
  in synthesizable RTL.
- Comments explain why, invariants, and timing assumptions.
- Valid/ready or valid/busy interfaces; documented backpressure.
- Parameters documented; no over-generalization.

Review checklist per change:

1. Spec and ADR reference in the commit message.
2. Lint clean; assertions updated; unit test added or updated.
3. Module README updated.
4. No testbench hierarchy references.
5. No generated artifacts staged.
6. If a milestone gate changed, the report names the exact command.

## 8. Traceability to the brief

| Brief section | Where it is addressed |
|---|---|
| §1 role/collaboration | `README.md`, this file, per-milestone teaching notes |
| §2 goal/definition of done | `README.md`, `03-milestones.md` |
| §3 ISA/platform contract | `02-architecture.md` §3-§8 |
| §4 fixed constraint and DSE | `01-design-space-exploration.md`, ADRs 0001-0008 |
| §5 baseline | `02-architecture.md` §7, DSE §2 |
| §6 milestones | `03-milestones.md` |
| §7 verification | `02-architecture.md` §7.10-§7.11, §9; `03-milestones.md` |
| §8 repository standards | this file |
| §9 learning resources | DSE references, module READMEs, reports |
| §10 working agreement | `03-milestones.md` process and report template |

## 9. Onboarding path (M6 deliverable)

A newcomer should be able to:

1. Read `README.md`, then `02-architecture.md` §1-§3.
2. Run `make env-report`, `make lint`, `make test-unit`.
3. Follow one instruction in `docs/microarchitecture/trace-walkthrough.md`
   through fetch, decode, rename, issue, execute, memory, commit, with signal
   names and the corresponding RTL files.
4. Pick a module README, read its invariants, run its unit test, and change one
   parameter with the documented effect.
5. Read the latest milestone report to see what is verified and what is not.
