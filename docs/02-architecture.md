# 02 — Architecture and platform specification

**Status: ACCEPTED with M0 (2026-11-22); implemented through the M3
reference core, M4 Linux bring-up, and M5 OoO backend. M5 gates are complete
and awaiting review (see `docs/reports/m5/`).** The in-order reference, M2
privilege/interrupt path, M3 MMU/atomic/xv6 path, M4 Linux path, and M5 OoO
core exist and are tested. "MUST/SHOULD" here means the implementation must match; it is
not evidence beyond the linked reports. ADRs 0001-0012 record the decisions;
the fixed 2-wide fetch is in `adr/0001-fixed-2-wide-fetch.md`.

## 1. Scope

Brian is a single-hart RV64IMA processor with M/S/U privilege, Sv39, precise
traps, PMP, and an out-of-order integer backend. It is integrated with a
QEMU-`virt`-compatible platform, runs under Verilator, and boots a minimal
Linux with a BusyBox initramfs over a 16550 UART console.

The project delivers two cores behind one platform interface:

1. **Reference core (M1-M4):** in-order, 5-stage, 2-wide fetch (constraint
   preserved), 1-wide decode/execute/commit. It exists to bring up privilege,
   MMU, devices, firmware, xv6, and Linux, and to produce a second architectural
   reference. It is not the final deliverable.
2. **Out-of-order core (M5-M6):** 2-wide fetch/decode/rename/commit, the
   backend specified in section 7. It reuses the platform, CSR/MMU work, and
   test harness of the reference core.

Non-goals are in section 10.

## 2. System overview

```mermaid
flowchart LR
  subgraph CORE["Brian core"]
    FE["Front end<br/>2-wide fetch, FIB 8, decode 2"]
    RN["Rename 2<br/>RAT, 160 PRF tags, free list,<br/>ROB-resident undo"]
    IQ["Int IQ 16<br/>ALU + MUL/DIV"]
    LQ["LSU IQ 12<br/>LQ 24, SQ 16"]
    EX0["ALU0"]
    EX1["ALU1 + MUL/DIV"]
    LSU["LSU / AGU / forwarding"]
    ROB["ROB 96<br/>commit 2"]
    CSRU["Commit-stage<br/>CSR / AMO / FENCE"]
    FE --> RN --> IQ
    RN --> LQ
    IQ --> EX0
    IQ --> EX1
    LQ --> LSU
    EX0 --> ROB
    EX1 --> ROB
    LSU --> ROB
    CSRU --> ROB
    ROB --> RN
  end
  EX1 -. "branch resolve / redirect" .-> FE
  ROB --> TRACE["Commit trace port"]
  FE <--> IMEM["I channel<br/>fixed-latency model"]
  LSU <--> DMEM["D channel<br/>RAM + device decode"]
  DMEM --- DEV["CLINT, PLIC, UART0, test finisher"]
  ROB --> CSR["CSR file / privilege"]
  CSR --> DMEM
```

The core exposes a commit-trace port and a platform memory interface. The
testbench observes only these interfaces and bound assertions; it never reaches
into internal signals.

## 3. ISA contract

### 3.1 Base and extensions

| Item | Contract |
|---|---|
| XLEN | 64 |
| Endianness | Little-endian |
| Instructions | 4 bytes; no compressed instructions |
| Base | RV64I |
| M | Integer multiply/divide |
| A | LR/SC and AMOs (.W and .D), aq/rl bits accepted |
| Zicsr | CSR instructions |
| Zifencei | FENCE.I |
| Zicntr | cycle, time, instret |
| Privilege | M, S, U |
| MMU | Bare and Sv39; 4 KiB, 2 MiB, 1 GiB pages; 16-bit ASID |
| PMP | 8 entries, TOR/NA4/NAPOT, lock bits |
| Interrupts | M/S external, software, timer |
| Not supported | C, F, D, Q, V, B, H, N, Sv48, Sv57, Sstc, Svnapot, Svpbmt, Zicbo*, debug mode, NMI |

`misa` reports I, M, A, S, U. Writes to `misa` are WARL with a fixed value.
`misa.MXL = 2` (RV64).

### 3.2 Instruction support matrix (target milestone)

| Group | Instructions | Target |
|---|---|---|
| Upper immediate | LUI, AUIPC | M1 |
| Control transfer | JAL, JALR, BEQ, BNE, BLT, BGE, BLTU, BGEU | M1 |
| Loads | LB, LH, LW, LD, LBU, LHU, LWU | M1 |
| Stores | SB, SH, SW, SD | M1 |
| Integer register-immediate | ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI | M1 |
| Integer register-register | ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND | M1 |
| Environment | FENCE, ECALL, EBREAK | M1/M2 |
| Multiply/divide | MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU | M2 |
| Atomics | LR.W/D, SC.W/D, AMOSWAP/ADD/XOR/AND/OR/MIN/MAX/MINU/MAXU.W/D | M3 |
| CSR | CSRRW/S/C, CSRRWI/SI/CI | M2 |
| Instruction fence | FENCE.I | M3 |

All instructions, including M/A, are implemented in the reference core by M3
and in the OoO core at M5.

### 3.3 Alignment and misaligned accesses

- Instruction addresses are 4-byte aligned; an instruction address with
  `pc[1:0] != 0` raises instruction-address-misaligned. JALR clears bit 0 of
  the target; bits 1:0 are checked.
- Integer loads and stores do not have hardware misaligned support in v1. A
  misaligned access raises load/store-address-misaligned with `tval` equal to
  the faulting virtual address. Atomics require natural alignment and raise the
  same exception when misaligned.
- In S/U mode, the operating system is responsible for fixup. The M4 Linux
  boot verifies whether the chosen kernel/userland exercises this path; if it
  does and the kernel cannot handle it, hardware split-access support requires
  an ADR and becomes an M4/M5 task. Bare-metal M-mode tests must not use
  misaligned accesses except in tests that expect the trap.
- `pc` values passed to `mepc/sepc` are the faulting instruction address.

### 3.4 Memory model

The implementation is stronger than RVWMO: one hart, stores visible in program
order, no speculative disambiguation. This is compliant and deliberately
simple. `FENCE` and `FENCE.I` semantics are in section 6.

