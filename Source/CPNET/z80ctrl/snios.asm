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
dmamag	equ	05ah		; magic reset value from port 0x07
dmasnd	equ	0c0h		; CPNET_DMA_SEND command
dmarcv	equ	0c1h		; CPNET_DMA_RECV command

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

; 128-byte scratch message buffer at offset 0045h (used by ntwkin/ntwkdn)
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
	in	dmaprt
	cpi	dmamag
	jnz	initerr
	mvi	a,0ffh
	sta	nodeid
	xra	a
	sta	netsts
	lxi	h,msgbuf
	mvi	m,00h		; FMT = request
	inx	h
	mvi	m,00h		; DID = server 00h
	inx	h
	mvi	m,0ffh		; SID = default client
	inx	h
	mvi	m,0ffh		; FNC = NTWKIN
	inx	h
	mvi	m,00h		; SIZ = 0 (1 payload byte)
	inx	h
	mvi	m,00h		; MSG[0] = 0
	lxi	b,msgbuf
	call	sndmsg
	ora	a
	rnz
	lxi	b,msgbuf
	call	rcvmsg
	ora	a
	rnz
	lda	msgbuf+1	; assigned client ID from response DID
	sta	nodeid
	mvi	a,10h		; bit 4 = network active
	sta	netsts
	xra	a
	sta	cfgtbl+2bh
	ret
initerr:
	mvi	a,0ffh
	ret

ntwkst:
	lda	netsts
	mov	b,a
	ani	0fch		; clear transient error bits 0-1
	sta	netsts
	mov	a,b
	ret

cnftbl:
	lxi	h,cfgtbl
	ret

sndmsg:
	push	b
	lda	nodeid
	inx	b
	inx	b
	stax	b		; stamp MSG.SID = nodeid
	pop	b
	in	dmaprt
	cpi	dmamag
	jnz	snderr
	mov	a,c
	out	dmaprt		; DMA addr low
	mov	a,b
	out	dmaprt		; DMA addr high
	mvi	a,dmasnd	; CPNET_DMA_SEND
	out	dmaprt
	xra	a
	ret
snderr:
	lda	netsts
	ori	01h
	sta	netsts
	call	ntwker
	mvi	a,0ffh
	ret

rcvmsg:
	mvi	a,0ffh
	stax	b		; sentinel: unchanged if server had no reply
	in	dmaprt
	cpi	dmamag
	jnz	rcverr
	mov	a,c
	out	dmaprt		; DMA addr low
	mov	a,b
	out	dmaprt		; DMA addr high
	mvi	a,dmarcv	; CPNET_DMA_RECV
	out	dmaprt
	ldax	b
	cpi	0ffh
	jz	rcverr
	xra	a
	ret
rcverr:
	lda	netsts
	ori	02h
	sta	netsts
	call	ntwker
	mvi	a,0ffh
	ret

ntwker:
	ret

ntwkbt:
	xra	a
	ret

ntwkdn:
	lxi	h,msgbuf
	mvi	m,00h		; FMT = request
	inx	h
	mvi	m,00h		; DID = server 00h
	inx	h
	lda	nodeid
	mov	m,a		; SID = nodeid
	inx	h
	mvi	m,0feh		; FNC = NTWKDN
	inx	h
	mvi	m,00h		; SIZ = 0
	inx	h
	mvi	m,00h		; MSG[0] = 0
	lxi	b,msgbuf
	call	sndmsg
	xra	a
	ret

	end
