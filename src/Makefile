# Atari Lynx core: the ISE flow (XST), as in core-atari7800.
#   make lynx-xst      the machine alone (lynx_machine), -iobuf NO: fit check
#   make lynx-report   LUT / FF / RAMB16 / DSP48 / Fmax of lynx.syr
ISE_SETTINGS ?= /opt/Xilinx/14.7/ISE_DS/settings64.sh
XIL = source $(ISE_SETTINGS) > /dev/null; nice -n 19
SHELL = /bin/bash
.SHELLFLAGS = -e -o pipefail -c

prj_src = $(shell sed -n 's/^[a-z]* work "\(.*\)"/\1/p' $(1) 2>/dev/null)

.PHONY: lynx-xst lynx-report clean

lynx.ngc: lynx.prj lynx.xst $(call prj_src,lynx.prj)
	mkdir -p xst/projnav.tmp
	$(XIL) xst -intstyle ise -ifn lynx.xst -ofn lynx.syr

lynx-xst: lynx.ngc

lynx-report:
	@sed -n '/Device utilization summary/,/Partition Resource Summary/p' lynx.syr | grep -E "Number of (Slice Registers|Slice LUTs|Block RAM/FIFO|DSP48)"
	@grep -E "Minimum period" lynx.syr | sort -u | head -3

clean:
	rm -rf xst _xmsgs _ngo xlnx_auto_0_xdb *.ngc *.ngr *.ngd *.ncd *.pcf *.lso *.srp *.syr *.bld *.mrp *.map \
		*.par *.pad *.twr *.twx *.xrpt *.unroutes *.drc *.bgn *.bit *_pad.csv *_pad.txt *.ptwx *.xpi *.ngm kg_*.stamp
