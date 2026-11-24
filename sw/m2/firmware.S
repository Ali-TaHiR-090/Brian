# M2 M-mode firmware and minimal SBI.
# Runs at 0x80000000. It installs PMP/delegation/traps, initializes the
# platform, and returns to the linked S-mode payload at 0x80010000.
.option norvc
.section .text.fw
.globl _start

.equ CLINT_BASE,   0x02000000
.equ CLINT_MSIP,   0x0000
.equ CLINT_MTIMECMP, 0x4000
.equ PLIC_BASE,    0x0C000000
.equ UART_BASE,    0x10000000
.equ FINISHER_BASE, 0x00100000
.equ M_TRAP_STACK, 0x8003F000
.equ S_SP,         0x80020000

_start:
  li    sp, 0x8003E000
  csrw  mscratch, zero
  li    t0, M_TRAP_STACK
  csrw  mscratch, t0
  la    t0, m_trap
  csrw  mtvec, t0

  # PMP entry 0: NAPOT, all addresses, R/W/X, unlocked.
  li    t0, -1
  csrw  pmpaddr0, t0
  li    t0, 0x1F
  csrw  pmpcfg0, t0

  # S-mode may read cycle/time/instret.
  li    t0, 0x7
  csrw  mcounteren, t0

  # Delegate S-visible exceptions except S ecall (handled by SBI below):
  # causes 0-8 and 12-15.
  li    t0, 0xF1FF
  csrw  medeleg, t0

  # Delegate S software/timer/external interrupts.
  li    t0, 0x222
  csrw  mideleg, t0

  # Enable M timer plus the delegated S interrupts.
  li    t0, 0x2A2
  csrw  mie, t0

  # PLIC: priority 1 for source 10, enable in S context, threshold 0.
  li    t0, PLIC_BASE
  li    t1, 1
  sw    t1, 0x28(t0)
  li    t1, 0x400
  li    t2, 0x2080
  add   t2, t0, t2
  sw    t1, 0(t2)
  li    t2, 0x201000
  add   t2, t0, t2
  sw    zero, 0(t2)
  li    t1, -1
  li    t2, 0x200000
  add   t2, t0, t2
  sw    t1, 0(t2)

  # UART: enable RX interrupt.
  li    t0, UART_BASE
  li    t1, 1
  sb    t1, 1(t0)

  # Enter S-mode at payload_entry. MPP = S, MIE = 1.
  li    t0, 0x1800
  csrc  mstatus, t0
  li    t0, 0x0808
  csrs  mstatus, t0
  la    t0, payload_entry
  csrw  mepc, t0
  mret

# ---------------------------------------------------------------
# M-mode trap handler. Saves the caller-saved register set and the
# interrupted stack pointer; mscratch holds the M trap stack while in M.
# ---------------------------------------------------------------
.align 2
m_trap:
  csrrw sp, mscratch, sp
  addi  sp, sp, -144
  sd    ra, 0(sp)
  sd    t0, 8(sp)
  sd    t1, 16(sp)
  sd    t2, 24(sp)
  sd    t3, 32(sp)
  sd    t4, 40(sp)
  sd    t5, 48(sp)
  sd    t6, 56(sp)
  sd    a0, 64(sp)
  sd    a1, 72(sp)
  sd    a2, 80(sp)
  sd    a3, 88(sp)
  sd    a4, 96(sp)
  sd    a5, 104(sp)
  sd    a6, 112(sp)
  sd    a7, 120(sp)
  csrr  t0, mscratch
  sd    t0, 128(sp)

  csrr  t0, mcause
  bltz  t0, m_interrupt

  li    t1, 9
  beq   t0, t1, sbi_dispatch
  j     m_fail

m_interrupt:
  andi  t0, t0, 0xFF
  li    t1, 7
  beq   t0, t1, m_timer
  li    t1, 3
  beq   t0, t1, m_soft
  li    t1, 11
  beq   t0, t1, m_external
  j     m_fail

m_timer:
  # Disable MTIP and inject STIP for the delegated S timer interrupt.
  li    t0, CLINT_BASE
  li    t1, -1
  li    t2, CLINT_MTIMECMP
  add   t2, t0, t2
  sd    t1, 0(t2)
  li    t0, 0x20
  csrs  mip, t0
  j     trap_ret

m_soft:
  li    t0, CLINT_BASE
  sw    zero, CLINT_MSIP(t0)
  li    t0, 0x2
  csrs  mip, t0
  j     trap_ret

m_external:
  # The M PLIC context is disabled; if it fires, claim and complete anyway.
  li    t0, PLIC_BASE
  li    t2, 0x200004
  add   t2, t0, t2
  lw    t1, 0(t2)
  sw    t1, 0(t2)
  j     trap_ret

# ---------------------------------------------------------------
# Minimal SBI 0.2 legacies: BASE, TIME, IPI, SRST, HSM.
# a0 is the result and is written into the saved a0 slot.
# ---------------------------------------------------------------
sbi_dispatch:
  li    t1, 0x10
  beq   a7, t1, sbi_base
  li    t1, 0x00
  beq   a7, t1, sbi_time
  li    t1, 0x04
  beq   a7, t1, sbi_ipi
  li    t1, 0x08
  beq   a7, t1, sbi_srst
  li    t1, 0x14
  beq   a7, t1, sbi_hsm
  j     sbi_unknown

sbi_base:
  bnez  a6, sbi_unknown
  li    t0, 2
  j     sbi_return

sbi_time:
  li    t0, CLINT_BASE
  li    t2, CLINT_MTIMECMP
  add   t2, t0, t2
  sd    a0, 0(t2)
  li    t0, 0x20
  csrc  mip, t0
  csrr  t1, mip
  andi  t1, t1, 0x20
  bnez  t1, m_fail
  li    t0, 0
  j     sbi_return

sbi_ipi:
  # Single-hart platform: a self-IPI is acknowledged but has no peer.
  li    t0, 0
  j     sbi_return

sbi_srst:
  j     m_pass

sbi_hsm:
  bnez  a6, sbi_hsm_start
  li    t0, 0
  j     sbi_return
sbi_hsm_start:
  li    t0, 1
  bne   a6, t0, sbi_unknown
  beqz  a0, sbi_return_zero
  li    t0, -1
  j     sbi_return
sbi_return_zero:
  li    t0, 0
  j     sbi_return

sbi_unknown:
  li    t0, -2
sbi_return:
  sd    t0, 64(sp)
  csrr  t0, mepc
  addi  t0, t0, 4
  csrw  mepc, t0
  j     trap_ret

trap_ret:
  ld    t0, 128(sp)
  csrw  mscratch, t0
  ld    ra, 0(sp)
  ld    t1, 16(sp)
  ld    t2, 24(sp)
  ld    t3, 32(sp)
  ld    t4, 40(sp)
  ld    t5, 48(sp)
  ld    t6, 56(sp)
  ld    a0, 64(sp)
  ld    a1, 72(sp)
  ld    a2, 80(sp)
  ld    a3, 88(sp)
  ld    a4, 96(sp)
  ld    a5, 104(sp)
  ld    a6, 112(sp)
  ld    a7, 120(sp)
  ld    t0, 8(sp)
  addi  sp, sp, 144
  csrrw sp, mscratch, sp
  mret

m_pass:
  li    t0, FINISHER_BASE
  li    t1, 0x5555
  sw    t1, 0(t0)
1:
  j     1b

m_fail:
  li    t0, FINISHER_BASE
  li    t1, 0x3333
  sw    t1, 0(t0)
1:
  j     1b
