// SPDX-License-Identifier: GPL-3.0-or-later
// The Intellivision core's register block as the app uses it. The gateware's block is cores/intv/rtl/trx/intv_regs.v, described by
// cores/intv/app/gateware.toml (TOML A); the driver table (drvtab.h) is made from it. The offset the core's register interface (RegBind, CoreIo rd/wr)
// takes is the address in the table minus the address of the block "ident", which sits at the start of the core's window.
#ifndef COREAPP_INTV_REGS_H
#define COREAPP_INTV_REGS_H

#include "drvtab.h"
#define IV_OFS(addr)    ((addr) - DRV_ident_ADDR)

#define IV_CTRL         IV_OFS(DRV_machine_ctrl_ADDR)      // b0 reset hold, b1 halt (Freeze)
#define IV_CFG0         IV_OFS(DRV_machine_cfg0_ADDR)      // b1:0 ECS, b3:2 Intellivoice (0 Auto, 1 On, 2 Off; next reset), b4 joystick swap, b5 voice 7-bit DAC
#define IV_CFG1         IV_OFS(DRV_machine_cfg1_ADDR)      // b2:0 voice level, b5:3 ECS level (0-4); reset 0x14
#define IV_VMODE        IV_OFS(DRV_machine_vmode_ADDR)     // b0 the 60 Hz idle raster (layer2_intv.v); reset 0x01
#define IV_STATUS       IV_OFS(DRV_machine_status_ADDR)    // b0 in reset, b1 held, b2 cartridge ready, b3 voice on, b4 ECS on
#define IV_ST_HELD      0x02
#define IV_ST_READY     0x04
#define IV_LD_ERR       IV_OFS(DRV_machine_ld_err_ADDR)    // the loader's err (intv_loader.sv)
#define IV_LD_FMT       IV_OFS(DRV_machine_ld_fmt_ADDR)    // its fmt_err
#define IV_LD_CTRL      IV_OFS(DRV_load_ld_ctrl_ADDR)      // b0 len_valid, b1 cfg_inlist, b3:2 len_chk (1)
#define IV_LD_ADDR      IV_OFS(DRV_load_ld_addr_ADDR)      // 32 bit: b27:24 slot, b23:0 offset; every LD_DATA write moves it
#define IV_LD_DATA      IV_OFS(DRV_load_ld_data_ADDR)      // one byte into the loader
#define IV_CART_LEN     IV_OFS(DRV_load_cart_len_ADDR)     // 32 bit
#define IV_CFG_LEN      IV_OFS(DRV_load2_cfg_len_ADDR)     // 32 bit
#define IV_PAD1         IV_OFS(DRV_pad_pad1_ADDR)          // 16 bit, low byte first, the high byte commits (pad.h)
#define IV_PAD2         IV_OFS(DRV_pad_pad2_ADDR)
#define IV_FB_LATEST    IV_OFS(DRV_video_fb_latest_ADDR)
#define IV_FRAME_SEQ    IV_OFS(DRV_video_frame_seq_ADDR)
#define IV_FB_BASE      IV_OFS(DRV_video_fb_base_ADDR)
#define IV_FB_STRIDE    IV_OFS(DRV_video_fb_stride_ADDR)

// the loader's data slots (openFPGA-Intellivision intv_loader.sv)
#define IV_SLOT_CART    0
#define IV_SLOT_CFG     1
#define IV_SLOT_EXEC    2
#define IV_SLOT_GROM    3
#define IV_SLOT_ECS     4
#define IV_SLOT_VOICE   5
#define IV_CART_MAX     (1024u * 1024u)    // a .rom or LUIGI image of up to 1 MiB; a raw .bin / .int up to 128 KB (64K words)
#define IV_CFG_MAX      (64u * 1024u)

// the picture: four buffers of 336 x 210 RGB565 (the STIC's 168 x 210 border window, each pixel twice)
#define IV_FB_W         336
#define IV_FB_H         210
#define IV_FB_ADDR      0x01C00000u
#define IV_FB_STRIDE_BYTES 0x00100000u

#endif
