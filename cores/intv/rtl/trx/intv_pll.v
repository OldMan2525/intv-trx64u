// SPDX-License-Identifier: GPL-3.0-or-later
// The Intellivision's clock: the machine (rtl/gen/intv_core_trx.sv and everything under it) runs on clk_sys = 12 x the NTSC master
// clock, 945/22 = 42.954545 MHz upstream (intv_timing.sv: SUB_TOTAL = 12 clk_sys per pixel clock). One PLLE2 from the host's cpu_clk
// (100 MHz) makes 100 x 58 / 5 / 27 = 42.962963 MHz (VCO 1160 MHz), 196 ppm fast: 59.93 instead of 59.92 frames a second, a pitch
// difference nobody hears. The host top uses 4 MMCMs and 2 PLLs of the XC7A50T's 5 + 5, so a PLL is free.
// locked goes low while the PLL settles; the core holds its timing reset until it has been high for 1024 clocks.
`timescale 1ns / 1ps
module intv_pll (
    input  wire clk_in,          // cpu_clk, 100 MHz
    output wire clk_out,         // 42.962963 MHz
    output reg  rst = 1'b1       // clk_out: high until the PLL has been locked for 1024 clocks
);
    wire fb, c0, locked;
    PLLE2_BASE #(
        .CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(5), .CLKFBOUT_MULT(58), .CLKFBOUT_PHASE(0.0),
        .CLKOUT0_DIVIDE(27), .CLKOUT0_PHASE(0.0), .CLKOUT0_DUTY_CYCLE(0.5)
    ) pll (
        .CLKIN1(clk_in), .CLKFBIN(fb), .CLKFBOUT(fb), .CLKOUT0(c0),
        .CLKOUT1(), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(),
        .LOCKED(locked), .PWRDWN(1'b0), .RST(1'b0)
    );
    BUFG bufg (.I(c0), .O(clk_out));
    (* ASYNC_REG = "TRUE" *) reg [1:0] lk = 2'b00;
    reg [10:0] cnt = 11'd0;
    always @(posedge clk_out) begin
        lk <= {lk[0], locked};
        if (!lk[1]) begin cnt <= 11'd0; rst <= 1'b1; end
        else if (!cnt[10]) cnt <= cnt + 11'd1;
        else rst <= 1'b0;
    end
endmodule
