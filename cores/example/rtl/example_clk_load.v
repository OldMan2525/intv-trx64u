// SPDX-License-Identifier: GPL-3.0-or-later
// EXAMPLE - owned by this core. Copy, rename and change it to what your core needs; it is not part of the host contract.
//
// A flop that toggles on its clock and that nothing reads: a load for a clock port of layer2 that the core does not use itself. A carry-over from
// MultiCore's DFX builds, where a clock port with no load inside the partition failed the DRC (HDPR-72); this repository builds flat, with no
// partition, and the flop is harmless here. layer2_example.v puts one on each unused clock; keep it or drop it, nothing in this build needs it.
`timescale 1ns / 1ps
module example_clk_load (input wire clk);
    (* DONT_TOUCH = "TRUE" *) reg t = 1'b0;
    always @(posedge clk) t <= ~t;
endmodule
