// Verilator harness of lynx_machine (the ghdl --synth Verilog of the machine).
//   sim_lynx FILE [--frames N] [--ppm PREFIX] [--bios FILE] [--wav FILE] [--joy MASK@FRAME ...]
// Loads FILE (.lnx / BS93 .o) like the board loader (16-bit words at byte addresses,
// reset held), serves rom_req from it, writes frame N to PREFIX_N.ppm, prints a CRC
// per frame and the audio range, optionally the audio as a .wav (64 MHz / 1452 = 44.1 kHz).
#include "Vlynx_machine.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <string>
#include <vector>

static Vlynx_machine *m;
static uint64_t cycles;

static void tick() {
	m->clk = 0; m->eval();
	m->clk = 1; m->eval();
	cycles++;
}

static std::vector<uint8_t> load(const char *name) {
	std::vector<uint8_t> v;
	FILE *f = fopen(name, "rb");
	if (!f) { fprintf(stderr, "cannot open %s\n", name); exit(2); }
	int c;
	while ((c = fgetc(f)) != EOF) v.push_back((uint8_t)c);
	fclose(f);
	return v;
}

static uint32_t crc32(const uint16_t *p, int n) {
	uint32_t c = 0xFFFFFFFF;
	for (int i = 0; i < n; i++)
		for (int b = 0; b < 2; b++) {
			c ^= (p[i] >> (8 * b)) & 0xFF;
			for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xEDB88320 & -(c & 1));
		}
	return ~c;
}

static void wav_header(FILE *f, uint32_t samples) {
	uint32_t data = samples * 4, rate = 44077;
	fwrite("RIFF", 1, 4, f); uint32_t v = 36 + data; fwrite(&v, 4, 1, f);
	fwrite("WAVEfmt ", 1, 8, f); v = 16; fwrite(&v, 4, 1, f);
	uint16_t s = 1; fwrite(&s, 2, 1, f); s = 2; fwrite(&s, 2, 1, f);
	fwrite(&rate, 4, 1, f); v = rate * 4; fwrite(&v, 4, 1, f);
	s = 4; fwrite(&s, 2, 1, f); s = 16; fwrite(&s, 2, 1, f);
	fwrite("data", 1, 4, f); fwrite(&data, 4, 1, f);
}

int main(int argc, char **argv) {
	Verilated::commandArgs(argc, argv);
	if (argc < 2) { fprintf(stderr, "usage: sim_lynx FILE [--frames N] [--ppm PREFIX] [--bios FILE] [--wav FILE] [--joy MASK@FRAME]\n"); return 2; }
	const char *cart = argv[1], *ppm = nullptr, *bios = nullptr, *wav = nullptr;
	int frames = 3;
	std::vector<std::pair<int, int>> joy; // (frame, mask): up down left right a b opt1 opt2 pause = bits 0..8
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "--frames") && i + 1 < argc) frames = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--ppm") && i + 1 < argc) ppm = argv[++i];
		else if (!strcmp(argv[i], "--bios") && i + 1 < argc) bios = argv[++i];
		else if (!strcmp(argv[i], "--wav") && i + 1 < argc) wav = argv[++i];
		else if (!strcmp(argv[i], "--joy") && i + 1 < argc) {
			int mask, fr; if (sscanf(argv[++i], "%i@%d", &mask, &fr) == 2) joy.push_back({fr, mask});
		}
	}
	m = new Vlynx_machine;
	m->reset = 1; m->pause = 0;
	for (int i = 0; i < 8; i++) tick();

	if (bios) {
		std::vector<uint8_t> b = load(bios);
		for (int i = 0; i < 512 && i < (int)b.size(); i++) {
			m->bios_wraddr = i; m->bios_wrdata = b[i]; m->bios_wr = 1; tick();
			m->bios_wr = 0; tick();
		}
	}
	std::vector<uint8_t> rom = load(cart);
	size_t n = rom.size();
	rom.resize(1 << 20, 0xFF);
	for (size_t a = 0; a < n; a += 2) {
		m->romwrite_addr = a; m->romwrite_data = rom[a] | (rom[a + 1] << 8);
		m->romsize = a; m->romwrite_wren = 1; tick();
		m->romwrite_wren = 0; tick(); tick(); tick();
	}
	for (int i = 0; i < 16; i++) tick();
	m->reset = 0;
	printf("file %s: %zu bytes\n", cart, n);

	static uint16_t fb[16320];
	int frame = 0, pend = 0, amin = 0, amax = 0;
	uint32_t rom_a = 0;
	FILE *fw = nullptr; uint32_t wav_n = 0; int wav_div = 0;
	if (wav) { fw = fopen(wav, "wb"); wav_header(fw, 0); }
	uint64_t limit = (uint64_t)(frames + 2) * 1400000;
	while (frame < frames && cycles < limit) {
		int mask = 0;
		for (auto &j : joy) if (frame >= j.first) mask = j.second;
		m->joy_up = mask & 1; m->joy_down = (mask >> 1) & 1; m->joy_left = (mask >> 2) & 1; m->joy_right = (mask >> 3) & 1;
		m->key_a = (mask >> 4) & 1; m->key_b = (mask >> 5) & 1; m->option1 = (mask >> 6) & 1; m->option2 = (mask >> 7) & 1;
		m->key_pause = (mask >> 8) & 1;
		// cartridge ROM: the byte 2 clocks after the request
		m->rom_ack = 0;
		if (m->rom_req) { pend = 2; rom_a = m->rom_addr; }
		else if (pend && --pend == 0) { m->rom_byte = rom[rom_a & 0xFFFFF]; m->rom_ack = 1; }
		tick();
		int al = (int16_t)m->audio_l;
		if (al < amin) amin = al;
		if (al > amax) amax = al;
		if (fw && ++wav_div == 1452) {
			wav_div = 0; int16_t s[2] = {(int16_t)m->audio_l, (int16_t)m->audio_r};
			fwrite(s, 2, 2, fw); wav_n++;
		}
		if (m->pixel_we) {
			fb[m->pixel_addr % 16320] = m->pixel_data;
			if (m->pixel_addr == 16319) {
				printf("frame %d at clk %llu crc %08x audio %d .. %d\n", frame, (unsigned long long)cycles,
				       crc32(fb, 16320), amin, amax);
				if (ppm) {
					char name[512]; snprintf(name, sizeof name, "%s_%d.ppm", ppm, frame);
					FILE *f = fopen(name, "wb");
					fprintf(f, "P6\n160 102\n255\n");
					for (int i = 0; i < 16320; i++) {
						uint16_t p = fb[i]; // R 11:8, G 7:4, B 3:0
						uint8_t c[3] = {(uint8_t)(((p >> 8) & 15) * 17), (uint8_t)(((p >> 4) & 15) * 17), (uint8_t)((p & 15) * 17)};
						fwrite(c, 1, 3, f);
					}
					fclose(f);
				}
				amin = amax = 0;
				frame++;
			}
		}
	}
	if (fw) { fseek(fw, 0, SEEK_SET); wav_header(fw, wav_n); fclose(fw); }
	if (frame < frames) { printf("TIMEOUT: %d frames in %llu clocks\n", frame, (unsigned long long)cycles); return 1; }
	delete m;
	return 0;
}
