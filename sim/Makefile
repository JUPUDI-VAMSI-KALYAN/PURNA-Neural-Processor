#------------------------------------------------------------------------------
# NPU V0 Simulation Makefile
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

# Project paths
PROJECT_ROOT := $(shell dirname $(realpath $(lastword $(MAKEFILE_LIST))))/..
RTL_DIR      := $(PROJECT_ROOT)/rtl
TB_DIR       := $(PROJECT_ROOT)/tb
SIM_DIR      := $(PROJECT_ROOT)/sim
BUILD_DIR    := $(SIM_DIR)/obj_dir

# Tool settings
VERILATOR    := verilator
VERILATOR_FLAGS := --sv --timing --trace --trace-fst \
                   -Wall -Wno-fatal \
                   -I$(RTL_DIR)/pkg \
                   -I$(TB_DIR)/common

# RTL source files
PKG_FILES := \
    $(RTL_DIR)/pkg/npu_pkg.sv

COMPUTE_FILES := \
    $(RTL_DIR)/compute/mac_unit.sv \
    $(RTL_DIR)/compute/pe.sv \
    $(RTL_DIR)/compute/systolic_array.sv \
    $(RTL_DIR)/compute/compute_tile.sv

MEMORY_FILES := \
    $(RTL_DIR)/memory/sram_sp.sv \
    $(RTL_DIR)/memory/sram_dp.sv \
    $(RTL_DIR)/memory/sram_controller.sv \
    $(RTL_DIR)/memory/dma_engine.sv \
    $(RTL_DIR)/memory/kv_cache_mgr.sv \
    $(RTL_DIR)/memory/lpddr5x_ctrl.sv \
    $(RTL_DIR)/memory/weight_buffer.sv \
    $(RTL_DIR)/memory/activation_buffer.sv

POSTPROC_FILES := \
    $(RTL_DIR)/postproc/lod.sv \
    $(RTL_DIR)/postproc/online_softmax.sv \
    $(RTL_DIR)/postproc/rmsnorm.sv \
    $(RTL_DIR)/postproc/activation_lut.sv \
    $(RTL_DIR)/postproc/requant.sv

COMMON_FILES := \
    $(RTL_DIR)/common/vec_to_stream.sv \
    $(RTL_DIR)/common/stream_to_vec.sv

INTERCONNECT_FILES := \
    $(RTL_DIR)/noc/noc_router.sv \
    $(RTL_DIR)/noc/noc_link.sv \
    $(RTL_DIR)/noc/noc_mesh_2x2.sv

CONTROL_FILES := \
    $(RTL_DIR)/control/cmd_decoder.sv \
    $(RTL_DIR)/control/shakti_wrapper.sv \
    $(RTL_DIR)/control/layer_sequencer.sv \
    $(RTL_DIR)/control/tile_coordinator.sv

INFRA_FILES := \
    $(RTL_DIR)/infra/clk_rst_tree.sv \
    $(RTL_DIR)/infra/power_gating_ctrl.sv \
    $(RTL_DIR)/infra/debug_jtag.sv

TOP_FILES := \
    $(RTL_DIR)/top/npu_tile.sv \
    $(RTL_DIR)/top/npu_top.sv

TB_COMMON_FILES := \
    $(TB_DIR)/common/tb_pkg.sv \
    $(TB_DIR)/common/clk_rst_gen.sv

ALL_RTL := $(PKG_FILES) $(COMPUTE_FILES) $(MEMORY_FILES) $(POSTPROC_FILES) \
           $(COMMON_FILES) $(INTERCONNECT_FILES) $(CONTROL_FILES) $(TOP_FILES)

#------------------------------------------------------------------------------
# Default target
#------------------------------------------------------------------------------
.PHONY: all
all: lint

#------------------------------------------------------------------------------
# Lint targets
#------------------------------------------------------------------------------
# Common lint flags - suppress multi-top warning when linting multiple files
LINT_FLAGS := --lint-only -Wno-MULTITOP -Wno-UNDRIVEN -Wno-UNUSED

