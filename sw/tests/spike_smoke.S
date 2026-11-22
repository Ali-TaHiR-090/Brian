# Toolchain/Spike smoke only. Not a CPU test and not part of M1.
# Write a nonzero value to the HTIF tohost symbol so Spike exits cleanly.
.section .text
.globl _start
_start:
  la t0, tohost
  li t1, 1
  sd t1, 0(t0)
1:
  j 1b

.section .tohost, "aw", @progbits
.align 3
.globl tohost
tohost:
  .dword 0

.section .fromhost, "aw", @progbits
.align 3
.globl fromhost
fromhost:
  .dword 0
