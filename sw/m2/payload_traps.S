# M2 exception-path test in S-mode.
# Exercises ebreak, illegal instruction, misaligned load/store, and load/store
# access faults. Each trap is delegated to the S handler, which checks the
# cause, advances sepc, and counts the case.
.option norvc
.section .text.payload
.globl payload_entry

.equ BAD_ADDR, 0x90000000

payload_entry:
  li    sp, 0x80020000
  la    t0, s_trap
  csrw  stvec, t0
  la    t0, s_step
  sw    zero, 0(t0)

  ebreak

  .word 0x00000000

  li    t0, 0x80020001
  lw    t1, 0(t0)

  li    t0, 0x80020002
  sw    t1, 0(t0)

  li    t0, BAD_ADDR
  lw    t1, 0(t0)

  li    t0, BAD_ADDR
  sw    t1, 0(t0)

  li    t0, BAD_ADDR
  jalr  x0, 0(t0)
after_ifault:

  la    t0, s_step
  lw    t1, 0(t0)
  li    t2, 7
  bne   t1, t2, s_fail
  j     s_pass

.align 2
s_trap:
  csrr  t0, scause
  la    t1, s_step
  lw    t2, 0(t1)

  beqz  t2, trap_ebreak
  li    t3, 1
  beq   t2, t3, trap_illegal
  li    t3, 2
  beq   t2, t3, trap_ld_misaligned
  li    t3, 3
  beq   t2, t3, trap_st_misaligned
  li    t3, 4
  beq   t2, t3, trap_ld_access
  li    t3, 5
  beq   t2, t3, trap_st_access
  li    t3, 6
  beq   t2, t3, trap_if_access
  j     s_fail

trap_ebreak:
  li    t3, 3
  bne   t0, t3, s_fail
  j     trap_advance

trap_illegal:
  li    t3, 2
  bne   t0, t3, s_fail
  j     trap_advance

trap_ld_misaligned:
  li    t3, 4
  bne   t0, t3, s_fail
  csrr  t3, stval
  li    t4, 0x80020001
  bne   t3, t4, s_fail
  j     trap_advance

trap_st_misaligned:
  li    t3, 6
  bne   t0, t3, s_fail
  csrr  t3, stval
  li    t4, 0x80020002
  bne   t3, t4, s_fail
  j     trap_advance

trap_ld_access:
  li    t3, 5
  bne   t0, t3, s_fail
  csrr  t3, stval
  li    t4, BAD_ADDR
  bne   t3, t4, s_fail
  j     trap_advance

trap_st_access:
  li    t3, 7
  bne   t0, t3, s_fail
  csrr  t3, stval
  li    t4, BAD_ADDR
  bne   t3, t4, s_fail
  j     trap_advance

trap_if_access:
  li    t3, 1
  bne   t0, t3, s_fail
  csrr  t3, stval
  li    t4, BAD_ADDR
  bne   t3, t4, s_fail
  addi  t2, t2, 1
  sw    t2, 0(t1)
  la    t0, after_ifault
  csrw  sepc, t0
  sret

trap_advance:
  addi  t2, t2, 1
  sw    t2, 0(t1)
  csrr  t0, sepc
  addi  t0, t0, 4
  csrw  sepc, t0
  sret

s_pass:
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

.section .data
.align 3
s_step:
  .word 0
