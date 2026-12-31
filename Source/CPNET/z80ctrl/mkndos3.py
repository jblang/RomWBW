#!/usr/bin/env python3
"""Graft z80ctrl DMA SNIOS onto DRI CP/NET 3.0 NDOS3.COM."""

import sys

CFGTBL_SPR_OFF = 0x0018
CFGTBL_LEN = 0x002D
SNIOS_CODE_OFF = 0x00C5
RSX_FILE_OFF = 0x0200
RSX_ORG = 0x0100
RSX_CFGTBL_OFF = 0x0A2E
RSX_CODE_OFF = 0x0ADB

# Verified CALL target offsets (relative to RSX start) in NDOS3 0x0000..0x0A2D.
NDOS3_PATCHES = (
    (0x01DD, 0x0C10, 0x00),  # NTWKIN
    (0x03FA, 0x0C5F, 0x09),  # SNDMSG
    (0x0402, 0x0CD3, 0x0C),  # RCVMSG
    (0x0938, 0x0C5F, 0x09),  # SNDMSG
    (0x0964, 0x0C50, 0x03),  # NTWKST
    (0x096B, 0x0C5B, 0x06),  # CNFTBL
    (0x0999, 0x0C5F, 0x09),  # SNDMSG
    (0x09A5, 0x0CD3, 0x0C),  # RCVMSG
    (0x09E4, 0x0D85, 0x12),  # NTWKBT
    (0x0A14, 0x0D87, 0x15),  # NTWKDN
)


def get_reloc_bit(bmap: bytes, idx: int) -> int:
    return (bmap[idx >> 3] >> (7 - (idx & 7))) & 1


def set_reloc_bit(bmap: bytearray, idx: int) -> None:
    bmap[idx >> 3] |= 1 << (7 - (idx & 7))


def main() -> int:
    if len(sys.argv) != 4:
        print(f"usage: {sys.argv[0]} <serial_ndos3.com> <z80ctrl_snios.spr> <out_ndos3.com>", file=sys.stderr)
        return 1

    serial_path, spr_path, out_path = sys.argv[1:4]
    ndos_raw = open(serial_path, "rb").read()
    spr_raw = open(spr_path, "rb").read()

    old_rsx_len = ndos_raw[0x12] | (ndos_raw[0x13] << 8)
    assert old_rsx_len == 0x0EEE, f"unexpected NDOS3 RSX len: 0x{old_rsx_len:04x}"
    assert ndos_raw[0x10] == 0x00 and ndos_raw[0x11] == 0x02, "unexpected NDOS3 RSX file offset"

    old_rsx = ndos_raw[RSX_FILE_OFF : RSX_FILE_OFF + old_rsx_len]
    old_bmap = ndos_raw[RSX_FILE_OFF + old_rsx_len :]

    spr_len = spr_raw[1] | (spr_raw[2] << 8)
    assert spr_len > SNIOS_CODE_OFF, f"unexpected snios.spr size: 0x{spr_len:04x}"
    spr_code = spr_raw[0x100 : 0x100 + spr_len]
    spr_bmap = spr_raw[0x100 + spr_len :]

    # Verify the 8 SNIOS jump vectors and CFGTBL layout.
    entries = {}
    for jmp_off in range(0, 24, 3):
        assert spr_code[jmp_off] == 0xC3, f"expected JMP at +0x{jmp_off:02x}"
        entries[jmp_off] = spr_code[jmp_off + 1] | (spr_code[jmp_off + 2] << 8)
    assert spr_code[CFGTBL_SPR_OFF : CFGTBL_SPR_OFF + CFGTBL_LEN] == old_rsx[RSX_CFGTBL_OFF : RSX_CFGTBL_OFF + CFGTBL_LEN], (
        "CFGTBL mismatch between snios.spr and NDOS3"
    )

    delta = (RSX_ORG + RSX_CFGTBL_OFF) - CFGTBL_SPR_OFF  # 0x0B2E - 0x0018 = 0x0B16

    rsx_code = bytearray(old_rsx[:RSX_CODE_OFF])
    graft = bytearray(spr_code[SNIOS_CODE_OFF:])
    new_rsx_len = len(rsx_code) + len(graft)
    new_bmap = bytearray((new_rsx_len + 7) // 8)

    # Preserve original NDOS3 relocation bits through 0x0ADA.
    for i in range(RSX_CODE_OFF):
        if get_reloc_bit(old_bmap, i):
            set_reloc_bit(new_bmap, i)

    # Graft SNIOS code starting at 0x00C5 -> RSX offset 0x0ADB (+delta to relocated operands).
    for spr_i in range(SNIOS_CODE_OFF, spr_len):
        if get_reloc_bit(spr_bmap, spr_i):
            assert spr_i > SNIOS_CODE_OFF
            g_i = spr_i - SNIOS_CODE_OFF
            addr = graft[g_i - 1] | (graft[g_i] << 8)
            assert addr >= CFGTBL_SPR_OFF, f"unexpected reloc target 0x{addr:04x} at snios+0x{spr_i:04x}"
            new_addr = addr + delta
            graft[g_i - 1] = new_addr & 0xFF
            graft[g_i] = (new_addr >> 8) & 0xFF
            set_reloc_bit(new_bmap, RSX_CODE_OFF + g_i)

    rsx_code.extend(graft)

    # Patch NDOS3 CALL targets into the grafted DMA SNIOS routines.
    for patch_off, expected_old, snios_vec in NDOS3_PATCHES:
        assert rsx_code[patch_off - 1] == 0xCD, f"expected CALL before +0x{patch_off:04x}"
        cur = rsx_code[patch_off] | (rsx_code[patch_off + 1] << 8)
        assert cur == expected_old, f"at +0x{patch_off:04x}: expected 0x{expected_old:04x}, got 0x{cur:04x}"
        target = entries[snios_vec] + delta
        rsx_code[patch_off] = target & 0xFF
        rsx_code[patch_off + 1] = (target >> 8) & 0xFF

    out = bytearray(ndos_raw[:RSX_FILE_OFF])
    out[0x12] = new_rsx_len & 0xFF
    out[0x13] = (new_rsx_len >> 8) & 0xFF
    out.extend(rsx_code)
    out.extend(new_bmap)
    pad = (-len(out)) % 128
    out.extend(b"\x1a" * pad)

    open(out_path, "wb").write(out)
    print(f"mkndos3: {out_path} ({len(out)} B, RSX 0x{new_rsx_len:04x} vs 0x{old_rsx_len:04x})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
