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
dmamb	equ	0fef0h		; common RAM mailbox, packet pointer at +0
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

; Initialize the requester and return 00h for success or FFh for failure.
ntwkin:
	in	dmaprt
	sta	dmasig		; Save the probe result for subsequent sends and receives
	cpi	dmamag
	jnz	initerr
	mvi	a,0ffh
	sta	nodeid		; Ask the server to assign the requester a node ID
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
	call	rcvmsg		; Receive the reply over the original request buffer
	ora	a
	rnz
	lda	msgbuf+1	; assigned client ID from response DID
	sta	nodeid
	mvi	a,10h		; bit 4 = network active
	sta	netsts
	xra	a
	sta	cfgtbl+2bh	; Clear the list message length for the new session
	ret
initerr:
	mvi	a,0ffh
	ret

; Return status in A. Reading acknowledges the send and receive error bits.
ntwkst:
	lda	netsts
	mov	b,a
	ani	0fch		; clear transient error bits 0-1
	sta	netsts
	mov	a,b		; Return the status as it stood before acknowledgment
	ret

; Return HL pointing to the live configuration and drive mapping table.
cnftbl:
	lxi	h,cfgtbl
	ret

; Send the packet at BC. Preserve BC so the caller can reuse the buffer.
sndmsg:
	push	b
	lda	nodeid
	inx	b
	inx	b
	stax	b		; stamp MSG.SID = nodeid
	pop	b		; Recover the start of the header for DMA
	lda	dmasig
	cpi	dmamag
	jnz	snderr
	mvi	a,dmasnd
	call	dmaexec
	xra	a
	ret
snderr:
	lda	netsts
	ori	01h		; Latch a send error until the next status call
	sta	netsts
	call	ntwker
	mvi	a,0ffh
	ret

; Receive into the buffer at BC. Return FFh if DMA supplies no packet.
rcvmsg:
	mvi	a,0ffh
	stax	b		; sentinel: unchanged if server had no reply
	lda	dmasig
	cpi	dmamag
	jnz	rcverr
	mvi	a,dmarcv
	call	dmaexec
	ldax	b		; FMT is the first byte overwritten by a reply
	cpi	0ffh
	jz	rcverr
	xra	a
	ret
rcverr:
	lda	netsts
	ori	02h		; Latch a receive error until the next status call
	sta	netsts
	call	ntwker
	mvi	a,0ffh
	ret

; A = opcode, BC = packet address. Both z80ctrl ROMs run in polled
; mode (INTMODE=0), so there is no interrupt handler using this mailbox.
dmaexec:
	db	0edh,043h	; LD (dmamb),BC
	dw	dmamb
	out	dmaprt		; The AVR transfers the packet before OUT returns
	ret

; The caller receives the error in A. This hook has no local recovery.
ntwker:
	ret

; Cold and warm boot need no transport setup. Return success to NDOS.
ntwkbt:
	xra	a
	ret

; Send the shutdown request. The server releases the session without a reply.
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
	xra	a		; Return success without issuing a receive
	ret

dmasig:	db	00h		; initial probe value, set by ntwkin

	end
