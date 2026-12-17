// SPDX-License-Identifier: GPL-3.0-or-later
// The Intellivision descriptor and its code (the tables are the same as desc.toml's, which the packers put into the .cor as record 6). Modelled on
// MultiCore's ColecoVision app (cores/coleco/app/lib/coleco.cc).
//
// The machine is openFPGA-Intellivision's (cores/intv/rtl): its loader takes the files as the Analogue Pocket's data slots deliver them, one byte at a
// time with the slot in the address's top bits (intv_loader.sv): 0 the cartridge (.int / .bin raw, .rom Intellicart, .luigi LTO Flash), 1 its .cfg,
// 2 EXEC, 3 GROM, 4 the ECS ROM, 5 the Intellivoice's SP0256-012 ROM. The register block (cores/intv/rtl/trx/intv_regs.v) hands each LD_DATA write to the
// loader and acknowledges it when the machine's clock took it, so this code just writes the bytes. When the files are in, a rising LD_CTRL.len_valid with
// CART_LEN / CFG_LEN runs the loader's finish (CRC, the mapping table, the cartridge RAM), which releases the machine; a finish without a cartridge (length
// 0) leaves the machine at the EXEC's title screen. The ROMs (never in the repository) come from the stick: exec.bin and grom.bin, required;
// sp0256-012.bin (Intellivoice) and ecs.bin (ECS), optional.
#include "hk_defaults.h"
#include "ctx.h"
#include "boot.h"
#include "engines.h"
#include "intv_regs.h"
#include "ops_glue.h"
#include "pad.h"
#include "picture.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

struct IntvState {
    bool cart;                                 // a cartridge is loaded
    uint32_t cart_len, cfg_len;                // what the next finish is told
    char cart_name[56];
    char cart_path[FS_PATH_MAX];
};

static IntvState *iv_state(CoreCtx *c)
{
    if (!c->state) {
        c->state = new IntvState();
        memset(c->state, 0, sizeof(IntvState));
    }
    return (IntvState *)c->state;
}

// ---- the loader's byte stream -----------------------------------------------------------------------------------------------------
static void wr32(CoreCtx *c, uint32_t reg, uint32_t v)
{
    for (int i = 0; i < 4; i++) {
        c->io->wr(reg + (uint32_t)i, (uint8_t)(v >> (8 * i)));
    }
}

static void stream_at(CoreCtx *c, uint32_t slot, uint32_t off)
{
    wr32(c, IV_LD_ADDR, (slot << 24) | (off & 0x00FFFFFFu));
}

static void stream_bytes(CoreCtx *c, const uint8_t *p, uint32_t n)
{
    for (uint32_t i = 0; i < n; i++) {
        c->io->wr(IV_LD_DATA, p[i]);
    }
}

static int stream_file(CoreCtx *c, CoreFile *f, uint32_t slot, uint32_t n, const char *what, char *msg, int msglen)
{
    static uint8_t chunk[4096];
    stream_at(c, slot, 0);
    for (uint32_t o = 0; o < n; o += sizeof(chunk)) {
        uint32_t k = n - o < sizeof(chunk) ? n - o : (uint32_t)sizeof(chunk);
        if (!f->read(o, chunk, k)) {
            snprintf(msg, msglen, "cannot read the %s (the medium is gone?)", what);
            return 1;
        }
        stream_bytes(c, chunk, k);
    }
    return 0;
}

