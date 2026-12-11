"""Build FATDRV.COM around the bundled loader for this CP/M version."""
import sys
from pathlib import Path

version, loader, mapper, output = sys.argv[1:]
image = bytearray(Path(loader).read_bytes())
code = Path(mapper).read_bytes()
entry = 0x800

def patch(offset, old, new):
    if image[offset:offset + len(old)] != old or len(old) != len(new):
        raise ValueError(f"unexpected CP/M {version} loader at {offset:#x}")
    image[offset:offset + len(old)] = new

if version == "2":
    patch(0, bytes.fromhex("c3 0c 02"), bytes.fromhex("c3 00 08"))
    patch(0x1e6, bytes.fromhex("21 bc 01"), bytes.fromhex("cd 03 08"))
    if len(image) > entry - 0x100:
        raise ValueError("loader overlaps mapper")
    image.extend(bytes(entry - 0x100 - len(image)) + code)
elif version == "3":
    # Keep the stock duplicate-RSX check. Both its exits now run the mapper.
    for offset in (0x144, 0x147):
        patch(offset, bytes.fromhex("c3 00 00"), bytes.fromhex("c3 00 08"))
    rsx = image[0x200:]
    image = image[:0x200] + bytes(entry - 0x200) + code
    image.extend(bytes(-len(image) % 256))
    patch(0x10, bytes.fromhex("00 02"), len(image).to_bytes(2, "little"))
    # CP/M 3 COM header stores the transient length in bytes (little endian).
    patch(1, bytes.fromhex("00 01"), (len(image) - 256).to_bytes(2, "little"))
    image.extend(rsx)
else:
    raise ValueError(version)
Path(output).write_bytes(image)
