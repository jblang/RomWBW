;
;==================================================================================================
;   Z80CTRL VIRTUAL UART1 DRIVER WITH DYNAMIC BAUD VIA PORT 0x07
;==================================================================================================
;
	DEVECHO	"Z8CSER: IO="
	DEVECHO	Z8CSERSTATUS
	DEVECHO	"\n"
;
;--------------------------------------------------------------------------------------------------
;   HBIOS MODULE HEADER
;--------------------------------------------------------------------------------------------------
;
ORG_Z8CSER	.EQU	$
;
	.DW	SIZ_Z8CSER		; MODULE SIZE
	.DW	Z8CSER_INITPHASE	; ADR OF INIT PHASE HANDLER
;
Z8CSER_INITPHASE:
	CP	HB_PHASE_PREINIT	; PREINIT PHASE?
	JP	Z,Z8CSER_PREINIT	; DO PREINIT
	CP	HB_PHASE_INIT		; INIT PHASE?
	JP	Z,Z8CSER_INIT		; DO INIT
	RET				; DONE
;
;=============================================================================
; INITIALIZATION
;=============================================================================
;
Z8CSER_PREINIT:
	XOR	A
	LD	(Z8CSER_PRESENT),A
	CALL	Z8CSER_DETECT
	RET	NZ
	OR	$FF
	LD	(Z8CSER_PRESENT),A
;
	LD	HL,Z8CSERCFG
	LD	(Z8CSER_CFG),HL
;
	LD	IY,Z8CSER_DDB
	LD	DE,Z8CSER_DDB
	CALL	CIO_ADDENT
	LD	(IY+DDB_UNIT),A
;
	XOR	A
	RET
;
Z8CSER_INIT:
	LD	A,(Z8CSER_PRESENT)
	OR	A
	RET	Z
;
	CALL	NEWLINE
	PRTS("Z8CSER: IO=0x$")
	LD	A,Z8CSERSTATUS
	CALL	PRTHEXBYTE
	PRTS(" MODE=$")
	LD	DE,(Z8CSER_CFG)
	CALL	PS_PRTSC0
;
	LD	DE,-1
	CALL	Z8CSER_INITDEV
;
	XOR	A
	RET
;
;=============================================================================
; DRIVER FUNCTION TABLE
;=============================================================================
;
Z8CSER_FNTBL:
	.DW	Z8CSER_IN
	.DW	Z8CSER_OUT
	.DW	Z8CSER_IST
	.DW	Z8CSER_OST
	.DW	Z8CSER_INITDEV
	.DW	Z8CSER_QUERY
	.DW	Z8CSER_DEVICE
	.DW	CIO_BLKIN
	.DW	CIO_BLKOUT
#IF (($ - Z8CSER_FNTBL) != (CIO_FNCNT * 2))
	.ECHO	"*** INVALID Z8CSER FUNCTION TABLE ***\n"
	!!!
#ENDIF
;
Z8CSER_DDB:
	.DW	Z8CSER_FNTBL
	.DB	'C'
	.DB	$FF
	.DB	0
	.DB	ERR_NONE
	.DW	Z8CSER_STR_TAG
;
Z8CSER_STR_TAG	.TEXT	"Z8CSER$"
;
;=============================================================================
; CHARACTER I/O FUNCTIONS
;=============================================================================
;
Z8CSER_IN:
	CALL	Z8CSER_IST
	JR	Z,Z8CSER_IN
	IN	A,(Z8CSERDATA)
	LD	E,A
	RET
;
Z8CSER_IST:
	IN	A,(Z8CSERSTATUS)
	AND	%00000001
	JP	Z,CIO_IDLE
	LD	A,1
	RET
;
Z8CSER_OUT:
	CALL	Z8CSER_OST
	JR	Z,Z8CSER_OUT
	LD	A,E
	OUT	(Z8CSERDATA),A
	RET
;
Z8CSER_OST:
	IN	A,(Z8CSERSTATUS)
	AND	%00000010
	JP	Z,CIO_IDLE
	LD	A,1
	RET
;
Z8CSER_INITDEV:
	LD	A,D
	AND	E
	INC	A
	JR	NZ,Z8CSER_INITDEV1
	LD	DE,(Z8CSER_CFG)
;
Z8CSER_INITDEV1:
	PUSH	DE
	IN	A,(Z8CDSKBASE)
	CP	Z8C_MAGIC
	JR	NZ,Z8CSER_INITDEV_OK
;
	LD	A,Z8CSERUART
	LD	(Z8CSER_BAUD_U),A
	LD	A,D
	AND	$1F
	LD	(Z8CSER_BAUD_B),A
	LD	A,Z8C_CMD_SYS_SET_BAUD
	LD	HL,Z8CSER_BAUD_MB
	CALL	Z8C_DMA_EXEC
	LD	A,(Z8CSER_BAUD_ST)
	OR	A
	JR	Z,Z8CSER_INITDEV_OK
	POP	DE
	SYSCHKERR(ERR_RANGE)
	RET
;
Z8CSER_INITDEV_OK:
	POP	DE
	LD	(Z8CSER_CFG),DE
	XOR	A
	RET
;
Z8CSER_QUERY:
	LD	DE,(Z8CSER_CFG)
	XOR	A
	RET
;
Z8CSER_DEVICE:
	LD	D,CIODEV_Z8CSER
	LD	E,0
	LD	C,$00
	LD	H,0
	LD	L,Z8CSERSTATUS
	XOR	A
	RET
;
Z8CSER_DETECT:
	IN	A,(Z8CSERSTATUS)
	CP	$FF
	JR	NZ,Z8CSER_DETECT1
	OR	$FF
	RET
Z8CSER_DETECT1:
	LD	C,Z8CSERSTATUS
	IN	B,(C)
	CP	B
	RET
;
;=============================================================================
; DATA & MODULE TRAILER
;=============================================================================
;
Z8CSER_PRESENT	.DB	0
Z8CSER_CFG	.DW	Z8CSERCFG
;
Z8CSER_BAUD_MB:
Z8CSER_BAUD_ST	.DB	0
Z8CSER_BAUD_U	.DB	Z8CSERUART
Z8CSER_BAUD_B	.DB	0
Z8CSER_BAUD_RES	.DB	0
;
END_Z8CSER	.EQU	$
SIZ_Z8CSER	.EQU	END_Z8CSER - ORG_Z8CSER
;
	MEMECHO	"Z8CSER occupies "
	MEMECHO	SIZ_Z8CSER
	MEMECHO	" bytes.\n"
