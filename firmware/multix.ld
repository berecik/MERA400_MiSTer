/* MERA-400 for MiSTer: memory of the MULTIX processor: 16 kB, program and data together. */
ENTRY(_start)
MEMORY { ram : ORIGIN = 0, LENGTH = 0x3c00 }
SECTIONS {
	.text : { *(.start) *(.text*) *(.rodata*) *(.srodata*) } > ram
	.data : { *(.data*) *(.sdata*) } > ram
	.bss  : { . = ALIGN(4); __bss_start = .; *(.bss*) *(.sbss*) *(COMMON) . = ALIGN(4); __bss_end = .; } > ram
	/DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame) }
}