## 4. Privilege, traps, and CSRs

### 4.1 Privilege and reset state

| State | Reset value / behavior |
|---|---|
| Privilege | M |
| PC | `0x0000_1000` (boot ROM) |
| `mhartid` | 0 |
| `mstatus.MIE` | 0 |
| `mstatus.MPP` | M (11) |
| `satp` | 0 (Bare) |
| PMP entries | all zero (no S/U access until firmware configures) |
| TLB | invalid |
| GPRs | architecturally unspecified; firmware must initialize what it uses |
| x0 | reads 0, never written |
| CLINT time | 0 at reset in the simulation model |

The boot ROM sets `a0 = 0` (hartid), `a1 = 0x8220_0000` (DTB), and jumps to
`0x8000_0000` (firmware). The firmware, not the ROM, configures privilege,
translation, PMP, and devices.

### 4.2 Trap causes

| Cause | Exception | Default delegation |
|---:|---|---|
| 0 | Instruction address misaligned | S for U/S origin |
| 1 | Instruction access fault | S for U/S origin |
| 2 | Illegal instruction | S for U/S origin |
| 3 | Breakpoint | S for U/S origin |
| 4 | Load address misaligned | S for U/S origin |
| 5 | Load access fault | S for U/S origin |
| 6 | Store/AMO address misaligned | S for U/S origin |
| 7 | Store/AMO access fault | S for U/S origin |
| 8 | ECALL from U | S |
| 9 | ECALL from S | M (SBI) |
| 11 | ECALL from M | M |
| 12 | Instruction page fault | S for U/S origin |
| 13 | Load page fault | S for U/S origin |
| 15 | Store/AMO page fault | S for U/S origin |

Interrupt causes: SSI=1, MSI=3, STI=5, MTI=7, SEI=9, MEI=11.

Default priority (highest first): MEI, MSI, MTI, SEI, SSI, STI. Within the same
class, the architecture-defined order applies. Firmware programs `medeleg` so
that S-mode Linux receives its own faults and U-mode faults, while S-mode
ECALL reaches M-mode firmware. The exact mask is part of the firmware and is
tested at M2.

`mtval/stval` policy:

| Trap | Value |
|---|---|
| Instruction/load/store page fault | faulting virtual address |
| Access fault | faulting physical address |
| Address misaligned | faulting address |
| Illegal instruction | instruction bits |
| Breakpoint | 0 (allowed by spec; documented) |
| ECALL | 0 |
| Interrupt | 0 |

For a fetch page fault, the instruction is delivered to the ROB with the fault
and raised at commit. Fetch beyond a faulting instruction is stopped until the
trap redirects.

### 4.3 Interrupt handling

- `mip` visible bits: MSIP, MTIP, MEIP, SSIP, STIP, SEIP.
- MTIP/MSIP are driven by the CLINT; MEIP/SEIP by the PLIC M/S contexts.
- M-mode may write SSIP and STIP. MSIP/MTIP reflect the CLINT; MEIP/SEIP
  reflect the PLIC and are read-only in `mip`. S-mode `sip` exposes delegated
  bits; SSIP is writable; STIP and SEIP are read-only.
- Delegation: SSI/STI/SEI may be delegated via `mideleg`; machine bits are
  hardwired non-delegable.
- Timer path without Sstc: firmware programs `mtimecmp` on `sbi_set_timer`
  and clears `mip.STIP` for the new deadline. On MTIP it clears the timer
  condition and sets `mip.STIP` (delegated to S). This is
  the minimal-SBI timer mechanism; it is tested at M2 and used by Linux.
- Interrupts are sampled at commit boundaries. An interrupt is taken only if
  it is enabled by the current privilege (`mstatus.MIE` or `sstatus.SIE`) and
  no older exception is pending. Taking an interrupt flushes younger
  instructions; `mepc/sepc` points at the next uncommitted instruction.
- `WFI` is implemented as a no-op in v1. It is legal, but the core does not
  sleep; this is documented in the limitations. `TW/TSR/TVM` are implemented
  as zero; writes are ignored (no traps).

### 4.4 CSR map

All unimplemented CSR addresses raise illegal instruction on access. CSR
writes to read-only addresses raise illegal instruction. WARL behavior for
unimplemented fields is "ignore writes, read zero" unless stated.

| Address | CSR | Implementation notes |
|---:|---|---|
| 0x100 | sstatus | Mirrors SIE/SPIE/SPP/SUM/MXR/UXL; FS/XS/SD = 0 |
| 0x104 | sie | S-level interrupt enables (SSIE/STIE/SEIE) |
| 0x105 | stvec | Direct and vectored modes |
| 0x106 | scounteren | CY/TM/IR enable for U-mode |
| 0x10A | senvcfg | WARL 0 (no CBO) |
| 0x140 | sscratch | Full 64-bit |
| 0x141 | sepc | 4-byte aligned; low bits ignored |
| 0x142 | scause | WLRL, implemented bits |
| 0x143 | stval | Trap value |
| 0x144 | sip | Delegated pending bits; SSIP writable |
| 0x180 | satp | MODE=Bare(0) or Sv39(8); ASID 16 bits; PPN 44 bits |
| 0x300 | mstatus | MIE/SIE/UIE, MPIE/SPIE/UPIE, MPP/SPP, SUM, MXR, UXL/SXL; MPRV reads 0 |
| 0x301 | misa | Read-only fixed IMA + S + U, MXL=2 |
| 0x302 | medeleg | WARL mask; M-mode ECALL not delegable |
| 0x303 | mideleg | WARL; SSI/STI/SEI only |
| 0x304 | mie | M/S interrupt enables |
| 0x305 | mtvec | Direct and vectored modes |
| 0x306 | mcounteren | CY/TM/IR |
| 0x30A | menvcfg | WARL 0 (no Sstc, no CBO) |
| 0x340 | mscratch | Full 64-bit |
| 0x341 | mepc | 4-byte aligned; low bits ignored |
| 0x342 | mcause | WLRL, implemented bits |
| 0x343 | mtval | Trap value |
| 0x344 | mip | Pending interrupts; write mask as in 4.3 |
| 0x3A0-0x3A1 | pmpcfg0-1 | 8 entries x 8 bits; R/W/X/A/L |
| 0x3B0-0x3B7 | pmpaddr0-7 | PMP address field (PA bits 55:2); implemented bits WARL |
| 0xB00 | mcycle | 64-bit core-cycle counter; writable |
| 0xB02 | minstret | 64-bit retired-instruction counter; writable |
| 0xB03-0xB1F | mhpmcounter3-31 | Implemented from M6 as defined performance counters; others read 0 |
| 0x323-0x33F | mhpmevent3-31 | WARL 0 for unimplemented counters |
| 0xC00 | cycle | Read-only if enabled by `mcounteren/scounteren` |
| 0xC01 | time | CLINT time input; read-only if enabled |
| 0xC02 | instret | Retired instructions; read-only if enabled |
| 0xF11-0xF14 | mvendorid/marchid/mimpid/mhartid | 0, 0, 0, 0 |

