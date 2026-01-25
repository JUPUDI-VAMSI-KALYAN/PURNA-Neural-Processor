// System Verification File List
// Includes base RTL and TB libs

// Base RTL (Include the auto-generated list)
// Since Verilator doesn't support -f inside .f nicely without relative path hell, 
// I will just copy the content or use include if supported. 
// Verilator supports nested -f.

-f projects/npu_v0/sim/filelist.f

// Testbench Libraries
projects/npu_v0/tb/lib/sparse_memory.sv
projects/npu_v0/tb/lib/driver_tasks.sv

// System Top
projects/npu_v0/tb/system/tb_npu_system.sv
