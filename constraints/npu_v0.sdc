#------------------------------------------------------------------------------
# NPU V0 Timing Constraints (SDC)
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

#------------------------------------------------------------------------------
# Clock Definitions
#------------------------------------------------------------------------------

# Core clock: 1 GHz (1 ns period)
create_clock -name clk -period 1.0 [get_ports clk]

# Clock uncertainty (for synthesis margins)
set_clock_uncertainty -setup 0.05 [get_clocks clk]
set_clock_uncertainty -hold 0.02 [get_clocks clk]

#------------------------------------------------------------------------------
# Input/Output Delays
#------------------------------------------------------------------------------

# AXI4-Lite slave interface (host)
set_input_delay -clock clk -max 0.3 [get_ports s_axi_*]
set_input_delay -clock clk -min 0.1 [get_ports s_axi_*]
set_output_delay -clock clk -max 0.3 [get_ports s_axi_*]
set_output_delay -clock clk -min 0.1 [get_ports s_axi_*]

# AXI4 master interface (memory)
set_input_delay -clock clk -max 0.3 [get_ports m_axi_*]
set_input_delay -clock clk -min 0.1 [get_ports m_axi_*]
set_output_delay -clock clk -max 0.3 [get_ports m_axi_*]
set_output_delay -clock clk -min 0.1 [get_ports m_axi_*]

# Interrupt
set_output_delay -clock clk -max 0.2 [get_ports irq]

#------------------------------------------------------------------------------
# Reset
#------------------------------------------------------------------------------

# Asynchronous reset, synchronizer inside
set_false_path -from [get_ports rst_n]

#------------------------------------------------------------------------------
# JTAG (asynchronous domain)
#------------------------------------------------------------------------------

set_false_path -from [get_ports jtag_*]
set_false_path -to [get_ports jtag_tdo]

#------------------------------------------------------------------------------
# Multicycle Paths
#------------------------------------------------------------------------------

# MAC accumulator paths (if pipelined)
# set_multicycle_path -setup 2 -from [get_pins */u_mac/acc_reg*/Q] -to [get_pins */u_mac/acc_reg*/D]
# set_multicycle_path -hold 1 -from [get_pins */u_mac/acc_reg*/Q] -to [get_pins */u_mac/acc_reg*/D]

#------------------------------------------------------------------------------
# False Paths
#------------------------------------------------------------------------------

# Configuration registers (static during operation)
# set_false_path -from [get_pins */config_reg*/Q]

#------------------------------------------------------------------------------
# Max Delay Constraints
#------------------------------------------------------------------------------

# Critical paths in systolic array
# set_max_delay 0.8 -from [get_pins */u_pe_*/weight_reg*/Q] -to [get_pins */u_pe_*/weight_reg*/D]

#------------------------------------------------------------------------------
# Area Constraints (placeholder)
#------------------------------------------------------------------------------

# set_max_area 0

#------------------------------------------------------------------------------
# Power Constraints (placeholder)
#------------------------------------------------------------------------------

# set_switching_activity -static_probability 0.5 -toggle_rate 0.1 [get_ports *]
