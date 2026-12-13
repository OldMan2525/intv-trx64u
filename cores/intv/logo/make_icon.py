#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes icon.rgb565 beside this file: the 32 x 32 tile of the host menu (RGB565, little endian, 2048 bytes; record 4 of the .cor):
an original drawing of a hand controller, a dark body with a 3 x 4 keypad of gold keys above a round disc, on blue."""
import os
import struct

BG, BODY, KEY, DISC, RIM = (0, 45, 255), (40, 32, 28), (250, 200, 80), (120, 110, 100), (200, 200, 200)
px = [[BG] * 32 for _ in range(32)]
for y in range(2, 30):
    for x in range(9, 23):
        px[y][x] = BODY
for r in range(4):
    for c in range(3):
        for y in range(4 + r * 4, 7 + r * 4):
            for x in range(11 + c * 4, 14 + c * 4):
                px[y][x] = KEY
for y in range(20, 30):
    for x in range(9, 23):
        d = (x - 15.5) ** 2 + (y - 24.5) ** 2
        if d <= 16:
            px[y][x] = DISC
        elif d <= 22:
            px[y][x] = RIM
out = bytearray()
for y in range(32):
    for x in range(32):
        r, g, b = px[y][x]
        out += struct.pack("<H", ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3))
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "icon.rgb565"), "wb").write(out)