Not implemented and documented as limitations: `mseccfg`, `mconfigptr`,
`mstatush` (not present on RV64), `stimecmp`, `scountovf`, debug CSRs, PMP
beyond 8 entries, `MPRV`, `TSR/TW/TVM` traps.

CSR privilege and read-only checks happen when the CSR instruction commits
(section 7.9); the resulting exception is precise.

### 4.5 PMP

Eight entries with the standard 64-bit layout. TOR, NA4, and NAPOT matching are
implemented. M-mode accesses are checked only for locked (L=1) entries; S/U
accesses are checked against all matching entries, with the lowest-numbered
match winning. PMP violations produce access faults, not page faults, at the
physical address. Instruction fetch, load, store, AMO, and page-table-walk
accesses are all checked. Firmware initially installs TOR entries covering the
implemented platform address space (all Brian ranges are below 4 GiB) with
R/W/X for S/U, and may install more specific locked regions later. The exact
firmware configuration is in section 8.5.

## 5. Memory management (Sv39)

### 5.1 Translation

- `satp.MODE`: 0 = Bare, 8 = Sv39. Other values are WARL-preserved/ignored and
  do not enable translation. Translation applies to S and U accesses; M-mode
  accesses are physical (MPRV is not implemented).
- Sv39 virtual addresses use bits 38:0; bits 63:39 must equal bit 38, else the
  access raises a page fault.
- Three-level walk over 4 KiB PTEs. 4 KiB, 2 MiB, and 1 GiB leaf pages are
  supported. Non-leaf PTE with R/W/X set is a page fault. `W=1, R=0` is
  reserved and faults.
- Permission checks: V, R/W/X by access type, U vs privilege, `SUM` for S-mode
  access to U pages, `MXR` for loads from execute-only pages. A/D are
  hardware-updated by the walker: A is set on first access, D on stores; the
  walker writes the updated PTE through the D channel. A failure to write the
  PTE is an access fault.
- Page-table accesses are S-mode physical accesses checked by PMP. They do not
  recursively translate.
- The page-table walker is one shared engine using the D channel. D-side misses
  have priority over I-side misses so commit is not starved by fetch. A walk is
  three dependent 8-byte reads; latency is the simulated memory latency per
  level. The walker supports one outstanding walk in v1; simultaneous I/D
  misses are serialized.
- `satp` writes and `SFENCE.VMA` commit effects are listed in section 7.9.
- `SFENCE.VMA` variants: all, by vaddr, by ASID, and ASID+vaddr. Global
  mappings survive ASID-scoped invalidations. The TLB is fully associative
  (I: 16 entries, D: 32 entries) with ASID and global bits. Invalidation is
  local (single hart).
- TLB fills are not architectural state; they may survive branch mispredicts
  and flushes. They are invalidated by `SFENCE.VMA` and by the relevant
  serializing CSR writes.

### 5.2 Faults

Page faults are recorded on the instruction in the ROB and raised at commit.
Speculative loads do not raise traps. A faulting load produces no destination
writeback and does not wake dependents; those dependents are flushed when the
trap is taken. Access faults (PMP or unmapped physical address) follow the same
rule. `tval` is the virtual address for page faults and the physical address
for access faults. For a single access that is both misaligned and would fault
in translation, v1 reports address-misaligned before translating; this
implementation-defined priority is covered by directed tests and recorded in
the trap table.

## 6. Memory subsystem

### 6.1 Interfaces

- One LSU issue port. Separate instruction and data channels to the platform
  simulation memory; this is a documented simulation simplification. A future
  single-port SoC would add arbitration at the platform boundary, not change
  the core-visible ordering rules.
- Addresses are 64-bit physical after translation. Accesses are naturally
  sized: byte, halfword, word, doubleword. Byte masks are supported on stores.
- Unmapped physical addresses and unsupported device accesses return an access
  fault. Loads and instruction fetches must not have side effects before
  commit.

### 6.2 Physical memory attributes (PMA)

A small, fixed PMA decode prevents speculative side effects:

| Range | Attribute | Consequence |
|---|---|---|
| `0x8000_0000-0x87FF_FFFF` | Normal, executable | Loads may execute speculatively; fetch allowed |
| `0x0000_1000-0x0000_1FFF` (boot ROM) | Device, executable, read-only | Loads are non-speculative; fetch allowed |
| CLINT, PLIC, UART, test finisher | Device, non-executable, side-effecting | Loads execute only when the instruction is at the commit head; fetch faults |
| Other | Unmapped | Access fault |

Device loads are decoded as "non-speculative" in the LSU. They issue only when
they are the oldest uncommitted instruction (commit-stage), because reading a
UART receive register or a PLIC claim register has side effects. Device stores
are performed at commit like normal stores. This is a correctness requirement,
not a performance feature; it serializes device access but not normal RAM
access.

### 6.3 Loading, forwarding, and ordering

- The load queue (24 entries) is allocated at issue; the store queue (16
  entries) at rename, preserving program order. Both are circular.
- A load may issue only after every older store has a known address and either
  does not overlap the load or can forward the required bytes. An unresolved
  older store stalls the load. This is conservative disambiguation; there is
  no memory dependence predictor and no speculative bypass of an unresolved
  store.
