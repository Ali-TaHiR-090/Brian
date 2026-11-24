# M2 PMP directed test in M-mode.
# Entry 0 is a locked NA4 region with R but no W. A load succeeds, a store
# must trap with store-access-fault and mtval equal to the target address.
.option norvc
.section .text.init
.globl _start

.equ TARGET, 0x80020000

_start:
  la    t0, trap
  csrw  mtvec, t0

  li    t0, (TARGET >> 2)
  csrw  pmpaddr0, t0
  li    t0, 0x91          # L=1, A=NA4, R=1, W=X=0
  csrw  pmpcfg0, t0

  li    t0, TARGET
  lw    t1, 0(t0)         # allowed by R

  li    t1, 0xBAD
  sw    t1, 0(t0)         # must trap
  j     fail

.align 2
trap:
  csrr  t0, mcause
  li    t1, 7
  bne   t0, t1, fail
  csrr  t0, mtval
  li    t1, TARGET
  bne   t0, t1, fail

  # A locked entry must ignore pmpcfg writes until reset.
  csrw  pmpcfg0, zero
  csrr  t0, pmpcfg0
  andi  t0, t0, 0x80
  beqz  t0, fail

  li    t0, 0x00100000
  li    t1, 0x5555
  sw    t1, 0(t0)
1:
  j     1b

fail:
  li    t0, 0x00100000
  li    t1, 0x3333
  sw    t1, 0(t0)
1:
  j     1b
