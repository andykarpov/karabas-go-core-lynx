#!/bin/bash
# The board path (Ф2): verilator model of sim_board.v (lynx_loader -> lynx_sdram -> sdram_model, the
# machine of run_sim.sh's ghdl Verilog, lynx_fb + an SRAM model -> 1024 x 768 on clk_65), as
# karabas_minig_top.v; runs sim_board with the given arguments (see sim_board.cpp).
#   ./run_board.sh build/carttest.lyx --bios build/cartboot.o --frames 6 --ppm build/b_cart
set -e
cd "$(dirname "$0")"
./run_sim.sh --tests-only
./run_sim.sh build/bars.o --frames 0 > /dev/null     # the ghdl Verilog of the machine
V="build/synth/lynx_machine.v ../rtl/karabas/lynx_loader.v ../rtl/karabas/lynx_sdram.v ../rtl/karabas/lynx_fb.v
 ../../modules/rtl/mem/kg_sdpram.v sdram_model.v sim_board.v"
BIN=build/obj_board/Vsim_board
if [ ! -x $BIN ] || [ -n "$(find $V sim_board.cpp run_board.sh -newer $BIN)" ]; then
	echo "JOB-STAGE: verilator"
	verilator -O3 --x-assign fast --x-initial fast -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-MULTIDRIVEN \
		--no-timing --top-module sim_board -Mdir build/obj_board --cc $V --exe $PWD/sim_board.cpp -o Vsim_board \
		> build/verilator_board.log 2>&1 || { tail -30 build/verilator_board.log; exit 1; }
	nice -n 19 make -s -j3 -C build/obj_board -f Vsim_board.mk OPT_FAST="-O2 -march=native" > build/make_board.log 2>&1 || { tail -30 build/make_board.log; exit 1; }
fi
echo "JOB-STAGE: sim"
exec $BIN "$@"