- Store-to-load forwarding is byte-granular. Partial overlaps merge forwarded
  and memory bytes; a store whose data is not ready blocks the dependent load.
- Stores become visible at commit. A store may be held in a store buffer until
  the platform acknowledges the write; commit of younger instructions stalls
  if the buffer is full. Store order to memory is program order.
- FENCE: at commit, wait until all older stores are visible and no older
  memory operation is outstanding; younger memory instructions must not issue
  until the fence has committed. ALU work and non-memory instructions may
  continue. This is stronger than RVWMO requires and simpler to verify. All
  FENCE encodings are accepted; `fence.tso` is executed as a full fence and
  `pause` is accepted as a fence hint (no Ztso claim).
- FENCE.I: at commit, wait for older stores to be visible, invalidate the FIB
  (and I-cache/TLB fill state as applicable in M6), and flush younger
  instructions so they re-fetch. Without an I-cache, this is a front-end flush.
- `SFENCE.VMA`: executes at commit, invalidates the TLB, and flushes younger
  instructions so no instruction commits using a stale translation. ALU work
  may have executed speculatively and is discarded.
- The single-hart memory model makes LR/SC tractable: a reservation is set by
  a committed LR, cleared by any committed store or trap, and SC succeeds only
  if the reservation matches the address. Spurious SC failure is permitted and
  is the conservative default. AMOs are performed atomically by the LSU at
  commit (section 7.9).

## 7. Microarchitecture

### 7.1 Reference core (M1-M4)

A conventional 5-stage in-order pipeline: IF (2-wide fetch into an 8-entry
FIB), ID (1-wide decode), EX, MEM, WB. Branch resolution in EX flushes younger
fetch. It starts in M-mode with physical addressing. M2 adds M/S/U, CSRs,
delegation, PMP, CLINT, PLIC, and UART; M3 adds Sv39 and A. It may use a
serialized CSR/atomic path because it is the reference core; the M5 OoO core
must replace that path with the commit-stage mechanisms below. Its commit
trace and architectural results are used as a second reference at M5.

### 7.2 OoO pipeline

| Stage | Width | Function |
|---|---|---|
| F0 | 2 | PC select; request 8-byte-aligned block from I channel |
| F1 | 2 | Receive block; align to PC; push instructions into FIB |
| FIB | 2 | 8-instruction queue; supplies decode |
| Decode | 2 | RV64IMA decode, immediate generation, class/port assignment, illegal checks |
| Rename | 2 | Read speculative RAT (with same-cycle bypass), allocate PR tags and ROB entries, write undo metadata, update RAT, allocate SQ for stores, dispatch to IQ/LSU IQ, record branch checkpoint |
| Issue | 2 int + 1 LSU | Age-matrix selection from ready entries; read PRF operands; resource/busy checks |
| Execute | 3 ports | ALU0, ALU1/MUL/DIV, LSU (AGU, forwarding, memory) |
| Writeback | 3 + commit | Result buses; ready-bit update; branch resolution |
| Commit | 2 | In-order retire, exceptions, stores, CSR/AMO/FENCE actions, RAT retirement, free list, trace |

Pipeline depth is intentionally not specified as a fixed number of external
stages; the M5 implementation documents its actual stage boundaries and
redirect latency. Target branch resolution is in execute, about 4-6 cycles
from fetch to redirect.

Allocation is all-or-nothing for the two rename lanes: if both instructions
cannot be given ROB/IQ/free-list/store-queue resources, neither advances. This
avoids partial-bundle corner cases; the cost is a wasted slot under pressure.
It is asserted that no partial bundle is committed.

### 7.3 Fetch

- The PC is 64-bit; instructions are 4 bytes. A fetch request returns an
  8-byte-aligned block. When `PC[2] == 1`, only the upper instruction is
  usable, so a redirect to a 4-mod-8 address costs one fetch slot. This is a
  property of 4-byte alignment with no compressed instructions, not a design
  choice.
- The FIB is 8 entries (four cycles of 2-wide decode; one 32-byte line in M6).
  It is flushed on redirect, trap, `FENCE.I`, and serializing CSR effects.
- No branch prediction in M5. The static policy is not-taken; every taken
  conditional branch, JAL, and JALR redirects when it resolves in execute.
  M6 adds BTB/BHT/RAS behind an ADR.
- A fetch page fault or fetch access fault is attached to the instruction and
  raised at commit; fetch of younger instructions is stopped at that PC until
  the trap redirects.
- Instructions are decoded in order; no macro-op fusion in v1.

### 7.4 Rename, RAT, free list, undo

- The speculative RAT has 32 entries of 8-bit physical tags. The architectural
  RAT is updated at commit. x0 maps permanently to p0 and is never allocated.
- The physical register file has 160 entries, p0-p159. The free list is a
  128-entry FIFO. At reset it contains p32-p159; afterwards it may contain any
  retired tags. Rename pops up to two tags; commit pushes up to two old tags;
  undo pushes tags back to the head in reverse allocation order. With at most
  96 uncommitted destinations, the free count is at least 32.
- Each destination-bearing ROB entry stores:
  - architectural destination number (5 bits),
  - previous physical tag (8 bits),
  - has-destination (1 bit).
  This is the undo log. No separate history array and no free-bitmap snapshot
  exist.
- A branch's checkpoint is its ROB index. There is no fixed checkpoint-slot
  array; any branch in the ROB can be recovered. The branch entry also stores
  resolved/taken/target state. Commit of an unresolved branch is stalled.
- On a mispredict, the recovery engine:
  1. stops rename and dispatch, flushes fetch/decode and younger IQ/LSU/ROB
     entries,
  2. walks ROB entries younger than the branch from youngest to oldest, one or
     two per cycle, restoring `spec_rat[arch_dest] = old_phys` and pushing the
     allocated tag back onto the free-list head,
  3. clears ready bits/valid state for freed tags and invalidates younger
     load/store queue entries (load responses arriving for invalid entries are
     discarded),
  4. redirects fetch to the correct target and resumes.
  The engine is a small FSM; it does not re-fetch surviving instructions. The
  worst-case undo is 96 entries, about 48 cycles at two per cycle; typical
  depth is much smaller and will be measured at M5.
