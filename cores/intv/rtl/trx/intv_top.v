// SPDX-License-Identifier: GPL-3.0-or-later
// Everything on the Intellivision's clock (intv_pll): the machine (rtl/gen/intv_core_trx.sv: loader, cartridge, ROMs, CP1610, STIC,
// PSG, ECS, Intellivoice, JLP) and its glue: the loader's byte stream from the register block, the settings, the controllers, the
// picture as the frame writer takes it, the sound for the host.
//
// The picture: the STIC's raster (intv_timing: 228 pixel clocks x 262 lines, one pixel clock = 12 clk) through openFPGA-Intellivision's
// border window (pocket_video.sv: the 160 x 192 playfield from pixel clock 37 and line 40, with 4 pixels left and right and 9 lines
// above and below, 168 x 210), each pixel written twice (dotst twice a pixel clock): 336 x 210 RGB565, the frame writer's COLS x LINES.
// While the machine is frozen or not running (live = 0) the window is black, as pocket_video makes it.
`timescale 1ns / 1ps
module intv_top #(
    parameter CRC_HEX    = "cart_crc.hex",
    parameter LAYOUT_HEX = "cart_layouts.hex"
) (
    input  wire         clk,
    input  wire         rst,                 // the PLL's: timing and loader power-on
    // from the register block (cpu_clk): quasi-static values and the loader's stream
    input  wire         hold,                // CTRL b0 | the host's reset request
    input  wire         halt,                // the halt line (Freeze)
    input  wire [7:0]   cfg0,
    input  wire [7:0]   cfg1,
    input  wire [7:0]   ld_ctrl,
    input  wire [31:0]  cart_len,
    input  wire [31:0]  cfg_len,
    input  wire         ld_tgl,
    input  wire [27:0]  ld_a,
    input  wire [7:0]   ld_d,
    output reg          ld_done_tgl = 1'b0,
    input  wire [4:0]   joy1,
    input  wire [4:0]   joy2,
    input  wire [63:0]  keys,
    input  wire [15:0]  pad1,
    input  wire [15:0]  pad2,
    // to the register block
    output reg  [7:0]   status = 8'h01,
    output reg  [7:0]   ld_err = 8'd0,
    output reg  [7:0]   ld_fmt = 8'd0,
    output reg  [31:0]  frames = 32'd0,
    // the picture
    output reg          dotst = 1'b0,
    output reg  [15:0]  rgb565 = 16'd0,
    output reg          hblank = 1'b1,
    output reg          vblank = 1'b1,
    // the sound: a 16-bit signed sample, renewed with snd_tgl
    output reg  [15:0]  snd = 16'd0,
    output reg          snd_tgl = 1'b0,
    // the memory port (intv_mem)
    output wire         mem_req,
    output wire         mem_we,
    output wire [16:0]  mem_addr,
    output wire [15:0]  mem_wdata,
    output wire [1:0]   mem_be,
    input  wire         mem_rdy,
    input  wire         mem_ack,
    input  wire [15:0]  mem_rdata
);
    // ------------------------------------------------------------------ crossings
    (* ASYNC_REG = "TRUE" *) reg [1:0] hold_s = 2'b11, halt_s = 2'b00;
    (* ASYNC_REG = "TRUE" *) reg [7:0] c0a = 8'd0, c0b = 8'd0, c1a = 8'h14, c1b = 8'h14, lca = 8'h04, lcb = 8'h04;
    (* ASYNC_REG = "TRUE" *) reg [2:0] lv_s = 3'b000;
    (* ASYNC_REG = "TRUE" *) reg [2:0] lt_s = 3'b000;
    reg [31:0] clen = 32'd0, flen = 32'd0;
    reg        ld_wr = 1'b0;
    reg [27:0] ld_addr = 28'd0;
    reg [7:0]  ld_data = 8'd0;
    reg [2:0]  ld_wait = 3'd0;
    reg        ld_busy = 1'b0;
    always @(posedge clk) begin
        hold_s <= {hold_s[0], hold};
        halt_s <= {halt_s[0], halt};
        c0a <= cfg0; c0b <= c0a; c1a <= cfg1; c1b <= c1a; lca <= ld_ctrl; lcb <= lca;
        lv_s <= {lv_s[1:0], ld_ctrl[0]};
        clen <= cart_len; flen <= cfg_len;          // written long before len_valid rises
        lt_s <= {lt_s[1:0], ld_tgl};
        ld_wr <= 1'b0;
        if (!ld_busy && (lt_s[2] != lt_s[1])) begin
            ld_wr <= 1'b1; ld_addr <= ld_a; ld_data <= ld_d; ld_busy <= 1'b1; ld_wait <= 3'd0;
        end else if (ld_busy) begin
            ld_wait <= ld_wait + 3'd1;                   // the loader wants 4 clk at least between bytes
            if (ld_wait == 3'd5) begin ld_busy <= 1'b0; ld_done_tgl <= ~ld_done_tgl; end
        end
    end

    // ------------------------------------------------------------------ controllers
    wire [7:0] pad_l, pad_r;
    intv_input inp (
        .clk(clk), .joy1(joy1), .joy2(joy2), .keys(keys), .pad1(pad1), .pad2(pad2), .swap(c0b[4]),
        .pad_l(pad_l), .pad_r(pad_r)
    );

    // ------------------------------------------------------------------ the machine
    wire        ce_pix, live, machine_reset, cart_ready, voice_on, ecs_full, tv_on;
    wire [8:0]  hcnt, vcnt, vline;
    wire [3:0]  colour;
    wire [15:0] audio, slot_st;
    wire [1:0]  len_st;
    wire [31:0] cart_crc;
    wire [5:0]  cart_err;
    wire [7:0]  cart_fmt;
    wire [4:0]  jlp_sectors;
    wire        tl_go;
    wire [3:0]  tl_k;
    wire [6:0]  tl_n;
    intv_core_trx #(.CRC_HEX(CRC_HEX), .LAYOUT_HEX(LAYOUT_HEX)) core (
        .clk(clk), .timing_reset(rst), .hold_req(hold_s[1]),
        .ld_wr(ld_wr), .ld_addr(ld_addr), .ld_data(ld_data),
        .len_valid(lv_s[2]), .cart_len(clen), .len_chk(lcb[3:2]), .cfg_len(flen), .cfg_inlist(lcb[1]),
        .slot_st(slot_st), .len_st(len_st), .machine_reset(machine_reset), .cart_crc_o(cart_crc), .cart_ready_o(cart_ready),
        .pad_r(pad_r), .pad_l(pad_l), .ecs_pa(8'hFF), .ecs_pb(8'hFF),
        .ecs_override(c0b[1:0]), .ecs_keys(64'd0), .ecs_synth(1'b0), .tape_instant(1'b0), .tape_choose(3'd0),
        .tl_go(tl_go), .tl_k(tl_k), .tl_n(tl_n), .ecs_full(ecs_full),
        .voice_override(c0b[3:2]), .voice_dac7(c0b[5]), .voice_level(c1b[2:0]), .voice_on(voice_on), .ecs_level(c1b[5:3]),
        .tv_setting(2'd1), .tv_bq_set(1'b0), .font_set(1'b0), .tv_on(tv_on),
        .ce_pix(ce_pix), .hcnt(hcnt), .vcnt(vcnt), .vline(vline), .live(live), .colour(colour), .audio(audio),
        .run_in(~halt_s[1]), .tape_erase(1'b0), .jlp_sectors(jlp_sectors), .cart_err_o(cart_err), .cart_fmt_err_o(cart_fmt),
        .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_be(mem_be),
        .mem_rdy(mem_rdy), .mem_ack(mem_ack), .mem_rdata(mem_rdata)
    );

    always @(posedge clk) begin
        status <= {3'd0, ecs_full, voice_on, cart_ready, halt_s[1] & ~live, machine_reset};
        ld_err <= {2'd0, cart_err};
        ld_fmt <= cart_fmt;
    end

    // ------------------------------------------------------------------ the picture
    localparam [8:0] BX0 = 9'd33, BX1 = 9'd201, BY0 = 9'd31, BY1 = 9'd241;
    function [15:0] pal(input [3:0] i);                 // intv_palette.sv's colours as RGB565
        case (i)
            4'd0:  pal = {5'h00, 6'h00, 5'h00};    // 000000 black
            4'd1:  pal = {5'h00, 6'h0B, 5'h1F};    // 002DFF blue
            4'd2:  pal = {5'h1F, 6'h0F, 5'h02};    // FF3D10 red
            4'd3:  pal = {5'h19, 6'h33, 5'h15};    // C9CFAB tan
            4'd4:  pal = {5'h07, 6'h1A, 5'h07};    // 386B3F dark green
            4'd5:  pal = {5'h00, 6'h29, 5'h0A};    // 00A756 green
            4'd6:  pal = {5'h1F, 6'h3A, 5'h0A};    // FAEA50 yellow
            4'd7:  pal = {5'h1F, 6'h3F, 5'h1F};    // FFFCFF white
            4'd8:  pal = {5'h17, 6'h2B, 5'h19};    // BDACC8 grey
            4'd9:  pal = {5'h04, 6'h2E, 5'h1F};    // 24B8FF cyan
            4'd10: pal = {5'h1F, 6'h2D, 5'h03};    // FFB41F orange
            4'd11: pal = {5'h0A, 6'h1B, 5'h00};    // 546E00 brown
            4'd12: pal = {5'h1F, 6'h13, 5'h0A};    // FF4E57 pink
            4'd13: pal = {5'h14, 6'h25, 5'h1F};    // A496FF light blue
            4'd14: pal = {5'h0E, 6'h33, 5'h10};    // 75CC80 yellow-green
            default: pal = {5'h16, 6'h06, 5'h0B};  // B51A58 purple
        endcase
    endfunction
    reg [3:0] sub = 4'd0;
    reg       vb_q = 1'b1;
    always @(posedge clk) begin
        dotst <= 1'b0;
        sub <= sub + 4'd1;
        if (ce_pix) begin
            sub <= 4'd0;
            hblank <= !(hcnt >= BX0 && hcnt < BX1);
            vblank <= !(vline >= BY0 && vline < BY1);
            rgb565 <= live ? pal(colour) : 16'd0;
        end
        if (sub == 4'd0 || sub == 4'd6) dotst <= 1'b1;     // two dots a pixel clock, the first one clock after ce_pix
        vb_q <= vblank;
        if (vblank && !vb_q && live) frames <= frames + 32'd1;      // frames the machine ran (not while frozen)
    end

    // ------------------------------------------------------------------ the sound: a new sample every 1,024 clk (42 kHz)
    reg [9:0] sc = 10'd0;
    always @(posedge clk) begin
        sc <= sc + 10'd1;
        if (sc == 10'd0) begin snd <= audio; snd_tgl <= ~snd_tgl; end
    end
endmodule