// ---- settings ----------------------------------------------------------------------------------------------------------------------
static const char *const auto_names[] = { "Auto (by cartridge)", "On", "Off" };
static const char *const vsound_names[] = { "Clean", "Chip DAC (7-bit)" };
static const char *const level_names[] = { "Off", "Half", "Normal", "Loud", "Loudest" };
static const char *const joy_names[] = { "Normal", "Swapped" };    // Normal: C64 port 2 = player 1 (the left controller)
static const char *const padmap_names[] = { "Default", "Custom" };
// The video system of the host's outputs (HDMI and the A/V port): the Intellivision makes an NTSC picture, 59.93 frames a second, whatever is set
// here; a 50 Hz output drops every sixth frame (scrolling judders), so NTSC is the default. As Alex's SNES and our Vectrex: picture_set_system
// only (0 PAL, 1 NTSC: picture.h), no C64_VIDEOFORMAT write, so sys_clk (the HDMI synthesizer's reference) stays PAL and 60 Hz HDMI is a true
// ~59.8 Hz; VMODE b0 picks the matching idle raster, whose line count sets the A/V port's and the menu's rate. PAL-60 stays (unlike our
// Vectrex): the host's PAL-60 row, PAL colour on the A/V port at 60 Hz, with the 60 Hz raster. Order kept, so stored settings keep their meaning.
static const char *const vsys_names[] = { "NTSC (60 Hz)", "PAL-60 (60 Hz)", "PAL (50 Hz)" };
static const int vsys_mode[3] = { 1, 2, 0 };
static int op_set_system(CoreCtx *c, const OpArgs &a, OpOut &)
{
    const int v = a.i(0);
    const int sys = vsys_mode[v < 0 || v > 2 ? 0 : v];
    picture_set_system(c, sys);
    c->io->wr(IV_VMODE, sys != 0 ? 1 : 0);
    return OPE_OK;
}
static const ArgSpec vsys_arg[] = { ARG_INT("value", 0, 2) };
static const RegBind b_ecs = { IV_CFG0, 0, 3, 0 };
static const RegBind b_voice = { IV_CFG0, 2, 3, 0 };
static const RegBind b_joy = { IV_CFG0, 4, 1, 0 };
static const RegBind b_dac = { IV_CFG0, 5, 1, 0 };
static const RegBind b_vlev = { IV_CFG1, 0, 7, 0 };
static const RegBind b_elev = { IV_CFG1, 3, 7, 0 };
static const Setting settings[8] = {
    { "Video system", vsys_names, 3, 0, WHEN_LIVE, "intv.set_system" },
    { "ECS", auto_names, 3, 0, WHEN_RESET, 0, &b_ecs, 0, 0 },
    { "Intellivoice", auto_names, 3, 0, WHEN_RESET, 0, &b_voice, 0, 0 },
    { "Voice sound", vsound_names, 2, 0, WHEN_LIVE, 0, &b_dac, 0, "audio" },
    { "Voice level", level_names, 5, 4, WHEN_LIVE, 0, &b_vlev, 0, "audio" },
    { "ECS level", level_names, 5, 2, WHEN_LIVE, 0, &b_elev, 0, "audio" },
    { "Joystick ports", joy_names, 2, 0, WHEN_LIVE, 0, &b_joy, 0, "input" },
    { "Pad map", padmap_names, 2, 0, WHEN_LIVE, "pad.set_map", 0, 0, "input" },
};

// ---- the USB pads (pad.h) ----------------------------------------------------------------------------------------------------------
// bit n of IV_PAD1/2 (cores/intv/rtl/trx/intv_input.v). Default map by position (an Xbox pad: A top buttons, B lower right, X lower left,
// Y Enter, LB Clear, RB 0, Back 1, Start 2); 3-6 have no default and can be given buttons with "Map buttons"; the rest of the keypad is on the
// C64 keyboard.
static const char *const pad_names[16] = { "Up", "Down", "Left", "Right", "Top buttons", "Lower left", "Lower right", "Clear",
                                           "Enter", "0", "1", "2", "3", "4", "5", "6" };
static const uint8_t pad_def[16] = { PAD_SRC_UP, PAD_SRC_DOWN, PAD_SRC_LEFT, PAD_SRC_RIGHT, PAD_D3_BOTTOM, PAD_D3_LEFT, PAD_D3_RIGHT, PAD_D3_L,
                                     PAD_D3_TOP, PAD_D3_R, PAD_D3_SELECT, PAD_D3_START, PAD_SRC_NONE, PAD_SRC_NONE, PAD_SRC_NONE, PAD_SRC_NONE };
static const PadSpec pad_spec = { { IV_PAD1, IV_PAD2 }, 16, pad_names, pad_def };