- The RAT is not snapshotted. This choice is documented in the DSE and ADR
  0005.

### 7.5 Issue queues and wakeup

- Integer IQ: 16 entries, unified ALU + MUL/DIV. LSU IQ: 12 entries. Both are
  circular with age matrices; entries are invalidated, never shifted.
- Ready state is a bitmap indexed by physical tag. An IQ entry's operands are
  ready when their tags' bits are set. At issue, operands are read from the
  PRF by tag; there is no value-capture at dispatch.
- Result buses broadcast physical tags. The writeback stage sets ready bits at
  the end of the cycle, so a consumer issues at the earliest in the next
  cycle. Dependent latency is FU latency plus one cycle. This is a deliberate
  simplicity; same-cycle bypass is M6 work if measurements justify it.
- Selection is oldest-ready per port with constraints:
  - ALU0 and ALU1 each take one integer op.
  - A MUL/DIV selected for ALU1 waits if the divider/multiplier cannot accept
    it; younger ALU operations may take the ALU1 slot. This bypass is not
    architecturally visible and keeps ALU1 busy.
  - The LSU takes one memory op per cycle.
- No speculative wakeup and no tag CAM over the ROB. IQ comparators are bounded
  by queue size (16/12), not ROB size.
- An instruction with an exception condition may still occupy an IQ entry; it
  is marked, does not write back, and is handled at commit. Dependents remain
  unready until the trap flushes them.

### 7.6 Execute

| Unit | Behavior |
|---|---|
| ALU0/ALU1 | ADD/SUB/logic/shift/compare; 1-cycle result; branch comparison and target generation in ALU1 path |
| MUL | 3-stage pipelined 64x64; one accept per cycle |
| DIV | Iterative unsigned/signed 64-bit divide/remainder; 32-64 cycles; one in flight; no early-out |
| MUL/DIV issue | Shared accept/busy for the attached unit: while a division is in progress, new MUL/DIV ops wait in the IQ; ordinary ALU ops may still take ALU1. The multiplier has its own pipeline but no second mul/div issue slot in v1. |
| LSU | AGU, TLB lookup, store-queue forwarding, load execution; device loads deferred to commit |
| CSR/atomic/fence | Not executed speculatively; commit-stage unit (7.9) |

Branch execution: conditional branch outcome and target are computed in
execute. If the branch was not predicted taken (always, through M5), a taken
branch redirects and starts recovery. JAL/JALR always redirect on resolution.
If two branches resolve in the same cycle, the older wins; the younger is
flushed and will not commit. No branch commits unresolved.

### 7.7 Load/store

- Loads allocate an LQ entry at issue and return data on the load result bus.
  A load that misses the TLB starts a walk; the LSU stalls that entry, not the
  whole core. Outstanding loads may complete out of order.
- Stores allocate an SQ entry at rename and issue address/data to the SQ.
  Store data is read from the PRF at issue; if a store's data operand is not
  ready, the store waits in the LSU IQ. Store memory writes happen at commit.
- The load queue tracks valid/committed state. A flushed load's response is
  discarded and cannot set a ready bit for a freed tag.
- `FENCE`, `FENCE.I`, `SFENCE.VMA`, LR/SC, AMO, and device loads use the
  commit-stage path in 7.9. Their ordering rules are in section 6.3.
- A load that faults records the fault and produces no value; dependents are
  flushed when the trap commits.

### 7.8 Commit

- Up to two instructions per cycle, strictly in ROB order. An exception or
  unresolved branch at the head stops commit before it. If the second
  instruction has an exception and the first does not, the first retires and
  the exception is taken on the next cycle; no instruction younger than the
  faulting one retires.
- On commit of a normal instruction: update the architectural RAT, free the
  previous physical tag, write the physical destination to the PRF if not
  already written, and emit a trace record.
- On commit of a store: write the store to memory (or a bounded store buffer)
  and free the SQ entry.
- On commit of a branch: clear its checkpoint state after retirement. A branch
  may not commit until resolved.
- On an exception: set `mepc/sepc`, `mcause/scause`, `mtval/stval`, update
  status (MPIE/SPIE, MPP/SPP, privilege), flush younger instructions, and
  redirect to the trap vector. Exception priority follows table 4.2.
- On an interrupt: same as a trap with `mcause/scause` set to the interrupt
  cause, taken at an instruction boundary when enabled. The interrupt is
  checked only when commit is otherwise able to retire the next instruction.
- `mstatus/sstatus` updates at trap/return are performed by the trap/return
  hardware, not by injected instructions.

### 7.9 Commit-stage system operations

These are real decoded instructions with ROB entries. They do not drain the
machine; younger ALU work and independent loads/stores may execute
speculatively. Their architectural effect occurs when they reach the commit
head:

| Instruction | Commit-stage action | Younger flush? |
|---|---|---|
| CSR read | Read CSR, privilege-check, write rd via commit result port | No |
| CSR write (non-control) | Write CSR, write rd | No |
| `satp` write | Write satp | Yes, after commit |
| `mstatus`/`sstatus` write | Write CSR | Yes if it changes privilege, translation, SUM, or MXR; conservative default: yes for any sstatus/mstatus write |
| `pmpcfg*/pmpaddr*` write | Write PMP | Yes |
| `sfence.vma` | Invalidate TLB | Yes, so no younger stale translation commits |
| `fence` | Wait for older stores visible; block younger memory issue | No general flush; younger non-memory work continues |
| `fence.i` | Drain stores, invalidate FIB/I-cache, flush younger | Yes |
| `LR` | Perform load, set reservation | No |
| `SC` | Check reservation, perform store or fail, write rd | No |
| `AMO` | Drain older stores, perform atomic read-modify-write, write rd | No |
| `ecall`/`ebreak` | Raise the precise trap at commit | Yes (trap flush) |
| `mret`/`sret` | Update privilege/status, redirect to the return PC | Yes |
| Device load | Perform load now, write rd | No |
| `wfi` | No-op | No |

Rules and rationale:

- CSR reads/writes at commit avoid speculative CSR values and privilege
  errors. They stall commit, not issue. This is not a machine-wide drain and
  does not inject fake instructions. Pure CSR accesses do not flush younger
  instructions. Control CSRs that can change the meaning of already-executed
  younger instructions do; this is the minimum correctness-preserving set and
  is recorded in ADR 0006 (M0).
