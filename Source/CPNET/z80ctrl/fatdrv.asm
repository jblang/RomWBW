; Transient mapper shared by the CP/M 2.2 loader and the CP/M 3 RSX.
; mkfatdrv.py installs the two entry vectors at the same address in each COM.
        .org    0800h
        jp      start
        jp      newmap

start:  ld      hl,0080h
        ld      b,(hl)
skip:   inc     hl
        ld      a,b
        cp      5
        jp      c,usage
        ld      a,(hl)
        cp      ' '
        jr      nz,parse
        djnz    skip
parse:  ld      a,b
        cp      5
        jp      nz,usage
        ld      a,(hl)
        and     05fh
        sub     'A'
        cp      16
        jp      nc,usage
        ld      (letter),a
        inc     hl
        ld      a,(hl)
        cp      ':'
        jp      nz,usage
        inc     hl
        ld      a,(hl)
        cp      '='
        jp      nz,usage
        inc     hl
        ld      a,(hl)
        and     05fh
        sub     'A'
        cp      8
        jp      nc,usage
        ld      (server),a
        inc     hl
        ld      a,(hl)
        cp      ':'
        jp      nz,usage

        in      a,(7)
        cp      0a5h
        jp      nz,missing
        xor     a
        ld      (0fef7h),a
        dec     a
        call    submit
        cp      1
        jp      nz,missing
        ld      a,(server)
        ld      (0fef3h),a
        ld      a,14
        call    submit
        or      a
        jp      nz,noexp

        ld      c,12
        call    5
        push    hl                      ; H bit 1 indicates installed NDOS
        ld      a,l
        cp      030h
        jr      nc,local3
        ; RomWBW 2.2 drive map, as used by ASSIGN. Unit FFh is free.
        ld      hl,(0040h)
        ld      de,0a857h               ; 'W' and its complement
        or      a
        sbc     hl,de
        jp      nz,missing
        ld      hl,(0044h)
        inc     hl
        inc     hl
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ex      de,hl
        dec     hl
        ld      a,(letter)
        cp      (hl)
        jr      nc,available            ; beyond the local BIOS table
        inc     hl
        add     a,a
        add     a,a
        ld      e,a
        ld      d,0
        add     hl,de
        ld      a,(hl)
        inc     a
        jr      nz,occupied
        jr      available
local3: ld      de,biospb               ; BIOS DRVTBL returns 16 common pointers
        ld      c,50
        call    5
        ld      a,(letter)
        add     a,a
        ld      e,a
        ld      d,0
        add     hl,de
        ld      a,(hl)
        inc     hl
        or      (hl)
        jr      nz,occupied
available:
        pop     hl
        bit     1,h
        jr      nz,resident
        ld      a,l
        cp      030h
        jr      nc,missing
        ld      a,' '                   ; CPNETLDR uses the default drive
        ld      (005dh),a
        jp      020ch                   ; stock 2.2 installation entry
resident:
        ld      c,69                    ; NDOS returns its configuration table
        call    5
        ld      de,2
        add     hl,de
        call    entry
        ld      a,(hl)
        or      a
        jr      z,install
        ld      a,(server)
        or      080h
        cp      (hl)
        jr      nz,occupied
        inc     hl
        ld      a,(hl)
        or      a
        jr      nz,occupied
        jp      0                       ; identical assignment
install:
        call    assign
        jp      0
; Called after CPNETLDR relocates SNIOS, before it initializes NDOS.
newmap: ld      hl,(0664h)
        ld      de,001ah                ; config at +18h, disk entries at +2
        add     hl,de
        call    entry
        call    assign
        ld      hl,01bch                ; displaced loader instruction
        ret
entry:  ld      a,(letter)
        add     a,a
        ld      e,a
        ld      d,0
        add     hl,de
        ret
assign: ld      a,(server)
        or      080h
        ld      (hl),a
        inc     hl
        ld      (hl),0
        ret
submit: ld      (0fef0h),a
        ld      a,050h
        out     (7),a
        ld      a,(0fef7h)
        ret
occupied:
        ld      de,busymsg
        jr      print
usage:  ld      de,syntax
        jr      print
missing:
        ld      de,service
        jr      print
noexp:  ld      de,absent
print:  ld      c,9
        call    5
        jp      0
letter: .db     0
server: .db     0
biospb: .db     22,0,0,0,0,0,0,0
syntax: .db     "Use FATDRV K:=C:",13,10,"$"
busymsg:.db     "Drive letter already assigned",13,10,"$"
service:.db     "RomWBW FAT drive service unavailable",13,10,"$"
absent: .db     "Server drive is not shared",13,10,"$"
        .end
