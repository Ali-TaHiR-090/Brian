// M4 M-mode firmware and minimal SBI 0.2 implementation.
// Loaded at 0x8000_0000; enters Linux at 0x8020_0000 with a0=hartid,
// a1=DTB. The firmware runs from RAM and uses a small M-mode trap stack in
// the 0x8000_0000..0x8010_0000 region.
  .option norvc
  .section .text.init
  .globl _start

  .equ MEDELEG_MASK, 0xB1FF
  .equ MIDELEG_MASK, 0x222
  .equ MIE_MTIE,     0x80
  .equ MIP_STIP,     0x20
  .equ MIP_SSIP,     0x02
  .equ CLINT_MTIMECMP, 0x02004000
  .equ UART_BASE,    0x10000000
  .equ FINISHER_BASE, 0x00100000
  .equ FINISHER_PASS, 0x5555
  .equ FINISHER_FAIL, 0x3333
  .equ KERNEL_ENTRY, 0x80200000
  .equ DTB_ADDR,     0x82200000
  .equ SBI_EXT_BASE, 0x10
  .equ SBI_EXT_TIME, 0x54494D45
  .equ SBI_EXT_IPI,  0x735049
  .equ SBI_EXT_RFENCE, 0x52464E43
  .equ SBI_EXT_HSM,  0x48534D
  .equ SBI_EXT_SRST, 0x53525354

_start:
  csrw mie, zero
  la sp, _stack_top
  csrw mscratch, sp
  la t0, trap_entry
  csrw mtvec, t0

  // PMP entry 0: NAPOT covering the full address space, RWX for S/U and M.
  li t0, -1
  csrw pmpaddr0, t0
  li t0, 0x0F
  csrw pmpcfg0, t0

  // Delegate the normal S/U exceptions to S-mode, but keep S-ecall in M-mode
  // for SBI and keep the M timer/software/external interrupts local.
  li t0, MEDELEG_MASK
  csrw medeleg, t0
  li t0, MIDELEG_MASK
  csrw mideleg, t0

  // Only the machine timer is enabled initially. Linux enables its delegated
  // S timer/software/external interrupts through sie.
  li t0, MIE_MTIE
  csrw mie, t0

  // Allow S/U accesses to the cycle/time/instret counters. Linux advertises
  // zicntr in the DTB and uses rdtime for entropy and delay calibration.
  li t0, -1
  csrw mcounteren, t0
  csrw scounteren, t0

  // MPP=S, MPIE=1; MIE/SIE are cleared before mret.
  li t0, (1 << 11) | (1 << 7)
  csrw mstatus, t0

  li a0, 0
  li a1, DTB_ADDR
  li t0, KERNEL_ENTRY
  csrw mepc, t0
  mret

// M-mode trap entry. mscratch holds the M stack pointer while S-mode runs.
  .align 2
trap_entry:
  csrrw sp, mscratch, sp
  addi sp, sp, -256
  sd ra,   0(sp)
  sd gp,   8(sp)
  sd tp,  16(sp)
  sd t0,  24(sp)
  sd t1,  32(sp)
  sd t2,  40(sp)
  sd s0,  48(sp)
  sd s1,  56(sp)
  sd a0,  64(sp)
  sd a1,  72(sp)
  sd a2,  80(sp)
  sd a3,  88(sp)
  sd a4,  96(sp)
  sd a5, 104(sp)
  sd a6, 112(sp)
  sd a7, 120(sp)
  sd s2, 128(sp)
  sd s3, 136(sp)
  sd s4, 144(sp)
  sd s5, 152(sp)
  sd s6, 160(sp)
  sd s7, 168(sp)
  sd s8, 176(sp)
  sd s9, 184(sp)
  sd s10, 192(sp)
  sd s11, 200(sp)
  sd t3, 208(sp)
  sd t4, 216(sp)
  sd t5, 224(sp)
  sd t6, 232(sp)

  csrr t0, mcause
  bltz t0, trap_interrupt
  li t1, 9
  beq t0, t1, sbi_ecall
  j unexpected_trap

trap_interrupt:
  li t1, 7
  and t2, t0, t1
  beq t2, t1, timer_interrupt
  j unexpected_trap

