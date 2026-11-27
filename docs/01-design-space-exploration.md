# 01 — Design-space exploration (outline)

**Status: OUTLINE / SETTLED BY USER (2026-11-22).** M0/M1/M2 are accepted and
the M3 MMU/atomic/xv6 reference path is implemented; the OoO backend is still
specification. Ratings remain engineering judgments, not measurements. ADRs
0002-0011 record the accepted choices; M5 occupancy and IPC counters are the
first quantitative evidence for sizing.

The user fixes one constraint: **instruction fetch is 2-wide**. It is not an
option and is recorded in `adr/0001-fixed-2-wide-fetch.md`. Everything else
below is derived.

## 1. Method

### 1.1 Evaluation criteria

Weights are for discussion, not arithmetic. A configuration is acceptable only
if it is understandable, verifiable, and does not block Linux bring-up.

| Criterion | Weight | What it means here |
|---|---:|---|
| Understandability | 25% | A student can trace one instruction end-to-end and explain every queue and pointer |
| IPC potential | 20% | Expected integer/Linux-boot throughput with 2-wide fetch, no cache, no predictor |
| Complexity / critical path | 20% | State bits, comparators, arbiters, muxing, expected frequency pressure |
| Verification cost | 15% | Number of interacting invariants, ease of directed tests, assertion coverage |
| Resource cost | 10% | FF/LUT/BRAM estimate if synthesis matters; ignored for pure simulation |
| Linux bring-up impact | 10% | Risk of blocking or slowing first boot and debugging |

### 1.2 Evidence phases

| Phase | Evidence | Status |
|---|---|---|
| E0 analytic | Queue/ROB arithmetic in this document | This document |
| E1 trace-driven sizing (optional M0/M1) | Instruction and branch traces from Spike or the in-order core feed a simple occupancy model | Not started |
| E2 in-order measurements (M1-M4) | IPC, branch mix, memory latency sensitivity | Not started |
| E3 OoO counters (M5) | IQ-full, LQ/SQ-full, undo depth, recovery penalty, load-use stalls | Not started |
| E4 prediction/cache A/B (M6) | Same benchmarks with feature disabled/enabled | Not started |

No configuration is called "better" until E2-E4 exist. Until then the language
is "hypothesis", "expect", and "revisit if".

### 1.3 Clean-room rule

References are conceptual only: RISC-V specifications, Hennessy & Patterson,
Shen & Lipasti, and published descriptions of BOOM/SonicBOOM, CVA6, Ibex,
Rocket, and XiangShan. No source code is copied and no parameter is adopted
because another core uses it. Every size below has a derivation or is marked as
a guess to be measured.

## 2. Provisional baseline

| Axis | Provisional choice |
|---|---|
| Fetch | 2-wide, 8-byte-aligned block per request, 4-byte redirects |
| Decode / rename / commit | 2 / 2 / 2 per cycle |
| Issue ports | 3: ALU0, ALU1(+MUL/DIV), LSU |
| Result buses | 3 execute + 1 commit-stage write port |
| Integer issue queue | Unified ALU + MUL/DIV, 16 entries, circular with age matrix |
| LSU issue queue | Separate, 12 entries |
| ROB | 96 entries, 8-bit sequence/pointer space |
| Physical registers | 160 tags, 8-bit tags; 32 initial architectural mappings; 128-entry free list |
| Branch recovery | ROB-resident undo log, checkpoint = branch's ROB index |
| Load/store queues | LQ 24, SQ 16 |
| Fetch buffer | 8 instructions |
| Branch prediction | None through M5; small BTB/BHT/RAS in M6 |
| Caches | None through M5; simple I/D caches in M6 |
| Memory | One LSU issue port, separate I and D memory channels to the platform, fixed-latency simulation memory |

Constraints that follow from this baseline:

- Sustained fetch/decode/rename/commit throughput is at most 2 instructions per
  cycle. Three issue ports exceed rename width; they only drain backlog.
- No compressed instructions means every instruction is 4 bytes and every
  branch target is 4-byte aligned. A redirect to an address with bit 2 set
  yields one instruction in the first fetch cycle; the next block supplies two.
- Precise state changes only at commit. Speculative side effects are limited to
  TLB fills and register/queue allocation, all of which are recoverable or
  harmless.

## 3. Axis W — decode / rename / commit width

