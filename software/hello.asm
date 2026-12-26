; hello.asm: a first program for the MERA-400 core. License: GPL-2.0 or later.
;
; Prints a greeting on the operator terminal (character channel 15, device 4),
; then echoes what is typed. No interrupts: the terminal is polled.
; Build: emas -O raw -o hello.bin hello.asm     Load: OSD menu, "Load program".

	.cpu	mera400

	.include cpu.inc
	.include io.inc

	.const	TERM	15\IO_CHAN | 4\IO_DEV

	uj	start

	.org	OS_START

; ------------------------------------------------------------------------
; putc: send the character in r1
putc:	.res	1
.again:	ou	r1, TERM | KZ_CMD_DEV_WRITE
	.word	.fail, .again, .done, .fail	; no answer, busy, done, parity error
.done:	uj	[putc]
.fail:	hlt	040
	ujs	.fail

; ------------------------------------------------------------------------
; getc: wait for a character, return it in r1
getc:	.res	1
.again:	in	r1, TERM | KZ_CMD_DEV_READ
	.word	.fail, .again, .done, .fail
.done:	uj	[getc]
.fail:	hlt	041
	ujs	.fail

; ------------------------------------------------------------------------
; puts: print the 0-terminated string whose word address is in r2
puts:	.res	1
	slz	r2			; byte address
.loop:	lb	r1, r2
	zlb	r1
	cwt	r1, 0
	jes	.done
	lj	putc
	awt	r2, 1
	ujs	.loop
.done:	uj	[puts]

; ------------------------------------------------------------------------
start:	lw	r2, hello
	lj	puts
prompt:	lw	r2, ready
	lj	puts
echo:	lj	getc
	cwt	r1, '\r'
	jes	prompt
	lj	putc
	ujs	echo

hello:	.asciiz	"\r\nMERA-400 for MiSTer FPGA\r\nCPU: mera400f by Jakub Filipowicz\r\n"
ready:	.asciiz	"\r\n> "
