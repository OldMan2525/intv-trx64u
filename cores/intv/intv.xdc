# The Intellivision's own clock (rtl/trx/intv_pll.v, 42.96 MHz from cpu_clk) meets the host's clocks only through the core's own crossings: toggles with three
# flops and fields that stand still while a toggle is out (intv_regs.v, intv_top.v, intv_mem.v, intv_pixw.v, the sound in layer2_intv.v), and
# two-flop synchronisers for the quasi-static settings and the controllers. Vivado derives the PLL's clock from cpu_clk and would time those paths
# as synchronous ones; they are not.
set_clock_groups -asynchronous -group [get_clocks -of_objects [get_pins l2/intv_clkgen/pll/CLKOUT0]]
