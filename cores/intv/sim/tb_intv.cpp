// SPDX-License-Identifier: GPL-3.0-or-later
// System bench of the Intellivision core (run.sh): the app's load sequence through the register block (stand-in EXEC, GROM, a
// cartridge), a DDR2 model on c_* and e_*, then the machine runs and the bench checks: the loader is ready without an error, the
// stand-in EXEC read the cartridge's first word through intv_mem and made it the border colour, and the frame writer published frames
// whose border pixels have that colour (RGB565), while the playfield's are black or the background.
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <deque>
#include <unordered_map>
#include "Vtb_top.h"
#include "verilated.h"

static Vtb_top *t;
static uint64_t now = 0;                                // ps
static const uint64_t P_CPU = 10000, P_I = 23276, P_UI = 13333;
static uint64_t n_cpu = 0, n_i = 0, n_ui = 0;           // next rising edge (half periods below)
static std::unordered_map<uint32_t, std::vector<uint8_t>> mem;   // 16-byte lines by byte address >> 4
struct Rd { int due; uint32_t line; };
static std::deque<Rd> rq;
static int ui_count = 0;
static uint64_t cpu_edges = 0;

static std::vector<uint8_t> &line(uint32_t l) { auto &v = mem[l]; if (v.empty()) v.assign(16, 0); return v; }
static void mig_write(uint32_t caddr, const uint32_t *d, uint32_t mask)
{
    auto &v = line((caddr * 2) >> 4);
    for (int b = 0; b < 16; b++) if (!((mask >> b) & 1)) v[b] = (d[b / 4] >> (8 * (b % 4))) & 0xFF;
}

static void ui_edge()
{
    ui_count++;
    if (t->c_en && t->c_rdy) {
        if (t->c_cmd == 1) rq.push_back({ui_count + 12, (uint32_t)((t->c_addr * 2) >> 4)});
        else mig_write(t->c_addr, t->c_wdf_data.data(), t->c_wdf_mask);
    }
    if (t->e_en && t->e_rdy && t->e_cmd == 0) mig_write(t->e_addr, t->e_wdf_data.data(), t->e_wdf_mask);
}

// one step: advance to the next clock edge (both edges of every clock), evaluate
static void step()
{
    uint64_t nc = n_cpu, ni = n_i, nu = n_ui;
    uint64_t m = std::min(nc, std::min(ni, nu));
    now = m;
    bool rc = false, ru = false;
    if (n_cpu == m) { t->cpu_clk = !t->cpu_clk; n_cpu += P_CPU / 2; rc = t->cpu_clk; }
    if (n_i == m)   { t->iclk = !t->iclk; n_i += P_I / 2; }
    if (n_ui == m)  { t->ui_clk = !t->ui_clk; n_ui += P_UI / 2; ru = t->ui_clk; }
    if (ru) {       // model's outputs change just after the edge: sample the DUT's outputs before the edge's eval
        ui_edge();
    }
    t->eval();
    if (ru) {
        t->c_rd_valid = 0;
        if (!rq.empty() && rq.front().due <= ui_count) {
            auto &v = line(rq.front().line);
            uint32_t *d = t->c_rd_data.data();
            for (int w = 0; w < 4; w++) d[w] = v[4*w] | (v[4*w+1] << 8) | (v[4*w+2] << 16) | ((uint32_t)v[4*w+3] << 24);
            t->c_rd_valid = 1;
            rq.pop_front();
        }
        t->c_rdy = (rand() % 4) != 0;
        t->e_rdy = (rand() % 3) != 0;
        t->eval();
    }
    if (rc) cpu_edges++;
}
static void cpu_cycles(uint64_t n) { uint64_t e = cpu_edges + n; while (cpu_edges < e) step(); }

static void wr(uint32_t a, uint8_t d)
{
    t->cw_addr = a; t->cw_wdata = d; t->cw_we = 1;
    cpu_cycles(1);
    t->cw_we = 0;
    for (int i = 0; i < 100000; i++) { if (t->cw_ack) { cpu_cycles(1); return; } cpu_cycles(1); }
    printf("FAIL: no ack for write %03x\n", a); exit(1);
}
static uint8_t rd(uint32_t a)
{
    t->cw_addr = a; t->cw_re = 1;
    cpu_cycles(1);
    t->cw_re = 0;
    for (int i = 0; i < 1000; i++) { if (t->cw_ack) { uint8_t v = t->cw_rdata; cpu_cycles(1); return v; } cpu_cycles(1); }
    printf("FAIL: no ack for read %03x\n", a); exit(1);
}
static void wr32(uint32_t a, uint32_t v) { for (int i = 0; i < 4; i++) wr(a + i, (v >> (8 * i)) & 0xFF); }
static uint32_t rd32(uint32_t a) { uint32_t v = 0; for (int i = 3; i >= 0; i--) v = (v << 8) | rd(a + i); return v; }
static void stream(uint32_t slot, const std::vector<uint8_t> &d)
{
    wr32(0x0B4, slot << 24);
    for (uint8_t b : d) wr(0x0B8, b);
}
static std::vector<uint8_t> load(const char *p)
{
    FILE *f = fopen(p, "rb"); if (!f) { printf("FAIL: %s\n", p); exit(1); }
    std::vector<uint8_t> v; int c; while ((c = fgetc(f)) != EOF) v.push_back((uint8_t)c); fclose(f); return v;
}
static uint16_t px(uint32_t base, int x, int y)
{
    uint32_t a = base + (uint32_t)y * 336 * 2 + (uint32_t)x * 2;
    auto &v = line(a >> 4);
    return v[a & 15] | (v[(a & 15) + 1] << 8);
}

