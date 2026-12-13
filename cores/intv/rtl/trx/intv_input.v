// SPDX-License-Identifier: GPL-3.0-or-later
// The two hand controllers from the C64's joysticks, its keyboard and the app's USB pads (all 1 = pressed). The codes are the lines
// each input pulls low on the PSG's port (openFPGA-Intellivision intv_input.sv, DESIGN.md 7.1; MIT): the port reads ~(OR of codes).
//   player 1 = the LEFT controller ($01FF, PSG port B), which most games read; player 2 = the right one ($01FE, port A)
//   C64 joystick port 2 -> player 1, port 1 -> player 2 (swap: the other way round); the stick gives 8 of the disc's 16 directions,
//     fire the top side buttons
//   C64 keyboard -> player 1, or player 2 while C= is held: 1-9 and 0 the keypad, INST/DEL = Clear, RETURN = Enter,
//     SPACE = the top side buttons, Z = lower left, X = lower right
//   USB pad 1 -> player 1, pad 2 -> player 2 (not swapped); bits: 0 up, 1 down, 2 left, 3 right, 4 top, 5 lower left, 6 lower right,
//     7 Clear, 8 Enter, 9 key 0, 10-15 keys 1-6 (app/desc.toml [pad])
// Keys: index col * 8 + row of the C64 matrix. Inputs from other clocks pass two flops; a code that is wrong for one clock is harmless.
`timescale 1ns / 1ps
module intv_input (
    input  wire        clk,
    input  wire [4:0]  joy1,               // up, down, left, right, fire
    input  wire [4:0]  joy2,
    input  wire [63:0] keys,
    input  wire [15:0] pad1,
    input  wire [15:0] pad2,
    input  wire        swap,
    output reg  [7:0]  pad_l = 8'hFF,      // player 1, to intv_core
    output reg  [7:0]  pad_r = 8'hFF       // player 2
);
    localparam [7:0] K_CLEAR = 8'h88, K_ENTER = 8'h28, S_TOP = 8'hA0, S_LL = 8'h60, S_LR = 8'hC0;
    function [7:0] key_code(input [3:0] n);
        case (n)
            4'd1: key_code = 8'h81;  4'd2: key_code = 8'h41;  4'd3: key_code = 8'h21;
            4'd4: key_code = 8'h82;  4'd5: key_code = 8'h42;  4'd6: key_code = 8'h22;
            4'd7: key_code = 8'h84;  4'd8: key_code = 8'h44;  4'd9: key_code = 8'h24;
            4'd0: key_code = 8'h48;
            default: key_code = 8'h00;
        endcase
    endfunction
    function [7:0] disc_code(input [3:0] d);           // 0 = N, clockwise
        case (d)
            4'd0:  disc_code = 8'h04;  4'd1:  disc_code = 8'h14;  4'd2:  disc_code = 8'h16;  4'd3:  disc_code = 8'h06;
            4'd4:  disc_code = 8'h02;  4'd5:  disc_code = 8'h12;  4'd6:  disc_code = 8'h13;  4'd7:  disc_code = 8'h03;
            4'd8:  disc_code = 8'h01;  4'd9:  disc_code = 8'h11;  4'd10: disc_code = 8'h19;  4'd11: disc_code = 8'h09;
            4'd12: disc_code = 8'h08;  4'd13: disc_code = 8'h18;  4'd14: disc_code = 8'h1C;  default: disc_code = 8'h0C;
        endcase
    endfunction
    function [7:0] dpad(input u, input d, input l, input r);   // opposites cancel
        reg uu, dd, ll, rr;
        begin
            uu = u & ~d; dd = d & ~u; ll = l & ~r; rr = r & ~l;
            case ({uu, dd, ll, rr})
                4'b1000: dpad = disc_code(4'd0);
                4'b1001: dpad = disc_code(4'd2);
                4'b0001: dpad = disc_code(4'd4);
                4'b0101: dpad = disc_code(4'd6);
                4'b0100: dpad = disc_code(4'd8);
                4'b0110: dpad = disc_code(4'd10);
                4'b0010: dpad = disc_code(4'd12);
                4'b1010: dpad = disc_code(4'd14);
                default: dpad = 8'h00;
            endcase
        end
    endfunction
    function [7:0] stick(input [4:0] j);
        stick = dpad(j[0], j[1], j[2], j[3]) | (j[4] ? S_TOP : 8'h00);
    endfunction
    function [7:0] padw(input [15:0] p);
        padw = dpad(p[0], p[1], p[2], p[3]) | (p[4] ? S_TOP : 8'h00) | (p[5] ? S_LL : 8'h00) | (p[6] ? S_LR : 8'h00)
             | (p[7] ? K_CLEAR : 8'h00) | (p[8] ? K_ENTER : 8'h00) | (p[9] ? key_code(4'd0) : 8'h00)
             | (p[10] ? key_code(4'd1) : 8'h00) | (p[11] ? key_code(4'd2) : 8'h00) | (p[12] ? key_code(4'd3) : 8'h00)
             | (p[13] ? key_code(4'd4) : 8'h00) | (p[14] ? key_code(4'd5) : 8'h00) | (p[15] ? key_code(4'd6) : 8'h00);
    endfunction
    // C64 keys: 1=56 2=59 3=8 4=11 5=16 6=19 7=24 8=27 9=32 0=35, DEL=0, RETURN=1, SPACE=60, Z=12, X=23, C==61
    function [7:0] kbd(input [63:0] k);
        kbd = (k[56] ? key_code(4'd1) : 8'h00) | (k[59] ? key_code(4'd2) : 8'h00) | (k[8]  ? key_code(4'd3) : 8'h00)
            | (k[11] ? key_code(4'd4) : 8'h00) | (k[16] ? key_code(4'd5) : 8'h00) | (k[19] ? key_code(4'd6) : 8'h00)
            | (k[24] ? key_code(4'd7) : 8'h00) | (k[27] ? key_code(4'd8) : 8'h00) | (k[32] ? key_code(4'd9) : 8'h00)
            | (k[35] ? key_code(4'd0) : 8'h00) | (k[0] ? K_CLEAR : 8'h00) | (k[1] ? K_ENTER : 8'h00)
            | (k[60] ? S_TOP : 8'h00) | (k[12] ? S_LL : 8'h00) | (k[23] ? S_LR : 8'h00);
    endfunction

    (* ASYNC_REG = "TRUE" *) reg [4:0]  j1a = 5'd0, j1b = 5'd0, j2a = 5'd0, j2b = 5'd0;
    (* ASYNC_REG = "TRUE" *) reg [63:0] ka = 64'd0, kb = 64'd0;
    (* ASYNC_REG = "TRUE" *) reg [15:0] p1a = 16'd0, p1b = 16'd0, p2a = 16'd0, p2b = 16'd0;
    (* ASYNC_REG = "TRUE" *) reg [1:0]  sw = 2'b00;
    reg [7:0] kq = 8'd0, s1 = 8'd0, s2 = 8'd0, q1 = 8'd0, q2 = 8'd0;
    reg       cm = 1'b0;
    always @(posedge clk) begin
        j1a <= joy1; j1b <= j1a; j2a <= joy2; j2b <= j2a;
        ka <= keys; kb <= ka;
        p1a <= pad1; p1b <= p1a; p2a <= pad2; p2b <= p2a;
        sw <= {sw[0], swap};
        kq <= kbd(kb); cm <= kb[61];
        s1 <= stick(sw[1] ? j1b : j2b);
        s2 <= stick(sw[1] ? j2b : j1b);
        q1 <= padw(p1b); q2 <= padw(p2b);
        pad_l <= ~(s1 | q1 | (cm ? 8'h00 : kq));
        pad_r <= ~(s2 | q2 | (cm ? kq : 8'h00));
    end
endmodule