.PHONY: lint
lint: lint_pkg lint_compute lint_memory lint_postproc lint_interconnect lint_control lint_top
	@echo "All lint checks passed!"

.PHONY: lint_pkg
lint_pkg:
	@echo "Linting package files..."
	$(VERILATOR) $(LINT_FLAGS) $(PKG_FILES)

.PHONY: lint_compute
lint_compute:
	@echo "Linting compute files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(COMPUTE_FILES)

.PHONY: lint_memory
lint_memory:
	@echo "Linting memory files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(MEMORY_FILES)

.PHONY: lint_postproc
lint_postproc:
	@echo "Linting postproc files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(POSTPROC_FILES)

.PHONY: lint_interconnect
lint_interconnect:
	@echo "Linting interconnect files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(INTERCONNECT_FILES)

.PHONY: lint_control
lint_control:
	@echo "Linting control files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(CONTROL_FILES)

.PHONY: lint_top
lint_top:
	@echo "Linting top-level files..."
	$(VERILATOR) $(LINT_FLAGS) -I$(RTL_DIR)/pkg $(PKG_FILES) $(COMPUTE_FILES) \
		$(MEMORY_FILES) $(POSTPROC_FILES) $(INTERCONNECT_FILES) $(CONTROL_FILES) $(TOP_FILES)

#------------------------------------------------------------------------------
# Compile targets
#------------------------------------------------------------------------------
.PHONY: compile
compile:
	@echo "Compiling all RTL..."
	$(VERILATOR) --cc $(VERILATOR_FLAGS) --top-module npu_top $(ALL_RTL)

#------------------------------------------------------------------------------
# Simulation targets
#------------------------------------------------------------------------------
.PHONY: sim_mac
sim_mac:
	@echo "Simulating MAC unit..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_mac_unit \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/compute/mac_unit.sv \
		$(TB_DIR)/unit/tb_mac_unit.sv \
		-o $(BUILD_DIR)/Vtb_mac_unit
	$(BUILD_DIR)/Vtb_mac_unit

.PHONY: sim_pe
sim_pe:
	@echo "Simulating PE..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_pe \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/compute/mac_unit.sv \
		$(RTL_DIR)/compute/pe.sv \
		$(TB_DIR)/unit/tb_pe.sv \
		-o $(BUILD_DIR)/Vtb_pe
	$(BUILD_DIR)/Vtb_pe

.PHONY: sim_array
sim_array:
	@echo "Simulating systolic array..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_systolic_array \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/compute/mac_unit.sv \
		$(RTL_DIR)/compute/pe.sv \
		$(RTL_DIR)/compute/systolic_array.sv \
		$(TB_DIR)/unit/tb_systolic_array.sv \
		-o $(BUILD_DIR)/Vtb_systolic_array
	$(BUILD_DIR)/Vtb_systolic_array

.PHONY: sim_tile
sim_tile:
	@echo "Simulating compute tile..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_compute_tile \
		$(PKG_FILES) $(TB_COMMON_FILES) $(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_compute_tile.sv \
		-o $(BUILD_DIR)/Vtb_compute_tile
	$(BUILD_DIR)/Vtb_compute_tile

.PHONY: sim_tile_simple
sim_tile_simple:
	@echo "Simulating compute tile (simple)..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_compute_tile_simple \
		$(PKG_FILES) $(TB_COMMON_FILES) $(COMPUTE_FILES) \
		$(TB_DIR)/unit/tb_compute_tile_simple.sv \
		-o $(BUILD_DIR)/Vtb_compute_tile_simple
	$(BUILD_DIR)/Vtb_compute_tile_simple

.PHONY: sim_softmax
sim_softmax:
	@echo "Simulating online softmax..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_online_softmax \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/postproc/online_softmax.sv \
		$(TB_DIR)/unit/tb_online_softmax.sv \
		-o $(BUILD_DIR)/Vtb_online_softmax
	$(BUILD_DIR)/Vtb_online_softmax

