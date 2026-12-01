# M5 recovery soak: branch-dense loop with calls, stores, loads, and two
# independently accumulated checksums. The branchy path is reconstructed by
# the straight-line path; any lost or mis-restored register fails the run.
.option norvc
.section .text
.globl _start
_start:
  lui s4, 0x10000          # UART
  la s5, buf               # 512-byte scratch buffer
  li s3, 20000             # iterations
  li s0, 0                 # straight-line checksum
  li s1, 0                 # branchy checksum
  li s2, 0                 # call count
  mv t1, s3

loop:
  andi t3, t1, 7
  addi t3, t3, 5
  add s0, s0, t3

  li t4, 5
  andi t5, t1, 7
  beqz t5, add_done
add_loop:
  addi t4, t4, 1
  addi t5, t5, -1
  bnez t5, add_loop
add_done:
  add s1, s1, t4
  bne t3, t4, fail

  andi t5, t1, 63
  slli t5, t5, 3
  add t6, s5, t5
  sd s1, 0(t6)
  ld a0, 0(t6)
  bne a0, s1, fail

  jal ra, sub
  addi t1, t1, -1
  bnez t1, loop

  bne s0, s1, fail
  bne s2, s3, fail

  la a1, pass_msg
  jal ra, puts
  lui t0, 0x100
  li t1, 0x5555
  sw t1, 0(t0)
1:
  j 1b

fail:
  la a1, fail_msg
  jal ra, puts
  lui t0, 0x100
  li t1, 0x3333
  sw t1, 0(t0)
2:
  j 2b

sub:
  addi s2, s2, 1
  andi a3, t1, 3
  beqz a3, 3f
  addi a4, a3, 0
4:
  addi a4, a4, -1
  bnez a4, 4b
3:
  ret

puts:
  lbu a2, 0(a1)
  beqz a2, 5f
  sb a2, 0(s4)
  addi a1, a1, 1
  j puts
5:
  ret

.section .rodata
pass_msg:
  .asciz "SOAK PASS\n"
fail_msg:
  .asciz "SOAK FAIL\n"

.section .bss
.align 3
buf:
  .space 512
