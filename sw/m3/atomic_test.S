# M3 directed LR/SC and AMO test, including reservation invalidation and a
# misaligned-atomic trap.
.option norvc
.section .text.init
.globl _start

_start:
  la    t0, trap
  csrw  mtvec, t0
  la    t0, word
  li    t1, 0x1111
  sw    t1, 0(t0)

  # SC without a reservation fails and does not write.
  li    t1, 0x2222
  sc.w  t2, t1, (t0)
  li    t3, 1
  bne   t2, t3, fail
  lw    t2, 0(t0)
  li    t3, 0x1111
  bne   t2, t3, fail

  # LR then SC succeeds.
  lr.w  t2, (t0)
  li    t3, 0x1111
  bne   t2, t3, fail
  li    t3, 0x2222
  sc.w  t2, t3, (t0)
  bnez  t2, fail
  lw    t2, 0(t0)
  li    t3, 0x2222
  bne   t2, t3, fail

  # An intervening store invalidates the reservation.
  lr.w  t2, (t0)
  li    t3, 0x3333
  sw    t3, 0(t0)
  li    t3, 0x4444
  sc.w  t2, t3, (t0)
  beqz  t2, fail
  lw    t2, 0(t0)
  li    t3, 0x3333
  bne   t2, t3, fail

  # AMO read-modify-write.
  li    t3, 5
  amoadd.w t2, t3, (t0)
  li    t4, 0x3333
  bne   t2, t4, fail
  lw    t2, 0(t0)
  li    t4, 0x3338
  bne   t2, t4, fail

  # Misaligned AMO must trap (store-address-misaligned) and not write.
  la    t0, word
  addi  t0, t0, 1
  li    t1, 1
  amoadd.w t2, t1, (t0)
  la    t0, misaligned
  lw    t2, 0(t0)
  li    t3, 1
  bne   t2, t3, fail

  li    t0, 0x00100000
  li    t1, 0x5555
  sw    t1, 0(t0)
1:
  j     1b

.align 2
trap:
  csrr  t0, mcause
  li    t1, 6
  bne   t0, t1, fail
  la    t0, misaligned
  li    t1, 1
  sw    t1, 0(t0)
  csrr  t0, mepc
  addi  t0, t0, 4
  csrw  mepc, t0
  mret

fail:
  li    t0, 0x00100000
  li    t1, 0x3333
  sw    t1, 0(t0)
1:
  j     1b

.section .data
.align 3
word:
  .word 0
misaligned:
  .word 0
