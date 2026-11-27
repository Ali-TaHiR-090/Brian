# M3 directed Sv39 test. Runs a small M-mode setup, then S-mode checks:
# 4K, 2M, and 1G mappings; A/D hardware update; SUM; MXR; non-canonical
# faults; and SFENCE.VMA TLB invalidation. It uses fixed physical pages in
# the 128 MiB RAM model and writes the finisher on completion.
.option norvc
.section .text.init
.globl _start

.equ PTE_V, 0x001
.equ PTE_R, 0x002
.equ PTE_W, 0x004
.equ PTE_X, 0x008
.equ PTE_U, 0x010
.equ PTE_A, 0x040
.equ PTE_D, 0x080
.equ ROOT, 0x80040000
.equ L1,   0x80041000
.equ L0,   0x80042000

_start:
  # PMP: allow S-mode access to all physical memory.
  li    t0, -1
  csrw  pmpaddr0, t0
  li    t0, 0x1F
  csrw  pmpcfg0, t0

  # Clear the three page-table pages.
  li    t0, ROOT
  li    t1, 0x80043000
1:
  sd    zero, 0(t0)
  addi  t0, t0, 8
  bltu  t0, t1, 1b

  # Root[0]: identity 1 GiB for MMIO/finisher, read/write.
  li    t1, (0 << 10) | PTE_V | PTE_R | PTE_W | PTE_A | PTE_D
  li    t0, ROOT
  sd    t1, 0(t0)

  # Root[1]: pointer to L1 for the 0x40000000 test region.
  li    t1, (L1 >> 12) << 10
  ori   t1, t1, PTE_V
  sd    t1, 8(t0)

  # Root[2]: identity 1 GiB for code/data/page tables, read/write/execute.
  li    t1, (0x80000000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W | PTE_X | PTE_A | PTE_D
  sd    t1, 16(t0)

  # L1[0]: pointer to L0 (4K mapping region).
  li    t0, L1
  li    t1, (L0 >> 12) << 10
  ori   t1, t1, PTE_V
  sd    t1, 0(t0)
  # L1[1]: 2 MiB leaf at VA 0x40200000 -> PA 0x80060000.
  li    t1, (0x80060000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W | PTE_A | PTE_D
  sd    t1, 8(t0)

  # L0 leaves.
  li    t0, L0
  li    t1, (0x80050000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W | PTE_A | PTE_D
  sd    t1, 0(t0)                 # 4K page at VA 0x40000000
  li    t1, (0x80051000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W | PTE_U | PTE_A | PTE_D
  sd    t1, 8(t0)                 # U page at VA 0x40001000
  li    t1, (0x80052000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_X | PTE_A | PTE_D
  sd    t1, 16(t0)                # execute-only page at VA 0x40002000
  li    t1, (0x80053000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W
  sd    t1, 24(t0)                # A/D test page at VA 0x40003000

  # satp = Sv39 | root PPN.
  li    t0, 0x8000000000000000
  li    t1, ROOT >> 12
  or    t0, t0, t1
  csrw  satp, t0
  sfence.vma zero, zero

  la    t0, s_trap
  csrw  stvec, t0
  li    t0, 0xFFFF
  csrw  medeleg, t0
  li    t0, 0x222
  csrw  mideleg, t0
  la    t0, s_entry
  csrw  mepc, t0
  li    t0, 0x1800
  csrc  mstatus, t0
  li    t0, 0x0800
  csrs  mstatus, t0
  mret

# ---------------------------------------------------------------
# S-mode test.
# ---------------------------------------------------------------
s_entry:
  li    sp, 0x80070000
  la    t0, s_faults
  sw    zero, 0(t0)

  # 4K mapping.
  li    t0, 0x40000000
  li    t1, 0x12345678
  sd    t1, 0(t0)
  ld    t2, 0(t0)
  bne   t1, t2, fail

  # 2M mapping.
  li    t0, 0x40200000
  li    t1, 0x23456789
  sd    t1, 0(t0)
  ld    t2, 0(t0)
  bne   t1, t2, fail

  # 1G identity mapping (code/data area).
  li    t0, 0x80100000
  li    t1, 0x3456789a
  sd    t1, 0(t0)
  ld    t2, 0(t0)
  bne   t1, t2, fail

  # Hardware A/D update on the 4K page at VA 0x40003000.
  li    t0, 0x40003000
  li    t1, 0x0
  sd    t1, 0(t0)
  ld    t2, 0(t0)
  li    t4, L0
  ld    t3, 24(t4)
  andi  t5, t3, PTE_A | PTE_D
  li    t6, PTE_A | PTE_D
  bne   t5, t6, fail

  # SUM: an S-mode load of a U page faults with SUM=0.
  li    t0, 0x80051000
  li    t1, 0x5a5a5a5a
  sd    t1, 0(t0)
  li    t0, 0x40001000
  ld    t2, 0(t0)                 # expected fault
  la    t0, s_faults
  lw    t1, 0(t0)
  li    t2, 1
  bne   t1, t2, fail
  li    t0, 0x40000               # sstatus.SUM
  csrs  sstatus, t0
  li    t0, 0x40001000
  ld    t2, 0(t0)
  li    t1, 0x5a5a5a5a
  bne   t1, t2, fail

  # MXR: an S-mode load of an execute-only page faults with MXR=0.
  li    t0, 0x80052000
  li    t1, 0x6b6b6b6b
  sd    t1, 0(t0)
  li    t0, 0x40002000
  ld    t2, 0(t0)                 # expected fault
  la    t0, s_faults
  lw    t1, 0(t0)
  li    t2, 2
  bne   t1, t2, fail
  li    t0, 0x80000               # sstatus.MXR
  csrs  sstatus, t0
  li    t0, 0x40002000
  ld    t2, 0(t0)
  li    t1, 0x6b6b6b6b
  bne   t1, t2, fail

  # Non-canonical virtual address.
  li    t0, 0x4000000000
  ld    t2, 0(t0)                 # expected fault
  la    t0, s_faults
  lw    t1, 0(t0)
  li    t2, 3
  bne   t1, t2, fail

  # TLB invalidation: remap VA 0x40003000 from PA 0x80053000 to
  # PA 0x80054000, then SFENCE.VMA and observe the new value.
  li    t0, 0x40003000
  li    t1, 0x1111
  sd    t1, 0(t0)
  li    t0, 0x80054000
  li    t1, 0x2222
  sd    t1, 0(t0)
  li    t0, L0
  li    t1, (0x80054000 >> 12) << 10
  ori   t1, t1, PTE_V | PTE_R | PTE_W
  sd    t1, 24(t0)
  sfence.vma zero, zero
  li    t0, 0x40003000
  ld    t2, 0(t0)
  li    t1, 0x2222
  bne   t1, t2, fail

  j     pass

.align 2
s_trap:
  csrr  t0, scause
  li    t1, 13
  beq   t0, t1, trap_skip
  li    t1, 15
  beq   t0, t1, trap_skip
  j     fail
trap_skip:
  la    t0, s_faults
  lw    t1, 0(t0)
  addi  t1, t1, 1
  sw    t1, 0(t0)
  csrr  t0, sepc
  addi  t0, t0, 4
  csrw  sepc, t0
  sret

pass:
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

.section .data
.align 3
s_faults:
  .word 0