The required comparison is 1-wide versus 2-wide. A 2-wide-rename/1-wide-commit
hybrid is included because it is a plausible de-risking step, not because the
brief asks for it.

| Option | Description | Consequences |
|---|---|---|
| W1: 1/1/1 | One instruction decoded, renamed, committed per cycle | Simplest control, one write port per structure, fewer invariants. Half of a 2-wide fetch is discarded. Integer IPC ceiling is about 1; OoO gains remain for latency hiding but not width. ROB/PRF can be smaller. |
| W2: 2/2/2 (baseline) | Two per cycle throughout | Uses the fixed fetch width. Two rename lanes, two commit lanes, two free-list pops, two ROB writes, port arbitration. Sustained IPC ceiling 2; branch recovery must flush and undo two lanes. |
| W3: 2/2/1 hybrid | Rename two, commit one | Commit logic and store/CSR ordering are simpler; ROB drains more slowly; the extra rename width mostly buys IQ occupancy, not throughput. A possible M5 fallback, not a destination. |

| Criterion | W1 | W2 | W3 |
|---|---|---|---|
| Understandability | H | M | M |
| IPC potential | L | H | M |
| Complexity / critical path | H | M | M-H |
| Verification cost | H | M | M |
| Resource cost | H | M | M |
| Linux bring-up | L | H | M |

Ratings: H = favorable, M = moderate, L = unfavorable.

**Proposal: W2.** The fetch width is fixed at two, and the brief makes 2-wide
the baseline. W1 deliberately throws away half the fetch bandwidth and makes
the final OoO core less interesting without saving much verification effort.
W3 is kept as a documented fallback if commit-stage ordering becomes the
critical bug source.

**Revisit trigger:** M5 commit-stage congestion or recovery bugs trace to
two-lane commit; then evaluate W3 with an ADR. W1 is rejected for the final
core.

## 4. Axis P — execution-port mix

| Option | Ports | Description | Consequences |
|---|---|---|---|
| P3 (baseline) | 3 | ALU0; ALU1 plus MUL/DIV attached to the same issue port; LSU | Two integer results per cycle plus one memory op. MUL/DIV shares ALU1 but has its own busy signal; ordinary ALU ops still issue on ALU1 while the divider is busy. One result bus is shared by ALU1 and MUL/DIV, needing a hold policy. |
| P4 | 4 | ALU0; ALU1; dedicated MUL/DIV; LSU | Removes ALU1/divider contention and the shared result bus. With 2-wide rename, a fourth port is almost never sustainable; it adds IQ read ports, a result bus, and wakeup fanout for a 2% instruction class. |
| P2 | 2 | One ALU/MUL/DIV port; one LSU | Simplest issue and wakeup. Integer throughput ceiling is one per cycle; a long division can block the only integer port unless the divider is a separate busy unit behind it. Not representative of a superscalar OoO machine. |

### 4.1 Result-bus policy for P3

There are three execute result buses plus one commit-stage write port:

1. ALU0 result.
2. ALU1 / MUL/DIV result, arbitrated.
3. Load result.
4. Commit-stage CSR/LR/AMO result.

For bus 2, ALU1 has priority because its result is single-cycle and cannot be
held cheaply. A completing MUL/DIV result is captured in a one-entry holding
register and written on the next free cycle. Its physical-tag ready bit is set
only when the value is actually written, so no consumer wakes early. The
divider is a single unpipelined unit (target 32-64 cycles, no data-dependent
early exit in v1); the multiplier is pipelined (target 3 cycles, one per
cycle). A ready-but-resource-blocked MUL/DIV in the issue queue may be bypassed
by a younger ALU op for ALU1; issue order among ALU ops is not architecturally
meaningful. Stores and loads are never bypassed in a way that violates memory
order.

| Criterion | P3 | P4 | P2 |
|---|---|---|---|
| Understandability | H | M | H |
| IPC potential | H | H | L |
| Complexity / critical path | M | L | H |
| Verification cost | M | L | H |
| Resource cost | M | L | H |
| Linux bring-up | H | M | L |

**Proposal: P3.** It matches the brief baseline, gives two integer issue slots
plus memory, and keeps the extra port count meaningful relative to 2-wide
rename. The MUL/DIV-attached-to-ALU1 arrangement will be tested by the busy/bypass
policy rather than by adding hardware.

