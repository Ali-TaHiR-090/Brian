# 0008 — No caches through M5; simple M6 caches

- Status: Accepted
- Date: 2026-11-22
- Owners: user (decision), assistant (record)
- Related: DSE axis C, architecture sections 5, 6, 9, milestones M4-M6

## Context

The first Linux boot must not be blocked by cache design. Caches add fill,
eviction, forwarding, and fence semantics. The brief says to add simple I/D
caches after the first Linux boot and to design FENCE/FENCE.I behavior before
enabling them. The user accepted the staged default.

## Decision

- M3-M5: no instruction or data caches. Fetch and data accesses go to a
  fixed-latency simulation memory; timing is a parameter, not silicon.
- M6 evaluates an I-cache first: 4 KiB direct-mapped, 32-byte lines,
  physically indexed and tagged.
- If the I-cache is correct and useful, evaluate a D-cache: 4 KiB
  direct-mapped, write-through, no write-allocate, byte-write masks.
- MMIO is never cached: the PMA marks device ranges non-cacheable and device
  loads remain commit-stage.
- FENCE drains older stores before younger memory issue. FENCE.I drains stores,
  invalidates the I-cache and FIB, and flushes younger instructions. With
  write-through D-cache, FENCE does not write back dirty lines. Physically
  indexed caches make SFENCE.VMA a TLB-only operation.
- No write-back cache in v1.

## Alternatives considered

- **I-cache only:** Largest boot-time benefit for the least new state;
  FENCE.I invalidates it. Chosen first for M6.
- **I + D write-through:** Removes load latency and repeated fetches; adds
  cache/fence/forwarding tests. Chosen as the second optional M6 step.
- **I + D write-back:** Best bandwidth but adds dirty eviction and writeback on
  fence; rejected for v1.
- **Caches before Linux:** Rejected because cache/fence bugs would block the
  first boot and obscure platform bring-up.

## Consequences

- Positive: first boot has no cache coherence or fill/eviction bugs; MMIO
  correctness is independent of cache state; FENCE/FENCE.I semantics are
  designed before caches exist.
- Negative: Linux boot is slower; simulated memory latency must be small (12
  cycles, capped at 16) or the boot budget may fail. A cache pulled forward
  needs an ADR and the fence tests.
- Invariants/tests: no stale instruction after FENCE.I; cacheable RAM only;
  MMIO uncached; store-to-load forwarding still correct with a D-cache;
  SFENCE does not require a cache flush; fill/eviction cannot alter
  architectural memory.
- M6 gate: correctness with features enabled, plus the agreed IPC/boot-time
  improvement or a documented disable decision.

## Evidence

No cache exists and no boot-time measurement exists. The user's Q-13
functional-only decision means no timing/PPA claim follows from this ADR.
M4's measured boot time is the evidence for whether M6 caches are worth it.

## Revisit trigger

If M4 boot exceeds the agreed wall-clock budget, evaluate pulling the I-cache
forward with a new ADR. If M6 cache verification is not complete, ship without
it; the first boot does not depend on caches.

## References

- DSE `docs/01-design-space-exploration.md`, axis C.
- Architecture `docs/02-architecture.md`, sections 5, 6.3, 9.
