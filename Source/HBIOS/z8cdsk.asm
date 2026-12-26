;
;==================================================================================================
;   Z80CTRL NATIVE BLOCK DISK DRIVER
;==================================================================================================
;
#IFDEF Z8C_CTRL_SEL
Z8C_DSK_SEL	.EQU	Z8C_CTRL_SEL
#ELSE
Z8C_DSK_SEL	.EQU	$05
#ENDIF
Z8C_DSK_DAT	.EQU	Z8C_DSK_SEL + 1
Z8C_DSK_READ	.EQU	$20		; READ BLOCK (20H..26H)
Z8C_DSK_WRITE	.EQU	$28		; WRITE BLOCK (28H..2EH)
Z8C_DSK_DEVCNT	.EQU	7
Z8C_DSK_FLAGS	.EQU	16		; SYSINFO DISK FLAGS
Z8C_DSK_DDBSIZ	.EQU	17
;
	DEVECHO	"Z8CDSK: IO="
	DEVECHO	Z8C_DSK_SEL
	DEVECHO	"\n"
;
;--------------------------------------------------------------------------------------------------
;   HBIOS MODULE HEADER
;--------------------------------------------------------------------------------------------------
;
ORG_Z8CDSK	.EQU	$
;
	.DW	SIZ_Z8CDSK		; MODULE SIZE
	.DW	Z8CDSK_INITPHASE	; ADR OF INIT PHASE HANDLER
	.DB	01H			; MODULE INFO BYTE
;
Z8CDSK_INITPHASE:
	CP	HB_PHASE_INIT
	JP	Z,Z8CDSK_INIT
	RET
;
; DEVICE DATA BLOCK TABLE (FILLED FROM SYSINFO BY Z8C_DISCOVER)
;
Z8CDSK_DDBTBL:
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,0,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,1,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,2,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,3,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,4,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,5,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
	.DW	Z8CDSK_FNTBL
	.DB	'D',$FF,6,ERR_NOTRDY
	.DW	Z8CDSK_STR_TAG
	.DW	0,0,0,0
	.DB	0
#IF ($ - Z8CDSK_DDBTBL) != (Z8C_DSK_DEVCNT * Z8C_DSK_DDBSIZ)
	.ECHO	"*** INVALID Z8CDSK DDB TABLE ***\n"
	!!!
#ENDIF
;
;--------------------------------------------------------------------------------------------------
;   INITIALIZATION
;--------------------------------------------------------------------------------------------------
;
Z8CDSK_INIT:
	LD	A,(Z8C_FEATURES)
	BIT	3,A
	RET	Z
	LD	IY,Z8CDSK_DDBTBL
	LD	B,Z8C_DSK_DEVCNT
Z8CDSK_INIT1:
	PUSH	BC
	CALL	Z8CDSK_INIT2
	POP	BC
	LD	DE,Z8C_DSK_DDBSIZ
	ADD	IY,DE
	DJNZ	Z8CDSK_INIT1
	XOR	A
	RET
;
Z8CDSK_INIT2:
	BIT	0,(IY+Z8C_DSK_FLAGS)
	RET	Z
	CALL	DRV_PRTTAG_NL
	LD	A,Z8C_DSK_SEL
	CALL	DRV_PRTIO
	PUSH	IY
	POP	DE
	CALL	DIO_ADDENT
	LD	(IY+DDB_UNIT),A
	XOR	A
	LD	(IY+DDB_STATUS),A
	BIT	1,(IY+Z8C_DSK_FLAGS)
	JR	Z,Z8CDSK_PRTCAP
	PRTS(" READ ONLY$")
Z8CDSK_PRTCAP:
	PRTS(" BLOCKS=0x$")
	LD	A,DDB_DSKCAP
	CALL	LDHLIYA
	CALL	LD32
	CALL	PRTHEX32
	PRTS(" SIZE=$")
	LD	B,11
	CALL	SRL32
	CALL	PRTDEC32
	PRTS("MB$")
	XOR	A
	RET
