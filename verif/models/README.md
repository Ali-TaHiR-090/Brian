# M0 behavioral models

These models are **simulation-only**. They are not synthesizable platform RTL
and are not part of the final SoC implementation. The eventual synthesizable
UART/CLINT/PLIC live under `rtl/platform/` with their own tests.

## mem_model

- Purpose: sparse-behavior RAM for M0 smoke tests; 8-byte reads, byte-mask
  writes, error response for out-of-range accesses.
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

## uart_model

- Purpose: 16550-lite register subset for the M0 smoke transcript.
- Interface: same request/response shape; 8-bit data and one-byte write strobe;
  `tx_valid_o/tx_data_o` emits one byte per THR write.
- State: IER, LCR, MCR, SCR. LSR reports THRE/TEMT set and DR clear.
- Invariants: a response is returned one cycle after a hit; a write to THR
  emits exactly one byte; out-of-range accesses error.
- Tests: toy transcript `M0 hello\n`; lint.
- Limitations: no RX, FIFO, baud timing, interrupt line, or modem status. These
  arrive with the M2/M4 platform work.

## finisher_model

- Purpose: pass/fail test finisher.
- Interface: 32-bit write data and 4-bit strobe; response one cycle later;
  `pass_o`/`fail_o` reflect the last write.
- Invariants: only the pass value sets `pass_o`; the fail value sets `fail_o`;
  reads return zero; out-of-range accesses error.
- Tests: toy top requires `pass_o` and the expected UART transcript; lint.
- Limitations: M0 model only; the eventual platform finisher is separate.

## clint_model (M2)

- Purpose: one-hart CLINT behavior: `msip`, `mtimecmp`, `mtime`, with
  `mtip_o`/`msip_o` outputs.
- Timing: mtime increments every core clock; reads are combinational; writes
  are synchronous; mtimecmp resets to all ones.
- Test: `make test-platform` checks mtime, MTIP after programming mtimecmp,
  and MSIP set/clear.
- Limitation: simulation timebase only; no real-time pacing.

## plic_model (M2)

- Purpose: 31-source PLIC with M and S contexts for one hart; source 10 is
  reserved for UART0. Priority/enable/threshold/claim/complete registers,
  pending gateway, and M/S external-interrupt outputs.
- Timing: reads are combinational; claim reads and completes have their
  effects at the next clock edge.
- Test: `make test-platform` programs source 10, observes SEIP, claims source
  10, and completes it.
- Limitation: priority selection scans sources in index order; with the
  UART-only platform this is sufficient. A multi-source priority selector is
  future work.

## Test command

```text
make lint
make test-unit
make test-platform
```