.PHONY: sim_rmsnorm
sim_rmsnorm:
	@echo "Simulating RMSNorm..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_rmsnorm \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/postproc/lod.sv \
		$(RTL_DIR)/postproc/rmsnorm.sv \
		$(TB_DIR)/unit/tb_rmsnorm.sv \
		-o $(BUILD_DIR)/Vtb_rmsnorm
	$(BUILD_DIR)/Vtb_rmsnorm

.PHONY: sim_requant
sim_requant:
	@echo "Simulating requantization..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_requant \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/postproc/requant.sv \
		$(TB_DIR)/unit/tb_requant.sv \
		-o $(BUILD_DIR)/Vtb_requant
	$(BUILD_DIR)/Vtb_requant

.PHONY: sim_activation
sim_activation:
	@echo "Simulating activation LUT..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_activation_lut \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/postproc/activation_lut.sv \
		$(TB_DIR)/unit/tb_activation_lut.sv \
		-o $(BUILD_DIR)/Vtb_activation_lut
	$(BUILD_DIR)/Vtb_activation_lut

.PHONY: sim_vec_to_stream
sim_vec_to_stream:
	@echo "Simulating vector-to-stream adapter..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_vec_to_stream \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/common/vec_to_stream.sv \
		$(TB_DIR)/unit/tb_vec_to_stream.sv \
		-o $(BUILD_DIR)/Vtb_vec_to_stream
	$(BUILD_DIR)/Vtb_vec_to_stream

.PHONY: sim_stream_to_vec
sim_stream_to_vec:
	@echo "Simulating stream-to-vector adapter..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_stream_to_vec \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/common/stream_to_vec.sv \
		$(TB_DIR)/unit/tb_stream_to_vec.sv \
		-o $(BUILD_DIR)/Vtb_stream_to_vec
	$(BUILD_DIR)/Vtb_stream_to_vec

.PHONY: sim_sram_dp
sim_sram_dp:
	@echo "Simulating dual-port SRAM..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_sram_dp \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/memory/sram_dp.sv \
		$(TB_DIR)/unit/tb_sram_dp.sv \
		-o $(BUILD_DIR)/Vtb_sram_dp
	$(BUILD_DIR)/Vtb_sram_dp

.PHONY: sim_sram_controller
sim_sram_controller:
	@echo "Simulating SRAM controller..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_sram_controller \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/memory/sram_sp.sv \
		$(RTL_DIR)/memory/sram_controller.sv \
		$(TB_DIR)/unit/tb_sram_controller.sv \
		-o $(BUILD_DIR)/Vtb_sram_controller
	$(BUILD_DIR)/Vtb_sram_controller

.PHONY: sim_dma_engine
sim_dma_engine:
	@echo "Simulating DMA engine..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_dma_engine \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/memory/dma_engine.sv \
		$(TB_DIR)/unit/tb_dma_engine.sv \
		-o $(BUILD_DIR)/Vtb_dma_engine
	$(BUILD_DIR)/Vtb_dma_engine

.PHONY: sim_kv_cache
sim_kv_cache:
	@echo "Simulating KV cache manager..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_kv_cache_mgr \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/memory/kv_cache_mgr.sv \
		$(TB_DIR)/unit/tb_kv_cache_mgr.sv \
		-o $(BUILD_DIR)/Vtb_kv_cache_mgr
	$(BUILD_DIR)/Vtb_kv_cache_mgr

.PHONY: sim_lpddr5x
sim_lpddr5x:
	@echo "Simulating LPDDR5X controller..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_lpddr5x_ctrl \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/memory/lpddr5x_ctrl.sv \
		$(TB_DIR)/unit/tb_lpddr5x_ctrl.sv \
		-o $(BUILD_DIR)/Vtb_lpddr5x_ctrl
	$(BUILD_DIR)/Vtb_lpddr5x_ctrl

