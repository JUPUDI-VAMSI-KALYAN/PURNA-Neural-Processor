# ThinkArc NPU-1 (V0) - Project NeuroVolt

An edge AI NPU chip designed for efficient transformer inference with INT8/INT4 quantized models.

## Architecture Overview

- **Compute**: 4 tiles with 64x64 systolic arrays (16,384 total MACs)
- **Memory**: 32MB on-chip SRAM (12MB weights, 8MB activations, 12MB KV cache)
- **Precision**: INT8 (1 TOPS/MAC) and INT4 (2 TOPS/MAC) modes
- **Interconnect**: 2D mesh NoC with 128 GB/s per link
- **Target**: 1 GHz operation, 16 TOPS INT8 / 32 TOPS INT4

## Directory Structure

```
npu_v0/
├── doc/                    # Architecture and verification documentation
├── rtl/                    # RTL source files
│   ├── pkg/                # Packages, parameters, types
│   ├── compute/            # MAC unit, PE, systolic array
│   ├── memory/             # SRAM wrappers, buffers
│   ├── postproc/           # Softmax, RMSNorm, activation functions
│   ├── interconnect/       # NoC routers and mesh
│   ├── control/            # DMA, sequencers, coordinators
│   └── top/                # Top-level integration
├── tb/                     # Testbenches
│   ├── common/             # Shared testbench utilities
│   ├── unit/               # Unit-level testbenches
│   └── integration/        # Integration testbenches
├── sim/                    # Simulation infrastructure
├── scripts/                # Build and utility scripts
├── constraints/            # Timing constraints (SDC)
└── golden/                 # Python golden models for verification
```

## Build Instructions

### Prerequisites

- Verilator 5.x+
- Python 3.10+ with cocotb, numpy
- Make, CMake, Ninja

### Quick Start

```bash
# Activate environment
source ~/npu_v0_workspace/env/npu_venv/bin/activate

# Lint all RTL
make lint

# Compile
make compile

# Run unit tests
make sim_mac      # MAC unit
make sim_array    # Systolic array
make sim_tile     # Compute tile

# Clean
make clean
```

## Development Status

- [ ] Phase 1: Single tile implementation
- [ ] Phase 2: Multi-tile with NoC
- [ ] Phase 3: Shakti CPU integration
- [ ] Phase 4: Full chip with LPDDR5X

## License

See LICENSE file.
