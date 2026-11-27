# Ядро Atari Lynx для Karabas Go / Mini / Mini G

[English version](README.md)

Портативная приставка Atari Lynx для плат семейства Karabas Go (Xilinx Spartan-6 XC6SLX25). Порт [ядра Atari Lynx для MiSTer](https://github.com/MiSTer-devel/AtariLynx_MiSTer) (Robert Peip, GPL-2) с обвязкой плат из [karabas-go-modules](https://github.com/andykarpov/karabas-go-modules).

| Плата | Файл ядра | Видео | Звук |
|---|---|---|---|
| Karabas Go | `lynx.kg` | VGA | I2S ЦАП (PCM5102) |
| Karabas Mini | `lynx.kg` | HDMI | HDMI, аналоговый выход (сигма-дельта), линейный вход |
| Karabas Mini G | `lynx.kg` | HDMI | HDMI, I2S ЦАП, линейный вход |

Файл ядра лежит в `src/`. Загрузочного ПЗУ Lynx и образов игр в комплекте нет.

- **Игры** (`.lnx` с заголовком LYNX, `.lyx` без заголовка, homebrew `.o` в формате BS93): положите на SD-карту в `/atarilynx`.
- **Boot ROM:** картриджам (`.lnx`, `.lyx`) нужно загрузочное ПЗУ Lynx, `lynxboot.img` (512 байт, Atari; MD5 `fcd403db69f54290b51035d82f835e7b`). Снимите его со своей приставки, положите в `/atarilynx/bios` и выберите в пункте OSD «Boot ROM» до запуска картриджа.
- **Homebrew в формате BS93** (`.o`) идёт без boot ROM: ядро само копирует программу в ОЗУ и запускает её.

Состояние: проверено на Mini G (игры с boot ROM, свои тестовые программы). Сборки для Go и Mini на плате ещё не запускались.

## Возможности

- **Машина:** 65C02, Suzy (спрайты, математика), Mikey (таймеры, дисплей, 4 канала звука в стерео) ядра MiSTer; картриджи до 1 МБ в SDRAM; ОЗУ 64 КБ в блочной памяти.
- **Видео:** 1024 × 768, 60 Гц (HDMI на Mini / Mini G, VGA на Go). Картинка 160 × 102 увеличена в 6 раз (960 × 612). Lynx меняет частоту кадров (50–79 Гц): буфер держит три кадра и показывает последний готовый, так что картинка не рвётся.
- **Поворот:** 90 / 270 градусов для игр, в которые играют, повернув Lynx (Klax, Gauntlet…): картинка 102 × 160 увеличена в 4 раза, направления крестовины поворачиваются вместе с ней.

## Управление

| Lynx | Геймпад | Клавиатура |
|---|---|---|
| Крестовина | крестовина | стрелки |
| A | A | Z |
| B | B | X |
| Option 1 | C, X | 1, C |
| Option 2 | Y, Z | 2, V |
| Pause | Start | Enter, P |

Menu+Esc открывает список файлов ядра (OSD), F12 — сброс машины.

## OSD

| Пункт | Значения |
|---|---|
| Rotate | Off / 90 / 270 |
| Boot ROM | ваш `lynxboot.img` |
| Reset | F12 |

## Пока нет

Savestates, перемотка назад, читы, турбо CPU, ускорение, сохранения в EEPROM некоторых картриджей, ComLynx (две платы), смешивание кадров. См. [docs/BACKLOG.md](docs/BACKLOG.md).

## Сборка

ISE 14.7: `cd src && make` (все платы) или `make minig` / `make go` / `make mini`. XST читает VHDL ядра MiSTer напрямую. Верхи Go и Mini делает из верха Mini G `src/tools/mktops.py`. Симуляция (синтез GHDL в Verilog, Verilator, свои тестовые программы на dasm): `src/sim/run_checks.sh` (машина) и `src/sim/run_board_checks.sh` (путь платы: загрузчик, SDRAM, буфер кадра, поворот). План и заметки порта: [docs/PLAN.md](docs/PLAN.md).

## Лицензия

GPL v2 (`LICENSE`), как у ядра MiSTer.