timer_interrupt:
  // Deliver the M timer as an S timer. Disable MTIE until Linux programs a
  // new timer through SBI; the pending MTIP level is harmless while off.
  li t0, MIP_STIP
  csrs mip, t0
  li t0, MIE_MTIE
  csrc mie, t0
  j trap_return

sbi_ecall:
  call sbi_dispatch
  sd a0, 64(sp)
  sd a1, 72(sp)
  csrr t0, mepc
  addi t0, t0, 4
  csrw mepc, t0
  j trap_return

unexpected_trap:
  li t0, FINISHER_BASE
  li t1, FINISHER_FAIL
  sw t1, 0(t0)
1:
  j 1b

trap_return:
  ld ra,   0(sp)
  ld gp,   8(sp)
  ld tp,  16(sp)
  ld t0,  24(sp)
  ld t1,  32(sp)
  ld t2,  40(sp)
  ld s0,  48(sp)
  ld s1,  56(sp)
  ld a0,  64(sp)
  ld a1,  72(sp)
  ld a2,  80(sp)
  ld a3,  88(sp)
  ld a4,  96(sp)
  ld a5, 104(sp)
  ld a6, 112(sp)
  ld a7, 120(sp)
  ld s2, 128(sp)
  ld s3, 136(sp)
  ld s4, 144(sp)
  ld s5, 152(sp)
  ld s6, 160(sp)
  ld s7, 168(sp)
  ld s8, 176(sp)
  ld s9, 184(sp)
  ld s10, 192(sp)
  ld s11, 200(sp)
  ld t3, 208(sp)
  ld t4, 216(sp)
  ld t5, 224(sp)
  ld t6, 232(sp)
  addi sp, sp, 256
  csrrw sp, mscratch, sp
  mret

// SBI dispatch: a7 = extension ID, a6 = function ID.
// Returns a0 = error, a1 = value per SBI ABI.
sbi_dispatch:
  li t0, SBI_EXT_BASE
  beq a7, t0, sbi_base
  li t0, SBI_EXT_TIME
  beq a7, t0, sbi_time
  li t0, SBI_EXT_IPI
  beq a7, t0, sbi_ipi
  li t0, SBI_EXT_RFENCE
  beq a7, t0, sbi_rfence
  li t0, SBI_EXT_HSM
  beq a7, t0, sbi_hsm
  li t0, SBI_EXT_SRST
  beq a7, t0, sbi_srst
  li t0, 0
  beq a7, t0, legacy_set_timer
  li t0, 1
  beq a7, t0, legacy_console_putchar
  li t0, 2
  beq a7, t0, legacy_console_getchar
  li t0, 3
  beq a7, t0, legacy_clear_ipi
  li t0, 4
  beq a7, t0, legacy_send_ipi
  li t0, 5
  beq a7, t0, legacy_remote_fence_i
  li t0, 6
  beq a7, t0, legacy_remote_sfence
  li t0, 7
  beq a7, t0, legacy_remote_sfence
  li t0, 8
  beq a7, t0, legacy_shutdown
  li a0, -2
  li a1, 0
  ret

sbi_base:
  beqz a6, base_spec_version
  li t0, 1
  beq a6, t0, base_impl_id
  li t0, 2
  beq a6, t0, base_impl_version
  li t0, 3
  beq a6, t0, base_probe
  li t0, 4
  beq a6, t0, base_mvendorid
  li t0, 5
  beq a6, t0, base_marchid
  li t0, 6
  beq a6, t0, base_mimpid
  li a0, -2
  li a1, 0
  ret
base_spec_version:
  li a0, 0
  li a1, 0x01000000
  ret
base_impl_id:
  li a0, 0
  li a1, 0
  ret
base_impl_version:
  li a0, 0
  li a1, 0
  ret
base_probe:
  li t1, 0
  li t0, SBI_EXT_BASE
  beq a0, t0, 1f
  li t0, SBI_EXT_TIME
  beq a0, t0, 1f
  li t0, SBI_EXT_IPI
  beq a0, t0, 1f
  li t0, SBI_EXT_RFENCE
  beq a0, t0, 1f
  li t0, SBI_EXT_HSM
  beq a0, t0, 1f
  li t0, SBI_EXT_SRST
  beq a0, t0, 1f
  j 2f
