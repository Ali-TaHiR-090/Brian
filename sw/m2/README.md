# M2 firmware and directed payloads

`firmware.S` starts in M-mode at `0x80000000`, installs an all-address NAPOT
PMP entry, delegates S-visible exceptions and S interrupts, enables M timer
and S interrupt sources, configures the PLIC S context for UART source 10,
enables UART RX interrupts, and enters S-mode at `payload_entry`
(`0x80010000`).

The minimal SBI uses legacy extension IDs:

| Extension | ID | Behavior |
|---|---|---|
| TIME | `0x00` | Program `mtimecmp`, clear STIP |
| IPI | `0x04` | Single-hart acknowledgement (no peer) |
| SRST | `0x08` | Shutdown exits through the finisher |
| BASE | `0x10` | Probe returns version 2 |
| HSM | `0x14` | Hart status and absent-hart start error |

Trap path: MTIP enters M firmware, disables MTIP, injects STIP, and returns to
S. The S timer handler calls SBI TIME to clear STIP and program the next
deadline, so M-mode is not re-entered until the next timer. SBI calls from
S use ECALL cause 9; delegated U-mode ECALL cause 8 goes to the S handler.

`link.ld` places firmware at `0x80000000` and payloads at `0x80010000`. The M2
RAM model is 256 KiB (`0x80000000`-`0x8003ffff`); the firmware trap stack is
near the top and the payload stack is at `0x80020000`.

| Payload | Coverage |
|---|---|
| `payload_smoke.S` | SBI BASE, S-mode UART output |
| `payload_priv.S` | SBI, S CSR privilege trap, U-mode transition and delegated ECALL |
| `payload_timer.S` | Five timer interrupts, MTIP -> STIP, TIME reprogramming |
| `payload_uart.S` | UART RX `A` through PLIC claim/complete in S-mode |
| `payload_sbi.S` | BASE, HSM probe/start, IPI, unknown extension, SRST shutdown |
| `payload_traps.S` | EBREAK, illegal, misaligned load/store, load/store access fault, fetch access fault |
| `pmp_m.S` | Standalone M-mode locked PMP allow/deny |

Build and run with `make test-m2`; the harness injects UART RX with
`--uart-rx` only for the UART test. See `docs/reports/m2/README.md`.
