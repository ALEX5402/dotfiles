#!/usr/bin/env python3
"""Add an identity vcgt table (type 0: 3ch x 256 x u16) to an ICC profile.
Needed by DMS/Hyprland ICC application, which only loads the vcgt ramp.
Identity ramp = panel native response unchanged (the profiles' rTRC/gTRC/
bTRC curves already describe the native gamma 2.2 EOTF)."""
import struct, sys, shutil

def add_vcgt(path):
    d = open(path, "rb").read()
    n = struct.unpack(">I", d[128:132])[0]
    tags = []
    for i in range(n):
        sig, off, sz = struct.unpack(">4sII", d[132 + i * 12:144 + i * 12])
        if sig == b"vcgt":
            print(path, "already has vcgt, skipping")
            return
        tags.append((sig, d[off:off + sz]))

    ramp = b"".join(struct.pack(">H", i * 257) for i in range(256))
    vcgt = (b"vcgt" + b"\0" * 4            # sig + reserved
            + struct.pack(">I", 0)          # gammaType 0 = table
            + struct.pack(">HHH", 3, 256, 2)
            + ramp * 3)                     # R, G, B channels
    tags.append((b"vcgt", vcgt))

    header = bytearray(d[:128])
    off = 128 + 4 + 12 * len(tags)
    entries, blobs = [], []
    for sig, data in tags:
        while off % 4:
            blobs.append(b"\0"); off += 1
        entries.append((sig, off, len(data)))
        blobs.append(data); off += len(data)
    struct.pack_into(">I", header, 0, off)
    table = struct.pack(">I", len(tags)) + b"".join(
        sig + struct.pack(">II", o, s) for sig, o, s in entries)
    out = bytes(header) + table + b"".join(blobs)
    assert len(out) == off
    shutil.copy(path, path + ".bak")
    open(path, "wb").write(out)
    print("patched", path, len(d), "->", len(out), "bytes (backup .bak kept)")

for p in sys.argv[1:]:
    add_vcgt(p)
