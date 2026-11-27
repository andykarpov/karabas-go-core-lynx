#!/bin/bash
# The quick checks of the machine (Verilator, own BS93 test programs, ~1 min, 2 sims at a time):
#   bars    16 colour bars, palette R G B order, audio channel 0 square wave
#   sprite  one literal 4 bpp Suzy sprite at its place
#   irq     the vertical timer interrupt once per frame (vectors from RAM)
#   input   the JOYSTICK / SWITCHES bits of the pad buttons
#   cart    an own boot ROM (tests/cartboot.asm) reads a headerless cartridge through RCART0 into the screen
set -e
cd "$(dirname "$0")"
./run_sim.sh --tests-only
./run_sim.sh build/bars.o --frames 0 > /dev/null   # builds the model once
run() { local t=$1; shift; local f=build/$t.o; [ $t = cart ] && f=build/carttest.lyx; ./run_sim.sh $f --ppm build/$t "$@" > build/check_$t.log && python3 -I check.py $t; }
fail=0
run bars --frames 4 & a=$!
run sprite --frames 2 & b=$!
wait $a || fail=1; wait $b || fail=1
run irq --frames 3 & a=$!
run input --frames 5 --joy 0x001@1 --joy 0x010@2 --joy 0x100@3 --joy 0x0C8@4 & b=$!
wait $a || fail=1; wait $b || fail=1
run cart --frames 4 --bios build/cartboot.o || fail=1
grep -q "audio -2048 .. 2048" build/check_bars.log && echo "PASS audio" || { echo "FAIL audio: $(tail -1 build/check_bars.log)"; fail=1; }
[ $fail = 0 ] && echo "ALL PASS" || { echo "SOME FAILED"; exit 1; }
