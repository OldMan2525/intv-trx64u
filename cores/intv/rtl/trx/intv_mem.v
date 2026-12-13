// SPDX-License-Identifier: GPL-3.0-or-later
// The Pocket's 128K x 16 SRAM of openFPGA-Intellivision, kept in the DDR2. intv_media (rtl/gen) asks with intv_sram's request port:
// hold req until ack, a request is taken while rdy is high, ack is one clock with the read data. Upstream's map (intv_media.sv):
// the cartridge image, the ECS ROM, the cartridge RAM, the JLP RAM and the loader's pool, 17-bit word addresses.
//
// Here word w lives at DDR2 byte BASE + 2 w, behind the host's real-time port c_* (ui_clk), one MIG word (16 bytes, 8 machine words)
// per access: a read fetches the line and picks the word, a write writes the line with only the enabled bytes unmasked (be[0] the low
// byte, be[1] the high one; c_wdf_mask bit = 1 keeps the byte). No cache: the cartridge port asks right after the address latch and
// needs the word two CPU cycles later (2 x 48 clk_sys = 2.2 us; intv_bus.sv), a DDR2 access with the clock crossings takes well under
// 1 us. The crossing is a toggle each way (3 flops); the request's fields are registers that do not move while a request is out.
// The ui side is the circuit of MultiCore's nes_mem.v (its ui side, U_IDLE / U_ISSUE / U_WAITR).
`timescale 1ns / 1ps
module intv_mem #(
    parameter [31:0] BASE = 32'h01000000      // DDR2 byte address of word 0 (16-byte aligned); 256 KB from here
) (
    input  wire         clk,                  // clk_sys of the machine
    input  wire         req,
    input  wire         we,
    input  wire [16:0]  addr,
    input  wire [15:0]  wdata,
    input  wire [1:0]   be,
    output reg          rdy = 1'b1,
    output reg          ack = 1'b0,
    output reg  [15:0]  rdata = 16'd0,
    output reg  [15:0]  reqs = 16'd0,         // accesses (diagnostic)
    // diagnostics, cleared while clr is high: the longest request-to-ack time in clk, and the reads that took more than 48 clk
    // (one CPU cycle) and more than 90 clk (near the cartridge port's deadline of two CPU cycles, intv_bus.sv)
    input  wire         clr,
    output reg  [15:0]  lat_max = 16'd0,
    output reg  [15:0]  n_slow = 16'd0,
    output reg  [15:0]  n_late = 16'd0,

    input  wire         ui_clk,
    input  wire         ui_rst,
    output reg  [26:0]  c_addr = 27'd0,
    output reg  [2:0]   c_cmd = 3'd0,
    output wire         c_en,
    input  wire         c_rdy,
    output reg  [127:0] c_wdf_data = 128'd0,
    output reg  [15:0]  c_wdf_mask = 16'hFFFF,
    output wire         c_wdf_wren,
    input  wire [127:0] c_rd_data,
    input  wire         c_rd_valid
);
    // ------------------------------------------------------------------ clk side
    reg         rq_tgl = 1'b0;
    reg         r_we = 1'b0;
    reg  [16:0] r_addr = 17'd0;
    reg  [15:0] r_wdata = 16'd0;
    reg  [1:0]  r_be = 2'b11;
    (* ASYNC_REG = "TRUE" *) reg [2:0] dn_s = 3'b000;
    reg         dn_tgl = 1'b0;
    reg  [127:0] ui_line = 128'd0;              // ui_clk; stable when dn_tgl moves
    wire [2:0]  lane = r_addr[2:0];
    reg  [15:0] lat = 16'd0;
    always @(posedge clk) begin
        if (!rdy && lat != 16'hFFFF) lat <= lat + 16'd1;
        if (clr) begin lat_max <= 16'd0; n_slow <= 16'd0; n_late <= 16'd0; end
        else if (!rdy && (dn_s[2] != dn_s[1])) begin
            if (lat > lat_max) lat_max <= lat;
            if (!r_we && lat > 16'd48 && n_slow != 16'hFFFF) n_slow <= n_slow + 16'd1;
            if (!r_we && lat > 16'd90 && n_late != 16'hFFFF) n_late <= n_late + 16'd1;
        end
        if (rdy && req && !ack) lat <= 16'd0;
    end
    always @(posedge clk) begin
        dn_s <= {dn_s[1:0], dn_tgl};
        ack <= 1'b0;
        if (rdy && req && !ack) begin
            r_we <= we; r_addr <= addr; r_wdata <= wdata; r_be <= be;
            rq_tgl <= ~rq_tgl; rdy <= 1'b0; reqs <= reqs + 16'd1;
        end else if (!rdy && (dn_s[2] != dn_s[1])) begin
            rdata <= ui_line[{lane, 4'b0000} +: 16];
            ack <= 1'b1; rdy <= 1'b1;
        end
    end
    // ------------------------------------------------------------------ ui side
    localparam [1:0] U_IDLE = 2'd0, U_ISSUE = 2'd1, U_WAITR = 2'd2;
    reg [1:0] us = U_IDLE;
    (* ASYNC_REG = "TRUE" *) reg [2:0] rq_s = 3'b000;
    reg       c_en_i = 1'b0, c_wr_i = 1'b0;
    wire [31:0] wbyte = BASE + {14'd0, r_addr, 1'b0};
    integer li;
    always @(posedge ui_clk) begin
        rq_s <= {rq_s[1:0], rq_tgl};
        if (ui_rst) begin
            us <= U_IDLE; c_en_i <= 1'b0; c_wr_i <= 1'b0;
        end else begin
            case (us)
            U_IDLE: if (rq_s[2] != rq_s[1]) us <= U_ISSUE;
            U_ISSUE: begin
                c_en_i <= 1'b1;
                c_addr <= {wbyte[27:4], 3'b000};        // 16-bit units, the line's first
                if (r_we) begin
                    c_cmd <= 3'b000; c_wr_i <= 1'b1;
                    for (li = 0; li < 8; li = li + 1) c_wdf_data[16 * li +: 16] <= r_wdata;
                    c_wdf_mask <= 16'hFFFF;
                    c_wdf_mask[{lane, 1'b0}] <= ~r_be[0];
                    c_wdf_mask[{lane, 1'b1}] <= ~r_be[1];
                end else begin
                    c_cmd <= 3'b001; c_wr_i <= 1'b0;
                end
                if (c_en_i && c_rdy) begin
                    c_en_i <= 1'b0; c_wr_i <= 1'b0;
                    if (r_we) begin dn_tgl <= ~dn_tgl; us <= U_IDLE; end else us <= U_WAITR;
                end
            end
            U_WAITR: if (c_rd_valid) begin ui_line <= c_rd_data; dn_tgl <= ~dn_tgl; us <= U_IDLE; end
            default: us <= U_IDLE;
            endcase
        end
    end
    assign c_en = c_en_i;
    assign c_wdf_wren = c_wr_i;
endmodule
