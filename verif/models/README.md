# Behavioral simulation models

These models are **simulation-only**. They are not synthesizable platform RTL
and are not part of the final SoC implementation. The eventual synthesizable
UART/CLINT/PLIC live under `rtl/platform/` with their own tests.

## mem_model

- Purpose: small behavioral RAM for the M0 toy smoke test; 8-byte reads,
  byte-mask writes, error response for out-of-range accesses.
- Interface: request (valid/write/address/data/strobe) and a one-cycle
  registered response (valid/read data/error). The address must remain stable
  through the response cycle for the toy top's response mux.
- State: `DEPTH_BYTES` byte array. The array is not reset; valid/response state
  is reset. No `initial` block.
- Invariants: no out-of-range array index; an error response accompanies any
  non-mapped request; a write with a zero strobe changes nothing.
- Tests: `make test-unit` (write/read of a 64-bit pattern and a byte-mask
  write/read), plus `make lint`.
- Limitations: not sparse (small fixed array), no ELF loader, no write
  response data, no cache behavior.

## mem_model_dual (M1/M2)

- Purpose: byte-addressed RAM with independent instruction and data ports plus
  a testbench loader port.
- Timing: reads are combinational within the 8-byte window; writes are
  synchronous. This matches the reference cores, which have no wait states.
- Tests: M1 hello/ISA suite and the M2 directed suite.
- Limitations: fixed 256 KiB, same-cycle reads, no cache or timing model.

## uart_model

- Purpose: 16550-lite register subset for M0-M4. It supports THR writes,
  one-byte RX with data-ready/overrun status, IER, IIR, LSR, LCR/MCR/SCR
  storage, and RX/TX interrupt outputs.
- Interface: request/response with an 8-bit data write and one-byte write
  strobe; `rx_valid_i/rx_data_i` inject one byte; `irq_o` covers the enabled
  RX and THRE interrupts; `tx_valid_o/tx_data_o` emits one byte per THR write.
- Timing: register reads are combinational; register state and RX/TX effects
  update on the clock. This is required by the no-wait-state reference SoCs.
- Invariants: a THR write emits exactly one byte; reading RBR clears the
  data-ready state; RX and THR-empty interrupt bits are modeled; out-of-range
  accesses error. IIR reports 0x04 for RX, 0x02 for THRE, and 0x01 otherwise.
  M4 uses the THRE path for the Linux tty; xv6 still uses its documented
  polled TX/console simulation patch.
- Tests: toy transcript `M0 hello\n`; M1 hello; M2 UART/PLIC directed test
  injects `A`, observes the S-mode handler, and echoes `A`; M4 boots Linux,
  drives the BusyBox tty, and powers off.
- Limitations: no FIFO or baud timing; THRE is always ready. These are
  sufficient for the M4 simulation platform and are not a timing-accurate
  UART.

## finisher_model

- Purpose: pass/fail test finisher.
- Interface: 32-bit write data and 4-bit strobe; response is combinational;
  `pass_o`/`fail_o` reflect the last write.
- Invariants: only the pass value sets `pass_o`; the fail value sets `fail_o`;
  reads return zero; out-of-range accesses error.
- Tests: toy top, M1 hello, and all M2 directed ELFs use it as the exit.
- Limitations: M0-M2 model only; the eventual platform finisher is separate.

## clint_model (M2)

- Purpose: one-hart CLINT behavior: `msip`, `mtimecmp`, `mtime`, with
  `mtip_o`/`msip_o`/`mtime_o` outputs.
- Timing: mtime increments every core clock; reads are combinational; writes
  are synchronous; mtimecmp resets to all ones.
- Test: `make test-platform` checks mtime, MTIP after programming mtimecmp,
  and MSIP set/clear. The M2 timer test uses MTIP -> STIP injection through
  firmware and an S-mode handler.
- Limitation: simulation timebase only; no real-time pacing.

## plic_model (M2)

- Purpose: 31-source PLIC with M and S contexts for one hart; source 10 is
  reserved for UART0. Priority/enable/threshold/claim/complete registers,
  pending gateway, and M/S external-interrupt outputs.
- Timing: reads are combinational; claim reads and completes have their
  effects at the next clock edge.
- Test: `make test-platform` programs source 10, observes SEIP, claims source
  10, and completes it. The M2 UART test exercises the same path from S-mode.
- Limitation: priority selection scans sources in index order; with the
  UART-only platform this is sufficient. A multi-source priority selector is
  future work.

## Test commands

```text
make lint
make test-unit
make test-platform
make test-m2
make test-um
```
