ENTRY(entry)
SECTIONS {
  . = 0x401000;
  .text : { *(.text .text.*) }
  . = ALIGN(0x1000);
  .rdata : { *(.rodata .rodata.*) }
  . = ALIGN(0x1000);
  .data : { *(.data .data.*) }
  .bss : { *(.bss .bss.* COMMON) }
  . = ALIGN(0x1000);
  idata_base = .;
  kernel_iat = idata_base;
  shell_iat = idata_base + 104;
  ole_iat = idata_base + 128;
  user_iat = idata_base + 160;
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
