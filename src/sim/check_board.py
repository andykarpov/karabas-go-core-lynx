#!/usr/bin/env python3
"""Compares a 1024 x 768 frame of run_board.sh with a 160 x 102 frame of run_sim.sh, scaled and
turned as lynx_fb does: check_board.py BOARD.ppm MACHINE.ppm ROT (0 / 1 / 2)."""
import sys

def ppm(name):
    d = open(name, 'rb').read()
    parts = d.split(b'\n', 3)
    w, h = map(int, parts[1].split())
    return w, h, parts[3]

bw, bh, b = ppm(sys.argv[1])
mw, mh, mm = ppm(sys.argv[2])
rot = int(sys.argv[3])
if rot == 0:
    s, ow, oh = 6, 160, 102
else:
    s, ow, oh = 4, 102, 160
x0, y0 = (1024 - ow * s) // 2, (768 - oh * s) // 2
bad = 0
for y in range(768):
    for x in range(1024):
        px = b[(y * 1024 + x) * 3:(y * 1024 + x) * 3 + 3]
        ox, oy = (x - x0) // s if x >= x0 else -1, (y - y0) // s if y >= y0 else -1
        if 0 <= ox < ow and 0 <= oy < oh:
            if rot == 0:
                sx, sy = ox, oy
            elif rot == 1:
                sx, sy = oy, 101 - ox
            else:
                sx, sy = 159 - oy, ox
            want = mm[(sy * 160 + sx) * 3:(sy * 160 + sx) * 3 + 3]
        else:
            want = b'\0\0\0'
        if px != want:
            if bad < 5:
                print(f'pixel {x},{y}: {tuple(px)} want {tuple(want)}')
            bad += 1
print('FAIL' if bad else 'PASS', f'board frame rot {rot}: {bad} pixels differ')
sys.exit(1 if bad else 0)