- AMOs and LR/SC perform their memory effect at commit to avoid speculative
  writes and reservations. Older stores are visible first; the AMO is atomic
  in the platform memory model. Younger independent work continues; only
  commit is held. This is slower than a fully speculative atomic pipeline and
  is a documented v1 tradeoff. A performance improvement is M6+ work.
- A device load is performed at commit because it may have side effects. The
  LSU reserves the D channel for the commit-stage access; normal loads may
  still be outstanding, and the commit-stage access orders after committed
  stores.
- `FENCE.I` and serializing CSR writes flush younger instructions, because
  those instructions may have used stale fetch/translation/privilege state.
  This is a targeted flush, not a drain of every CSR.
- `ECALL`, `EBREAK`, `MRET`, and `SRET` follow the trap/return rules in 7.8.
  They are ordinary decoded instructions with ROB entries; no instruction is
  injected to emulate them.

### 7.10 Commit trace

The core drives a trace port at the SoC boundary. One record is emitted for
each committed instruction, in order, after its architectural effects:

| Field | Meaning |
|---|---|
| valid | record valid |
| priv | privilege at commit |
| pc | instruction address |
| instr | 32-bit instruction bits |
| rd | architectural destination (0 if none) |
| wdata | value written to rd |
| mem_valid / mem_write / mem_addr / mem_size / mem_wdata | committed memory access |
| exception | trap/interrupt taken with this record (if any) |
| cause / tval | trap cause and value |

The trace is written to a file by the harness in a Spike-compatible commit-log
format for diffing. Spy/inspection ports are not testbench hierarchical
references; assertions are bound at the SoC top.

### 7.11 Invariants (assertion targets)

1. A ROB entry commits at most once.
2. A physical tag is allocated at most once without an intervening free. Every
   physical tag is in exactly one ownership category: free, reserved p0,
   architecturally mapped, or held by an uncommitted destination. The four
   counts sum to 160 at all times. Undo entries may reference old tags but do
   not own them.
3. x0 is never allocated, written, or freed; writes to x0 are suppressed.
4. No invalid IQ/LQ/SQ entry issues; no entry issues with an unready operand.
5. No instruction commits past an unresolved branch or a head exception; no
   younger instruction commits after a trap.
6. No tag is freed while still referenced by the speculative RAT or a valid
   queue entry.
7. Store visibility only at or after commit; no load forwards from a younger
   store; no device load executes before commit.
8. Privilege changes only at commit, trap, or return.
9. At most one redirect wins per cycle; the losing younger branch is flushed.
10. A load response for an invalidated LQ entry changes no architectural
    state.
11. On recovery, the speculative RAT and free-list count equal the state at
    the branch, and no stale ready bit remains.
12. The architectural state after every test matches Spike (PC, registers,
    memory, traps, privilege).

### 7.12 Reset and clocking

- One clock, positive-edge sequential logic. `rst_n` is asynchronous assertion
  and synchronous deassertion through a reset synchronizer in the SoC top.
- Control state (valid bits, pointers, CSRs, counters, RAT, free list) has
  synchronous reset. Large datapath arrays (PRF, ROB payload, IQ payload,
  caches) do not have reset. No `initial` blocks in synthesizable RTL.
- No latches, no combinational loops, no negative-edge logic, no CDC.
- Simulation does not model X propagation by default. Tests must not rely on
  uninitialized state; the Verilator build may use `--x-assign unique` and
  assertions to expose reads of uninitialized control state. This is a test
  configuration, not a substitute for reset.

### 7.13 Parameters

| Parameter | Value | Source |
|---|---:|---|
| FETCH_WIDTH | 2 | User constraint |
| DECODE_WIDTH / RENAME_WIDTH / COMMIT_WIDTH | 2 | DSE axis W |
| FIB_DEPTH | 8 | DSE section 8.1 |
| INT_IQ_DEPTH | 16 | DSE section 8.2 |
| LSU_IQ_DEPTH | 12 | DSE section 8.3 |
| ROB_DEPTH | 96 | DSE section 7.2 |
| PRF_ENTRIES | 160 | DSE section 7.3 |
| FREE_LIST_DEPTH | 128 | PRF_ENTRIES - 32 |
| SEQ_WIDTH | 8 | ROB < half sequence space |
| LQ_DEPTH / SQ_DEPTH | 24 / 16 | DSE section 8.4 |
| ITLB/DLTB entries | 16 / 32 | Section 5 |
| PMP entries | 8 | Section 4.5 |

Parameters are localparams in a shared package or module parameters with a
documented default. The implementation must not silently vary them.

## 8. Platform specification

### 8.1 Memory map

| Region | Base | Size | Attributes |
|---|---:|---:|---|
| Boot ROM | 0x0000_1000 | 4 KiB | read-only, executable, device |
| Test finisher | 0x0010_0000 | 4 KiB | device, 32-bit writes |
| CLINT | 0x0200_0000 | 64 KiB | device |
| PLIC | 0x0C00_0000 | 64 MiB (address window) | device |
| UART0 (16550) | 0x1000_0000 | 256 B | device, IRQ 10 |
| RAM | 0x8000_0000 | 128 MiB | normal, executable |
| Firmware | 0x8000_0000 | up to 2 MiB | loaded by the simulation loader |
| Linux Image | 0x8020_0000 | up to 32 MiB | 2 MiB-aligned |
| DTB | 0x8220_0000 | up to 1 MiB | loaded/patched by the loader |
| Initramfs | 0x8400_0000 | up to 64 MiB | loaded by the loader |

Address ranges not listed are unmapped and produce access faults. The boot ROM
sets `a0=0`, `a1=0x8220_0000`, and jumps to `0x8000_0000`. The DTB's
`/chosen/linux,initrd-start` and `linux,initrd-end` are patched by the build or
loader to match the actual initramfs; this is a documented boot-protocol step,
not a fixed hardware constant beyond the base address.

### 8.2 Devices

CLINT (one hart):

