#!/usr/bin/env python3
"""Generate a matrix ICC profile for AOpen 24HC1QR (HDMI-A-1) from its EDID
primaries/white point, gamma 2.2, Bradford-adapted to D50 PCS. Mirrors the
tag layout of LG's official ULTRAGEAR.icm."""
import struct

# EDID color characteristics (CIE xy), from edid-decode of card1-HDMI-A-1
prim = {"R": (0.6513, 0.3330), "G": (0.3193, 0.6132), "B": (0.1513, 0.0576)}
white_xy = (0.3125, 0.3291)
D50 = (0.9642, 1.0, 0.8249)


def xyz_from_xy(x, y):
    return (x / y, 1.0, (1.0 - x - y) / y)


def mat_inv(m):
    (a, b, c), (d, e, f), (g, h, i) = m
    A = e * i - f * h
    B = -(d * i - f * g)
    C = d * h - e * g
    det = a * A + b * B + c * C
    return (
        (A / det, -(b * i - c * h) / det, (b * f - c * e) / det),
        (B / det, (a * i - c * g) / det, -(a * f - c * d) / det),
        (C / det, -(a * h - b * g) / det, (a * e - b * d) / det),
    )


def mat_mul(a, b):
    return tuple(
        tuple(sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3))
        for r in range(3)
    )


def mat_vec(m, v):
    return tuple(sum(m[r][k] * v[k] for k in range(3)) for r in range(3))


# Absolute RGB->XYZ matrix from primaries + white
P = [xyz_from_xy(*prim[k]) for k in "RGB"]  # columns
W = xyz_from_xy(*white_xy)
Pmat = tuple(tuple(P[c][r] for c in range(3)) for r in range(3))
S = mat_vec(mat_inv(Pmat), W)
Mabs = tuple(tuple(P[c][r] * S[c] for c in range(3)) for r in range(3))

# Bradford adaptation media-white -> D50
B = (
    (0.8951, 0.2664, -0.1614),
    (-0.7502, 1.7135, 0.0367),
    (0.0389, -0.0685, 1.0296),
)
src = mat_vec(B, W)
dst = mat_vec(B, D50)
ratio = [dst[i] / src[i] for i in range(3)]
D = tuple(tuple(ratio[r] if r == c else 0.0 for c in range(3)) for r in range(3))
chad = mat_mul(mat_mul(mat_inv(B), D), B)
Mpcs = mat_mul(chad, Mabs)
cols = {"rXYZ": tuple(Mpcs[r][0] for r in range(3)),
        "gXYZ": tuple(Mpcs[r][1] for r in range(3)),
        "bXYZ": tuple(Mpcs[r][2] for r in range(3))}


def s15(v):
    return struct.pack(">i", int(round(v * 65536)))


def xyz_tag(vals):
    return b"XYZ " + b"\0" * 4 + b"".join(s15(v) for v in vals)


def desc_tag(text):
    s = text.encode("ascii") + b"\0"
    return (b"desc" + b"\0" * 4 + struct.pack(">I", len(s)) + s
            + b"\0" * 4 + b"\0" * 4 + b"\0" * 2 + b"\0" + b"\0" * 67)


def text_tag(text):
    return b"text" + b"\0" * 4 + text.encode("ascii") + b"\0"


def curv_gamma(gamma):
    return b"curv" + b"\0" * 4 + struct.pack(">I", 1) + struct.pack(">H", int(round(gamma * 256)))


def sf32_tag(mat):
    flat = [mat[r][c] for r in range(3) for c in range(3)]
    return b"sf32" + b"\0" * 4 + b"".join(s15(v) for v in flat)


tags = [
    (b"cprt", text_tag("Generated from EDID primaries; gamma 2.2")),
    (b"desc", desc_tag("AOpen 24HC1QR")),
    (b"wtpt", xyz_tag(D50)),
    (b"rXYZ", xyz_tag(cols["rXYZ"])),
    (b"gXYZ", xyz_tag(cols["gXYZ"])),
    (b"bXYZ", xyz_tag(cols["bXYZ"])),
    (b"rTRC", curv_gamma(2.2)),
    (b"gTRC", curv_gamma(2.2)),
    (b"bTRC", curv_gamma(2.2)),
    (b"chad", sf32_tag(chad)),
]

header = bytearray(128)
off = 128 + 4 + 12 * len(tags)
entries, blobs = [], []
for sig, data in tags:
    while off % 4:
        blobs.append(b"\0")
        off += 1
    entries.append((sig, off, len(data)))
    blobs.append(data)
    off += len(data)
body = b"".join(blobs)
total = off

hdr = struct.pack(">4s", b"")  # placeholder replaced below
header[0:4] = struct.pack(">I", total)
header[4:8] = b"PYIC"
header[8:12] = bytes([2, 0x10, 0, 0])          # ICC v2.1
header[12:16] = b"mntr"
header[16:20] = b"RGB "
header[20:24] = b"XYZ "
struct.pack_into(">6H", header, 24, 2026, 12, 19, 0, 0, 0)
header[36:40] = b"acsp"
struct.pack_into(">I", header, 64, 1)          # relative colorimetric
header[68:80] = b"".join(s15(v) for v in D50)
header[48:52] = b"AOP "
struct.pack_into(">I", header, 52, 1692)       # EDID model code

tag_table = struct.pack(">I", len(tags)) + b"".join(
    sig + struct.pack(">II", o, s) for sig, o, s in entries)

out = bytes(header) + tag_table + body
assert len(out) == total, (len(out), total)

path = "/home/alex/Downloads/icc/AOpen-24HC1QR.icc"
open(path, "wb").write(out)
print("wrote", path, len(out), "bytes")
for sig in (b"rXYZ", b"gXYZ", b"bXYZ"):
    print(sig.decode(), ["%.4f" % v for v in cols[sig.decode()]])
print("column sum:",
      ["%.4f" % sum(cols[k][r] for k in cols) for r in range(3)], "(D50 =", D50, ")")
print("chad:", ["%.4f" % chad[r][c] for r in range(3) for c in range(3)])
