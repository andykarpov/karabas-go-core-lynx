#!/usr/bin/env python3
"""Checks the frames of run_checks.sh: check.py TEST (reads build/TEST_N.ppm)."""
import sys

def ppm(name):
    d = open(name, 'rb').read()
    # "P6\n160 102\n255\n" + RGB
    hdr = d.split(b'\n', 3)
    px = hdr[3]
    return lambda x, y: tuple(px[(y * 160 + x) * 3:(y * 160 + x) * 3 + 3])

def fail(msg):
    print('FAIL', msg)
    sys.exit(1)

t = sys.argv[1]
if t in ('bars', 'cart'):
    p = ppm(f'build/{t}_3.ppm')
    for y in range(102):
        for x in range(160):
            i = x // 10
            if p(x, y) != (i * 17, i * 17, (15 - i) * 17):
                fail(f'{t}: pixel {x},{y} = {p(x, y)}, bar {i}')
elif t == 'sprite':
    p = ppm('build/sprite_1.ppm')
    for y in range(102):
        for x in range(160):
            want = (255, 0, 0) if 72 <= x <= 87 and 47 <= y <= 54 else (0, 0, 0)
            if p(x, y) != want:
                fail(f'sprite: pixel {x},{y} = {p(x, y)}, want {want}')
elif t == 'irq':
    g = [ppm(f'build/irq_{i}.ppm')(80, 50)[1] // 17 for i in range(3)]
    if g[1] != g[0] + 1 or g[2] != g[1] + 1:
        fail(f'irq: green per frame {g}, want steps of 1')
elif t == 'input':
    want = [(0, 0, 0), (8, 0, 0), (0, 1, 0), (0, 0, 15), (1, 12, 0)]
    got = [tuple(c // 17 for c in ppm(f'build/input_{i}.ppm')(80, 50)) for i in range(5)]
    if got != want:
        fail(f'input: {got}, want {want}')
else:
    fail(f'unknown test {t}')
print('PASS', t)