int main(int argc, char **argv)
{
    Verilated::commandArgs(argc, argv);
    t = new Vtb_top;
    t->irst = 1; t->c_rdy = 1; t->e_rdy = 1;
    cpu_cycles(3000);
    t->irst = 0;
    cpu_cycles(1000);
    int bad = 0;
    uint32_t id = rd32(0x000);
    printf("ID %08x\n", id); bad += id != 0x56544E49;
    wr(0x0A0, 0x01);                       // hold
    wr(0x0B0, 0x04);                       // len_valid 0, len_chk 1
    std::vector<uint8_t> exec = load(argc > 1 ? argv[1] : "exec_test.bin");
    stream(2, exec);
    printf("EXEC streamed, %zu bytes, %.2f ms\n", exec.size(), now / 1e9);
    stream(3, std::vector<uint8_t>(2048, 0));
    std::vector<uint8_t> cart;
    for (int i = 0; i < 4096; i++) { cart.push_back(0x00); cart.push_back(0x02); }   // $0002 red, 4K words: $5000-$5FFF
    stream(0, cart);
    wr32(0x0BC, (uint32_t)cart.size());
    wr32(0x0D0, 0);
    wr(0x0B0, 0x05);                       // len_valid rises: the loader's finish
    cpu_cycles(2000000);                   // 20 ms
    uint8_t st = rd(0x0A4);
    printf("STATUS %02x LD_ERR %02x LD_FMT %02x\n", st, rd(0x0A5), rd(0x0A6));
    bad += !(st & 0x04);                   // cartridge ready
    wr(0x0A0, 0x00);                       // run
    cpu_cycles(6000000);                   // 60 ms
    st = rd(0x0A4);
    uint32_t frames = rd32(0x0A8);
    uint8_t lat = rd(0x0C0), seq = rd(0x0C1);
    uint32_t base = rd32(0x0C4), stride = rd32(0x0C8);
    printf("STATUS %02x frames %u latest %02x seq %u overruns %u fb %08x/%08x, %.2f ms simulated\n", st, frames, lat, seq,
           rd(0x0C2) | (rd(0x0C3) << 8), base, stride, now / 1e9);
    bad += st & 0x01;                      // out of reset
    printf("MEM_DIAG max %u clk, slow %u, late %u\n", rd(0x0E0) | (rd(0x0E1) << 8), rd(0x0E2) | (rd(0x0E3) << 8), rd(0x0E4) | (rd(0x0E5) << 8));
    bad += !(lat & 0x80);
    uint32_t b = base + (lat & 3) * stride;
    uint16_t c0 = px(b, 0, 0), c1 = px(b, 170, 4), c2 = px(b, 3, 100), c3 = px(b, 335, 209), c4 = px(b, 170, 100);
    printf("pixels: (0,0) %04x (170,4) %04x (3,100) %04x (335,209) %04x playfield (170,100) %04x\n", c0, c1, c2, c3, c4);
    bad += c0 != 0xF9E2 || c1 != 0xF9E2 || c2 != 0xF9E2 || c3 != 0xF9E2;
    // freeze: CTRL b1, STATUS b1 must follow
    wr(0x0A0, 0x02); cpu_cycles(20000);
    st = rd(0x0A4); printf("frozen STATUS %02x\n", st); bad += !(st & 0x02);
    wr(0x0A0, 0x00); cpu_cycles(20000);
    st = rd(0x0A4); printf("running STATUS %02x\n", st); bad += st & 0x02;
    // the dump of the picture (PPM) for a look
    FILE *f = fopen("frame.ppm", "wb");
    fprintf(f, "P6 336 210 255\n");
    for (int y = 0; y < 210; y++) for (int x = 0; x < 336; x++) {
        uint16_t p = px(b, x, y);
        fputc(((p >> 11) & 31) << 3, f); fputc(((p >> 5) & 63) << 2, f); fputc((p & 31) << 3, f);
    }
    fclose(f);
    printf("tb_intv: %s\n", bad ? "FAIL" : "PASS");
    delete t;
    return bad ? 1 : 0;
}
