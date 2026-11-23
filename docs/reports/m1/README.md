# M1 report — In-order RV64I bring-up core

**Status: PARTIAL — NOT YET ACCEPTED.** The in-order core, hello, the full
pinned RV64I riscv-tests suite, and the Spike commit diff pass. Two M1
acceptance items remain open:

1. selected `riscv-arch-test` cases — the ACT4 framework needs mise/uv,
   Ruby/UDB, and Sail; none are installed;
2. module-level unit benches for ALU/decoder/regfile/branch/FIB/fetch
   alignment — the ISA suite covers these behaviors, but the M1 unit-test
   gate is not yet separately implemented.

- Date: 2026-11-23
- Code baseline before M1: `6e131a3` (M0 evidence)
- Test sources:
  - riscv-tests commit `3df703cd52d5f0d8224e3c50bf03c6cb70efff98`
  - env submodule `6de71edb142be36319e380ce782c3d1830c65d68`
  - checkout is outside the repository at
    `~/Miscellaneous/brian-tools/riscv-tests` (shallow, Q-19)
- Owner: Ali Tahir
- Reviewer: user (pending)

## 1. Gate evidence

| Gate | Result | Log |
|---|---|---|
| `make lint` | PASS — zero warnings for M0 toy and M1 SoC | [lint.log](lint.log) |
| `make run-hello` | PASS — `UART: Brian M1 hello\n`, finisher pass | [hello.log](hello.log) |
| `make test-isa` | PASS — 54/54 riscv-tests, Spike trace diff 54/54 | [isa.log](isa.log) |
| Trace detail | 54 `TRACE_MATCH` results | [trace-diff-summary.log](trace-diff-summary.log) |
| Test revisions | pinned | [revisions.txt](revisions.txt) |
| Test manifest | 54 RV64I tests | [manifest.txt](manifest.txt) |
| Selected riscv-arch-test | **PENDING** — ACT4 toolchain absent | — |
| Module unit benches | **PENDING** — see section 6 | — |

The trace diff compares PC, instruction bits, destination/value when Spike
logs one, and committed memory effect. Boot-ROM PCs below `0x80000000` are
filtered. The core trace stops at the first committed `tohost` store.

## 2. What was built

- 2-wide fetch into an 8-entry FIB; 1-wide decode/execute/commit, 5-stage
  reference core (`rtl/in_order/`).
- RV64I including the `*W` instructions; `Zicsr` and `Zifencei`; no M/A/F/D.
- Minimal M-mode CSR storage, MRET/SRET, ECALL/EBREAK trap entry, and
  illegal-instruction trapping sufficient for the bare-metal p-tests. This is
  reference behavior, not the M2 privileged implementation.
- Branch redirect, load-use stall, EX/MEM and MEM/WB forwarding, WB-to-ID
  bypass, unaligned load/store through the behavioral memory, and `FENCE.I`
  fetch flush for self-modifying code.
- Boot ROM trampoline, hello firmware, behavioral dual-port RAM, UART,
  finisher, ELF loader with `tohost` symbol resolution, and C++ commit trace.
- `make run-hello`, `make test-isa`, and a pinned manifest/runner.

## 3. Known deviations and limitations

- **Behavioral memory has same-cycle reads** and the M1 LSU relies on the
  memory model's byte-addressed 8-byte window for unaligned accesses. This is
  not a synthesizable memory timing model or a split-access implementation.
  The final core's misaligned policy remains the Q-06/ADR-0006 decision
  (precise trap, no hardware split) unless an ADR changes it.
- **Privilege is not modeled.** The p-tests enter U-mode after MRET, but the
  M1 reference does not track mode; its ECALL uses cause 8 (U-mode) so the
  p-test trap vector takes the expected path. Full privilege and trap
  semantics are M2.
- **`mnstatus` is treated as illegal** to match Spike's p-test behavior; the
  test installs a local `mtvec` around that optional write.
- **Spike needs `zicclsm`** to enable misaligned memory operations for the
  `ma_data` reference run. The core does not implement Zicclsm and executes
  no Zicclsm instructions; this is a Spike reference-model option only.
- No MMU, S-mode, A extension, interrupts, or CLINT/PLIC yet. Those are M2/M3.
- No selected riscv-arch-test ELFs and no module unit bench yet.

## 4. Reproduce

```text
make run-hello
make test-isa
make lint
```

The ISA runner refuses a test checkout other than the pinned commits above.
It builds tests outside the repository and stores transient logs under
`build/isa/`.

## 5. Why

This reference core establishes the platform, boot flow, UART, commit trace,
and Spike comparison before the OoO backend. The full `rv64ui` suite and trace
diff exercise all RV64I instruction classes, branches, loads/stores, CSR setup,
traps used by the test environment, and self-modifying `fence.i` code.

## 6. Remaining M1 work before acceptance

1. Decide whether to install the ACT4 prerequisites and generate a selected
   RV64I `riscv-arch-test` set, or record a user-approved deferral.
2. Add module-level unit benches for ALU, decoder, regfile, branch unit, FIB,
   and explicit fetch alignment at PC offsets 0 and 4 mod 8.
3. Rerun the M1 gate and update this report; then request review.

Do not start M2 until M1 is accepted.
