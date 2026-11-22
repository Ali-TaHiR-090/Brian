# Normative specification index

The normative tables currently live in `docs/02-architecture.md` to keep one
source of truth while the design is young. This directory records where each
table is, so it can be split without duplication if the document grows.

| Topic | Source of truth |
|---|---|
| ISA support matrix and extensions | `docs/02-architecture.md` sections 3.1-3.2 |
| Memory map and devices | `docs/02-architecture.md` sections 8.1-8.3 |
| CSR map | `docs/02-architecture.md` section 4.4 |
| Trap/interrupt table and delegation | `docs/02-architecture.md` section 4.2 |
| MMU/TLB/page-fault rules | `docs/02-architecture.md` section 5 |
| Microarchitecture and sizing | `docs/02-architecture.md` section 7; ADRs 0002-0008 |
| Verification contract | `docs/07-verification-plan.md` |

When a table is split out, the architecture document is changed to link to the
new file in the same commit. No facts are copied.
