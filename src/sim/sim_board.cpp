// Verilator harness of sim_board.v (the board path): clk_m 64 MHz and clk_65 65 MHz as two
// unrelated clocks (picosecond time), the file through the LD port as kg_mcu2 gives it (a byte
// every 64 clk_m), the boot ROM first when given; the 1024 x 768 output of lynx_fb is captured per
// output frame (PPM), with the bounding box of the non-black picture.
//   sim_board FILE [--bios F] [--frames N] [--ppm P] [--rot R] [--joy MASK@FRAME]
#include "Vsim_board.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>

static Vsim_board *m;
static uint64_t t_ps = 0, next_m = 0, next_65 = 0;
static const uint64_t HALF_M = 7812, HALF_65 = 7692;   // ps
static bool clk_m = false, clk_65 = false;
static uint64_t cyc_m = 0;
static std::vector<uint32_t> frame(1024 * 768);
static int out_frames = 0, want_frames = 3;
static const char *ppm = nullptr;
static int de_x = 0, de_y = 0, prev_vs = 0, prev_de = 0;
static bool started = false;

// on each rising clk_65 (after eval): the registered outputs of lynx_fb
static void video_edge() {
	if (m->vs && !prev_vs) {
		if (started) {
			int x0 = 1024, y0 = 768, x1 = -1, y1 = -1;
			for (int y = 0; y < 768; y++)
				for (int x = 0; x < 1024; x++)
					if (frame[y * 1024 + x]) {
						if (x < x0) x0 = x;
						if (x > x1) x1 = x;
						if (y < y0) y0 = y;
						if (y > y1) y1 = y;
					}
			uint32_t h = 0;
			for (auto p : frame) h = h * 31 + p;
			printf("out frame %d at clk_m %llu: lines %d, picture x %d..%d y %d..%d hash %08x\n", out_frames,
			       (unsigned long long)cyc_m, de_y, x0, x1, y0, y1, h);
			if (ppm) {
				char name[512]; snprintf(name, sizeof name, "%s_%d.ppm", ppm, out_frames);
				FILE *f = fopen(name, "wb");
				fprintf(f, "P6\n1024 768\n255\n");
				for (auto p : frame) { uint8_t c[3] = {(uint8_t)(p >> 16), (uint8_t)(p >> 8), (uint8_t)p}; fwrite(c, 1, 3, f); }
				fclose(f);
			}
			out_frames++;
		}
		started = true;
		de_y = 0;
		std::fill(frame.begin(), frame.end(), 0);
	}
	if (m->de) {
		if (!prev_de) de_x = 0;
		if (de_x < 1024 && de_y < 768) frame[de_y * 1024 + de_x] = m->rgb;
		de_x++;
	}
	else if (prev_de) de_y++;
	prev_de = m->de;
	prev_vs = m->vs;
}

int main(int argc, char **argv) {
	Verilated::commandArgs(argc, argv);
	if (argc < 2) { fprintf(stderr, "usage: sim_board FILE [--bios F] [--frames N] [--ppm P] [--rot R]\n"); return 2; }
	const char *cart = argv[1], *bios = nullptr;
	int rot = 0;
	std::vector<std::pair<int, int>> joy;
	for (int i = 2; i < argc; i++) {
		if (!strcmp(argv[i], "--frames") && i + 1 < argc) want_frames = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--ppm") && i + 1 < argc) ppm = argv[++i];
		else if (!strcmp(argv[i], "--bios") && i + 1 < argc) bios = argv[++i];
		else if (!strcmp(argv[i], "--rot") && i + 1 < argc) rot = atoi(argv[++i]);
		else if (!strcmp(argv[i], "--joy") && i + 1 < argc) {
			int mask, fr; if (sscanf(argv[++i], "%i@%d", &mask, &fr) == 2) joy.push_back({fr, mask});
		}
	}
	auto load = [](const char *n) {
		std::vector<uint8_t> v; FILE *f = fopen(n, "rb");
		if (!f) { fprintf(stderr, "cannot open %s\n", n); exit(2); }
		int c; while ((c = fgetc(f)) != EOF) v.push_back(c); fclose(f); return v;
	};
	std::vector<uint8_t> file = load(cart), boot;
	if (bios) boot = load(bios);

	m = new Vsim_board;
	m->rot = rot;
	// the loader schedule: (kind, bytes)
	struct Job { int kind; std::vector<uint8_t> *data; };
	std::vector<Job> jobs;
	if (bios) jobs.push_back({2, &boot});
	jobs.push_back({1, &file});
	size_t job = 0, pos = 0;
	int gap = 0, phase = 0;   // phase 0: before (idle), 1: active, 2: after
	uint64_t limit = (uint64_t)(want_frames + 3) * 1100000ull + file.size() * 70ull;

	while (out_frames < want_frames && cyc_m < limit) {
		uint64_t t = next_m < next_65 ? next_m : next_65;
		t_ps = t;
		if (t == next_m) {
			clk_m = !clk_m; next_m += HALF_M;
			m->clk_m = clk_m;
			if (clk_m) {
				cyc_m++;
				// the LD port, set after the edge (as registered outputs of kg_mcu2)
				m->ld_wr = 0;
				if (job < jobs.size()) {
					if (++gap >= 64) {
						gap = 0;
						if (phase == 0) { m->ld_kind = jobs[job].kind; m->ld_active = 1; phase = 1; pos = 0; }
						else if (phase == 1) {
							if (pos < jobs[job].data->size()) {
								m->ld_addr = pos; m->ld_data = (*jobs[job].data)[pos]; m->ld_wr = 1; pos++;
							} else { m->ld_active = 0; phase = 0; job++; }
						}
					}
				}
				int mask = 0;
				for (auto &j : joy) if (out_frames >= j.first) mask = j.second;
				m->pad = mask;
			}
		}
		if (t == next_65) {
			clk_65 = !clk_65; next_65 += HALF_65;
			m->clk_65 = clk_65;
		}
		m->eval();
		if (t == next_65 - HALF_65 && clk_65) video_edge();
	}
	printf("sdram errors %u, m_reset %d, cart_ready %d\n", m->sdram_errors, m->m_reset_o, m->cart_ready);
	if (out_frames < want_frames) { printf("TIMEOUT\n"); return 1; }
	delete m;
	return 0;
}
