# NPU Synthesis Script for Vivado (TCL)
# Run inside Docker: vivado -mode batch -source scripts/synth.tcl

# 1. Project Setup
set project_name "npu_v0_synth"
set part_name "xczu7ev-ffvc1156-2-e" 
# (Zynq UltraScale+ XCZU7EV)

create_project -force $project_name ./build/vivado -part $part_name

# 2. Add Source Files (Recursive)
add_files [glob rtl/pkg/*.sv]
add_files [glob rtl/common/*.sv]
add_files [glob rtl/compute/*.sv]
add_files [glob rtl/control/*.sv]
add_files [glob rtl/memory/*.sv]
add_files [glob rtl/noc/*.sv]
add_files [glob rtl/postproc/*.sv]
add_files [glob rtl/soc/*.sv]
add_files [glob rtl/top/*.sv]

# 3. Set Top Module
set_property top soc_top [current_fileset]
update_compile_order -fileset sources_1

# 4. Constraints (Basic Clock)
file mkdir constraints
set constr_file "constraints/timings.xdc"
set fp [open $constr_file w]
puts $fp "create_clock -period 5.0 -name clk [get_ports clk]"
close $fp
add_files -fileset constrs_1 $constr_file

# 5. Run Synthesis
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# 6. Report
open_run synth_1
report_utilization -file build/utilization.rpt
report_timing_summary -file build/timing.rpt

puts "Synthesis Complete! Check build/ directory for reports."
exit
