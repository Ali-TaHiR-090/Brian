# M2 S-mode privilege/delegation test.
# - SBI BASE probe from S-mode
# - S-mode read of mstatus must trap (delegated illegal instruction)
# - U-mode ecall must be delegated to the S-mode handler
.option norvc
.section .text.payload
.globl payload_entry

payload_entry:
  li    sp, 0x80020000
  la    t0, s_trap
  csrw  stvec, t0

  # SBI BASE probe.
  li    a7, 0x10
  li    a6, 0
  ecall
  li    t0, 2
  bne   a0, t0, s_fail

  la    t0, s_priv_trap
  sw    zero, 0(t0)
  la    t0, s_u_trap
  sw    zero, 0(t0)

  # This must raise illegal-instruction and be delegated to S.
priv_csr:
  csrr  t0, mstatus

  la    t0, s_priv_trap
  lw    t1, 0(t0)
  li    t2, 1
  bne   t1, t2, s_fail

  # Enter U-mode.
  la    t0, u_entry
  csrw  sepc, t0
  li    t0, 0x100
  csrc  sstatus, t0
  sret

u_entry:
  la    t0, s_u_trap
  li    t1, 1
  sw    t1, 0(t0)
u_ecall:
  ecall
  j     s_fail

# ---------------------------------------------------------------
# S-mode trap handler.
# ---------------------------------------------------------------
.align 2
s_trap:
  csrr  t0, scause
  li    t1, 2
  beq   t0, t1, s_illegal
  li    t1, 8
  beq   t0, t1, s_user_ecall
  j     s_fail

s_illegal:
  csrr  t0, sepc
  la    t1, priv_csr
  bne   t0, t1, s_fail
  la    t0, s_priv_trap
  li    t1, 1
  sw    t1, 0(t0)
  csrr  t0, sepc
  addi  t0, t0, 4
  csrw  sepc, t0
  sret

s_user_ecall:
  csrr  t0, sepc
  la    t1, u_ecall
  bne   t0, t1, s_fail
  la    t0, s_u_trap
  lw    t1, 0(t0)
  li    t2, 1
  bne   t1, t2, s_fail
  csrr  t0, sstatus
  andi  t0, t0, 0x100
  bnez  t0, s_fail
  j     s_pass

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
s_priv_trap:
  .word 0
s_u_trap:
  .word 0
