# M1 bare-metal hello. Boot ROM jumps here at 0x80000000.
# UART0 THR = 0x10000000. Test finisher = 0x00100000.
.option norvc
.section .text
.globl _start
_start:
  lui t0, 0x10000
  li  t1, 'B'
  sb  t1, 0(t0)
  li  t1, 'r'
  sb  t1, 0(t0)
  li  t1, 'i'
  sb  t1, 0(t0)
  li  t1, 'a'
  sb  t1, 0(t0)
  li  t1, 'n'
  sb  t1, 0(t0)
  li  t1, ' '
  sb  t1, 0(t0)
  li  t1, 'M'
  sb  t1, 0(t0)
  li  t1, '1'
  sb  t1, 0(t0)
  li  t1, ' '
  sb  t1, 0(t0)
  li  t1, 'h'
  sb  t1, 0(t0)
  li  t1, 'e'
  sb  t1, 0(t0)
  li  t1, 'l'
  sb  t1, 0(t0)
  li  t1, 'l'
  sb  t1, 0(t0)
  li  t1, 'o'
  sb  t1, 0(t0)
  li  t1, '\n'
  sb  t1, 0(t0)

  lui t0, 0x100          # 0x00100000 finisher
  li  t1, 0x5555
  sw  t1, 0(t0)
1:
  j 1b
