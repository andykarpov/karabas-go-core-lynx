#!/bin/bash
# Verilator model of lynx_machine: the VHDL of lynx.prj (dpram -> dpram_sim.vhd) goes
# through ghdl --synth to Verilog, then Verilator with sim_lynx.cpp. Builds the own test
# programs of tests/ (dasm, BS93) first. The build goes to src/sim/build.
#   ./run_sim.sh build/bars.o --frames 3 --ppm build/bars
set -e
cd "$(dirname "$0")"
mkdir -p build/synth
for t in tests/*.asm; do
	n=$(basename $t .asm)
	[ $n = lynx.h ] && continue
	if [ ! -f build/$n.o ] || [ $t -nt build/$n.o ] || [ tests/lynx.h.asm -nt build/$n.o ]; then
		(cd tests && dasm $n.asm -f3 -o../build/$n.o -l../build/$n.lst > ../build/dasm_$n.log) || { cat build/dasm_$n.log; exit 1; }
	fi
done
if [ ! -f build/carttest.lyx ] || [ tests/mkcart.py -nt build/carttest.lyx ]; then python3 -I tests/mkcart.py build/carttest.lyx; fi
[ "$1" = --tests-only ] && exit 0
SRC="dpram_sim.vhd $(sed -n 's/^vhdl work "\(.*\)"/..\/\1/p' ../lynx.prj | grep -v /dpram.vhd)"
V=build/synth/lynx_machine.v
if [ ! -f $V ] || [ -n "$(find $SRC run_sim.sh -newer $V)" ]; then
	echo "JOB-STAGE: ghdl synth"
	rm -f build/synth/*.cf
	ghdl --synth --std=08 -frelaxed --workdir=build/synth --out=verilog $SRC -e lynx_machine > $V.tmp 2> build/synth/synth.log \
		|| { grep -i error build/synth/synth.log | head; exit 1; }
	mv $V.tmp $V
fi
BIN=build/obj/Vlynx_machine
if [ ! -x $BIN ] || [ -n "$(find $V sim_lynx.cpp -newer $BIN)" ]; then
	echo "JOB-STAGE: verilator"
	verilator -O3 --x-assign fast --x-initial fast -Wno-fatal -Wno-lint -Wno-style -Wno-UNOPTFLAT -Wno-MULTIDRIVEN --no-timing \
		--top-module lynx_machine -Mdir build/obj --cc $V --exe $PWD/sim_lynx.cpp -o Vlynx_machine \
		> build/verilator.log 2>&1 || { tail -30 build/verilator.log; exit 1; }
	nice -n 19 make -s -j3 -C build/obj -f Vlynx_machine.mk OPT_FAST="-O2 -march=native" > build/make.log 2>&1 || { tail -30 build/make.log; exit 1; }
fi
echo "JOB-STAGE: sim"
exec $BIN "$@"
