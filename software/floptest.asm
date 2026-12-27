; floptest.asm: writes to floppy 0 and reads it back. For the MERA-400 core. License: GPL-2.0 or later.
;
; The write and read part is the test flop8-poll-write-positioned of the em400 emulator
; (https://github.com/jakubfi/em400, Jakub Filipowicz), changed to channel 15 and to drive 0 only.
; Two bytes go to the first and the last sector of tracks 0 and 76; each is read back and compared. The rest of a written sector becomes zeros.
; Prints "FLOPPY WRITE OK" on the operator terminal (15:4), or stops in HLT with the place of the failure.
; Needs an image in Floppy 0: IT IS CHANGED. Build: make -C software

	.cpu	mera400

	.include cpu.inc
	.include io.inc

	uj	start

	.const	FLOP_CHAN 15
	.const	FLOP_DEV 2
	.const	FLOP FLOP_CHAN\IO_CHAN | FLOP_DEV\IO_DEV
	.const	TERM	15\IO_CHAN | 4\IO_DEV

	.org	OS_START

	.include prng.inc

; ------------------------------------------------------------------------
; putc: send the character in r1
putc:	.res	1
.again:	ou	r1, TERM | KZ_CMD_DEV_WRITE
	.word	.fail, .again, .done, .fail
.done:	uj	[putc]
.fail:	hlt	040
	ujs	.fail

; ------------------------------------------------------------------------
write_positions:
	;	physical sector address		generated random
	.word	0\1 | 0\2 | 0\3 |  0\10 | 1,	0
	.word	0\1 | 0\2 | 0\3 |  0\10 | 26,	0
	.word	0\1 | 0\2 | 0\3 | 76\10 | 1,	0
	.word	0\1 | 0\2 | 0\3 | 76\10 | 26,	0


	.word	0

; ------------------------------------------------------------------------
detach:
	.res	1
.retry:
	ou	r2, FLOP | KZ_CMD_DEV_DETACH
	.word	.no, .en, .ok, .pe
.no:	hlt	45
.en:	ujs	.retry
.pe:	hlt	47
.ok:
	uj	[detach]

; ------------------------------------------------------------------------
; check if writes work
positioned_write:
	.res	1

	lw	r6, write_positions

.loop:
	lj	detach
.write_pos:
	; position head
	lw	r2, [r6]
	ou	r2, FLOP | KZ_CMD_CTL1
	.word	.now1, .enw1, .okw1, .pew1
.now1:	hlt	044
.enw1:	ujs	.write_pos
.pew1:	hlt	045
.okw1:
	; write byte 1
	lw	r2, [r6+1]
	zlb	r2
	ou	r2, FLOP | KZ_CMD_DEV_WRITE
	.word	.now2, .enw2, .okw2, .pew2
.now2:	hlt	046
.enw2:	ujs	.okw1
.pew2:	hlt	047
.okw2:
	; write byte 2
	lw	r2, [r6+1]
	shc	r2, 8
	zlb	r2
	ou	r2, FLOP | KZ_CMD_DEV_WRITE
	.word	.now3, .enw3, .okw3, .pew3
.now3:	hlt	050
.enw3:	ujs	.okw2
.pew3:	hlt	051
.okw3:
	lj	detach
	; position head
	lw	r2, [r6]
	ou	r2, FLOP | KZ_CMD_CTL4
	.word	.nor1, .enr1, .okr1, .per1
.nor1:	hlt	052
.enr1:	ujs	.okw3
.per1:	hlt	053
.okr1:
	; read byte 1
	in	r2, FLOP | KZ_CMD_DEV_READ
	.word	.nor2, .enr2, .okr2, .per2
.nor2:	hlt	054
.enr2:	ujs	.okr1
.per2:	hlt	055
.okr2:
	lw	r3, [r6+1]
	zlb	r3
	cw	r3, r2
	jes	.read2
	hlt	056

.read2:
	; read byte 2
	in	r2, FLOP | KZ_CMD_DEV_READ
	.word	.nor3, .enr3, .okr3, .per3
.nor3:	hlt	057
.enr3:	ujs	.okr2
.per3:	hlt	060
.okr3:
	lw	r3, [r6+1]
	shc	r3, 8
	zlb	r3
	cw	r3, r2
	jes	.loop_over
	hlt	061

.loop_over:
	awt	r6, 2
	lwt	r7, 0
	cw	r7, [r6]
	jes	.end
	uj	.loop

.end:
	uj	[positioned_write]

; ------------------------------------------------------------------------
gen_randoms:
	.res	1

	lw	r6, write_positions
.loop:

	lj	urand
	rw	r1, r6+1

	awt	r6, 2
	lwt	r7, 0
	cw	r7, [r6]
	jes	.end
	ujs	.loop

.end:
	uj	[gen_randoms]

; ------------------------------------------------------------------------
start:
	lj	gen_randoms
	lj	positioned_write

	lw	r6, ok
.loop:	lw	r1, [r6]
	cwt	r1, 0
	jes	.end
	lj	putc
	awt	r6, 1
	ujs	.loop
.end:	hlt	077
	ujs	.end

ok:	.word	'\r', '\n', 'F', 'L', 'O', 'P', 'P', 'Y', ' ', 'W', 'R', 'I', 'T', 'E', ' ', 'O', 'K', '\r', '\n', 0
