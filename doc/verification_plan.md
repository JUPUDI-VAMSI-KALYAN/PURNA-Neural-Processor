# NPU V0 Verification Plan

## Overview

This document outlines the verification strategy for the NPU V0 project, covering unit tests, integration tests, and system-level validation.

## Verification Hierarchy

```
                    ┌─────────────────┐
                    │  System Tests   │
                    │  (Full NPU)     │
                    └────────┬────────┘
                             │
              ┌──────────────┼──────────────┐
              │              │              │
    ┌─────────▼─────┐ ┌──────▼──────┐ ┌─────▼─────────┐
    │ Integration   │ │ Integration │ │ Integration   │
    │ (Compute Tile)│ │ (NoC Mesh)  │ │ (Memory Sys)  │
    └───────┬───────┘ └──────┬──────┘ └───────┬───────┘
            │                │                │
    ┌───────┼───────┐  ┌─────┼─────┐  ┌───────┼───────┐
    │       │       │  │     │     │  │       │       │
  ┌─▼─┐  ┌──▼──┐ ┌──▼──┐ ┌──▼──┐ ┌─▼─┐   ┌───▼───┐ ┌──▼──┐
  │MAC│  │ PE  │ │Array│ │Rtr │ │Link│   │Weight │ │ KV  │
  │   │  │     │ │     │ │    │ │    │   │Buffer │ │Cache│
  └───┘  └─────┘ └─────┘ └────┘ └────┘   └───────┘ └─────┘
```

## Phase 1: Unit Tests

### MAC Unit Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| mac_basic | INT8 multiply-accumulate | Result matches golden |
| mac_signed | Signed operand handling | Correct sign extension |
| mac_int4 | INT4 dual-MAC mode | 2x throughput verified |
| mac_overflow | Accumulator saturation | No overflow errors |
| mac_timing | Pipeline timing | Valid output after N cycles |

### PE Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| pe_weight_load | Weight register loading | Weight captured correctly |
| pe_act_forward | Activation forwarding | Correct systolic flow |
| pe_psum_chain | Partial sum chaining | Accumulation correct |
| pe_modes | Precision mode switching | Both modes work |

### Systolic Array Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| sa_identity | Multiply by identity | Input = Output |
| sa_small | 4x4 matrix multiply | Matches golden |
| sa_full | 64x64 matrix multiply | Matches golden |
| sa_streaming | Continuous input stream | No stalls |

## Phase 2: Integration Tests

### Compute Tile Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| tile_config | Configuration interface | Settings applied |
| tile_gemm | End-to-end GEMM | Result matches golden |
| tile_postproc | Post-processing chain | Softmax/norm correct |
| tile_double_buf | Double buffering | No bubbles |

### NoC Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| noc_unicast | Single destination | Packet delivered |
| noc_routing | XY routing paths | Correct routes |
| noc_contention | Multiple sources | Fair arbitration |
| noc_bandwidth | Sustained traffic | Target BW achieved |

### Memory System Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| mem_dma_read | DMA read burst | Data correct |
| mem_dma_write | DMA write burst | Data stored |
| mem_concurrent | Read/write overlap | No conflicts |
| mem_bandwidth | Sustained access | Target BW achieved |

## Phase 3: System Tests

### Full NPU Tests
| Test | Description | Pass Criteria |
|------|-------------|---------------|
| npu_single_layer | Single layer inference | Matches golden |
| npu_multi_layer | Multi-layer sequence | Correct results |
| npu_multi_tile | Distributed GEMM | Reduction correct |
| npu_attention | Attention mechanism | QKV + softmax correct |

## Golden Models

### Python Reference Models
- `golden/matrix_mult.py` - Matrix multiplication
- `golden/softmax.py` - Softmax computation (future)
- `golden/rmsnorm.py` - RMSNorm computation (future)
- `golden/attention.py` - Full attention mechanism (future)

### Test Vector Generation

```python
# Example test vector generation
import numpy as np

def generate_gemm_vectors(m, n, k, precision='int8'):
    if precision == 'int8':
        A = np.random.randint(-128, 127, (m, k), dtype=np.int8)
        B = np.random.randint(-128, 127, (k, n), dtype=np.int8)
    else:  # int4
        A = np.random.randint(-8, 7, (m, k), dtype=np.int8)
        B = np.random.randint(-8, 7, (k, n), dtype=np.int8)

    C = np.matmul(A.astype(np.int32), B.astype(np.int32))
    return A, B, C
```

## Coverage Goals

### Code Coverage
- Line coverage: >90%
- Branch coverage: >85%
- FSM coverage: 100% states, >90% transitions

### Functional Coverage
- All precision modes exercised
- All operation types tested
- Edge cases (max dimensions, saturation)
- Error injection and recovery

## Test Automation

### CI/CD Pipeline
1. Lint check on every commit
2. Unit tests on every PR
3. Integration tests on merge to main
4. Nightly full regression

### Reporting
- Test pass/fail summary
- Coverage reports
- Performance benchmarks
- Waveform archives for failures
