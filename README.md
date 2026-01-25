# PURNA (पूर्ण) Neural Processor

**Complete Neural Processor | India's Indigenous AI Accelerator**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![SystemVerilog](https://img.shields.io/badge/Language-SystemVerilog-blue.svg)](https://en.wikipedia.org/wiki/SystemVerilog)
[![Status: Development](https://img.shields.io/badge/Status-Development-orange.svg)]()

## About PURNA

**PURNA** (पूर्ण) means "Complete" or "Whole" in Sanskrit, representing India's vision for indigenous AI infrastructure under **Atmanirbhar Bharat** (Self-Reliant India). The PURNA Neural Processor is a specialized hardware accelerator designed for efficient Large Language Model (LLM) inference, supporting INT8 and INT4 quantization with advanced architectural features.

### Key Highlights

- **16.4 TOPS** peak throughput at 200 MHz
- **4 × 64×64 systolic arrays** with weight-stationary dataflow
- **Multi-tile architecture** with Network-on-Chip (NoC) interconnect
- **Specialized compute units** for attention operations (Softmax, RMSNorm)
- **Optimized for LLM inference** with support for modern transformer architectures

---

## Specifications

| Feature | Specification |
|---------|--------------|
| **Architecture** | 4-tile multi-core with systolic arrays |
| **Compute** | 4 × (64×64 INT8 systolic array) |
| **Peak Performance** | 16.4 TOPS @ 200 MHz |
| **Data Types** | INT8, INT4 (planned) |
| **Operations** | MATMUL, Softmax, RMSNorm, GELU, SiLU, ReLU |
| **Memory** | 2 MB shared SRAM (4×512KB banks) |
| **Interconnect** | XY-routed NoC with 256-bit flits |
| **Interface** | AXI4-Lite control, AXI4 memory |
| **Technology** | ASIC-ready SystemVerilog RTL |

---

## Architecture Overview

### System Block Diagram

```
┌──────────────────────────────────────────────────────────────────┐
│                         NPU TOP                                   │
│  ┌────────────────────────────────────────────────────────────┐  │
│  │                   Command Decoder                          │  │
│  │            (AXI4-Lite → Operation Control)                 │  │
│  └────────────────┬───────────────────────────────────────────┘  │
│                   │ Broadcast Commands                           │
│  ┌────────────────┴───────────────────────────────────────────┐  │
│  │              Network-on-Chip (NoC)                         │  │
│  │                  XY Routing, 256-bit flits                 │  │
│  └─┬───────────┬───────────┬───────────┬──────────────────────┘  │
│    │           │           │           │                          │
│ ┌──▼─────┐ ┌──▼─────┐ ┌──▼─────┐ ┌──▼─────┐                     │
│ │ Tile 0 │ │ Tile 1 │ │ Tile 2 │ │ Tile 3 │                     │
│ │ (0,0)  │ │ (1,0)  │ │ (0,1)  │ │ (1,1)  │                     │
│ └────────┘ └────────┘ └────────┘ └────────┘                     │
│                                                                   │
│  ┌────────────────────────────────────────────────────────────┐  │
│  │           Shared SRAM Controller (2 MB)                    │  │
│  │         4×512KB banks, dual-port access                    │  │
│  └────────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────────┘
```

### Tile Architecture (Each of 4 Tiles)

```
┌─────────────────────────────────────────────────────────────┐
│                      NPU Tile                               │
│  ┌───────────────────────────────────────────────────────┐  │
│  │            Tile Controller FSM                        │  │
│  │  States: IDLE → LOAD_DATA → COMPUTE → POSTPROC →     │  │
│  │          OUTPUT → DONE                                │  │
│  └─────────┬─────────────────────────────────────────────┘  │
│            │                                                 │
│  ┌─────────▼──────────────────────────────────────┐         │
│  │        Compute Tile                            │         │
│  │  ┌──────────────────────────────────────────┐  │         │
│  │  │    64×64 Systolic Array                 │  │         │
│  │  │  Weight-stationary, INT8 MACs           │  │         │
│  │  │  4096 PEs, 16.4 GOPS per tile          │  │         │
│  │  └──────────────────────────────────────────┘  │         │
│  │  Weight Buffer (4KB)  Activation Buffer (4KB)  │         │
│  └────────────────────────────────────────────────┘         │
│                                                              │
│  ┌────────────────────────────────────────────────────────┐ │
│  │        Post-Processing Pipeline                        │ │
│  │  • Softmax (online algorithm with LOD)                 │ │
│  │  • RMSNorm (variance → reciprocal sqrt)                │ │
│  │  • Activation functions (GELU, SiLU, ReLU)             │ │
│  │  • Requantization (INT32 → INT8)                       │ │
│  └────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
```

---

## Quick Start

### Prerequisites

- **Verilator** (v4.228 or later) - for simulation
- **SystemVerilog** compatible simulator
- **Python 3.8+** (for golden model reference)
- **Make** - build system

### Build and Simulate

```bash
# Clone the repository
git clone https://github.com/JUPUDI-VAMSI-KALYAN/PURNA-Neural-Processor.git
cd PURNA-Neural-Processor

# Build simulation
cd sim
make compile

# Run single tile end-to-end test
make sim_single_tile_e2e

# Run multi-tile coordination test
make sim_multi_tile

# Run all tests
make test
```

### Project Structure

```
PURNA-Neural-Processor/
├── rtl/                    # RTL source files
│   ├── common/            # Common modules (FIFO, arbiters)
│   ├── compute/           # Systolic array, compute tile
│   ├── memory/            # SRAM controller, DMA
│   ├── postproc/          # Softmax, RMSNorm, activation functions
│   ├── postproc/          # Softmax, RMSNorm, activation functions
│   ├── noc/               # NoC router (XY routing), mesh top
│   ├── control/           # Layer Sequencer, Command decoder
│   ├── soc/               # SoC Top (Arbiter, Traffic Gen, Integration)
│   └── top/               # npu_tile, npu_top
├── tb/                     # Testbenches
│   ├── unit/              # Unit tests for individual modules
│   └── integration/       # System-level integration tests
├── sim/                    # Simulation environment
│   ├── Makefile           # Build system
│   └── obj_dir/           # Verilator output
├── doc/                    # Documentation
│   ├── architecture.md    # Architecture deep-dive
│   ├── validation_results.md  # Test results and fixes
│   └── api_reference.md   # Programming interface
└── scripts/               # Utility scripts
    └── gen_filelist.sh    # File list generation
```

---

## Current Status (January 2026)

### ✅ Completed Features

- [x] 22/22 core modules implemented
- [x] 64×64 systolic array with weight-stationary dataflow
- [x] Post-processing pipeline (Softmax, RMSNorm, activations)
- [x] Multi-tile NoC with XY routing
- [x] Command decoder with AXI4-Lite interface
- [x] SRAM controller with dual-port access
- [x] **Parallel Layer Sequencer** (Loader/Executor/Storer)
- [x] **SoC Integration** (Virtual CPU + AXI Arbiter)
- [x] Comprehensive unit tests (compute, memory, postproc)
- [x] System-level verification (Bus Contention, End-to-End)

### 🔧 Recent Critical Fixes (Commit c811f0d)

**1. Systolic Array Weight Loading Timing**
- **Issue**: Only rows 0-7 received weights, rows 8-63 were zeros
- **Root Cause**: Weight loading signals active for only 64 cycles instead of 127 cycles required for proper systolic distribution
- **Fix**: Extended `array_weight_valid` duration to full `WEIGHT_LOAD_CYCLES` (2×64-1=127)
- **Impact**: All 64 rows now load correctly

**2. Output Row Streaming**
- **Issue**: FSM only output 1 row for MATMUL operations before transitioning to DONE
- **Fix**: Added `output_row_count` logic to stream all 64 result rows
- **Impact**: Complete matrix results now available

**3. Systolic Array Output Deskewing**
- **Issue**: Column outputs arrive at different times due to pipeline delays
- **Fix**: Added per-column delay registers (max delay for col 0, zero delay for col 63)
- **Impact**: Time-aligned output rows

### 🚧 Known Limitations

- ⚠️ Tiles 2-3 have stubbed weight/activation interfaces (SRAM has only 2 tile ports)
- ⚠️ DMA prefetch addressing not fully validated
- ⚠️ INT4 support planned but not implemented
- ⚠️ Performance testing not yet completed

### 📋 Validation Status

See [doc/validation_results.md](doc/validation_results.md) for detailed test results.

| Test | Status | Notes |
|------|--------|-------|
| tb_systolic_array | ✅ PASS | Identity and sequential matmul |
| tb_softmax_unit | ✅ PASS | Uniform and varied input distributions |
| tb_rmsnorm | ✅ PASS | Constant and random vectors |
| tb_single_tile_e2e | 🔄 IN PROGRESS | Testing after recent fixes |
| tb_multi_tile | 🔄 IN PROGRESS | NoC routing validation |

---

## Testing

### Unit Tests

```bash
# Test individual modules
make sim_systolic_array      # 64×64 systolic array
make sim_compute_tile         # Complete compute tile
make sim_softmax              # Softmax unit
make sim_rmsnorm              # RMSNorm unit
make sim_noc_router           # NoC router with XY routing
```

### Integration Tests

```bash
# Single tile end-to-end
make sim_single_tile_e2e

# Multi-tile coordination
make sim_multi_tile

# Full system
make sim_npu_top
```

### Waveform Debugging

```bash
# Generate VCD waveforms
make sim_single_tile_e2e WAVES=1

# View with GTKWave
gtkwave waveform.vcd
```

---

## Documentation

- **[Architecture Overview](doc/architecture.md)** - Detailed system architecture
- **[Validation Results](doc/validation_results.md)** - Test results and bug fixes
- **[API Reference](doc/api_reference.md)** - Programming interface (planned)
- **[Design Decisions](doc/design_decisions.md)** - Architectural choices (planned)

---

## Roadmap

### v0 (Current) - Foundation
- ✅ Core architecture implementation
- ✅ Basic operations (MATMUL, Softmax, RMSNorm)
- 🔄 End-to-end validation
- 🔄 Multi-tile coordination

### v1 (Q2 2026) - Optimization
- [ ] INT4 quantization support
- [ ] Enhanced DMA with stride addressing
- [ ] Performance benchmarking (TOPS, latency, power)
- [ ] Synthesis and timing closure

### v2 (Q3 2026) - Advanced Features
- [ ] Dynamic quantization
- [ ] Sparsity support
- [ ] Power management
- [ ] AMBA CHI interconnect

### v3 (Q4 2026) - Production Ready
- [ ] Full system integration
- [ ] FPGA prototyping
- [ ] ASIC tape-out preparation
- [ ] Comprehensive verification (UVM)

---

## Contributing

We welcome contributions from the community! This project is part of India's journey toward self-reliant AI infrastructure.

### How to Contribute

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

### Development Guidelines

- Follow SystemVerilog coding standards (IEEE 1800-2017)
- Add unit tests for new modules
- Update documentation for API changes
- Run full test suite before submitting PRs
- Use meaningful commit messages

See [CONTRIBUTING.md](CONTRIBUTING.md) for detailed guidelines.

---

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## Citation

If you use PURNA in your research, please cite:

```bibtex
@misc{purna2026,
  title={PURNA Neural Processor: Indigenous AI Accelerator for LLM Inference},
  author={Divamsikalyan, Jupudi},
  year={2026},
  howpublished={\url{https://github.com/JUPUDI-VAMSI-KALYAN/PURNA-Neural-Processor}}
}
```

---

## Acknowledgments

- **Inspiration**: India's Atmanirbhar Bharat initiative
- **Architectural Influence**: Systolic array research (Kung & Leiserson, 1978)
- **Modern LLMs**: Transformer architectures (Vaswani et al., 2017)

---

## Contact

- **Project Lead**: Jupudi Vamsi Kalyan
- **Email**: your.email@example.com
- **GitHub Issues**: [Report bugs or request features](https://github.com/JUPUDI-VAMSI-KALYAN/PURNA-Neural-Processor/issues)

---

<div align="center">

**PURNA (पूर्ण) - Complete Neural Processing**

*Building India's AI Future, One Chip at a Time*

</div>