**Revisit trigger:** M5 counters show MUL/DIV occupancy or result-bus holds
cost more than 5% of cycles; then compare P4 with an ADR. Do not add P4
speculatively.

## 5. Axis Q — issue-queue organization

| Option | Description | Consequences |
|---|---|---|
| Q1 (baseline) | One unified integer queue (ALU + MUL/DIV) and one separate LSU queue | Dispatch needs only a class bit (integer vs memory). ALU selection sees all integer work, so a blocked divider does not starve ALU ops. LSU gets its own age order and one selector. Two queues, two age matrices, two full/empty checks. |
| Q2 | Per-pipe queues: ALU0, ALU1, LSU | Each queue has one consumer and simple selection. Capacity fragments: an idle ALU0 queue cannot hold work for ALU1. Dispatch must steer and possibly steal; two integer queues must agree on age for MUL/DIV fairness. More queues, more wakeup/selection logic, less effective capacity. |
| Q3 | One fully unified queue for ALU, MUL/DIV, load, store | Best packing and latency hiding; one age order for everything. Selection must respect one LSU per cycle and two integer results; entries carry memory payloads (address offsets, store data, size), making the queue wide. Three selectors scan the same array; read/write port pressure and critical path grow. Debugging mixed memory ordering inside one queue is harder. |

All queues are circular storage with an age matrix. Issue does not shift or
collapse entries. A freed entry is marked invalid; allocation uses a free
pointer. Selection scans valid, ready, resource-eligible entries and grants the
oldest. Ready state is a bitmap indexed by physical tag; an IQ entry checks its
two operand ready bits. There is no ROB-wide tag CAM.

Sizing derivation is in section 8.

| Criterion | Q1 | Q2 | Q3 |
|---|---|---|---|
| Understandability | H | M | L |
| IPC potential | H | M | H |
| Complexity / critical path | M | M | L |
| Verification cost | M | M | L |
| Resource cost | M | M | L |
| Linux bring-up | H | M | M |

**Proposal: Q1.** It separates the two genuinely different execution
disciplines (ALU vs memory) while keeping all integer work in one age-ordered
pool. Q2's capacity fragmentation is a subtle source of performance bugs for a
student; Q3 makes one queue carry every payload and three selectors.

**Revisit trigger:** M5 IQ-full stalls above 5% on the benchmark set, or the
unified queue's selector becomes the critical path. A Q3 variant then needs an
ADR.

## 6. Axis R — branch recovery

The required comparison is a history buffer/undo log, RAT/free-bitmap
snapshots, and ROB replay. A separate-log variant of the undo approach is
included to explain why the log lives in the ROB.

| Option | Description | Consequences |
|---|---|---|
| R1: ROB-resident undo log + checkpoint pointers (baseline) | Each ROB entry stores the destination's architectural number, the previous physical tag, and a has-destination bit. Every branch's checkpoint is simply its own ROB index. On a mispredict, walk ROB entries younger than the branch backwards, restore the speculative RAT, push the allocated physical tags back onto the free list in reverse order, and redirect fetch. | No duplicate log array, no fixed checkpoint slots, no snapshot of the free bitmap. Recovery cost is proportional to the younger window: at two undo entries per cycle, at most about 48 cycles, typical much less. The subtle part is the reverse-walk and free-list order, which is covered by assertions and directed tests. |
| R2: Separate history buffer / undo log | Same metadata in a dedicated circular log indexed by sequence number; branch checkpoints point into the log. | Conceptually separable from the ROB, but duplicates storage and pointers. Commit must retire log entries; the log and ROB can drift out of sync, which is one more invariant to verify. No reduction in recovery complexity. |
| R3: RAT + free-list snapshots per branch | Snapshot the 32-entry speculative map and free-list state at each branch; restore in one cycle. | A 32 x 8-bit RAT snapshot is cheap, but the free list is not: a FIFO free list's head/tail alone cannot restore tags allocated after the branch. A full free bitmap is 160 bits per checkpoint (plus the RAT), and the allocator changes to a priority-encoder bitmap scan, which the brief explicitly discourages. Four checkpoints cost roughly 1.7 kbit plus wide muxing. Overflow requires resnapshot logic. Fast recovery, high state and verification cost. |
| R4: ROB replay / re-rename | On mispredict, flush younger instructions, keep surviving ROB entries, and rebuild the speculative map by walking the ROB forward from the commit head. Free list is rebuilt by collecting surviving tags and resetting the allocator. | No per-entry old-tag metadata, so the ROB is narrower. Recovery is O(window) forward and must rebuild the free list; survivors' mappings are re-established without re-fetching. Longer recovery than R1 and a more complex allocator reset. A useful fallback if undo metadata proves buggy. |

