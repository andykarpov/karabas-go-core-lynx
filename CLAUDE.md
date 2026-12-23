# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

An Atari Lynx core (65C02, Suzy, Mikey, `.lnx` cartridges) for the Karabas Go, Mini and Mini G boards: Xilinx Spartan-6 XC6SLX25, ISE 14.7 (XST).

Status: started 2026-11-27. **Ф0 done** (branch `f0-import`, merged into the local master): import, `dpram` inferred, `lynx_machine`, `make lynx-xst` 8856 LUT / 33 RAMB16 / 91 MHz. **Ф1 done** (branch `f1-sim`): `src/sim/run_checks.sh` (~45 s; ghdl --synth -> Verilator, own BS93 test programs that need no boot ROM). **Ф2 done** (branch `f2-minig`): Mini G top, build 26112701 hw ok (own tests, .lnx games with the user's boot ROM). **Ф3 done** (branch `f3-boards`): Go / Mini tops (`src/tools/mktops.py`: edit only the Mini G top), README en / ru, build 26112702 all boards. Public repo github.com/andykarpov/karabas-go-core-lynx; release = `src/lynx.kg` on master, synced by karabas-go `cores.json`. Docs, in Russian: `docs/PLAN.md` (research, decisions, architecture, phases), `docs/BACKLOG.md`. Follow the phases; record a changed decision in PLAN.md.

Base: [MiSTer-devel/AtariLynx_MiSTer](https://github.com/MiSTer-devel/AtariLynx_MiSTer) (Robert Peip, VHDL-93, GPL-2), 3708e45 (`upstream/SOURCE.txt`). XST reads its VHDL directly (no sv2v). Imported files keep their content; changed lines are marked `-- karabas:`. The core is GPL v2 (`LICENSE`).

User decisions (2026-11-27): the Lynx boot ROM (Atari's `lynxboot.img`, 512 bytes) is the user's own file loaded through an FL slot, never in the repo or the `.kg`; v1 = machine, sound, screen rotation 90 / 270 (+ flickerblend if room); savestates, rewind, cheats, turbo, fast forward go to the backlog.

All file work goes through the firmware (OSD, `FL` / `F` items, burst): no loader or soft CPU in the core.

Pieces from our cores: `../karabas-go-core-atari7800` (1024 x 768 glue, cartridge in SDRAM, SRAM frame buffer, BIOS FL slot, `mktops.py`, Verilator harness, Makefile), `../karabas-go-core-sms`, `../karabas-go-core-gameboy`.

## Layout

- `docs/PLAN.md`, `docs/BACKLOG.md`.
- `src/rtl/lynx/`: `rtl/*.vhd` of AtariLynx_MiSTer 3708e45 (`upstream/SOURCE.txt`), edits marked `-- karabas:`.
- `src/rtl/karabas/`: `lynx_machine.vhd` (LynxTop with savestates / rewind / cheats / fps overlay / turbo tied off).
- Board glue `src/rtl/karabas/`: `lynx_sdram.v`, `lynx_loader.v`, `lynx_fb.v`, `lynx_kbd.v`, `i2s_transceiver.vhd`; top `src/rtl/karabas_minig_top.v`. Clocks: DCM_SP clk_m 64 MHz (50 * 32 / 25), its CLK0 into the PLL (65 / 325 video); clk_m and clk_65 are TIG.
- `src/Makefile`: `make` (all boards) / `make minig` (bitstream + `lynx.kg`), `minig-report`; `make lynx-xst`, `make lynx-report` (the machine alone, `-iobuf NO`). `src/tools/mkprj.sh` makes `karabas_minig.prj`, `src/tools/mktops.py` the Go / Mini tops, ucf timing parts, prj / xst / ut.
- Test files for the SD: `~/Documents/Projects/Retrocomp/ZX-Spectrum/karabas-files/karabas-sd-lynx` (own tests, the user's lynxboot.img and games: local only).
- `src/sim/`: `run_sim.sh FILE [opts]` (ghdl --synth of the lynx.prj VHDL with `dpram_sim.vhd` -> Verilator + `sim_lynx.cpp`, options there), `run_checks.sh` + `check.py` (the quick checks), `run_ghdl.sh` (slow event GHDL cross-check, `tb_lynx.vhd`), `tests/*.asm` own BS93 programs (dasm, `lynx.h.asm`: registers, `bs93` header macro, `lynx_init` = the display set-up of the boot ROM). BS93 files run without the boot ROM (the core copies them to RAM and starts there).
- `upstream/lynx/`: the MiSTer top `AtariLynx.sv`, README: reference only.

## Rules of the core

The rules of the other karabas-go cores apply: one clock with enables (no gated / derived clocks), standard video timing with syncs always present, `FT_CLK_OUT` about 8 MHz on Mini / Mini G, Go `FDC_*` outputs 0 when unused, Mini / Mini G drive T3 (`FLASH_CS_N`), OSD switch index = item position unless `"index"`, an OSD value shows 10 characters at most, FL slots 0..7 only, Verilog-2001 / VHDL-93 for XST, imported code marked `karabas:`, F12 = reset.

- No game ROMs and no Lynx boot ROM in the repo or the `.kg`; free test ROMs (homebrew) only if their licence allows, else locally in `~/Documents/Projects/Retrocomp/ZX-Spectrum/karabas-files/karabas-sd-lynx`.
- `karabas-go-modules` is shared with other sessions: change it only in a git worktree, PR there, then move the submodule.
- Tests run in seconds; simulations of minutes only after asking. Start builds / sims with `job run "<name>" -- <cmd>`.
- Before a step that needs the board or the HDMI capture, tell the user; capture frames only after a yes; ask before a firmware flash.
- One branch per phase of `docs/PLAN.md`, merged into the local master at its end.
- The base set of every board top: audio peaks to the MCU, the ADC (PCM1808) in the mix, FT_CLK_OUT, MIDI_TX (idle), tape in / out where it makes sense. Go / Mini files: edit the Mini G top, then `src/tools/mktops.py`.
- Heavy builds: Mini G only while working on one feature, all boards for a release; map with cost table 2 first; `nice -n 19`, one build at a time.

## Memory

The Claude Code memory of this repo is shared with all karabas-go repos: `~/.claude/projects/<this project>/memory` is a symlink to `../karabas-go-notes` (private repo `andykarpov/karabas-go-notes`, `link.sh` there makes the links). Its `MEMORY.md` is split by repo; commit and push it after every memory change. This core: `lynx-survey.md`.
