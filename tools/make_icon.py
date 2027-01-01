#!/usr/bin/env python3
"""Generate a simple 1024x1024 app icon PNG using only the standard library."""
import os, struct, zlib

W = H = 1024
BG = (18, 22, 31)
PANEL_A = (79, 140, 255)
PANEL_B = (52, 211, 153)
LINE = (226, 232, 240)

rows = []
for y in range(H):
    row = bytearray([0])
    for x in range(W):
        c = BG
        # two vertical panes, like a dual-pane file manager
        if 150 <= x < 490 and 230 <= y < 794:
            c = PANEL_A
        elif 534 <= x < 874 and 230 <= y < 794:
            c = PANEL_B
        # top "toolbar" bar
        if 150 <= x < 874 and 140 <= y < 190:
            c = LINE
        row += bytes(c)
    rows.append(bytes(row))

raw = b"".join(rows)

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(raw, 9))
png += chunk(b"IEND", b"")

out = os.path.join(os.path.dirname(__file__), "..", "Resources", "Assets.xcassets",
                   "AppIcon.appiconset", "icon1024.png")
out = os.path.normpath(out)
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as f:
    f.write(png)
print("icon written:", out, len(png), "bytes")
