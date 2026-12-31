;
;==================================================================================================
;   ROMWBW BUILD SETTINGS FOR Z80CTRL (ROMLESS 512K RAM, MM_Z80CTRL)
;==================================================================================================
;
#INCLUDE "Config/RCZ80_z80ctrl.asm"
;
ROMSIZE		.SET	0
MEMMGR		.SET	MM_Z80CTRL	; PORT 78H MAPS TWO 32K WINDOWS
MDROM		.SET	FALSE
