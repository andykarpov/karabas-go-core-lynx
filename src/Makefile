# Atari Lynx core: the ISE flow (XST), as in core-atari7800.
#   make minig         the Mini G bitstream and lynx.kg (make minig-report: size, timing)
#   make lynx-xst      the machine alone (lynx_machine), -iobuf NO: fit check
#   make lynx-report   LUT / FF / RAMB16 / DSP48 / Fmax of lynx.syr
# karabas_<board>.prj come from tools/mkprj.sh (run it after a change of the source lists).
ISE_SETTINGS ?= /opt/Xilinx/14.7/ISE_DS/settings64.sh
XIL = source $(ISE_SETTINGS) > /dev/null; nice -n 19
SHELL = /bin/bash
.SHELLFLAGS = -e -o pipefail -c

prj_src = $(shell sed -n 's/^[a-z]* work "\(.*\)"/\1/p' $(1) 2>/dev/null)

PART = xc6slx25-ftg256-2
BOARDS = minig go mini
KG = lynx.kg
JSON = core.json

# map / par options (cost table 2 by default, the rule of all the cores)
MAP_T_minig ?= 2
MAP_T_go ?= 2
MAP_T_mini ?= 2
MAP = -logic_opt off -ol high -xe n -xt 3 -register_duplication off -r 4 -global_opt off -mt 2 -detail -ir off -pr b -lc auto -power off
PAR = -ol high -xe c -mt 4

INCLUDES = $(wildcard ../modules/rtl/mcu/*.vh)

.PHONY: all lynx-xst lynx-report clean \
	$(BOARDS) $(BOARDS:=-xst) $(BOARDS:=-impl) $(BOARDS:=-core) $(BOARDS:=-report)
all: $(BOARDS)

define board
SRC_$(1) := $$(call prj_src,karabas_$(1).prj)

karabas_$(1).ngc: karabas_$(1).prj karabas_$(1).xst $$(SRC_$(1)) $(INCLUDES)
	mkdir -p xst/projnav.tmp
	$(XIL) xst -intstyle ise -ifn karabas_$(1).xst -ofn karabas_$(1).syr

karabas_$(1).bin: karabas_$(1).ngc karabas_$(1).ucf karabas_$(1).ut
	$(XIL) ngdbuild -intstyle ise -dd _ngo -nt timestamp -uc karabas_$(1).ucf -p $(PART) karabas_$(1).ngc karabas_$(1).ngd
	$(XIL) map -intstyle ise -p $(PART) -w $(MAP) -t $(MAP_T_$(1)) -o karabas_$(1)_map.ncd karabas_$(1).ngd karabas_$(1).pcf
	$(XIL) par -w -intstyle ise $(PAR) karabas_$(1)_map.ncd karabas_$(1).ncd karabas_$(1).pcf
	$(XIL) trce -intstyle ise -v 3 -s 2 -n 3 -fastpaths -xml karabas_$(1).twx karabas_$(1).ncd -o karabas_$(1).twr karabas_$(1).pcf -ucf karabas_$(1).ucf
	$(XIL) bitgen -intstyle ise -f karabas_$(1).ut karabas_$(1).ncd

kg_$(1).stamp: karabas_$(1).bin $(JSON)
	python3 tools/check_osd.py $(JSON)
	python3 make_core.py $(JSON) $(KG) --boards $(1)
	touch $$@

$(1): kg_$(1).stamp
$(1)-xst: karabas_$(1).ngc
$(1)-impl: karabas_$(1).bin
$(1)-core: kg_$(1).stamp
$(1)-report:
	@grep -E "Number of (Slice LUTs|occupied Slices|RAMB16BWERs|RAMB8BWERs):" karabas_$(1)_map.mrp
	@grep -E "constraints? (was|were) met|constraints? not met|Timing Score" karabas_$(1).par | sort -u
endef

$(foreach b,$(BOARDS),$(eval $(call board,$(b))))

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