.PHONY: sim_cmd_decoder
sim_cmd_decoder:
	@echo "Simulating command decoder..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_cmd_decoder \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/control/cmd_decoder.sv \
		$(TB_DIR)/unit/tb_cmd_decoder.sv \
		-o $(BUILD_DIR)/Vtb_cmd_decoder
	$(BUILD_DIR)/Vtb_cmd_decoder

.PHONY: sim_shakti_wrapper
sim_shakti_wrapper:
	@echo "Simulating Shakti wrapper..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_shakti_wrapper \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/control/shakti_wrapper.sv \
		$(TB_DIR)/unit/tb_shakti_wrapper.sv \
		-o $(BUILD_DIR)/Vtb_shakti_wrapper
	$(BUILD_DIR)/Vtb_shakti_wrapper

.PHONY: sim_axi_interface
sim_axi_interface:
	@echo "Simulating AXI interface..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_axi_interface \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/control/axi_interface.sv \
		$(TB_DIR)/unit/tb_axi_interface.sv \
		-o $(BUILD_DIR)/Vtb_axi_interface
	$(BUILD_DIR)/Vtb_axi_interface

.PHONY: sim_clk_rst
sim_clk_rst:
	@echo "Simulating clock/reset tree..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_clk_rst_tree \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/infra/clk_rst_tree.sv \
		$(TB_DIR)/unit/tb_clk_rst_tree.sv \
		-o $(BUILD_DIR)/Vtb_clk_rst_tree
	$(BUILD_DIR)/Vtb_clk_rst_tree

.PHONY: sim_power_gating
sim_power_gating:
	@echo "Simulating power gating controller..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_power_gating_ctrl \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/infra/power_gating_ctrl.sv \
		$(TB_DIR)/unit/tb_power_gating_ctrl.sv \
		-o $(BUILD_DIR)/Vtb_power_gating_ctrl
	$(BUILD_DIR)/Vtb_power_gating_ctrl

.PHONY: sim_debug_jtag
sim_debug_jtag:
	@echo "Simulating debug/JTAG interface..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_debug_jtag \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/infra/debug_jtag.sv \
		$(TB_DIR)/unit/tb_debug_jtag.sv \
		-o $(BUILD_DIR)/Vtb_debug_jtag
	$(BUILD_DIR)/Vtb_debug_jtag

.PHONY: sim_npu_top
sim_npu_top:
	@echo "Simulating NPU top integration..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_npu_top \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) $(POSTPROC_FILES) $(COMMON_FILES) \
		$(CONTROL_FILES) $(MEMORY_FILES) $(INTERCONNECT_FILES) \
		$(RTL_DIR)/top/npu_tile.sv \
		$(RTL_DIR)/top/npu_top.sv \
		$(TB_DIR)/integration/tb_npu_top.sv \
		-o $(BUILD_DIR)/Vtb_npu_top
	$(BUILD_DIR)/Vtb_npu_top

.PHONY: sim_npu_tile
sim_npu_tile:
	@echo "Simulating NPU tile integration..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_npu_tile \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) $(POSTPROC_FILES) $(COMMON_FILES) \
		$(RTL_DIR)/top/npu_tile.sv \
		$(TB_DIR)/integration/tb_npu_tile.sv \
		-o $(BUILD_DIR)/Vtb_npu_tile
	$(BUILD_DIR)/Vtb_npu_tile

.PHONY: sim_single_tile_e2e
sim_single_tile_e2e:
	@echo "Simulating single tile end-to-end validation..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_single_tile_e2e \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) $(POSTPROC_FILES) $(COMMON_FILES) \
		$(RTL_DIR)/top/npu_tile.sv \
		$(TB_DIR)/integration/tb_single_tile_e2e.sv \
		-o $(BUILD_DIR)/Vtb_single_tile_e2e
	$(BUILD_DIR)/Vtb_single_tile_e2e

.PHONY: sim_debug_compute
sim_debug_compute:
	@echo "Simulating debug compute tile test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_debug_compute_tile \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_debug_compute_tile.sv \
		-o $(BUILD_DIR)/Vtb_debug_compute_tile
	$(BUILD_DIR)/Vtb_debug_compute_tile

