# M2 SBI test: BASE, HSM probe/start, IPI, unknown extension, SRST shutdown.
.option norvc
.section .text.payload
.globl payload_entry

payload_entry:
  li    sp, 0x80020000
  la    t0, s_fail
  csrw  stvec, t0

  # BASE probe.
  li    a7, 0x10
  li    a6, 0
  ecall
  li    t0, 2
  bne   a0, t0, s_fail

  # HSM get_status for hart 0.
  li    a7, 0x14
  li    a6, 0
  li    a0, 0
  ecall
  bnez  a0, s_fail

  # HSM start for an absent hart must fail.
  li    a7, 0x14
  li    a6, 1
  li    a0, 1
  ecall
  li    t0, -1
  bne   a0, t0, s_fail

  # IPI to self returns success on the single-hart platform.
  li    a7, 0x04
  li    a0, 1
  li    a1, 0
  ecall
  bnez  a0, s_fail

  # Unknown extension returns SBI_ERR_NOT_SUPPORTED (-2).
  li    a7, 0x7F
  li    a6, 0
  ecall
  li    t0, -2
  bne   a0, t0, s_fail

  # SRST shutdown is the pass exit.
  li    a7, 0x08
  li    a0, 0
  li    a1, 0
  ecall

s_fail:
  li    t0, 0x00100000
  li    t1, 0x3333
  sw    t1, 0(t0)
1:
  j     1b
