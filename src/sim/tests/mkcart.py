#!/usr/bin/env python3
"""carttest.lyx: a headerless cartridge of 8 KB = the bars picture (102 lines of 80 bytes, pixel x
in colour x / 10, two pixels per byte, the left one high), the rest 0."""
import sys
row = bytes(((x * 2 // 10) << 4) | ((x * 2 + 1) // 10) for x in range(80))
data = row * 102
data += bytes(8192 - len(data))
open(sys.argv[1], 'wb').write(data)
