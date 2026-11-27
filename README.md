# Atari Lynx core for Karabas Go / Mini / Mini G

[Русская версия](README.ru.md)

The Atari Lynx handheld for the Karabas Go board family (Xilinx Spartan-6 XC6SLX25). A port of the [MiSTer Atari Lynx core](https://github.com/MiSTer-devel/AtariLynx_MiSTer) (Robert Peip, GPL-2), with the board glue of [karabas-go-modules](https://github.com/andykarpov/karabas-go-modules).

| Board | Core file | Video | Sound |
|---|---|---|---|
| Karabas Go | `lynx.kg` | VGA | I2S DAC (PCM5102) |
| Karabas Mini | `lynx.kg` | HDMI | HDMI, analog output (sigma-delta), line in |
| Karabas Mini G | `lynx.kg` | HDMI | HDMI, I2S DAC, line in |

The core file is in `src/`. No Lynx boot ROM and no game images are included.

- **Games** (`.lnx` with the LYNX header, a headerless `.lyx`, homebrew `.o` in the BS93 format): put them on the SD card in `/atarilynx`.
- **Boot ROM:** cartridges (`.lnx`, `.lyx`) need the Lynx boot ROM, `lynxboot.img` (512 bytes, Atari's; MD5 `fcd403db69f54290b51035d82f835e7b`). Dump it from your own console. Put it in `/atarilynx/bios`, choose it in the OSD item "Boot ROM" before starting a cartridge.
- **Homebrew in the BS93 format** (`.o`) runs without the boot ROM: the core copies the program into the RAM and starts it.

Status: checked on Mini G (games with the boot ROM, own test programs). The Go and Mini builds have not been run on a board yet.

## Features

- **Machine:** 65C02, Suzy (sprites, maths), Mikey (timers, display, 4 sound channels in stereo) of the MiSTer core; cartridges up to 1 MB in the SDRAM; the 64 KB of RAM in block RAM.
- **Video:** 1024 x 768 at 60 Hz (HDMI on Mini / Mini G, VGA on Go). The 160 x 102 picture is scaled x 6 (960 x 612). The Lynx changes its frame rate (50..79 Hz): the frame buffer keeps three frames and shows the last complete one, so the picture never tears.
- **Rotate:** 90 / 270 degrees for the games played with the Lynx turned (Klax, Gauntlet ...): the picture 102 x 160 scaled x 4, and the directions of the pad turn with it.

## Controls

| Lynx | Pad | Keyboard |
|---|---|---|
| Joypad | D-pad | arrows |
| A | A | Z |
| B | B | X |
| Option 1 | C, X | 1, C |
| Option 2 | Y, Z | 2, V |
| Pause | Start | Enter, P |

Menu+Esc opens the file list of the core (the OSD), F12 resets the machine.

## OSD

| Item | Values |
|---|---|
| Rotate | Off / 90 / 270 |
| Boot ROM | your `lynxboot.img` |
| Reset | F12 |

## Not supported (yet)

Savestates, rewind, cheats, CPU turbo, fast forward, the EEPROM saves of some cartridges, ComLynx (two boards), frame blending. See [docs/BACKLOG.md](docs/BACKLOG.md).

## Building

ISE 14.7: `cd src && make` (all boards) or `make minig` / `make go` / `make mini`. XST reads the VHDL of the MiSTer core directly. The Go and Mini tops are made from the Mini G one by `src/tools/mktops.py`. Simulation (GHDL synthesis to Verilog, Verilator, own test programs built with dasm): `src/sim/run_checks.sh` (the machine) and `src/sim/run_board_checks.sh` (the board path: loader, SDRAM, frame buffer, rotation). The plan and the notes of the port (in Russian): [docs/PLAN.md](docs/PLAN.md).

## Licence

GPL v2 (`LICENSE`), as the MiSTer core.