Why snapshots are not the easy option: the free list is mutable state whose
history matters. At branch B, the live tags and the next-free order are a
function of all allocations and commit-time frees since reset. Saving the RAT
alone restores names but leaks or double-frees tags. Saving a 160-bit bitmap
restores correctness but changes the allocator and costs area per checkpoint.
The undo log records exactly the actions needed to reverse, which is why it is
the smallest correct mechanism.

The baseline's checkpoint count is not fixed: any branch in the ROB can be a
recovery point because its entry persists until commit. To make this safe, an
unresolved branch must not commit; commit stalls at the head until the branch
resolves. This also bounds how long a checkpoint can be used. Commits are in
order, so once a branch commits, every older instruction has committed and no
older branch can still mispredict. The invariant is asserted.

| Criterion | R1 | R2 | R3 | R4 |
|---|---|---|---|---|
| Understandability | M | M | M | H |
| IPC potential | H | H | H | M |
| Complexity / critical path | M | M | L | M |
| Verification cost | M | L | L | M |
| Resource cost | H | M | L | H |
| Linux bring-up | H | M | M | H |

**Proposal: R1.** It is a history-buffer/undo scheme with checkpoint pointers,
but the history is a field of the ROB rather than a second array. It avoids
both the duplicate log and the free-bitmap snapshot. "History buffer" in the
brief's M5 acceptance is satisfied by this mechanism; the ADR records the
interpretation.

**Revisit trigger:** Average undo depth or recovery penalty exceeds the M5
budget, or the reverse-walk produces an invariant failure that cannot be fixed
cheaply. R4 is the fallback, not R3.

## 7. Axis S — ROB and physical-register sizing

### 7.1 Assumptions

These are simulation parameters and workload assumptions, not measurements:

| Symbol | Value | Meaning |
|---|---|---|
| f_load | 22% | Loads as a fraction of committed instructions |
| f_store | 8% | Stores |
| f_branch | 18% | Conditional branches |
| f_muldiv | 2% | MUL/DIV |
| L_mem | 12 cycles | Load-to-use latency after address generation, fixed simulated memory, no cache |
| L_fetch | 8 cycles | 8-byte fetch block latency |
| Commit/rename width | 2/cycle | From axis W |

### 7.2 ROB window

To keep the single load port useful, enough loads must be in flight to cover
memory latency. At most one load issues per cycle:

```
loads_in_flight_needed = L_mem x load_issue_rate = 12 x 1 = 12
W_min = loads_in_flight_needed / f_load = 12 / 0.22 = 55 instructions
```

A 96-entry ROB holds about 96 x 0.22 = 21 loads, a 1.75x margin over the
minimum, and absorbs branch-recovery bubbles and commit head-of-line stalls.

Sensitivity:

| L_mem | W_min | ROB 96 verdict |
|---:|---:|---|
| 8 | 37 | comfortable |
| 12 | 55 | chosen |
| 16 | 73 | acceptable |
| 20 | 91 | marginal; revisit ROB or cap latency |

For v1, the simulated load latency is capped at 16 cycles unless an ADR
changes the ROB.

Sequence/pointer width: 8 bits (256 values). The live window is at most 96,
which is less than half of 256. Modulo age comparisons are therefore
unambiguous. Allocation advances the pointer by 0-2 per cycle; commit drains
0-2 per cycle. The ROB also stores a valid bit and a resolved/exception state
per entry; those are control state and are reset.

### 7.3 Physical registers

Worst case, every in-flight instruction has a destination, so in-flight
destinations are bounded by ROB depth. Add the 32 committed architectural
mappings and a recovery/staging margin:

```
P_min = ROB + 32 = 96 + 32 = 128
P     = P_min + 32 margin = 160
tag width = 8 bits (256 encodings, 160 used)
```

At reset, architectural x0..x31 map to physical p0..p31. x0 maps permanently to
p0, which reads zero and is never written or freed. p1..p31 are committed
mappings and are not on the free list at reset. The free list initially holds
p32..p159 (128 tags); afterwards it may contain any retired tags.
At most 96 are allocated in flight, so at least 32 free tags remain, including
during recovery. The free list is a FIFO (not a bitmap scan): two pops per
cycle for rename, two pushes per cycle for commit, and undo pushes back to the
head in reverse allocation order. Free-list underflow/overflow and tag
double-allocation are asserted.