// ---- the ROMs ------------------------------------------------------------------------------------------------------------------------
static int put_rom(CoreCtx *c, const OpArgs &a, OpOut &o, uint32_t slot, uint32_t size, const char *role)
{
    if (a.len(0) != size) {
        snprintf(o.msg, o.msglen, "%s: %u bytes, the machine takes %u", role, (unsigned)a.len(0), (unsigned)size);
        return OPE_FAILED;
    }
    stream_at(c, slot, 0);
    stream_bytes(c, a.p(0), size);
    printf("[intv] %s: %u bytes into slot %u\n", role, (unsigned)size, (unsigned)slot);
    return OPE_OK;
}
static int op_put_exec(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_rom(c, a, o, IV_SLOT_EXEC, 8192, "EXEC"); }
static int op_put_grom(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_rom(c, a, o, IV_SLOT_GROM, 2048, "GROM"); }
static int op_put_voice(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_rom(c, a, o, IV_SLOT_VOICE, 2048, "Intellivoice ROM"); }
static int op_put_ecs(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_rom(c, a, o, IV_SLOT_ECS, 24576, "ECS ROM"); }
static const ArgSpec rom_arg[] = { ARG_BLOB("data") };

static const RomSpec roms[4] = {
    { "EXEC", { "exec.bin", "exec.rom", 0 }, { 8192, 0 }, true, 0, "intv.put_exec" },
    { "GROM", { "grom.bin", "grom.rom", 0 }, { 2048, 0 }, true, 0, "intv.put_grom" },
    { "Intellivoice", { "sp0256-012.bin", "ivoice.bin", "012.bin", 0 }, { 2048, 0 }, false, 0, "intv.put_voice" },
    { "ECS", { "ecs.bin", "ecs.rom", 0 }, { 24576, 0 }, false, 0, "intv.put_ecs" },
};

// ---- control -------------------------------------------------------------------------------------------------------------------
// init holds the machine (CTRL b0; the loader's bytes may come while it is held). release runs the loader's finish with the lengths of what was
// streamed, waits until the loader is ready and lets the machine run; a refused cartridge is reported (the core then shows the EXEC's title).
static int iv_init(CoreCtx *c, char *, int)
{
    c->io->mode_reset(true);
    c->io->wr(IV_CTRL, 0x01);
    return 0;
}

static int iv_release(CoreCtx *c, char *msg, int msglen)
{
    IntvState *st = iv_state(c);
    wr32(c, IV_CART_LEN, st->cart_len);
    wr32(c, IV_CFG_LEN, st->cfg_len);
    c->io->wr(IV_LD_CTRL, 0x06);               // len_chk 1, the table has the CFG slot (size 0: no CFG), len_valid low
    c->io->delay_ms(1);
    c->io->wr(IV_LD_CTRL, 0x07);               // len_valid rises: the finish runs if a cartridge (or nothing) was streamed since the last one
    bool ready = false;
    for (int i = 0; i < 500 && !ready; i++) {
        ready = (c->io->rd(IV_STATUS) & IV_ST_READY) != 0;
        if (!ready) {
            c->io->delay_ms(1);
        }
    }
    c->io->wr(IV_CTRL, 0x00);
    c->io->mode_reset(false);
    if (!ready) {
        snprintf(msg, msglen, "Intellivision: the loader did not finish");
        return 1;
    }
    uint8_t err = c->io->rd(IV_LD_ERR) & 0x2F, fmt = c->io->rd(IV_LD_FMT);
    if (st->cart && (err || fmt)) {
        snprintf(msg, msglen, "Intellivision: the cartridge was refused (loader error %02X, format %02X)", err, fmt);
        st->cart = false;
        c->program_loaded = false;
        mount_notify(c, 0);
        return 1;
    }
    return 0;
}

// ---- cartridges ------------------------------------------------------------------------------------------------------------------
static bool ext_is(const char *path, const char *ext)
{
    const char *base = strrchr(path, '/');
    base = base ? base + 1 : path;
    const char *dot = strrchr(base, '.');
    return dot && !strcasecmp(dot, ext);
}

