# Internal-clock target only; not a board pin/IO timing constraint set.
create_clock -name clk -period 10.000 [get_ports clk]
