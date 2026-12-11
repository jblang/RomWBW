; z80ctrl (https://github.com/jblang/z80ctrl)
; Copyright 2018-2026 J.B. Langston
;
; Permission is hereby granted, free of charge, to any person obtaining a
; copy of this software and associated documentation files (the "Software"),
; to deal in the Software without restriction, including without limitation
; the rights to use, copy, modify, merge, publish, distribute, sublicense,
; and/or sell copies of the Software, and to permit persons to whom the
; Software is furnished to do so, subject to the following conditions:
;
; The above copyright notice and this permission notice shall be included in
; all copies or substantial portions of the Software.
;
; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
; FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
; DEALINGS IN THE SOFTWARE.

; CP/NET 1.2 SNIOS for z80ctrl unified DMA mailbox transport (port 0x07)
; Assemble with DRI RMAC and link with LINK -SNIOS[OS]=SNIOS

dmaprt	equ	07h		; unified z80ctrl DMA port
dmamag	equ	0a5h		; fixed mailbox probe value
dmamb	equ	0fef0h		; 12-byte BDOS mailbox in common memory
bdosc	equ	50h		; submit synchronous BDOS operation

	cseg

; SNIOS jump table (offsets 0000h..0017h)
	jmp	ntwkin		; +00h initialize network
	jmp	ntwkst		; +03h get network status
	jmp	cnftbl		; +06h get configuration table address
	jmp	sndmsg		; +09h send message on network
	jmp	rcvmsg		; +0Ch receive message from network
	jmp	ntwker		; +0Fh network error handler
	jmp	ntwkbt		; +12h network cold/warm boot
	jmp	ntwkdn		; +15h shut down network

; NDOS3 uses this same table layout. mkndos3.py checks it when installing the driver.
; CP/NET configuration table (offset 0018h..0044h, 45 bytes)
cfgtbl:
netsts:	db	00h		; +00h network status byte (bit 4 active)
nodeid:	db	0ffh		; +01h requester node ID
; +02h..+21h: 16 logical disk entries (2 bytes each, initialized local = 00h)
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	00h,00h		; +22h..+23h console device
	db	00h,00h		; +24h..+25h list device
	db	00h		; +26h list buffer count / temp
	db	00h,00h,0ffh	; +27h..+29h list message header prefix
	db	05h,00h,00h	; +2Ah..+2Ch FNC=5, SIZ=0, DATA=0 (cfgtbl+2Bh clear)

; NDOS list buffer at offset 0045h. The pending disk reply lives separately.
msgbuf:
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
	db	0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0


ntwkin:
	xra	a
	sta	netsts
	sta	ready
	in	dmaprt
	cpi	dmamag
	jnz	bad
	mvi	a,0ffh
	sta	dmamb
	xra	a
	sta	dmamb+7
	mvi	a,bdosc
	out	dmaprt
	lda	dmamb+7
	cpi	1
	jnz	bad
	call	reset
	rnz
	mvi	a,0feh
	sta	nodeid
	mvi	a,10h
	sta	netsts
	xra	a
	ret
bad:
	mvi	a,0ffh
	ret
ntwkst:
	lda	netsts
	mov	b,a
	ani	0fch
	sta	netsts
	mov	a,b
	ret
cnftbl:
	lxi	h,cfgtbl
	ret
; BC points to an NDOS header. SIZ counts payload bytes minus one.
sndmsg:
	push	b
	xra	a
	sta	ready
	lxi	h,5
	dad	b
	jc	fail
	; Header and first data byte fit. Check the rest of the declared payload.
	dcx	h
	mov	e,m
	mvi	d,0
	inx	h
	dad	d
	jc	fail
	mov	h,b
	mov	l,c
	mov	a,m
	ora	a
	jnz	fail
	inx	h
	mov	a,m
	ora	a
	jnz	fail
	inx	h
	mvi	m,0feh
	inx	h
	mov	a,m
	sta	reply+3
	sta	dmamb
	inx	h
	mov	a,m
	sta	reqsiz
	inx	h
	shld	payptr
	mov	a,m
	sta	dmamb+1
	sta	dmamb+2
	sta	dmamb+3
	xra	a
	sta	dmamb+4
	sta	reply+5
	sta	reply+4
	lda	reply+3
	lxi	h,table
scan:
	cmp	m
	inx	h
	jz	found
	inx	h
	inx	h
	mov	b,a
	mov	a,m
	ora	a
	mov	a,b
	jnz	scan
	jmp	sent
found:
	mov	e,m
	inx	h
	mov	d,m
	xchg
	pchl
fail:
	pop	b
	mvi	a,1
latch:
	lxi	h,netsts
	ora	m
	mov	m,a
	jmp	bad
; Extended errors use FFh and a reason byte. Ordinary EOF has no reason.
doio:
	mvi	a,1
	sta	dmamb+8	; report I/O error if the bus request times out
	lda	rovec
	sta	dmamb+10
	mvi	a,bdosc
	out	dmaprt
	lda	dmamb+8
	ora	a
	rz
	sta	reply+6
	mvi	a,0ffh
	sta	reply+5
	mvi	a,1
	sta	reply+4
	ora	a
	ret
; The returned FCB belongs to the pending reply. Writes can read the
; record in place in the NDOS request, reads go directly into the reply.
file:
	lda	reqsiz
	cpi	36
	jc	short
	lhld	payptr
	inx	h
	mov	a,m
	dcr	a
	sta	dmamb+2
	lxi	d,reply+6
	lxi	b,36
	db	0edh,0b0h	; Z80 LDIR
	lda	reply+3
	cpi	102
	jz	nodate
	cpi	42
	jz	ackfcb
	cpi	43
	jz	ackfcb
	cpi	21
	jz	wrdata
	cpi	34
	jz	wrdata
	cpi	40
	jz	wrdata
	lxi	h,reply+42
	jmp	dataok
wrdata:
	lda	reqsiz
	cpi	164
	jc	short
dataok:
	shld	dmamb+5
	lxi	h,reply+6
	shld	dmamb+3
	call	doio
	jnz	sent
	lda	dmamb+7
	sta	reply+5
	lda	reply+3
	cpi	19
	jz	sent
	cpi	23
	jz	sent
	cpi	30
	jz	sent
	cpi	20
	jz	readsz
	cpi	33
	jnz	ackfcb
readsz:
	lda	reply+5
	ora	a
	jnz	ackfcb
	mvi	a,164
	jmp	szdone
nodate:
	lxi	h,reply+6+24
	mvi	b,8
nodt1:
	mvi	m,0
	inx	h
	dcr	b
	jnz	nodt1
ackfcb:
	mvi	a,36
	jmp	szdone
search:
	lda	reqsiz
	ora	a
	jz	short
	lda	reply+3
	cpi	18
	jz	srchok
	lda	reqsiz
	cpi	37
	jc	short
srchok:
	lhld	payptr
	inx	h
	mov	a,m
	sta	dmamb+1
	inx	h
	shld	dmamb+3
	lxi	h,reply+6
	shld	dmamb+5
	call	doio
	jnz	sent
	lda	dmamb+7
	sta	reply+5
	lda	dmamb+9
	jmp	szdone
short:
	mvi	a,9
	sta	reply+6
	mvi	a,0ffh
	sta	reply+5
	mvi	a,1
	jmp	szdone
setro:
	mvi	a,14
	sta	dmamb
	call	doio
	jnz	sent
	lda	dmamb+3
	mov	b,a
	inr	b
	mvi	a,80h
robit:
	rlc
	dcr	b
	jnz	robit
	mov	b,a
	lda	rovec
	ora	b
	sta	rovec
	jmp	sent
drive:
	call	doio
	jnz	sent
	lda	dmamb+7
	sta	reply+5
	lda	dmamb
	cpi	13
	jnz	maskro
	xra	a
	jmp	savero
maskro:
	cpi	37
	jnz	sent
	lda	dmamb+3
	cma
	mov	b,a
	lda	rovec
	ana	b
savero:
	sta	rovec
	jmp	sent
vector:
	call	doio
	jnz	sent
	lda	dmamb+7
	sta	reply+5
	xra	a
	sta	reply+6
	mvi	a,1
	jmp	szdone
clock:
	lxi	h,reply+5
	shld	dmamb+5
	call	doio
	jnz	sent
	mvi	a,4
	jmp	szdone
geom:
	mvi	a,14
	sta	dmamb
	call	doio
	jnz	sent
	lda	reply+3
	cpi	101
	jz	label
	cpi	46
	jz	space
	cpi	31
	jz	dpb
	xra	a
	sta	reply+6
	lxi	h,reply+6
	lxi	d,reply+7
	lxi	b,126
	db	0edh,0b0h	; Z80 LDIR
	mvi	a,0f0h
	sta	reply+5
	mvi	a,127
	jmp	szdone
dpb:
	lxi	h,dpbval
	lxi	d,reply+5
	lxi	b,16
	db	0edh,0b0h	; Z80 LDIR
	mvi	a,15
	jmp	szdone
space:
	lxi	h,0ff00h
	shld	reply+5
	xra	a
	sta	reply+7
	mvi	a,2
	jmp	szdone
label:
	mvi	a,1
	sta	reply+5
	jmp	sent
srvstat:
	lxi	h,reply+5
	lxi	d,reply+6
	mvi	m,0
	lxi	b,22
	db	0edh,0b0h	; Z80 LDIR
	mvi	a,0ffh
	sta	reply+5
	mvi	a,1
	sta	reply+8
	mvi	a,22
szdone:
	sta	reply+4
sent:
	mvi	a,1
	sta	ready
	pop	b
	xra	a
	ret
dpbval:
	db	40h,0,6,3fh,3,0ffh,3,0ffh,3,0f0h,0,0,0,0,0,0
payptr: dw 0
reqsiz: db 0
; Known operations. Every other function receives a local success reply.
table:
	db	15
	dw	file
	db	16
	dw	file
	db	19
	dw	file
	db	20
	dw	file
	db	21
	dw	file
	db	22
	dw	file
	db	23
	dw	file
	db	30
	dw	file
	db	33
	dw	file
	db	34
	dw	file
	db	35
	dw	file
	db	36
	dw	file
	db	40
	dw	file
	db	42
	dw	file
	db	43
	dw	file
	db	102
	dw	file
	db	99
	dw	file
	db	17
	dw	search
	db	18
	dw	search
	db	13
	dw	drive
	db	14
	dw	drive
	db	28
	dw	setro
	db	37
	dw	drive
	db	39
	dw	drive
	db	48
	dw	drive
	db	98
	dw	drive
	db	24
	dw	vector
	db	29
	dw	vector
	db	27
	dw	geom
	db	31
	dw	geom
	db	46
	dw	geom
	db	101
	dw	geom
	db	105
	dw	clock
	db	71
	dw	srvstat
	db	0
rcvmsg:
	lda	ready
	ora	a
	jz	rcerr
	xra	a
	sta	ready
	push	b
	mov	d,b
	mov	e,c
	lda	reply+4
	adi	6
	mov	c,a
	mvi	b,0
	mov	h,d
	mov	l,e
	dcx	b
	dad	b
	jc	rcwrap
	inx	b
	lxi	h,reply
	db	0edh,0b0h	; Z80 LDIR
	pop	b
	xra	a
	ret
rcwrap:
	pop	b
rcerr:
	mvi	a,2
	jmp	latch
ntwker:
ntwkbt:
	xra	a
	ret
ntwkdn:
reset:
	mvi	a,0ffh
	sta	dmamb+7
	mvi	a,13
	sta	dmamb
	mvi	a,bdosc
	out	dmaprt
	lda	dmamb+7
	ora	a
	rnz
	sta	rovec
	sta	ready
	ret
rovec: db 0
ready: db 0
reply: db 1,0feh,0,0,0
	ds	165
	end
