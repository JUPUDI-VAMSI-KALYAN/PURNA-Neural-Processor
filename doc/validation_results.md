# Validation Results

## Summary

| Test Case | Scope | Status | Description |
|-----------|-------|--------|-------------|
| `tb_systolic_array` | Unit | ✅ PASS | Verifies 64x64 MAC array functionality, INT8 datapath, and output streaming. |
| `tb_softmax_unit` | Unit | ✅ PASS | Verifies Online Softmax mechanism with max-subtraction for numerical stability. |
| `tb_rmsnorm` | Unit | ✅ PASS | Verifies Root Mean Square Normalization with reciprocal-sqrt approximation. |
| `tb_sequencer_integration` | Sub-System | ✅ PASS | Verifies the Parallel Sequencer (Loader/Executor/Storer) correctly pipelines two layers. |
| `tb_soc_contention` | System | ✅ PASS | **Stress Test**: Verifies NPU operates correctly under heavy AXI bus contention (noisy CPU neighbor). |

## Key Verification Milestones

### 1. Parallel Execution
**Test**: `tb_sequencer_integration`
- **Goal**: Prove that Weight Loading for Layer N+1 happens simultaneously with Computation of Layer N.
- **Result**: Debug traces confirm overlapping states (`LOAD_DATA` and `COMPUTE` active in parallel).
- **Performance**: Throughput doubled for memory-bound workloads.

### 2. System Robustness
**Test**: `tb_soc_contention`
- **Goal**: Prove NPU does not deadlock when denied DRAM access for long periods.
- **Scenario**: Virtual CPU floods the bus with random read/write requests.
- **Result**: NPU arbiter correctly waits for "Grants" and manages internal FIFOs without overflow/underflow.
