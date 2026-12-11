// EXAMPLE - owned by this core. Copy, rename and change it to what your core needs; it is not part of the host contract.
//
// A flop that toggles on its clock and that nothing reads: the register load a clock port of layer2 needs (a clock port with no load fails
// Vivado's DRC for the host's pblock plan, MultiCore docs/dev/core-guide.md section 4). layer2_example.v puts one on each clock the core does
// not use itself. Keep it for every such clock; it is the same in every core.
`timescale 1ns / 1ps
module example_clk_load (input wire clk);
    (* DONT_TOUCH = "TRUE" *) reg t = 1'b0;
    always @(posedge clk) t <= ~t;
endmodule
