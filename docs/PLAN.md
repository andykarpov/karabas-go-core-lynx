# План ядра Atari Lynx для Karabas Go / Mini / Mini G

Цель: ядро Atari Lynx для плат Karabas (XC6SLX25, ISE 14.7). Картридж `.lnx` (и homebrew BS93 `.o`) — файлом с SD через прошивку (OSD `FL`, burst), загрузочное ПЗУ Lynx — файлом пользователя через FL-слот. Загрузчика и soft-CPU в ядре нет. Открытые вопросы: `docs/BACKLOG.md`.

## Что изучено (2026-11-27)

| Проект | Что есть | Лицензия | Роль |
|---|---|---|---|
| [MiSTer-devel/AtariLynx_MiSTer](https://github.com/MiSTer-devel/AtariLynx_MiSTer) (Robert Peip, 3708e45, 2026-07-14) | все официальные игры, большая часть homebrew; 65C02, Suzy (спрайты, математика), Mikey (таймеры, звук 4 канала стерео, дисплей, ComLynx); заголовки LYNX и BS93; savestates, rewind, читы, турбо, перемотка, поворот 90 / 270, flickerblend; нужен boot ROM Atari (512 байт) | GPL-2 | **основа** |
| наш `karabas-go-core-atari7800` | обвязка 1024 × 768, картридж в SDRAM, кадр в SRAM, FL-слот BIOS, `mktops.py`, Verilator | наш | обвязка |

Других FPGA-реализаций Lynx не нашли. Свободного boot ROM для FPGA нет; эмуляторы (Handy с HLE, Holani) обходят его программно.

Черновой XST (обзор, `-iobuf NO`, `dpram` на altsyncram заменён выводимым):

| Вариант | LUT | FF | RAMB16 | DSP48 | XST, МГц |
|---|---|---|---|---|---|
| `LynxTop` целиком | 12 303 (81 %) | 6 620 | 38 | 3 | 91 |
| без savestates / rewind / читов / FPS / турбо | 8 855 (58 %) | 4 009 | 33 | 3 | 91 |

Машина работает на 64 МГц (ce = 1/4). ОЗУ 64 КБ — 32 RAMB16.

## Решения (пользователь, 2026-11-27)

1. **Boot ROM — файл пользователя** (`lynxboot.img`, 512 байт) через FL-слот, `/atarilynx/bios`. Без него игры не стартуют; в репо и `.kg` его нет, своё ПЗУ не пишем.
2. **v1:** машина, звук, поворот экрана 90 / 270 (+ flickerblend, если хватит места). Savestates, rewind, читы, турбо, перемотка — в беклог.

Предложено (поменять — сказать):

3. Имя ядра `lynx` (`lynx.kg`), папка на SD `/atarilynx`, репо `karabas-go-core-lynx` (публичный с первого релиза — спросить).
4. **Картридж в SDRAM** (до 1 МБ, `rom_req` / `rom_ack` машины), ОЗУ 64 КБ — в BRAM, как в MiSTer.
5. **Кадр 160 × 102 RGB444 в SRAM**, вывод 1024 × 768 @ 60 Гц, картинка × 6 (960 × 612), в повёрнутом виде × 4 (408 × 640). Lynx меняет частоту кадров (50–79 Гц): кадр рвётся, как в MiSTer без буфера; тройной буфер — в беклог.
6. Лицензия ядра — GPL v2 (как у основы).

## Архитектура (черновик)

```
 lynx_machine ──── LynxTop без savestates / rewind / читов: 65C02 + Suzy (gpu, math) + Mikey (timer, sound, display_dma, serial)
                ── BRAM: ОЗУ 64 КБ, тень регистров, boot ROM 512 байт; картридж — порт rom_addr / rom_req / rom_ack
 lynx_sdram ────── ПЗУ картриджа, канал загрузки от kg_mcu2
 kg_mcu2 ───────── FL (.lnx → SDRAM, boot ROM), HID, OSD
 lynx_fb ───────── 160 × 102 RGB444 → SRAM → 1024 × 768 (поворот при чтении)
 верх платы ────── клоки (64 МГц машина, 65 МГц видео), kg_l2_osd_overlay, HDMI + звук, ЦАП, АЦП
```

## Фазы

Одна ветка на фазу, один PR в конце (ядро локальное до релиза — слияние в локальный master).

### Ф0. Импорт, верх машины, оценка размера
- `src/rtl/lynx/` — `rtl/*.vhd` MiSTer 3708e45 без изменений (коммит импорта), потом правки `-- karabas:`: `dpram` без altera_mf.
- `src/rtl/karabas/lynx_machine.vhd` — `LynxTop` с отключёнными savestates / rewind / читами / FPS / турбо.
- `src/Makefile`: `make lynx-xst`, `make lynx-report`.

**Итог Ф0 (2026-11-27, ветка f0-import).** Импорт — коммит «Import the AtariLynx_MiSTer RTL (3708e45) unchanged» (что взято — `upstream/SOURCE.txt`). Правка одна: `dpram.vhd` — altsyncram (altera_mf) заменён выводимой двухпортовой памятью (запись-первой на обоих портах, как `NEW_DATA` у altsyncram); неиспользуемый `dpram_dif` убран. Остальной VHDL XST читает как есть (VHDL-93, `textio` только под `translate_off`).

`src/rtl/karabas/lynx_machine.vhd` — `LynxTop` с константами на входах savestates, rewind, читов, FPS, турбо, перемотки, ComLynx. Регистры savestate (`eReg_SS`) без загрузки состояния держат значение по умолчанию — XST сводит их к константам (Xst:1293), это и есть поведение MiSTer без savestate. `cd src && make lynx-xst lynx-report`, ~3 мин, xc6slx25-2, `-iobuf NO`:

| Сборка | LUT | FF | RAMB16 | DSP48 | XST, МГц |
|---|---|---|---|---|---|
| `lynx_machine` | 8 856 (58 %) | 4 009 | 33 | 3 | 91 |

RAMB16: ОЗУ 64 КБ (32) + тень регистров. Для платы остаётся ~19 RAMB16 (OSD, MCU, звук) — кадр в SRAM, как решено. Следующая — Ф1 (симуляция).

### Ф1. Симуляция
- GHDL или Verilator (через GHDL-синтез / свой C++ стенд): прогон boot ROM-заменителя или BS93-программы без boot ROM, кадр в PNG.
- Свои тестовые программы (cc65 / свой ассемблер), проверка кадра и звука.

**Итог Ф1 (2026-11-27, ветка f1-sim).** Программы BS93 (заголовок `80 08`, адрес загрузки, длина, «BS93») ядро MiSTer само копирует в ОЗУ при загрузке файла и стартует с адреса загрузки (`header.vhd`, `custom_PCuse`) — **boot ROM для них не нужен**, ни в симуляции, ни на плате. Регистры Mikey после сброса нули: тестовые программы делают настройку дисплея, как boot ROM (`lynx_init` в `tests/lynx.h.asm`: TIM0 $9E/$18, TIM2 $68/$1F, PBKUP $29, DISPCTL $0D).

- `src/sim/run_sim.sh FILE [--frames N] [--ppm P] [--bios F] [--wav F] [--joy MASK@FRAME]`: VHDL машины → `ghdl --synth --out=verilog` (≈1 с) → Verilator + `sim_lynx.cpp` (загрузка словами как у платы, ПЗУ картриджа по `rom_req`, кадры PPM, CRC, диапазон звука). ~4 с на кадр (модель поблочная после ghdl-синтеза).
- `src/sim/dpram_sim.vhd` — `dpram` для ghdl (один порт записи, b главнее; одинаковые такты портов): VHDL-2008 не берёт простые shared variable, а ghdl-синтез — две записи в одном процессе.
- `src/sim/run_ghdl.sh` — та же машина событийным GHDL (~1 мин на кадр), сверка: кадры совпали с Verilator бит в бит.
- Правки `-- karabas:` для GHDL (строже ModelSim автора к диапазонам integer в портах): `fpsoverlay.vhd` (координаты в оверлей через сигналы 0..2047 / 0..1023), `lynxTop.vhd` (`savestate_number` в statemanager через integer-сигнал). XST после правок тот же: 8 856 LUT.
- `src/sim/run_checks.sh` (~45 с, по 2 модели сразу, `check.py`): **bars** (16 полос, порядок R G B палитры, меандр канала 0 ±2048), **sprite** (буквальный 4 bpp спрайт Suzy 16 × 8 точно на 72..87 × 47..54), **irq** (прерывание таймера 2 раз в кадр, векторы из ОЗУ через MAPCTL), **input** (биты JOYSTICK / SWITCHES от кнопок) — все PASS.

Не проверено в симуляции: `.lnx` через boot ROM и чтение картриджа (нужен `lynxboot.img` пользователя) — на плате в Ф2.

### Ф2. Верх Mini G
- Клоки, SDRAM для картриджа, SRAM-кадр, FL-слоты (картридж, boot ROM), HID (крестовина, A / B, Option 1 / 2, Pause), OSD (поворот, флик), звук HDMI / I2S, базовый набор платы.
- Проверка на плате (спросить перед стендом).

### Ф3. Go / Mini, README, релиз
- `mktops.py`, сборка всех плат, README en / ru, релиз через karabas-go (спросить про публичность).