| Offset | Register | Notes |
|---:|---|---|
| 0x0000 | msip | software interrupt pending (bit 0) |
| 0x4000 | mtimecmp | 64-bit compare; MTIP when mtime >= mtimecmp |
| 0xBFF8 | mtime | 64-bit timer |

The simulation timebase is cycle-based; the DT declares 10 MHz. Wall-clock
time is not meaningful. This convention is documented in the M2/M4 reports.

PLIC:

- 31 usable sources (1-31); source 0 is reserved. Source 10 = UART0,
  level-triggered.
- Contexts: 0 = hart 0 M-mode, 1 = hart 0 S-mode.
- Registers: priority (0x0 + 4*source), pending (0x1000), enable
  (0x2000 + 0x80*context), threshold (0x200000 + 0x1000*context), claim/complete
  (0x200004 + 0x1000*context).
- Claim reads are device loads with side effects; completes are device stores.
  Both are commit-stage accesses in the OoO core.
- Only the UART source is wired in v1. `riscv,ndev = 31` in the DTB.

UART0 (16550-compatible):

- 8-bit registers at 0x1000_0000; clock 3,686,400 Hz; IRQ 10.
- RBR/THR/DLL (0), IER/DLM (1), IIR/FCR (2), LCR (3), MCR (4), LSR (5),
  MSR (6), SCR (7). Read-only status bits behave as the 16550 requires for the
  8250 Linux driver and xv6.
- TX is always ready in simulation; THR-empty and RX-available interrupts are
  supported. RX bytes are injected by the harness from a scripted console
  stream. No DMA.
- Console choice: 8250 UART + PLIC is the primary console for both xv6 and
  Linux. This matches QEMU `virt`, exercises external interrupts, and avoids
  needing an SBI console implementation for the first boot. An SBI DBCN console
  is optional and not on the critical path.

Test finisher: a 32-bit write of 0x5555 requests simulator exit with success;
0x3333 requests failure exit; 0x7777 requests reset. SBI system reset writes
0x5555 after shutting down.

### 8.3 Interrupt wiring

| Source | Route | Use |
|---|---|---|
| UART0 IRQ 10 | PLIC source 10 -> context 1 (S) | xv6 and Linux console |
| CLINT MTIP | `mip.MTIP` | M-mode timer; firmware injects STIP |
| CLINT MSIP | `mip.MSIP` | M-mode software interrupt; SBI IPI |
| PLIC M context | `mip.MEIP` | optional firmware external interrupts |
| PLIC S context | `mip.SEIP` | Linux/xv6 external interrupts |

The PLIC gateways are level-triggered and require claim/complete. The core
does not have a separate NMI.

### 8.4 Device tree

The build produces a DTB for boot; it is validated by booting the same image on
QEMU where possible. The required nodes and properties are:

```dts
/dts-v1/;
/ {
  #address-cells = <2>;
  #size-cells = <2>;
  compatible = "brian,virt";
  model = "Brian RV64IMA Virt";

  chosen {
    bootargs = "console=ttyS0,115200 earlycon=uart8250,mmio,0x10000000 \
                rdinit=/init no4lvl";
    stdout-path = "/soc/serial@10000000";
    linux,initrd-start = <0x0 0x84000000>;
    linux,initrd-end   = <0x0 0x84800000>; /* fixed 8 MiB window */
  };

  memory@80000000 {
    device_type = "memory";
    reg = <0x0 0x80000000 0x0 0x8000000>; /* 128 MiB */
  };

  cpus {
    #address-cells = <1>;
    #size-cells = <0>;
    timebase-frequency = <10000000>;

    cpu0: cpu@0 {
      device_type = "cpu";
      reg = <0>;
      status = "okay";
      compatible = "riscv";
      riscv,isa = "rv64ima_zicsr_zifencei_zicntr";
      riscv,isa-base = "rv64i";
      riscv,isa-extensions = "i", "m", "a", "zicsr", "zifencei", "zicntr";
      mmu-type = "riscv,sv39";

      cpu0_intc: interrupt-controller {
        #interrupt-cells = <1>;
        interrupt-controller;
        compatible = "riscv,cpu-intc";
      };
    };
  };

  soc {
    #address-cells = <2>;
    #size-cells = <2>;
    compatible = "simple-bus";
    ranges;

    clint@2000000 {
      compatible = "riscv,clint0";
      reg = <0x0 0x02000000 0x0 0x10000>;
      interrupts-extended = <&cpu0_intc 3>, <&cpu0_intc 7>;
    };

    plic: plic@c000000 {
      compatible = "riscv,plic0";
      reg = <0x0 0x0c000000 0x0 0x4000000>;
      #interrupt-cells = <1>;
      interrupt-controller;
      riscv,ndev = <31>;
      interrupts-extended = <&cpu0_intc 11>, <&cpu0_intc 9>;
    };

    serial@10000000 {
      compatible = "ns16550a";
      reg = <0x0 0x10000000 0x0 0x100>;
      clock-frequency = <3686400>;
      interrupts = <10>;
      interrupt-parent = <&plic>;
      reg-io-width = <1>;
      reg-shift = <0>;
    };

    test@100000 {
      compatible = "sifive,test1";
      reg = <0x0 0x00100000 0x0 0x1000>;
    };
  };
};
```

Notes:

- The exact `riscv,isa`/`riscv,isa-extensions` properties accepted by the
  pinned Linux version are validated at M4. Both forms are provided so older
  and newer parsers can read the ISA string.
- The DTB is a build artifact; the source-of-truth DTS lives at
  `sw/m4/linux.dts`. The initrd start/end is a fixed 8 MiB window; the current
  BusyBox image uses 804 KiB and must stay within that window.
- `riscv,ndev` reflects the implemented PLIC sources, not QEMU's full device
  set.

### 8.5 Firmware and minimal SBI

The M-mode firmware runs at 0x8000_0000 and performs:

1. Set `mtvec`, clear pending timer/software interrupts.
2. Program PMP entries granting R/W/X to S/U over all implemented platform
   ranges, plus any locked regions needed. Concretely: a TOR entry from 0 to
   0x1_0000_0000 (4 GiB) covers every device, ROM, and RAM range in this map.
   A single all-ones `pmpaddr` is not valid for this purpose: the RV64 PMP
   address field is 54 bits and covers PA 0 to 2^56, and the firmware should
   not rely on upper physical bits it does not implement. Remaining PMP
   entries are programmed OFF or with specific locked regions.
