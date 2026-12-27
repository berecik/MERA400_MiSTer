; awptest.asm: one use of every instruction of the arithmetic unit (AWP), for a check on real hardware.
; License: GPL-2.0 or later.
;
; Prints the name of each instruction before it runs and "ok" or "BAD" after it, on the operator
; terminal (character channel 15, device 4). A name with nothing after it: the instruction did not
; finish. Ends with "AWP TEST END" and HLT 077.
; Build: emas -O raw -o awptest.bin awptest.asm     Load: OSD menu, "Load program".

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
start:
	lw	r2, n0
	lj	puts
	lw	r2, 3
	mw	five
	cw	r1, [q15]
	jn	bad0
	cw	r2, [q15+1]
	jn	bad0
	lw	r2, ok
	lj	puts
	ujs	next0
bad0:	lw	r2, bad
	lj	puts
next0:
	lw	r2, n1
	lj	puts
	ld	q15
	dw	three
	cwt	r2, 5
	jn	bad1
	lw	r2, ok
	lj	puts
	ujs	next1
bad1:	lw	r2, bad
	lj	puts
next1:
	lw	r2, n2
	lj	puts
	ld	d100000
	ad	d23
	cw	r1, [q100023]
	jn	bad2
	cw	r2, [q100023+1]
	jn	bad2
	lw	r2, ok
	lj	puts
	ujs	next2
bad2:	lw	r2, bad
	lj	puts
next2:
	lw	r2, n3
	lj	puts
	ld	q100023
	sd	d23
	cw	r1, [d100000]
	jn	bad3
	cw	r2, [d100000+1]
	jn	bad3
	lw	r2, ok
	lj	puts
	ujs	next3
bad3:	lw	r2, bad
	lj	puts
next3:
	lw	r2, n4
	lj	puts
	lf	unnorm
	nrf
	cw	r1, [f2]
	jn	bad4
	cw	r2, [f2+1]
	jn	bad4
	cw	r3, [f2+2]
	jn	bad4
	lw	r2, ok
	lj	puts
	ujs	next4
bad4:	lw	r2, bad
	lj	puts
next4:
	lw	r2, n5
	lj	puts
	lf	f1
	af	f2
	cw	r1, [f3]
	jn	bad5
	cw	r2, [f3+1]
	jn	bad5
	cw	r3, [f3+2]
	jn	bad5
	lw	r2, ok
	lj	puts
	ujs	next5
bad5:	lw	r2, bad
	lj	puts
next5:
	lw	r2, n6
	lj	puts
	lf	f3
	sf	f2
	cw	r1, [f1]
	jn	bad6
	cw	r2, [f1+1]
	jn	bad6
	cw	r3, [f1+2]
	jn	bad6
	lw	r2, ok
	lj	puts
	ujs	next6
bad6:	lw	r2, bad
	lj	puts
next6:
	lw	r2, n7
	lj	puts
	lf	f2
	mf	f3
	cw	r1, [f6]
	jn	bad7
	cw	r2, [f6+1]
	jn	bad7
	cw	r3, [f6+2]
	jn	bad7
	lw	r2, ok
	lj	puts
	ujs	next7
bad7:	lw	r2, bad
	lj	puts
next7:
	lw	r2, n8
	lj	puts
	lf	f6
	df	f2
	cw	r1, [f3]
	jn	bad8
	cw	r2, [f3+1]
	jn	bad8
	cw	r3, [f3+2]
	jn	bad8
	lw	r2, ok
	lj	puts
	ujs	next8
bad8:	lw	r2, bad
	lj	puts
next8:
	lw	r2, n9
	lj	puts
	lf	f10
	af	f025
	cw	r1, [f1025]
	jn	bad9
	cw	r2, [f1025+1]
	jn	bad9
	cw	r3, [f1025+2]
	jn	bad9
	lw	r2, ok
	lj	puts
	ujs	next9
bad9:	lw	r2, bad
	lj	puts
next9:
	lw	r2, n10
	lj	puts
	lf	f1
	df	f3
	cw	r1, [fthird]
	jn	bad10
	cw	r2, [fthird+1]
	jn	bad10
	cw	r3, [fthird+2]
	jn	bad10
	lw	r2, ok
	lj	puts
	ujs	next10
bad10:	lw	r2, bad
	lj	puts
next10:
; six AWP instructions one right after another (the second one of such a pair used to hang the CPU)
	lw	r2, nchain
	lj	puts
	lf	f2
	mf	f10
	af	f2
	sf	f2
	df	f10
	nrf
	cw	r1, [f2]
	jn	badc
	cw	r2, [f2+1]
	jn	badc
	cw	r3, [f2+2]
	jn	badc
	lw	r2, ok
	lj	puts
	ujs	nextc
badc:	lw	r2, bad
	lj	puts
nextc:
	lw	r2, done
	lj	puts
end:	hlt	077
	ujs	end

five:	.word	5
three:	.word	3
q15:	.dword	15
d100000: .dword	100000
d23:	.dword	23
q100023: .dword	100023
unnorm:	.word	0x1000, 0, 4		; 2.0, not normalized: mantissa 0.125, exponent 4
f1:	.float	1
f2:	.float	2
f3:	.float	3
f6:	.float	6
f10:	.float	10
f025:	.float	0.25
f1025:	.float	10.25
fthird:	.float	0.3333333333333333
ok:	.asciiz	" ok\r\n"
bad:	.asciiz	" BAD\r\n"
done:	.asciiz	"AWP TEST END\r\n"
nchain:	.asciiz	"CHAIN"
n0:	.asciiz	"MW"
n1:	.asciiz	"DW"
n2:	.asciiz	"AD"
n3:	.asciiz	"SD"
n4:	.asciiz	"NRF"
n5:	.asciiz	"AF"
n6:	.asciiz	"SF"
n7:	.asciiz	"MF"
n8:	.asciiz	"DF"
n9:	.asciiz	"AF2"
n10:	.asciiz	"DF3"