### 7.4 Alternatives considered

| ROB/PRF | Consequence |
|---|---|
| 64 / 128 | Smaller undo walk and PRF, but W_min is 55 at 12 cycles; almost no margin for branch recovery or bursts. Would force a shorter memory latency to keep IPC. |
| 96 / 160 (proposed) | Covers 16-cycle memory with margin and leaves 32 free tags. |
| 128 / 192 | More latency tolerance, larger undo walk, larger PRF and comparator/mux cost. Deferred until M5 counters show window saturation. |

No number above is copied from another core; the arithmetic is the
justification. The margin factors are explicit guesses to be tested.

## 8. Axis F — fetch buffer and queue sizing

### 8.1 Fetch buffer (FIB)

Two-wide decode consumes two instructions per cycle. Eight entries hold four
cycles of decode supply and match one 32-byte fetch line (eight 4-byte
instructions) when an I-cache is added in M6. The buffer smooths fetch-return
bursts; it cannot hide a full 8-cycle fetch latency after a redirect, because
decode starves once it drains. That is why the front end needs a redirect
policy and (later) a predictor, not a deeper FIB.

### 8.2 Integer issue queue

```
IQ_int ~= int_dispatch_per_cycle x refill_latency x burst_factor
       ~= (2 x 0.52) x 8 x 2
       ~= 16.6 -> 16 entries
```

Sixteen entries hold roughly eight cycles of peak integer dispatch. The
factor-two burst allowance covers a fetch redirect plus the arrival of a
dependent chain that cannot issue two per cycle. This is a hypothesis;
occupancy counters at M5 decide. Sizes 12 and 24 are the comparison points.

The queue is circular with an age matrix (16 entries -> 120 age bits). It is
not shifted on issue. The age matrix is updated on allocation and issue; the
selector picks the oldest valid, ready, resource-eligible entry for each of
ALU0 and ALU1. MUL/DIV entries wait for the divider busy signal and may be
bypassed by younger ALU work on ALU1.

### 8.3 LSU issue queue

```
IQ_lsu ~= (2 x 0.30) x 8 x 2
       ~= 9.6 -> 12 entries
```

Twelve entries absorb a fetch redirect plus store-address ordering stalls.
Loads issue only after all older stores have known addresses and either do not
overlap or can forward; an unresolved older store stalls the load. This is
conservative disambiguation, not speculation. The queue is circular with an
age matrix.

### 8.4 Load and store queues

```
LQ = 24  (>= W x f_load = 21.1, with ~3 spare)
SQ = 16  (>= W x f_store = 7.7, with burst margin)
```

The store queue is allocated at rename to preserve program order; it holds
address, data, byte mask, and a valid/committed state. The load queue is
allocated at issue for loads that have left the IQ; it tracks outstanding
loads until commit. Both are circular. A full queue backpressures rename/issue
rather than dropping work. Sizes will be verified by M5 occupancy counters.

### 8.5 MUL/DIV and memory latencies

| Unit | Target | Notes |
|---|---|---|
| ALU | 1 cycle | Single-cycle result written to a result bus |
| Multiplier | 3-stage pipelined | One accept per cycle, 64x64 -> 128 |
| Divider | 32-64 cycles, unpipelined | One in flight; no early-out; busy signal bypassed for ALU1 |
| Load | 12 cycles after AGU | Configurable 8-16; no cache |
| Fetch | 8 cycles per 8-byte block | Configurable; separate I channel |
| Store | Commit-time write, 2-cycle ack | Store queue drains in order |

## 9. Axis B — branch prediction

| Option | Description | Consequences |
|---|---|---|
| B0: none, static not-taken (M5 baseline) | Redirect on every taken branch, JAL, and JALR; no predictor state | Smallest front end and easiest recovery tests. Every control transfer costs a redirect, so IPC is expected to be poor; Linux still boots. This is deliberate: recovery correctness before prediction. |
| B1: decode-time backward-taken heuristic | Predict backward conditional branches taken, forward not taken; no target cache | Cheap, no speculative target; JALR still redirects. Small gain, adds a direction rule in decode. |
| B2: small BTB + 2-bit BHT + RAS (M6) | BTB predicts target and taken; BHT direction; RAS for returns | Large IPC gain on calls/returns/loops; RAS needs speculative-depth recovery; BTB/BHT updates must be squashed/aged correctly. This is M6 work after Linux boots. |

