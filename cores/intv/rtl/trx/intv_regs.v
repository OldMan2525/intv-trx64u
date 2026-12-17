// SPDX-License-Identifier: GPL-3.0-or-later
// Made from the example core's file (cores/example/rtl/example_regs.v), with the Intellivision's registers (0A1-0A6, 0B0-0BF, 0D0, 0F4-0F7). Owned by this core, yours to change; it is not part of the host contract.
//
// The register block of the example: the bytes at 0x101A0000 in the app's window cw_*, the part of the host's TRX IO block (blocks/common/trx_io.v)
// that the generic core application uses. The offsets are the ones of app/gateware.toml (TOML A); change both together.
// What this file fixes: the ID parameter, the geometry parameters GEOM_LINES and PIX_W (the picture's size, 16 bit each; layer2 passes the same
// numbers as intv_pixw's COLS and LINES), four frame buffers (FB_LATEST holds a 2 bit buffer number), no register of the machine besides
// CTRL, STATUS and INFO, and the reset values of FB_BASE and FB_STRIDE below.
//   000-003 ID        the core's ID (parameter ID: four ASCII characters, byte 0 first)
//   004 CAPS 0xC0     b6 page 6 (pixel layer), b7 RGB565 pixel layer: the host's, forwarded below
//   005 CAPS2 0x02    b1 BUILD is there
//   006 CONTRACT      the layer-2 contract this core was written for (2)
//   008-00B BUILD     the bitstream's build stamp (USR_ACCESS)
//   010 IRQ_EN, 014 IRQ_CAUSE (W1C)   b7 page flip done (px_ev_flip), b6 video frame start (px_ev_vsync)
//   020-027 DDR_CAL   the host's DDR2 calibration
//   035-036 GEOM_LINES  lines of the frame buffer (16 bit)    037-038 PIX_W pixels per line of it (16 bit)
//   0A0 CTRL     RW   b0 reset hold, b1 halt (Freeze)
//   0A1 CFG0     RW   b1:0 ECS (0 Auto, 1 On, 2 Off), b3:2 Intellivoice (0 Auto, 1 On, 2 Off), b4 joystick ports swapped,
//                     b5 voice sound 7-bit DAC (0 clean); ECS and Intellivoice are taken at the next machine reset
//   0A2 CFG1     RW   b2:0 voice level 0-4 (reset 4), b5:3 ECS level 0-4 (reset 2)
//   0A4 STATUS   R    b0 in reset, b1 held (Freeze), b2 cartridge ready (the loader's ready), b3 Intellivoice on, b4 ECS on
//   0A5 LD_ERR   R    the loader's err (intv_media), 0A6 LD_FMT R its fmt_err
//   0A8-0AB INFO R    the frame counter
//   0B0 LD_CTRL  RW   b0 len_valid (its rise runs the loader's finish), b1 cfg_inlist (the CFG slot is in the table), b3:2 len_chk
//   0B4-0B7 LD_ADDR RW the loader's next byte address: b27:24 the slot (0 cartridge, 1 CFG, 2 EXEC, 3 GROM, 4 ECS ROM, 5 Intellivoice ROM),
//                     b23:0 the offset; every LD_DATA write moves it by one
//   0B8 LD_DATA  W    one byte to the loader at LD_ADDR; the write is acknowledged when the machine's clock took the byte before
//   0BC-0BF CART_LEN RW the cartridge file's length (the finish reads it)
//   0D0-0D3 CFG_LEN  RW the CFG file's length
//   0E0-0E5 MEM_DIAG R the DDR2 memory port: 0E0-1 longest access (clk), 0E2-3 reads over 48 clk, 0E4-5 reads over 90 clk;
//                     cleared while the machine is held in reset (a load, a reset)
//   0F4-0F5 PAD1, 0F6-0F7 PAD2  RW the USB pads, 16 bit, the low byte latched, the high byte write commits both (bit n: desc.toml [pad] buttons[n])
//   0C0 FB_LATEST R   b7 valid, b1:0 the buffer of the newest complete frame
//   0C1 FRAME_SEQ R   8 bit counter that changes with every complete frame
//   0C2-0C3 FB_OVERRUNS R   lines that could not be handed to the DDR2 side in time
//   0C4-0C7 FB_BASE   RW  DDR2 byte address of frame buffer 0 (default 0x01C00000: the REU block of the host)
//   0C8-0CB FB_STRIDE RW  bytes between the four frame buffers (default 0x00100000)
//   page 6 (0x6000-0x6FFF)   forwarded to the host's pixel layer (px_we, px_re, px_rdata)
//   everything else reads 0 and is acknowledged.
`timescale 1ns / 1ps
module intv_regs #(
    parameter [31:0] ID = 32'h56544E49,         // "INTV", byte 0 first
    parameter [15:0] GEOM_LINES = 16'd256,
    parameter [15:0] PIX_W = 16'd352
) (
    input  wire        clk,                         // cpu_clk
    input  wire        we,
    input  wire        re,
    input  wire [16:0] addr,
    input  wire [7:0]  wdata,
    output wire [7:0]  rdata,
    output wire        ack,
    output wire        irq,
    input  wire [31:0] build,
    input  wire [63:0] ddr_cal,
    output wire        px_we,
    output wire        px_re,
    input  wire [7:0]  px_rdata,
    input  wire        ev_vsync,
    input  wire        ev_flip,
    output wire [7:0]  ctrl,
    input  wire [7:0]  status,
    input  wire [31:0] info,
    input  wire [7:0]  fb_latest,                   // from the frame writer's clock: a value counts when two samples in a row agree
    input  wire [7:0]  fb_seq,
    input  wire [15:0] fb_over,
    output wire [31:0] fb_base,
    output wire [31:0] fb_stride,
    output wire [7:0]  cfg0,
    output wire [7:0]  cfg1,
    output wire [7:0]  vmode,                 // 0x0A3 b0: the idle raster is the 60 Hz one (layer2_intv.v)
    input  wire [7:0]  ld_err,
    input  wire [7:0]  ld_fmt,
    output wire [7:0]  ld_ctrl,
    output wire [31:0] cart_len,
    output wire [31:0] cfg_len,
    output wire [15:0] pad1,
    output wire [15:0] pad2,
    // the loader's byte stream: ld_tgl moves once a byte, ld_a / ld_d stay until ld_done_tgl answers (into the machine's clock)
    output reg         ld_tgl = 1'b0,
    output reg  [27:0] ld_a = 28'd0,
    output reg  [7:0]  ld_d = 8'd0,
    input  wire        ld_done_tgl,
    input  wire [47:0] mem_diag            // intv_mem: {n_late, n_slow, lat_max} (machine clock; read for a look, not exact)
);
    // the offsets of app/gateware.toml (TOML A), copied here by hand: a register moved there moves here
    localparam [11:0] R_IDENT_ID = 12'h000;
    localparam [11:0] R_IDENT_CAPS = 12'h004;
    localparam [11:0] R_IDENT_CAPS2 = 12'h005;
    localparam [11:0] R_IDENT_CONTRACT = 12'h006;
    localparam [11:0] R_IDENT_BUILD = 12'h008;
    localparam [11:0] R_IRQ_IRQ_EN = 12'h010;
    localparam [11:0] R_IRQ_IRQ_CAUSE = 12'h014;
    localparam [11:0] R_DDR_CAL_DDR_CAL0 = 12'h020;
    localparam [11:0] R_DDR_CAL_DDR_CAL1 = 12'h024;
    localparam [11:0] R_GEOM_LINES = 12'h035;
    localparam [11:0] R_GEOM_PIX_W = 12'h037;
    localparam [11:0] R_MACHINE_CTRL = 12'h0A0;
    localparam [11:0] R_MACHINE_STATUS = 12'h0A4;
    localparam [11:0] R_MACHINE_FRAMES = 12'h0A8;
    localparam [11:0] R_MACHINE_CFG0 = 12'h0A1;
    localparam [11:0] R_MACHINE_CFG1 = 12'h0A2;
    localparam [11:0] R_MACHINE_VMODE = 12'h0A3;
    localparam [11:0] R_MACHINE_LD_ERR = 12'h0A5;
    localparam [11:0] R_MACHINE_LD_FMT = 12'h0A6;
    localparam [11:0] R_LOAD_LD_CTRL = 12'h0B0;
    localparam [11:0] R_LOAD_LD_ADDR = 12'h0B4;
    localparam [11:0] R_LOAD_LD_DATA = 12'h0B8;
    localparam [11:0] R_LOAD_CART_LEN = 12'h0BC;
    localparam [11:0] R_LOAD_CFG_LEN = 12'h0D0;
    localparam [11:0] R_PAD_PAD1 = 12'h0F4;
    localparam [11:0] R_PAD_PAD2 = 12'h0F6;
    localparam [11:0] R_VIDEO_FB_LATEST = 12'h0C0;
    localparam [11:0] R_VIDEO_FRAME_SEQ = 12'h0C1;
    localparam [11:0] R_VIDEO_FB_OVERRUNS = 12'h0C2;
    localparam [11:0] R_VIDEO_FB_BASE = 12'h0C4;
    localparam [11:0] R_VIDEO_FB_STRIDE = 12'h0C8;
    reg [7:0]  ctrl_r = 8'h00, cfg0_r = 8'h00, cfg1_r = 8'h14, vmode_r = 8'h01, ldc_r = 8'h04;
    reg [31:0] ladr_r = 32'd0, clen_r = 32'd0, flen_r = 32'd0;
    reg [7:0]  p1lo = 8'd0, p2lo = 8'd0;
    reg [15:0] p1_r = 16'd0, p2_r = 16'd0;
    (* ASYNC_REG = "TRUE" *) reg [47:0] md_a = 48'd0;
    reg [47:0] md_b = 48'd0, md_q = 48'd0;
    reg [7:0]  e_a = 8'd0, e_b = 8'd0, e_q = 8'd0, f_a = 8'd0, f_b = 8'd0, f_q = 8'd0;
    // the loader's byte: a write waits (no ack) while the previous byte is still on its way
    reg        ld_pend = 1'b0, ld_busy = 1'b0, ld_ack = 1'b0;
    reg [7:0]  ld_pd = 8'd0;
    (* ASYNC_REG = "TRUE" *) reg [2:0] ldn_s = 3'b000;
    reg [31:0] fbb_r = 32'h01C00000, fbs_r = 32'h00100000;
    reg [7:0]  l_a = 8'd0, l_b = 8'd0, l_q = 8'd0, n_a = 8'd0, n_b = 8'd0, n_q = 8'd0;
    reg [15:0] o_a = 16'd0, o_b = 16'd0, o_q = 16'd0;
    reg [31:0] i_a = 32'd0, i_b = 32'd0, i_q = 32'd0;
    reg [7:0]  s_a = 8'd0, s_b = 8'd0, s_q = 8'd0;
    reg [7:0]  irq_en = 8'd0, cause = 8'd0;
    reg [7:0]  q = 8'd0;
    reg        q_p6 = 1'b0, ack_r = 1'b0;
    wire       win  = addr[16];
    wire [3:0] page = addr[15:12];
    wire [11:0] off = addr[11:0];
    wire [7:0] ev = {ev_flip, ev_vsync, 6'b000000};

    assign px_we = we & ~win & (page == 4'h6);
    assign px_re = re & ~win & (page == 4'h6);
    assign ctrl = ctrl_r;
    assign fb_base = fbb_r;
    assign fb_stride = fbs_r;
    assign ack = ack_r | ld_ack;
    assign cfg0 = cfg0_r;
    assign cfg1 = cfg1_r;
    assign vmode = vmode_r;
    assign ld_ctrl = ldc_r;
    assign cart_len = clen_r;
    assign cfg_len = flen_r;
    assign pad1 = p1_r;
    assign pad2 = p2_r;
    wire ld_wr_now = we && !win && page == 4'h0 && off == R_LOAD_LD_DATA;
    assign irq = |(irq_en & cause);
    assign rdata = q_p6 ? px_rdata : q;

    always @(posedge clk) begin
        l_a <= fb_latest; l_b <= l_a; if (l_a == l_b) l_q <= l_b;
        n_a <= fb_seq;    n_b <= n_a; if (n_a == n_b) n_q <= n_b;
        o_a <= fb_over;   o_b <= o_a; if (o_a == o_b) o_q <= o_b;
        i_a <= info;      i_b <= i_a; if (i_a == i_b) i_q <= i_b;
        s_a <= status;    s_b <= s_a; if (s_a == s_b) s_q <= s_b;
        cause <= cause | ev;
        md_a <= mem_diag; md_b <= md_a; if (md_a == md_b) md_q <= md_b;
        e_a <= ld_err;    e_b <= e_a; if (e_a == e_b) e_q <= e_b;
        f_a <= ld_fmt;    f_b <= f_a; if (f_a == f_b) f_q <= f_b;
        ack_r <= 1'b0;
        if (re | (we & ~ld_wr_now)) ack_r <= 1'b1;
        // the loader's bytes
        ldn_s <= {ldn_s[1:0], ld_done_tgl};
        ld_ack <= 1'b0;
        if (ld_busy && (ldn_s[2] != ldn_s[1])) ld_busy <= 1'b0;
        if (ld_wr_now) begin ld_pend <= 1'b1; ld_pd <= wdata; end
        else if (ld_pend && !ld_busy && !ld_ack) begin
            ld_a <= ladr_r[27:0]; ld_d <= ld_pd; ld_tgl <= ~ld_tgl;
            ld_busy <= 1'b1; ld_pend <= 1'b0; ld_ack <= 1'b1;
            ladr_r <= ladr_r + 32'd1;
        end
        q_p6 <= 1'b0;
        if (re && !win && page == 4'h6) q_p6 <= 1'b1;

        if (we && !win && page == 4'h0) begin
            case (off)
                R_IRQ_IRQ_EN: irq_en <= wdata;
                R_IRQ_IRQ_CAUSE: cause <= (cause & ~wdata) | ev;
                R_MACHINE_CTRL: ctrl_r <= wdata;
                R_MACHINE_CFG0: cfg0_r <= wdata;
                R_MACHINE_CFG1: cfg1_r <= wdata;
                R_MACHINE_VMODE: vmode_r <= wdata;
                R_LOAD_LD_CTRL: ldc_r <= wdata;
                R_LOAD_LD_ADDR: ladr_r[7:0] <= wdata;
                R_LOAD_LD_ADDR + 12'd1: ladr_r[15:8] <= wdata;
                R_LOAD_LD_ADDR + 12'd2: ladr_r[23:16] <= wdata;
                R_LOAD_LD_ADDR + 12'd3: ladr_r[31:24] <= wdata;
                R_LOAD_CART_LEN: clen_r[7:0] <= wdata;
                R_LOAD_CART_LEN + 12'd1: clen_r[15:8] <= wdata;
                R_LOAD_CART_LEN + 12'd2: clen_r[23:16] <= wdata;
                R_LOAD_CART_LEN + 12'd3: clen_r[31:24] <= wdata;
                R_LOAD_CFG_LEN: flen_r[7:0] <= wdata;
                R_LOAD_CFG_LEN + 12'd1: flen_r[15:8] <= wdata;
                R_LOAD_CFG_LEN + 12'd2: flen_r[23:16] <= wdata;
                R_LOAD_CFG_LEN + 12'd3: flen_r[31:24] <= wdata;
                R_PAD_PAD1: p1lo <= wdata;
                R_PAD_PAD1 + 12'd1: p1_r <= {wdata, p1lo};
                R_PAD_PAD2: p2lo <= wdata;
                R_PAD_PAD2 + 12'd1: p2_r <= {wdata, p2lo};
                R_VIDEO_FB_BASE: fbb_r[7:0] <= wdata;
                R_VIDEO_FB_BASE + 12'd1: fbb_r[15:8] <= wdata;
                R_VIDEO_FB_BASE + 12'd2: fbb_r[23:16] <= wdata;
                R_VIDEO_FB_BASE + 12'd3: fbb_r[31:24] <= wdata;
                R_VIDEO_FB_STRIDE: fbs_r[7:0] <= wdata;
                R_VIDEO_FB_STRIDE + 12'd1: fbs_r[15:8] <= wdata;
                R_VIDEO_FB_STRIDE + 12'd2: fbs_r[23:16] <= wdata;
                R_VIDEO_FB_STRIDE + 12'd3: fbs_r[31:24] <= wdata;
                default: ;
            endcase
        end

        q <= 8'h00;
        if (!win && page == 4'h0) begin
            case (off)
                R_IDENT_ID: q <= ID[7:0];
                R_IDENT_ID + 12'd1: q <= ID[15:8];
                R_IDENT_ID + 12'd2: q <= ID[23:16];
                R_IDENT_ID + 12'd3: q <= ID[31:24];
                R_IDENT_CAPS: q <= 8'hC0;
                R_IDENT_CAPS2: q <= 8'h02;
                R_IDENT_CONTRACT: q <= 8'd2;
                R_IDENT_BUILD: q <= build[7:0];
                R_IDENT_BUILD + 12'd1: q <= build[15:8];
                R_IDENT_BUILD + 12'd2: q <= build[23:16];
                R_IDENT_BUILD + 12'd3: q <= build[31:24];
                R_IRQ_IRQ_EN: q <= irq_en;
                R_IRQ_IRQ_CAUSE: q <= cause;
                R_DDR_CAL_DDR_CAL0: q <= ddr_cal[7:0];
                R_DDR_CAL_DDR_CAL0 + 12'd1: q <= ddr_cal[15:8];
                R_DDR_CAL_DDR_CAL0 + 12'd2: q <= ddr_cal[23:16];
                R_DDR_CAL_DDR_CAL0 + 12'd3: q <= ddr_cal[31:24];
                R_DDR_CAL_DDR_CAL1: q <= ddr_cal[39:32];
                R_DDR_CAL_DDR_CAL1 + 12'd1: q <= ddr_cal[47:40];
                R_DDR_CAL_DDR_CAL1 + 12'd2: q <= ddr_cal[55:48];
                R_DDR_CAL_DDR_CAL1 + 12'd3: q <= ddr_cal[63:56];
                R_GEOM_LINES: q <= GEOM_LINES[7:0];
                R_GEOM_LINES + 12'd1: q <= GEOM_LINES[15:8];
                R_GEOM_PIX_W: q <= PIX_W[7:0];
                R_GEOM_PIX_W + 12'd1: q <= PIX_W[15:8];
                R_MACHINE_CTRL: q <= ctrl_r;
                R_MACHINE_STATUS: q <= s_q;
                R_MACHINE_CFG0: q <= cfg0_r;
                R_MACHINE_CFG1: q <= cfg1_r;
                R_MACHINE_VMODE: q <= vmode_r;
                R_MACHINE_LD_ERR: q <= e_q;
                R_MACHINE_LD_FMT: q <= f_q;
                R_LOAD_LD_CTRL: q <= ldc_r;
                R_LOAD_LD_ADDR: q <= ladr_r[7:0];
                R_LOAD_LD_ADDR + 12'd1: q <= ladr_r[15:8];
                R_LOAD_LD_ADDR + 12'd2: q <= ladr_r[23:16];
                R_LOAD_LD_ADDR + 12'd3: q <= ladr_r[31:24];
                R_LOAD_CART_LEN: q <= clen_r[7:0];
                R_LOAD_CART_LEN + 12'd1: q <= clen_r[15:8];
                R_LOAD_CART_LEN + 12'd2: q <= clen_r[23:16];
                R_LOAD_CART_LEN + 12'd3: q <= clen_r[31:24];
                R_LOAD_CFG_LEN: q <= flen_r[7:0];
                R_LOAD_CFG_LEN + 12'd1: q <= flen_r[15:8];
                R_LOAD_CFG_LEN + 12'd2: q <= flen_r[23:16];
                R_LOAD_CFG_LEN + 12'd3: q <= flen_r[31:24];
                12'h0E0: q <= md_q[7:0];
                12'h0E1: q <= md_q[15:8];
                12'h0E2: q <= md_q[23:16];
                12'h0E3: q <= md_q[31:24];
                12'h0E4: q <= md_q[39:32];
                12'h0E5: q <= md_q[47:40];
                R_PAD_PAD1: q <= p1_r[7:0];
                R_PAD_PAD1 + 12'd1: q <= p1_r[15:8];
                R_PAD_PAD2: q <= p2_r[7:0];
                R_PAD_PAD2 + 12'd1: q <= p2_r[15:8];
                R_MACHINE_FRAMES: q <= i_q[7:0];
                R_MACHINE_FRAMES + 12'd1: q <= i_q[15:8];
                R_MACHINE_FRAMES + 12'd2: q <= i_q[23:16];
                R_MACHINE_FRAMES + 12'd3: q <= i_q[31:24];
                R_VIDEO_FB_LATEST: q <= l_q;
                R_VIDEO_FRAME_SEQ: q <= n_q;
                R_VIDEO_FB_OVERRUNS: q <= o_q[7:0];
                R_VIDEO_FB_OVERRUNS + 12'd1: q <= o_q[15:8];
                R_VIDEO_FB_BASE: q <= fbb_r[7:0];
                R_VIDEO_FB_BASE + 12'd1: q <= fbb_r[15:8];
                R_VIDEO_FB_BASE + 12'd2: q <= fbb_r[23:16];
                R_VIDEO_FB_BASE + 12'd3: q <= fbb_r[31:24];
                R_VIDEO_FB_STRIDE: q <= fbs_r[7:0];
                R_VIDEO_FB_STRIDE + 12'd1: q <= fbs_r[15:8];
                R_VIDEO_FB_STRIDE + 12'd2: q <= fbs_r[23:16];
                R_VIDEO_FB_STRIDE + 12'd3: q <= fbs_r[31:24];
                default: ;
            endcase
        end
    end
endmodule
