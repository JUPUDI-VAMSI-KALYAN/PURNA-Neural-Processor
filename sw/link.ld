OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY { 
  BRAM (rwx) : ORIGIN = 0x00000000, LENGTH = 256K
}
SECTIONS {
  .text : { *(.text*) } > BRAM
  .data : { *(.data*) } > BRAM
  .bss  : { *(.bss*)  } > BRAM
  _stack_top = ORIGIN(BRAM) + LENGTH(BRAM);
}