**Proposal:** B0 through M5, then B2 as the M6 experiment. B1 is a possible
cheap intermediate if M5 performance is unusably slow but correctness is
stable. No predictor complexity before the first Linux boot.

## 10. Axis C — caches

| Option | Description | Consequences |
|---|---|---|
| C0: no caches (M3-M5) | Fetch and data accesses go to fixed-latency simulation memory | No coherence, no FENCE cache interaction, no fill/eviction bugs. Linux boot is slower; the simulation memory latency is a parameter, not silicon. |
| C1: I-cache only (M6 first) | 4 KiB direct-mapped, 32-byte lines, physically indexed/tagged | Largest boot-time benefit; FENCE.I must drain stores and invalidate the cache plus FIB; sfence only affects TLB. One cache to verify. |
| C2: I + D write-through, no write-allocate | 4 KiB each, byte-write masks, physically indexed/tagged | Removes load latency and repeated fetches, but adds store forwarding/cache interaction, FENCE drain, and M5 forwarding tests must be rerun with the cache. Write-through avoids dirty eviction and makes FENCE a drain, not a writeback. |
| C3: I + D write-back | Dirty lines, eviction, fence writeback | Best bandwidth but the most verification; rejected for v1. |

**Proposal:** C0 for the first Linux boot; M6 evaluates C1 first, then C2. No
cache is allowed to precede a correct `FENCE.I`/`FENCE` design and tests.
Caches are physically indexed/tagged so `SFENCE.VMA` never needs a cache flush.

## 11. Alternatives summary and decision record

| Axis | Chosen (proposed) | Rejected for v1 | ADR |
|---|---|---|---|
| Fetch | 2-wide (fixed) | 1-wide | 0001 (accepted constraint) |
| Width | 2/2/2 | 1/1/1, 2/2/1 | 0002 (M0) |
| Ports | 3 | 4, 2 | 0003 (M0) |
| Queues | Unified integer + separate LSU | Per-pipe, fully unified | 0004 (M0) |
| Recovery | ROB-resident undo + branch ROB index | Separate log, RAT/free-bitmap snapshots, ROB replay | 0005 (M0) |
| Sizes | ROB 96, PRF 160, IQ 16/12, FIB 8, LQ 24, SQ 16 | Smaller/larger variants per section 7-8 | 0006 (M0) |
| Prediction | None through M5; BTB/BHT/RAS M6 | Predictor before Linux, decode heuristic | 0007 (M0/M6) |
| Caches | None through M5; I then I+D M6 | Caches before Linux, write-back | 0008 (M0/M6) |

M0 writes ADRs 0002-0008 using this outline, with the user's M0 answers
recorded. Until then the architecture spec is provisional.

## 12. What would make us change the baseline

| Observation | Change |
|---|---|
| M5 IQ-full or LQ-full stalls above 5% of cycles | Resize queues (new ADR), or evaluate Q3 |
| MUL/DIV result-bus holds or divider blocking above 5% | Evaluate P4 |
| Average mispredict/recovery penalty above 25 cycles | Improve recovery (snapshots) or pull a BTB forward |
| M4 Linux boot exceeds the agreed wall-clock budget | Pull I-cache or a small BTB forward with an ADR |
| L_mem cannot be kept at 16 cycles or less | Revisit ROB depth and PRF size |
| Commit-stage CSR/AMO serialization dominates | Revisit speculative CSR/atomic design |
| Undo walk cannot be made to pass assertions | Fall back to ROB replay (R4) with an ADR |

## References (conceptual, not templates)

- RISC-V Unprivileged and Privileged Architecture specifications (current
  ratified versions; pin exact revisions at M0).
- RISC-V SBI specification; OpenSBI documentation.
- Hennessy & Patterson, *Computer Architecture: A Quantitative Approach*.
- Shen & Lipasti, *Modern Processor Design*.
- Published microarchitecture descriptions of BOOM/SonicBOOM, CVA6, Ibex,
  Rocket, and XiangShan (for comparison only).
- xv6-riscv, Spike, QEMU, and Linux RISC-V documentation.