3. Program `medeleg`/`mideleg` per section 4.2; set `mstatus.MPP=S`, set
   `mepc` to the Linux entry, set `satp=0` for firmware, and enable M-mode
   interrupts as needed.
4. Initialize CLINT `mtimecmp` to a large value; zero `msip`.
5. Enter S-mode at 0x8020_0000 with `a0=0`, `a1=0x8220_0000`.

The SBI implementation supports:

| Extension | Support |
|---|---|
| BASE | spec version, implementation ID/version, probe extension |
| TIME | set_timer clears STIP and programs `mtimecmp`; MTIP handler sets STIP for S-mode |
| IPI | send_ipi sets CLINT `msip` for hart 0 |
| SRST | system_reset writes the test finisher (0x5555) |
| HSM | probe hart 0 only; no secondary start |
| DBCN | optional debug console, not required for boot |
| RFENCE | not needed for one hart; return not-supported |

The ABI is the standard SBI register convention (`a0-a7`, `ecall` from S).
Firmware never uses injected instructions or pipeline drains; it is ordinary
M-mode software. The exact SBI version is pinned and recorded at M2.

### 8.6 Boot protocol

1. Simulator reset: PC=0x1000, M-mode, PMP empty.
2. Boot ROM: `a0=0`, `a1=0x8220_0000`, jump to 0x8000_0000.
3. Firmware configures PMP/CSRs/CLINT, then `mret` to S-mode at 0x8020_0000.
4. Linux receives `a0=hartid`, `a1=DTB`, starts in S-mode with translation
   disabled, initializes its own page tables, writes `satp`, executes
   `sfence.vma`, and proceeds.
5. Kernel console is `ttyS0` on the 8250 UART; `earlycon` uses the same UART.
6. Initramfs contains BusyBox and a scripted init; the harness drives
   `uname -a`, `cat /proc/cpuinfo`, and `poweroff` through the UART console.

### 8.7 QEMU reference and documented deviations

QEMU `virt` is the platform reference for device behavior, memory map, and
Linux expectations. Differences that must be documented in test reports:

- Brian has one hart and a minimal SBI; QEMU's default firmware is OpenSBI.
- Brian implements only 32 PLIC sources and the UART; QEMU exposes more.
- Brian's UART/PLIC/CLINT timing is a behavioral model, not cycle-accurate.
- Brian's boot ROM is fixed and sets the DTB pointer; QEMU's firmware path
  differs.
- Brian has no caches before M6; QEMU timing is not comparable.

The M4 control experiment boots the same kernel/initramfs under QEMU (where
possible with the chosen image) and archives both transcripts. QEMU is not
used as an architectural golden model for instruction results; Spike is.

### 8.8 Shared platform interface

The reference and OoO cores use the same request/response types, CSR/trap
interface, commit-trace type, and platform top. The OoO core replaces the
backend behind a stable boundary; this keeps M1-M4 test infrastructure
reusable and makes architectural diffs meaningful.

## 9. Simulation and verification interface

### 9.1 Harness

- Verilator C++/SV testbench: loads ELF/DTB/initramfs into a sparse memory
  model, models CLINT/PLIC/UART behavior and the test finisher, drives console
  input, and records the UART transcript and commit trace.
- Memory latency, fetch latency, divider latency, and UART response are
  parameters. Changing them changes performance, not architectural results.
- The SoC top is the only DUT boundary. Assertions are `bind`-ed; the harness
  does not reference internal hierarchies. Debug visibility is via the trace
  port and optional state-dump ports, not forces into RTL.
- Spike runs the same bare-metal ELFs for ISA tests; QEMU runs Linux/xv6 where
  the platform permits. Diffs compare PC, instruction, destination, value,
  memory effect, and trap cause/tval.
- Generated images, object directories, and waveforms stay out of git.
  Milestone transcripts and diff summaries are committed under `docs/reports/`.

### 9.2 Reset and X handling

Synthesizable RTL has no `initial` state. The harness resets the DUT for at
least the documented reset period and checks that all architectural valid
state starts defined. Arrays may contain stale data; valid bits prevent
architectural use. Assertions check that no invalid entry is issued or
committed; simulation flags do not replace this.

### 9.3 What is simulated vs. what is not

Simulated: the full core RTL, platform peripherals (behavioral), sparse RAM,
UART console, CLINT timer, PLIC, test finisher, commit trace, Linux/xv6/bare-
metal images, Spike/QEMU references.

Not simulated: real DRAM timing, caches before M6, real UART analog behavior,
SMP, external PCIe/virtio, debug transport, FPGA timing/area, power.

## 10. Non-goals and known limitations (v1)

Non-goals: production PPA, SMP/coherence, full distributions, compressed
instructions, F/D/Q/V, hypervisor, formal ISA certification, debug mode,
thermal/power modeling, OpenSBI unless adopted by ADR, PLIC devices beyond the
UART, caches before M6, branch prediction before M6.

Known limitations to document with tests:

- Misaligned integer loads/stores trap; no hardware split access.
- `WFI` is a no-op.
- `MPRV`, `TVM`, `TW`, `TSR`, PMP >8 entries, and Sstc are not implemented.
- Device loads are commit-stage; they serialize console/PLIC access.
- CSR writes that change privilege/translation/permissions flush younger
  instructions; this is a targeted serialization.
- AMOs and LR/SC perform their memory effect at commit.
- Single outstanding page-table walk, shared by I and D misses.
- No I-cache/D-cache until M6; no predictor until M6.
- One hart, no IPI targets beyond hart 0, no HSM secondary start.
- Simulation timebase is cycle-based.
- The in-order reference core's serialized CSR/atomic path is not carried into
  the OoO core.

## 11. Change control

Any change to this contract requires an ADR that states the old behavior, the
new behavior, the affected tests, and the milestone impact. The M0 decisions
are accepted; M2 reference-core mechanics are in ADR 0010. The DSE is the
place to compare alternatives; this document records the chosen contract.
