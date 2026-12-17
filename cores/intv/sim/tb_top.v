// SPDX-License-Identifier: GPL-3.0-or-later
// System bench top (tb_intv.cpp): the register block, the machine, the DDR2 memory port and the frame writer as layer2_intv.v connects
// them, with the clocks from the bench instead of intv_pll (cpu 100 MHz, the machine 42.96 MHz, ui 75 MHz).
`timescale 1ns / 1ps
module tb_top (
    input  wire         cpu_clk,
    input  wire         iclk,
    input  wire         ui_clk,
    input  wire         irst,
    input  wire         cw_we,
    input  wire         cw_re,
    input  wire [16:0]  cw_addr,
    input  wire [7:0]   cw_wdata,
    output wire [7:0]   cw_rdata,
    output wire         cw_ack,
    input  wire [4:0]   joy1,
    input  wire [4:0]   joy2,
    input  wire [63:0]  keys,
    output wire [26:0]  c_addr,
    output wire [2:0]   c_cmd,
    output wire         c_en,
    input  wire         c_rdy,
    output wire [127:0] c_wdf_data,
    output wire [15:0]  c_wdf_mask,
    output wire         c_wdf_wren,
    input  wire [127:0] c_rd_data,
    input  wire         c_rd_valid,
    output wire [26:0]  e_addr,
    output wire [2:0]   e_cmd,
    output wire         e_en,
    input  wire         e_rdy,
    output wire [127:0] e_wdf_data,
    output wire [15:0]  e_wdf_mask,
    output wire         e_wdf_wren,
    output wire signed [15:0] snd
);
    wire [7:0]  ctrl;
    wire [31:0] fb_base, fb_stride, frames, cart_len, cfg_len;
    wire [7:0]  fb_latest, fb_seq, status, cfg0, cfg1, vmode, ld_err, ld_fmt, ld_ctrl, ld_d;
    wire [15:0] fb_over, pad1, pad2;
    wire [27:0] ld_a;
    wire        ld_tgl, ld_done_tgl;
    wire [47:0] mem_diag;
    wire        m_clr;
    intv_regs #(.ID(32'h56544E49), .GEOM_LINES(16'd210), .PIX_W(16'd336)) regs (
        .clk(cpu_clk), .we(cw_we), .re(cw_re), .addr(cw_addr), .wdata(cw_wdata), .rdata(cw_rdata), .ack(cw_ack), .irq(),
        .build(32'h12345678), .ddr_cal(64'd0), .px_we(), .px_re(), .px_rdata(8'd0),
        .ev_vsync(1'b0), .ev_flip(1'b0), .ctrl(ctrl), .status(status), .info(frames),
        .fb_latest(fb_latest), .fb_seq(fb_seq), .fb_over(fb_over), .fb_base(fb_base), .fb_stride(fb_stride),
        .cfg0(cfg0), .cfg1(cfg1), .vmode(vmode), .ld_err(ld_err), .ld_fmt(ld_fmt), .ld_ctrl(ld_ctrl), .cart_len(cart_len), .cfg_len(cfg_len),
        .pad1(pad1), .pad2(pad2), .ld_tgl(ld_tgl), .ld_a(ld_a), .ld_d(ld_d), .ld_done_tgl(ld_done_tgl), .mem_diag(mem_diag)
    );
    wire        dotst, hblank, vblank, snd_tgl;
    wire [15:0] rgb565;
    wire        m_req, m_we, m_rdy, m_ack;
    wire [16:0] m_addr;
    wire [15:0] m_wdata, m_rdata;
    wire [1:0]  m_be;
    intv_top #(.CRC_HEX("../rtl/upstream/tables/cart_crc.hex"), .LAYOUT_HEX("../rtl/upstream/tables/cart_layouts.hex")) machine (
        .clk(iclk), .rst(irst), .hold(ctrl[0]), .halt(ctrl[1]),
        .cfg0(cfg0), .cfg1(cfg1), .ld_ctrl(ld_ctrl), .cart_len(cart_len), .cfg_len(cfg_len),
        .ld_tgl(ld_tgl), .ld_a(ld_a), .ld_d(ld_d), .ld_done_tgl(ld_done_tgl),
        .joy1(joy1), .joy2(joy2), .keys(keys), .pad1(pad1), .pad2(pad2),
        .status(status), .ld_err(ld_err), .ld_fmt(ld_fmt), .frames(frames),
        .dotst(dotst), .rgb565(rgb565), .hblank(hblank), .vblank(vblank), .snd(snd), .snd_tgl(snd_tgl),
        .mem_req(m_req), .mem_we(m_we), .mem_addr(m_addr), .mem_wdata(m_wdata), .mem_be(m_be),
        .mem_rdy(m_rdy), .mem_ack(m_ack), .mem_rdata(m_rdata)
    );
    assign m_clr = status[0];             // the machine in reset: a load or a reset starts the counts again
    intv_mem #(.BASE(32'h01000000)) mem (
        .clk(iclk), .req(m_req), .we(m_we), .addr(m_addr), .wdata(m_wdata), .be(m_be), .rdy(m_rdy), .ack(m_ack), .rdata(m_rdata), .reqs(), .clr(m_clr), .lat_max(mem_diag[15:0]), .n_slow(mem_diag[31:16]), .n_late(mem_diag[47:32]),
        .ui_clk(ui_clk), .ui_rst(1'b0), .c_addr(c_addr), .c_cmd(c_cmd), .c_en(c_en), .c_rdy(c_rdy),
        .c_wdf_data(c_wdf_data), .c_wdf_mask(c_wdf_mask), .c_wdf_wren(c_wdf_wren), .c_rd_data(c_rd_data), .c_rd_valid(c_rd_valid)
    );
    intv_pixw #(.COLS(336), .LINES(210)) pixw (
        .sys_clk(iclk), .sys_rst(irst), .dotst(dotst), .rgb565(rgb565), .hblank(hblank), .vblank(vblank),
        .quiet(), .frame_tgl(), .latest(fb_latest), .seq(fb_seq), .overruns(fb_over), .lines_out(), .e_acc(), .ui_dbg(),
        .fb_base(fb_base), .fb_stride(fb_stride),
        .ui_clk(ui_clk), .ui_rst(1'b0), .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy),
        .e_wdf_data(e_wdf_data), .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren)
    );
endmodule