static int cart_load(CoreCtx *c, const char *path, char *msg, int msglen)
{
    IntvState *st = iv_state(c);
    MediaLoading loading(c);
    CoreFile *f = c->fs->open(path, false);
    if (!f) {
        snprintf(msg, msglen, "cannot open %s", path);
        return 1;
    }
    uint32_t n = fs_size32(f->size());
    if (n == 0 || n > IV_CART_MAX) {
        c->fs->close(f);
        snprintf(msg, msglen, "This core takes cartridge images of up to 1 MB (this one is %u bytes).", (unsigned)n);
        return 1;
    }
    // a raw image's memory map: <name>.cfg beside it (jzIntv's CFG), when there is one
    char cfg[FS_PATH_MAX];
    CoreFile *g = 0;
    uint32_t gn = 0;
    if (ext_is(path, ".bin") || ext_is(path, ".int") || ext_is(path, ".itv")) {
        snprintf(cfg, sizeof(cfg), "%s", path);
        char *dot = strrchr(cfg, '.');
        if (dot && (size_t)(dot - cfg) + 5 <= sizeof(cfg)) {
            strcpy(dot, ".cfg");
            g = c->fs->open(cfg, false);
            if (!g) {
                strcpy(dot, ".CFG");
                g = c->fs->open(cfg, false);
            }
            if (g) {
                gn = fs_size32(g->size());
                if (gn > IV_CFG_MAX) {
                    c->fs->close(g);
                    g = 0;
                    gn = 0;
                }
            }
        }
    }
    iv_init(c, msg, msglen);
    c->io->wr(IV_LD_CTRL, 0x06);               // len_valid low while the files stream
    int rc = stream_file(c, f, IV_SLOT_CART, n, "cartridge", msg, msglen);
    c->fs->close(f);
    if (!rc && g) {
        rc = stream_file(c, g, IV_SLOT_CFG, gn, "CFG file", msg, msglen);
    }
    if (g) {
        c->fs->close(g);
    }
    st->cart_len = rc ? 0 : n;
    st->cfg_len = rc || !g ? 0 : gn;
    st->cart = !rc;
    if (rc) {
        st->cart_name[0] = 0;
        st->cart_path[0] = 0;
        c->program_loaded = false;
        mount_notify(c, 0);
        char m2[8];
        iv_release(c, m2, sizeof(m2));
        return 1;
    }
    const char *slash = strrchr(path, '/');
    fs_short_name(st->cart_name, sizeof(st->cart_name), slash ? slash + 1 : path);
    snprintf(st->cart_path, sizeof(st->cart_path), "%s", path);
    c->program_loaded = true;
    mount_notify(c, 0);
    printf("[intv] cartridge %s, %u bytes%s; reset\n", st->cart_name, (unsigned)n, g ? ", with its CFG" : "");
    return boot_cold_reset(c, msg, msglen);
}
static int op_cart_load(CoreCtx *c, const OpArgs &a, OpOut &o) { return cart_load(c, a.s(0), o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }

// Eject: one byte into the cartridge slot starts a new image and the finish with length 0 refuses it, so nothing is mapped and the EXEC shows its title.
static int cart_eject(CoreCtx *c, char *msg, int msglen)
{
    IntvState *st = iv_state(c);
    iv_init(c, msg, msglen);
    c->io->wr(IV_LD_CTRL, 0x06);
    stream_at(c, IV_SLOT_CART, 0);
    c->io->wr(IV_LD_DATA, 0x00);
    st->cart = false;
    st->cart_len = 0;
    st->cfg_len = 0;
    st->cart_name[0] = 0;
    st->cart_path[0] = 0;
    c->program_loaded = false;
    mount_notify(c, 0);
    return boot_cold_reset(c, msg, msglen);
}
static int op_cart_eject(CoreCtx *c, const OpArgs &, OpOut &o) { return cart_eject(c, o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }

static const ArgSpec path_arg[] = { ARG_PATH("path") };

static const char *const slot_names[] = { "Cartridge" };
static const char *slot_spec(CoreCtx *c, int)
{
    IntvState *st = iv_state(c);
    return st->cart && st->cart_path[0] ? st->cart_path : 0;
}
static int slot_mount(CoreCtx *c, int, const char *spec, char *msg, int msglen) { return cart_load(c, spec, msg, msglen); }
static int slot_eject(CoreCtx *c, int, char *msg, int msglen) { return cart_eject(c, msg, msglen); }
static const MountSlots mount_slots = { 1, slot_names, slot_spec, slot_mount, slot_eject };
// The cartridge row of the menu shows the name and, for the board tests of this version, the DDR2 memory port's diagnostics (intv_regs 0E0-0E5):
// the longest access in machine clocks, then the reads slower than one CPU cycle and the reads near the cartridge port's deadline (late > 0: the
// machine read a word that had not arrived yet).
static const char *cart_name(CoreCtx *c)
{
    static char line[96];
    IntvState *st = iv_state(c);
    unsigned mx = c->io->rd(0x0E0) | (c->io->rd(0x0E1) << 8), sl = c->io->rd(0x0E2) | (c->io->rd(0x0E3) << 8);
    unsigned lt = c->io->rd(0x0E4) | (c->io->rd(0x0E5) << 8);
    snprintf(line, sizeof(line), "%s [mem %u/%u/%u]", st->cart && st->cart_name[0] ? st->cart_name : "none", mx, sl, lt);
    return line;
}

static const OpBind file_bind[] = { B_FILE("path") };
static const FileAction cart_actions[] = { { "Run cartridge", "intv.cart_load", file_bind, 1, true, 0, 0 } };
static const FileType filetypes[5] = {
    { ".int", cart_actions, 1 },
    { ".bin", cart_actions, 1 },
    { ".rom", cart_actions, 1 },
    { ".itv", cart_actions, 1 },
    { ".luigi", cart_actions, 1 },
};

static const Task tasks[5] = {
    { "Reset", "machine.cold_reset", 0, 0, true },
    { "Reload ROMs, reset", "machine.reload_roms", 0, 0, true },
    { "Eject cartridge", "intv.cart_eject", 0, 0, true },
    { "Map buttons, pad 1", "menu.pad_map_1", 0, 0, false, 0, 0, false, 0, "input" },
    { "Map buttons, pad 2", "menu.pad_map_2", 0, 0, false, 0, 0, false, 0, "input" },
};

static const MediaSlot media[] = {
    { "Cartridge", "intv.cartridge", 0, 0, 0, 0, ".int,.bin,.rom,.itv,.luigi", "Run cartridge", 0, "Eject cartridge" },
};

static void iv_register(OpRegistry &r)
{
    r.contributor("intv");
    r.add_op("intv.set_system", vsys_arg, 1, op_set_system);
    r.add_op("intv.put_exec", rom_arg, 1, op_put_exec);
    r.add_op("intv.put_grom", rom_arg, 1, op_put_grom);
    r.add_op("intv.put_voice", rom_arg, 1, op_put_voice);
    r.add_op("intv.put_ecs", rom_arg, 1, op_put_ecs);
    r.add_op("intv.cart_load", path_arg, 1, op_cart_load);
    r.add_op("intv.cart_eject", 0, 0, op_cart_eject);
    r.add_state("intv.cartridge", cart_name);
}

static const char *const caps[] = { "cartridge", "pad" };

extern const CoreDesc intv_desc;
const CoreDesc intv_desc = {
    { 'I', 'N', 'T', 'V' },
    "Mattel Intellivision",
    "Intellivision",
    "INTV",
    "intv",
    "Intellivision Settings",
    1,
    roms, 4,
    settings, 8,
    tasks, 5,
    filetypes, 5,
    media, 1,
    // 336 x 210 (the STIC's 168 x 210 border window, each pixel twice) shown 3 x 3 (1008 x 630), centred on 1920 x 1080
    { IV_FB_W, IV_FB_H, 3, 456, 225, IV_FB_ADDR, IV_FB_STRIDE_BYTES, 4, IV_FB_LATEST, IV_FRAME_SEQ, IV_FB_BASE, IV_FB_STRIDE },
    { IV_STATUS, IV_ST_HELD, 200 },
    iv_init, iv_release, 0, 20,
    "pad.poll", 16, false,                    // the USB pads' words every 16 ms (pad_ops.cc)
    0, 0,
    iv_register,
    caps, 2,
    false, false, 0, 0, 0, 0, 0, 0, 0,
    0,                                         // type_op
    "intv.cart_load",                          // run_op
    0,                                         // cold_ram_bytes
    0, 0, 0, 0,                                // cold_start, id_feat_reg, id_feat_mask, id_feat_val
    0, 0,                                      // menu_rec, menu_rec_n
    0,                                         // core_id
    0, 0,                                      // report_regs, n
    0, false, &pad_spec, 0, false,             // rawkeys, own_volume, pad, live_ms, menu_first
    0, 0,                                      // media_flush, media_pending
    &mount_slots,
    &hk_console,
    0, false, 0,                               // alt_video, no_tone, rom_key
    0,                                         // machine_info
};