1:
  li t1, 1
2:
  li a0, 0
  mv a1, t1
  ret
base_mvendorid:
  li a0, 0
  li a1, 0
  ret
base_marchid:
  li a0, 0
  li a1, 0
  ret
base_mimpid:
  li a0, 0
  li a1, 0
  ret

// a0 = absolute time at which STIP should become pending.
sbi_time:
  bnez a6, sbi_not_supported
  li t0, CLINT_MTIMECMP
  sd a0, 0(t0)
  li t0, MIP_STIP
  csrc mip, t0
  li t0, MIE_MTIE
  csrs mie, t0
  li a0, 0
  li a1, 0
  ret

// a0 = hart mask, a1 = hart mask base. This platform has hart 0 only.
sbi_ipi:
  bnez a6, sbi_not_supported
  bnez a1, 1f
  andi t0, a0, 1
  beqz t0, 1f
  li t0, MIP_SSIP
  csrs mip, t0
1:
  li a0, 0
  li a1, 0
  ret

// Single-hart remote fences become local fences.
sbi_rfence:
  li t0, 0
  beq a6, t0, rfence_i
  li t0, 1
  beq a6, t0, rfence_vma
  li t0, 2
  beq a6, t0, rfence_vma
  j sbi_not_supported
rfence_i:
  fence.i
  j rfence_done
rfence_vma:
  sfence.vma zero, zero
rfence_done:
  li a0, 0
  li a1, 0
  ret

// Hart 0 is already running. Linux UP does not start secondaries.
sbi_hsm:
  beqz a6, hsm_start
  li t0, 1
  beq a6, t0, hsm_stop
  li t0, 2
  beq a6, t0, hsm_status
  li t0, 3
  beq a6, t0, hsm_suspend
  j sbi_not_supported
hsm_start:
  bnez a0, hsm_invalid
  li a0, 0
  li a1, 0
  ret
hsm_stop:
  li t0, FINISHER_BASE
  li t1, FINISHER_PASS
  sw t1, 0(t0)
1:
  wfi
  j 1b
hsm_status:
  bnez a0, hsm_invalid
  li a0, 0
  li a1, 0                 // SBI_HSM_STATE_STARTED
  ret
hsm_suspend:
  li a0, 0
  li a1, 0
  ret
hsm_invalid:
  li a0, -3
  li a1, 0
  ret

// a0 = reset type (0 shutdown, 1 cold reboot), a1 = reason.
sbi_srst:
  bnez a6, sbi_not_supported
  beqz a0, sbi_poweroff
  li t0, 1
  beq a0, t0, sbi_reboot
  li a0, -3
  li a1, 0
  ret
sbi_poweroff:
  li t0, FINISHER_BASE
  li t1, FINISHER_PASS
  sw t1, 0(t0)
1:
  wfi
  j 1b
sbi_reboot:
  j _start

sbi_not_supported:
  li a0, -2
  li a1, 0
  ret

// Legacy SBI v0.1 fallbacks.
legacy_set_timer:
  j sbi_time
legacy_console_putchar:
  li t0, UART_BASE
  sb a0, 0(t0)
  li a0, 0
  li a1, 0
  ret
legacy_console_getchar:
  li t0, UART_BASE
  lbu t1, 5(t0)
  andi t1, t1, 1
  beqz t1, 1f
  lbu a0, 0(t0)
  li a1, 0
  ret
1:
  li a0, -1
  li a1, 0
  ret
legacy_clear_ipi:
  li t0, MIP_SSIP
  csrc mip, t0
  li a0, 0
  li a1, 0
  ret
legacy_send_ipi:
  li t0, MIP_SSIP
  csrs mip, t0
  li a0, 0
  li a1, 0
  ret
legacy_remote_fence_i:
  fence.i
  li a0, 0
  li a1, 0
  ret
legacy_remote_sfence:
  sfence.vma zero, zero
  li a0, 0
  li a1, 0
  ret
legacy_shutdown:
  j sbi_poweroff
legacy_remote_fence:
  fence
  li a0, 0
  li a1, 0
  ret

  .section .bss
  .align 4
  .space 65536
_stack:
  .equ _stack_top, 0x80100000
