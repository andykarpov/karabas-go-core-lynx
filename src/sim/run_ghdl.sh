#!/bin/bash
# GHDL event sim of lynx_machine (slow, ~1 min per frame; the cross-check of run_sim.sh): run_ghdl.sh FILE [FRAMES] [BIOS]
# frames -> build/<name>_<n>.ppm (+ .png)
set -e
cd "$(dirname "$0")"
CART=$(realpath "$1"); FRAMES=${2:-3}; BIOS=${3:+$(realpath "$3")}
NAME=$(basename "${CART%.*}")
mkdir -p build/work; NAME=ghdl_$NAME
SRC="dpram_sim.vhd $(sed -n 's/^vhdl work "\(.*\)"/..\/\1/p' ../lynx.prj | grep -v /dpram.vhd)"
if [ ! -f build/work/.stamp ] || [ -n "$(find $SRC tb_lynx.vhd run_sim.sh -newer build/work/.stamp)" ]; then
  rm -f build/work/*.cf
  ghdl -i --std=08 -frelaxed --workdir=build/work $SRC tb_lynx.vhd
  ghdl -m --std=08 -frelaxed --workdir=build/work tb_lynx 2>&1 | grep -E "error" && exit 1 || true
  touch build/work/.stamp
fi
ghdl -r --std=08 -frelaxed --workdir=build/work tb_lynx \
  -gCART="$CART" -gOUTP="build/${NAME}_" -gFRAMES=$FRAMES ${BIOS:+-gBIOS="$BIOS"} \
  --ieee-asserts=disable 2>&1 | grep -E "report note|error|failure" | sed 's/.*report note): //'
python3 - "$NAME" "$FRAMES" <<'PY'
import sys
from PIL import Image
name, n = sys.argv[1], int(sys.argv[2])
for i in range(n):
    p = f"build/{name}_{i}.ppm"
    v = open(p).read().split()
    w, h, mx = int(v[1]), int(v[2]), int(v[3])
    px = [int(x) * 255 // mx for x in v[4:]]
    im = Image.frombytes("RGB", (w, h), bytes(px))
    im.save(p[:-4] + ".png")
PY
