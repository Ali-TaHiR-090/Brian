# M2 timer/STIP test: S-mode programs an SBI timer, the M firmware
# injects STIP, and the S-mode handler observes exactly five interrupts.
.option norvc
.section .text.payload
.globl payload_entry

.equ TIMER_COUNT, 5
.equ TIMER_DELTA, 3000

payload_entry:
  li    sp, 0x80020000
  la    t0, s_timer_trap
  csrw  stvec, t0
  la    t0, s_count
  sw    zero, 0(t0)
  la    t0, s_done
  sw    zero, 0(t0)

  li    t0, 2
  csrs  sstatus, t0

  rdtime t0
  li    t1, TIMER_DELTA
  add   a0, t0, t1
  li    a7, 0
  li    a6, 0
  ecall
  bnez  a0, s_fail

wait_done:
  la    t0, s_done
  lw    t1, 0(t0)
  beqz  t1, wait_done

  li    t0, 2
  csrc  sstatus, t0
  j     s_pass

.align 2
s_timer_trap:
  csrr  t0, scause
  bltz  t0, s_timer_is_irq
  j     s_fail
s_timer_is_irq:
  andi  t0, t0, 0xFF
  li    t1, 5
  bne   t0, t1, s_fail

  la    t0, s_count
  lw    t1, 0(t0)
  addi  t1, t1, 1
  sw    t1, 0(t0)
  li    t2, 0x10000000
  li    t3, 'T'
  sb    t3, 0(t2)
  li    t2, TIMER_COUNT
  blt   t1, t2, s_timer_next

  # Final timer: clear STIP and disable mtimecmp through SBI TIME.
  li    a0, -1
  li    a7, 0
  li    a6, 0
  ecall

  la    t0, s_done
  li    t1, 1
  sw    t1, 0(t0)
  la    t0, wait_done
  csrw  sepc, t0
  sret

s_timer_next:
  rdtime t0
  li    t1, TIMER_DELTA
  add   a0, t0, t1
  li    a7, 0
  li    a6, 0
  ecall
  la    t0, wait_done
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
s_count:
  .word 0
s_done:
  .word 0