# Direct comparison test
sim_direct_comparison:
	@echo "Simulating direct comparison test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_direct_comparison \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/compute/mac_unit.sv $(RTL_DIR)/compute/pe.sv $(RTL_DIR)/compute/systolic_array.sv \
		$(TB_DIR)/integration/tb_direct_comparison.sv \
		-o $(BUILD_DIR)/Vtb_direct_comparison
	$(BUILD_DIR)/Vtb_direct_comparison
sim_pe_forward_debug:
	@echo "Simulating PE forwarding debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_pe_forward_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_pe_forward_debug.sv \
		-o $(BUILD_DIR)/Vtb_pe_forward_debug
	$(BUILD_DIR)/Vtb_pe_forward_debug

.PHONY: sim_pe_chain_debug
sim_pe_chain_debug:
	@echo "Simulating PE chain debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_pe_chain_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_pe_chain_debug.sv \
		-o $(BUILD_DIR)/Vtb_pe_chain_debug
	$(BUILD_DIR)/Vtb_pe_chain_debug

.PHONY: sim_array_2x2_debug
sim_array_2x2_debug:
	@echo "Simulating 2x2 array debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_array_2x2_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_array_2x2_debug.sv \
		-o $(BUILD_DIR)/Vtb_array_2x2_debug
	$(BUILD_DIR)/Vtb_array_2x2_debug

sim_timing_debug:
	@echo "Simulating timing debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_timing_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_timing_debug.sv \
		-o $(BUILD_DIR)/Vtb_timing_debug
	$(BUILD_DIR)/Vtb_timing_debug

.PHONY: sim_simple_debug
sim_simple_debug:
	@echo "Simulating simple compute debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_simple_compute_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_simple_compute_debug.sv \
		-o $(BUILD_DIR)/Vtb_simple_compute_debug
	$(BUILD_DIR)/Vtb_simple_compute_debug

.PHONY: sim_array_direct_debug
sim_array_direct_debug:
	@echo "Simulating array direct debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_array_direct_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_array_direct_debug.sv \
		-o $(BUILD_DIR)/Vtb_array_direct_debug
	$(BUILD_DIR)/Vtb_array_direct_debug

.PHONY: sim_compute_tile_allones
sim_compute_tile_allones:
	@echo "Simulating compute tile all-ones test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_compute_tile_allones \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(RTL_DIR)/compute/mac_unit.sv $(RTL_DIR)/compute/pe.sv $(RTL_DIR)/compute/systolic_array.sv $(RTL_DIR)/compute/compute_tile.sv \
		$(TB_DIR)/integration/tb_compute_tile_allones.sv \
		-o $(BUILD_DIR)/Vtb_compute_tile_allones
	$(BUILD_DIR)/Vtb_compute_tile_allones

.PHONY: sim_data_debug
sim_data_debug:
	@echo "Simulating data debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_data_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_data_debug.sv \
		-o $(BUILD_DIR)/Vtb_data_debug
	$(BUILD_DIR)/Vtb_data_debug

.PHONY: sim_compare_debug
sim_compare_debug:
	@echo "Simulating comparison debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_compare_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_compare_debug.sv \
		-o $(BUILD_DIR)/Vtb_compare_debug
	$(BUILD_DIR)/Vtb_compare_debug

.PHONY: sim_timing_debug
sim_timing_debug:
	@echo "Simulating timing debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_timing_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_timing_debug.sv \
		-o $(BUILD_DIR)/Vtb_timing_debug
	$(BUILD_DIR)/Vtb_timing_debug

.PHONY: sim_array_direct_debug
sim_array_direct_debug:
	@echo "Simulating direct array debug test..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_array_direct_debug \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) \
		$(TB_DIR)/integration/tb_array_direct_debug.sv \
		-o $(BUILD_DIR)/Vtb_array_direct_debug
	$(BUILD_DIR)/Vtb_array_direct_debug

