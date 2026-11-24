# M2 UART/PLIC interrupt test. The testbench injects 'A' into UART RX.
# The S-mode handler claims source 10, reads RBR, completes the PLIC source,
# and sets a completion flag for the main loop.
.option norvc
.section .text.payload
.globl payload_entry

.equ PLIC_BASE, 0x0C000000
.equ UART_BASE, 0x10000000

payload_entry:
  li    sp, 0x80020000
  la    t0, s_uart_trap
  csrw  stvec, t0
  la    t0, s_uart_seen
  sw    zero, 0(t0)

  li    t0, 2
  csrs  sstatus, t0

wait_uart:
  la    t0, s_uart_seen
  lw    t1, 0(t0)
  beqz  t1, wait_uart

  li    t0, 2
  csrc  sstatus, t0
  j     s_pass

.align 2
s_uart_trap:
  csrr  t0, scause
  bltz  t0, s_uart_is_irq
  j     s_fail
s_uart_is_irq:
  andi  t0, t0, 0xFF
  li    t1, 9
  bne   t0, t1, s_fail

  li    t0, PLIC_BASE
  li    t1, 0x201004
  add   t1, t0, t1
  lw    t3, 0(t1)
  li    t4, 10
  bne   t3, t4, s_fail

  li    t0, UART_BASE
  lbu   t4, 0(t0)
  li    t5, 'A'
  bne   t4, t5, s_fail
  sb    t4, 0(t0)

  sw    t3, 0(t1)

  la    t0, s_uart_seen
  li    t1, 1
  sw    t1, 0(t0)
  la    t0, wait_uart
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
s_uart_seen:
  .word 0
