# S-mode M2 smoke payload: SBI BASE probe and UART message.
.option norvc
.section .text.payload
.globl payload_entry

payload_entry:
  li    sp, 0x80020000
  la    t0, s_fail
  csrw  stvec, t0

  li    a7, 0x10
  li    a6, 0
  ecall
  li    t0, 2
  bne   a0, t0, s_fail

  li    t0, 0x10000000
  li    t1, 'M'
  sb    t1, 0(t0)
  li    t1, '2'
  sb    t1, 0(t0)
  li    t1, ' '
  sb    t1, 0(t0)
  li    t1, 'S'
  sb    t1, 0(t0)
  li    t1, ' '
  sb    t1, 0(t0)
  li    t1, 'O'
  sb    t1, 0(t0)
  li    t1, 'K'
  sb    t1, 0(t0)
  li    t1, '\n'
  sb    t1, 0(t0)

  li    t0, 0x00100000
  li    t1, 0x5555
  sw    t1, 0(t0)
1:
  j     1b

s_fail:
  li    t0, 0x00100000
  li    t1, 0x3333
  sw    t1, 0(t0)
1:
  j     1b