.PHONY: sim_multi_tile
sim_multi_tile:
	@echo "Simulating multi-tile coordination..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_multi_tile \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) $(POSTPROC_FILES) $(COMMON_FILES) \
		$(RTL_DIR)/top/npu_tile.sv \
		$(TB_DIR)/integration/tb_multi_tile.sv \
		-o $(BUILD_DIR)/Vtb_multi_tile
	$(BUILD_DIR)/Vtb_multi_tile
	
.PHONY: sim_soc_contention
sim_soc_contention:
	@echo "Simulating SoC contention (Bus Stress Test)..."
	$(VERILATOR) --binary $(VERILATOR_FLAGS) --top-module tb_soc_contention \
		$(PKG_FILES) $(TB_COMMON_FILES) \
		$(COMPUTE_FILES) $(POSTPROC_FILES) $(COMMON_FILES) \
		$(RTL_DIR)/soc/axi_arbiter_2to1.sv $(RTL_DIR)/soc/traffic_gen_cpu.sv $(RTL_DIR)/soc/soc_top.sv \
		$(CONTROL_FILES) $(MEMORY_FILES) $(INTERCONNECT_FILES) \
		$(RTL_DIR)/top/npu_tile.sv $(RTL_DIR)/top/npu_top.sv \
		$(TB_DIR)/system/tb_soc_contention.sv \
		-o $(BUILD_DIR)/Vtb_soc_contention
	$(BUILD_DIR)/Vtb_soc_contention

#------------------------------------------------------------------------------
# Utility targets
#------------------------------------------------------------------------------
.PHONY: clean
clean:
	rm -rf $(BUILD_DIR)
	rm -f *.vcd *.fst *.log

.PHONY: view
view:
	gtkwave *.fst &

.PHONY: filelist
filelist:
	@echo "RTL files:"
	@for f in $(ALL_RTL); do echo "  $$f"; done

.PHONY: help
help:
	@echo "NPU V0 Simulation Makefile"
	@echo ""
	@echo "Targets:"
	@echo "  make lint        - Lint all RTL files"
	@echo "  make compile     - Compile all RTL"
	@echo "  make sim_mac     - Simulate MAC unit"
	@echo "  make sim_pe      - Simulate PE"
	@echo "  make sim_array   - Simulate systolic array"
	@echo "  make sim_tile    - Simulate compute tile"
	@echo "  make sim_softmax - Simulate online softmax"
	@echo "  make sim_rmsnorm - Simulate RMSNorm"
	@echo "  make sim_requant - Simulate requantization"
	@echo "  make sim_activation - Simulate activation LUT"
	@echo "  make sim_vec_to_stream - Simulate vector-to-stream adapter"
	@echo "  make sim_stream_to_vec - Simulate stream-to-vector adapter"
	@echo "  make sim_sram_controller - Simulate SRAM controller"
	@echo "  make sim_dma_engine - Simulate DMA engine"
	@echo "  make sim_kv_cache - Simulate KV cache manager"
	@echo "  make sim_lpddr5x - Simulate LPDDR5X controller"
	@echo "  make sim_cmd_decoder - Simulate command decoder"
	@echo "  make sim_shakti_wrapper - Simulate Shakti RISC-V wrapper"
	@echo "  make sim_axi_interface - Simulate AXI interface"
	@echo "  make sim_clk_rst - Simulate clock/reset tree"
	@echo "  make sim_power_gating - Simulate power gating controller"
	@echo "  make sim_debug_jtag - Simulate debug/JTAG interface"
	@echo "  make sim_npu_top - Simulate NPU top integration"
	@echo "  make sim_npu_tile - Simulate NPU tile integration"
	@echo "  make sim_single_tile_e2e - Single tile end-to-end validation"
	@echo "  make sim_multi_tile - Multi-tile coordination test"
	@echo "  make sim_soc_contention - Full system contention stress test"
	@echo "  make clean       - Clean build artifacts"
	@echo "  make view        - Open waveform viewer"
	@echo "  make filelist    - List all RTL files"
