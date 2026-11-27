#!/bin/bash
# The board path checks (~1.5 min, 2 sims at a time): run_board.sh frames against the run_sim.sh
# frames of the same program, scaled / turned as lynx_fb does (check_board.py):
#   cart    rot 0: own boot ROM + headerless cartridge through lynx_loader / lynx_sdram / SDRAM model
#   sprite  rot 1 and rot 2 (the BS93 program through the loader into the RAM of the machine)
set -e
cd "$(dirname "$0")"
./run_sim.sh build/carttest.lyx --bios build/cartboot.o --frames 4 --ppm build/cart > /dev/null
./run_sim.sh build/sprite.o --frames 2 --ppm build/sprite > /dev/null
./run_board.sh build/bars.o --frames 0 > /dev/null 2>&1 || true     # builds the model once
fail=0
./run_board.sh build/carttest.lyx --bios build/cartboot.o --frames 6 --ppm build/b_cart > build/b_cart.log & a=$!
./run_board.sh build/sprite.o --frames 4 --rot 1 --ppm build/b_spr1 > build/b_spr1.log & b=$!
wait $a || fail=1; wait $b || fail=1
./run_board.sh build/sprite.o --frames 4 --rot 2 --ppm build/b_spr2 > build/b_spr2.log || fail=1
grep -q "sdram errors 0," build/b_cart.log && echo "PASS sdram" || { echo "FAIL sdram: $(tail -1 build/b_cart.log)"; fail=1; }
python3 -I check_board.py build/b_cart_5.ppm build/cart_3.ppm 0 || fail=1
python3 -I check_board.py build/b_spr1_3.ppm build/sprite_1.ppm 1 || fail=1
python3 -I check_board.py build/b_spr2_3.ppm build/sprite_1.ppm 2 || fail=1
[ $fail = 0 ] && echo "ALL PASS" || { echo "SOME FAILED"; exit 1; }
