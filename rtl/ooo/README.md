# M5 out-of-order backend

This directory contains the final OoO integer core. It is separate from the
accepted M1-M4 in-order cores; `m5_soc` is the only SoC that instantiates it.

| File | Role |
|---|---|
| `ooo_pkg.sv` | ROB, IQ, SQ, and LQ entry types plus the M5 sizing constants |
| `fetch_unit_m5.sv` | 2-wide fetch from 8-byte I blocks, FIB-8, synthetic fetch-fault entry |
| `core_m5.sv` | decode/rename, RAT/PRF/free list, ROB, IQ issue, ALUs/MDU, LSU, commit, recovery, CSRs/traps |

Related shared modules: `rtl/in_order/decoder.sv` (with `CSR_IMMEDIATE=1` and
`uses_rs1`/`uses_rs2`), `rtl/in_order/alu.sv`, `rtl/in_order/mdu.sv`,
`rtl/csr/csr_m2.sv`, `rtl/pmp/pmp.sv`, `rtl/mmu/mmu.sv`.

## Pipeline

1. **Fetch.** `fetch_unit_m5` requests an 8-byte-aligned I block through the
   I-MMU/PMP. A redirect to `block+4` consumes only the high word. It pushes
   one or two instructions into an 8-entry FIB. A fetch/MMU/PMP fault becomes
   a synthetic FIB entry and stops younger fetch until a commit redirect.
2. **Decode/rename.** Two lanes read the speculative RAT, allocate a ROB entry
   for every instruction, allocate destination tags from the free list for
   `rd != x0`, write the ROB-resident undo fields (`old_tag`, `dest_tag`,
   `has_dest`), and dispatch integer work to the 16-entry IQ or memory work to
   the 12-entry LSU IQ. Stores allocate SQ entries here. Rename is
   all-or-nothing for the available lanes.
3. **Issue/execute.** Integer issue scans the IQ oldest-first and issues up to
   two ready operations to ALU0 (ALU only) and ALU1 (ALU or MDU). Branches
   resolve here; a taken branch launches recovery and redirects fetch. The LSU
   IQ issues only its oldest ready memory operation. Normal loads execute at
   issue only after all older stores have committed; stores, device loads,
   atomics, LR/SC, and fences execute at commit.
4. **Writeback.** Integer and normal-load results write the PRF and set the
   destination ready bit. ROB entries record done/exception/branch outcome and
   store address/data. There is no separate physical-register busy table: the
   ready bitmap plus the tag in the IQ entry is the wakeup state.
5. **Commit.** Up to two instructions retire in ROB order. Commit updates the
   architectural RAT, writes commit-stage results, consumes LQ/SQ entries,
   frees `old_tag`s, performs CSR/atomic/fence/device effects, and raises
   precise traps. Control CSR writes, `fence.i`, and `sfence.vma` flush
   younger instructions. Interrupts are sampled at commit.

## Sizing and storage

| Structure | Size |
|---|---|
| ROB | 96 entries, 7-bit index |
| Integer IQ | 16 entries, 4-bit index |
| LSU IQ | 12 entries, 4-bit index |
| PRF | 160 tags, p0 hardwired zero |
| Free list | 128 tags, 7-bit head/tail |
| Store queue / load queue | 16 / 24 entries |
| FIB | 8 instructions |

ROB and LQ depths are not powers of two, so all index arithmetic uses explicit
modulo helpers (`rob_add`, `rob_prev1/2`, `lq_add`); never truncate a raw
counter.

## Memory ordering (deliberately conservative)

The single LSU port issues **in order**: only the oldest ready LSU IQ entry
may issue. Younger normal loads/stores do not bypass older memory operations,
and a committed system operation acts as a barrier for younger normal memory.
A load is additionally blocked while any older store remains uncommitted in
the ROB, so it reads committed memory rather than relying on speculative
store-to-load forwarding. Normal stores write memory at commit. Device reads
and atomics are commit-stage and side-effect free until then.
This is stronger than RVWMO and avoids speculative disambiguation in v1.

## Recovery invariants

- A branch checkpoint is its ROB index. Recovery walks younger ROB entries
  from the youngest (`tail-1`) toward the surviving branch, two entries per
  cycle.
- For every undone destination-bearing entry, restore
  `spec_rat[rd] = old_tag`, clear `ready[dest_tag]`, and return
  **`dest_tag`** to the free list. Returning `old_tag` would free a tag that is
  still architectural and allow a double allocation.
- IQ/LSU/LQ/SQ entries younger than the surviving branch/system instruction
  are invalidated. The FIB is flushed and fetch redirects to the branch target
  or the instruction after a serializing system commit.
- A trap and a serializing system commit undo all younger work and force the
  speculative RAT to the architectural RAT.
- If an interrupt is taken while the ROB is empty, the saved PC is the FIB
  head PC (the oldest prefetched instruction), never the next fetch PC.

## Trace and counters

The commit trace has two valid lanes. `trace_exception_o` marks a trap; trap
records are not retirement records. Store trace data is masked/zero-extended
to the access width so it can be compared with Spike. Performance counters
report cycles, retirements, redirects, recovery cycles, undo entries, queue
full stalls, branches, and mispredicts; they are the first measured validation
of the analytic sizing in `docs/02-architecture.md`.

## Reading order for a new maintainer

1. `ooo_pkg.sv` for the entry formats.
2. `fetch_unit_m5.sv` (small, self-contained).
3. `core_m5.sv` sections: RAT/free list, issue selectors, LSU, commit and
   recovery. Read the recovery section twice; it owns the tag lifetime rules.
4. `verif/soc/tb_m5_isa.cpp` for the commit trace format and test harness.

## Limitations for M5

- No branch predictor and no caches (M6 work).
- In-order memory issue, a load guard that waits for older stores to commit,
  and no load/store disambiguation.
- Functional Verilator simulation only; no timing, frequency, or PPA claim.
- The write ports are modeled at the functional level; there is no bypass
  timing model.

References: RISC-V unprivileged/privileged specs (chapters 2, 3, 4, 5, 8,
10); Hennessy & Patterson, *Computer Architecture* (rename/ROB/issue);
Shen & Lipasti, *Modern Processor Design* (dispatch, wakeup, recovery).
