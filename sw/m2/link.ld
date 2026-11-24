OUTPUT_ARCH("riscv")
ENTRY(_start)

SECTIONS
{
  . = 0x80000000;
  .text : { *(.text.fw) *(.text) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }

  . = 0x80010000;
  .payload : { *(.text.payload) *(.payload) }

  .bss : { *(.bss*) *(COMMON) }
}