;
;--------------------------------------------------------------------------------------------------
;   DRIVER FUNCTION TABLE
;--------------------------------------------------------------------------------------------------
;
Z8CDSK_FNTBL:
	.DW	Z8CDSK_STATUS
	.DW	Z8CDSK_RESET
	.DW	HB_DSKSEEKLBA
	.DW	Z8CDSK_READ
	.DW	Z8CDSK_WRITE
	.DW	Z8CDSK_NOTIMPL
	.DW	Z8CDSK_NOTIMPL
	.DW	Z8CDSK_DEVICE
	.DW	Z8CDSK_MEDIA
	.DW	Z8CDSK_NOTIMPL
	.DW	HB_DSKCAP
	.DW	HB_DSKGEOMLBA
#IF (($ - Z8CDSK_FNTBL) != (DIO_FNCNT * 2))
	.ECHO	"*** INVALID Z8CDSK FUNCTION TABLE ***\n"
	!!!
#ENDIF
;
Z8CDSK_NOTIMPL:
	SYSCHKERR(ERR_NOTIMPL)
	RET
;
Z8CDSK_STATUS:
	LD	A,(IY+DDB_STATUS)
	OR	A
	RET
;
Z8CDSK_RESET:
	XOR	A
	LD	(IY+DDB_STATUS),A
	RET
;
Z8CDSK_DEVICE:
	LD	D,DIODEV_HDSK
	LD	E,(IY+DDB_DEVNUM)
	LD	C,%00110000
	LD	A,(IY+Z8C_DSK_FLAGS)
	AND	2			; H BIT 1 REPORTS WRITE PROTECTION
	LD	H,A
	LD	L,Z8C_DSK_SEL
	XOR	A
	RET
;
Z8CDSK_MEDIA:
	BIT	0,E
	LD	D,0
	JR	Z,Z8CDSK_MEDIA_Z
	XOR	A
	LD	(IY+DDB_STATUS),A
	LD	D,1
Z8CDSK_MEDIA_Z:
	LD	A,(IY+DDB_STATUS)
	OR	A
	LD	E,MID_HD
	RET	Z
	LD	E,MID_NONE
	RET
;
Z8CDSK_READ:
	CALL	HB_DSKREAD
	LD	E,Z8C_DSK_READ
	JR	Z8CDSK_IO
;
Z8CDSK_WRITE:
	CALL	HB_DSKWRITE
	LD	E,Z8C_DSK_WRITE
;
; ISSUE BLOCK REQUEST: E = BASE OPCODE, HL = DMA BUFFER
;
Z8CDSK_IO:
	LD	A,(IY+DDB_DSKADR+3)
	AND	$7F
	JR	NZ,Z8CDSK_RANGE		; LBA EXCEEDS 24 BITS
	LD	A,(IY+DDB_DEVNUM)
	ADD	A,E
	OUT	(Z8C_DSK_SEL),A
	LD	A,(IY+DDB_DSKADR+0)
	OUT	(Z8C_DSK_DAT),A
	LD	A,(IY+DDB_DSKADR+1)
	OUT	(Z8C_DSK_DAT),A
	LD	A,(IY+DDB_DSKADR+2)
	OUT	(Z8C_DSK_DAT),A
	LD	A,L
	OUT	(Z8C_DSK_DAT),A
	LD	A,H
	OUT	(Z8C_DSK_DAT),A
	IN	A,(Z8C_DSK_DAT)
	OR	A
	JR	NZ,Z8CDSK_ERR
	CALL	HB_DSKINCLBA
	XOR	A
	RET
Z8CDSK_ERR:
	CP	2
	JR	Z,Z8CDSK_RANGE
	CP	3
	JR	Z,Z8CDSK_RO
	LD	A,ERR_IO
	LD	(IY+DDB_STATUS),A
	OR	A
	RET
Z8CDSK_RANGE:
	LD	A,ERR_RANGE
	OR	A
	RET
Z8CDSK_RO:
	LD	A,ERR_READONLY
	OR	A
	RET
;
Z8CDSK_STR_TAG	.DB	"Z8CDSK",0
;
;--------------------------------------------------------------------------------------------------
;   HBIOS MODULE TRAILER
;--------------------------------------------------------------------------------------------------
;
END_Z8CDSK	.EQU	$
SIZ_Z8CDSK	.EQU	END_Z8CDSK - ORG_Z8CDSK
;
	MEMECHO	"Z8CDSK occupies "
	MEMECHO	SIZ_Z8CDSK
	MEMECHO	" bytes.\n"
