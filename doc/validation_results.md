# NPU V0 Validation Results

**Date**: 2026-01-23
**Status**: CRITICAL BUG DISCOVERED - Tests Failing

## Validation Tests Run

1. **tb_multi_tile** - Multi-tile coordination test
   - Status: **FAILING**
   - All 5 test scenarios timeout waiting for tile completion

## Root Cause Analysis

### Critical Bug: Interface Mismatch Between npu_tile and compute_tile

**Location**: `rtl/top/npu_tile.sv` integration with `rtl/compute/compute_tile.sv`

**Problem**: Fundamental architectural mismatch in data loading model

####  compute_tile Expects (Buffer Pre-Load Model):
1. All weight data written to weight buffer via `weight_wr_en/addr/data`
2. All activation data written to activation buffer via `act_wr_en/addr/data`
3. **THEN** `start` signal asserted to begin computation
4. FSM progresses: IDLE → LOAD_WEIGHTS → STREAM_ACT → DRAIN_RESULTS → DONE

#### npu_tile Provides (Streaming Model):
1. Asserts `compute_start` immediately when `op_start` received
2. Attempts to stream data **WHILE** compute is running
3. Uses streaming `weight_valid/ready` handshake
4. No buffering or pre-loading phase

### Evidence from Simulation

Debug output from tb_multi_tile at cycle 1000:
```
Tile 0: ready(w=1,a=1) valid(w=0,a=0) state=2 wcnt=64 acnt=64
- state=2 (STREAM_ACT): compute_tile FSM stuck waiting
- wcnt=64, acnt=64: All data was transferred to compute_tile
- ready=1: npu_tile still requesting more data
- compute_done=0: compute_tile never completes
```

### Why It Fails

1. **npu_tile FSM** (rtl/top/npu_tile.sv:555-560):
   ```systemverilog
   S_IDLE: begin
       if (op_start) begin
           op_busy <= 1'b1;
           compute_start <= 1'b1;  // BUG: Starts immediately!
           compute_accumulate <= cfg_accumulate;
       end
   end
   ```
   - Pulses `compute_start` immediately when `op_start` received
   - No data loading phase

2. **compute_tile FSM** (rtl/compute/compute_tile.sv:242-245):
   ```systemverilog
   IDLE: begin
       if (start) begin
           next_state = LOAD_WEIGHTS;  // Assumes buffers already filled!
       end
   end
   ```
   - Immediately transitions to LOAD_WEIGHTS
   - Expects weight/act buffers to contain all data
   - But npu_tile hasn't loaded anything yet!

3. **Result**:
   - compute_tile starts reading from EMPTY buffers
   - Systolic array operates on garbage/zero data
   - FSM eventually reaches DONE but with invalid results
   - OR FSM gets stuck if internal counters don't progress properly

## Additional Bugs Found and Fixed

### 1. Testbench Memory Feeder Bug (FIXED)
**File**: `tb/integration/tb_multi_tile.sv`
**Issue**: Single counter used for both weight and activation transfers
**Fix**: Separated into `tile0_weight_count` and `tile0_act_count` (Commit pending)

### 2. FSM compute_start Bug (FIXED - Previous Session)
**File**: `rtl/top/npu_tile.sv:558`
**Issue**: compute_start pulsed in impossible state condition
**Fix**: Moved pulse to S_IDLE state (Commit 6aa93d8)

### 3. Output Handshaking Bug (FIXED - Previous Session)
**File**: `rtl/top/npu_tile.sv:708`
**Issue**: output_buffer_valid cleared every cycle
**Fix**: Made sticky until handshake completes (Commit 6aa93d8)

## Impact Assessment

### Critical (Blocks All Testing)
- ❌ Single-tile operation completely non-functional
- ❌ Multi-tile operation blocked
- ❌ End-to-end validation impossible
- ❌ All operation modes (matmul, softmax, rmsnorm) affected

### Severity
**CRITICAL** - Core compute functionality is broken. The tile cannot execute any operations.

## Recommended Fixes

### Option 1: Add Data Pre-Load Phase to npu_tile (Recommended)

Modify `npu_tile.sv` FSM to add S_LOAD_DATA state:

```systemverilog
typedef enum logic [2:0] {
    S_IDLE,
    S_LOAD_DATA,     // NEW: Pre-load weight and activation data
    S_COMPUTE,
    S_POSTPROC,
    S_OUTPUT,
    S_DONE
} tile_state_t;

// FSM transitions:
S_IDLE → S_LOAD_DATA (when op_start)
S_LOAD_DATA → S_COMPUTE (when weight_wr_count == 64 && act_wr_count == 64)
S_COMPUTE → S_POSTPROC (when compute_done)
...
```

**Pros**:
- Matches compute_tile's expected data model
- Minimal changes to compute_tile
- Clear separation of data loading and computation phases

**Cons**:
- Requires FSM restructuring in npu_tile
- All higher-level code must wait for load phase

### Option 2: Modify compute_tile for True Streaming

Redesign `compute_tile.sv` to accept streaming data:

```systemverilog
// Remove internal buffers
// Connect weight_wr_* and act_wr_* directly to systolic array
// Systolic array loads weights and processes activations on-the-fly
```

**Pros**:
- More efficient (no buffering overhead)
- Better matches streaming paradigm

**Cons**:
- Major redesign of compute_tile
- Systolic array may need modifications
- Higher risk of introducing new bugs

### Option 3: Add Shadow Buffers in npu_tile

Add intermediate buffers in `npu_tile` between streaming interface and compute_tile:

```systemverilog
// Dual-port RAMs in npu_tile
// Port A: Write from streaming interface
// Port B: Read to compute_tile buffer interface
```

**Pros**:
- No changes to compute_tile
- Decouples interface timing

**Cons**:
- Increased area (duplicate buffering)
- Added latency
- More complex control logic

## Recommended Action Plan

1. **Immediate** (Option 1): Add S_LOAD_DATA state to npu_tile
   - Estimated effort: 2-3 hours
   - Load all data before pulsing compute_start
   - Update testbenches to expect load phase

2. **Validate**: Re-run tb_multi_tile after fix
   - Should see tiles complete successfully
   - Verify compute results are correct

3. **Comprehensive Testing**: Run full validation suite
   - tb_single_tile_e2e
   - tb_multi_tile
   - tb_npu_top

4. **Future Enhancement** (Option 2): Consider true streaming compute
   - After basic functionality validated
   - As performance optimization
   - Requires careful design review

## Test Infrastructure Status

### Working
- ✅ Compilation infrastructure (Verilator, Makefile)
- ✅ Testbench frameworks (clock gen, reset, stimulus)
- ✅ Debug output and observability
- ✅ NoC XY routing implementation (untested due to tile bugs)

### Blocked
- ❌ All integration tests (root cause: npu_tile/compute_tile interface bug)
- ❌ Result checking (can't get to output phase)
- ❌ Multi-tile coordination (single tiles don't work)

## Files Requiring Changes

### Priority 1 (Critical Fix)
1. **rtl/top/npu_tile.sv**
   - Add S_LOAD_DATA state (enum at line 107)
   - Modify FSM transitions (lines 548-626)
   - Delay compute_start until data loaded (line 558)
   - Update state transition conditions

### Priority 2 (Testbench Updates)
2. **tb/integration/tb_multi_tile.sv**
   - Commit pending changes (separate weight/act counters)
   - May need timing adjustments for load phase

3. **tb/integration/tb_single_tile_e2e.sv**
   - Review data feeding logic
   - May need similar counter separation

## Next Steps

**User Decision Required**: Which fix approach to pursue?

- **Option 1 (Recommended)**: Add data pre-load phase - safest, matches existing architecture
- **Option 2**: Redesign for streaming - more optimal but higher risk
- **Option 3**: Add shadow buffers - quick workaround but wasteful

Once direction is chosen, implementation can proceed immediately.

## Summary

A critical architectural bug was discovered during validation that prevents any tile operations from completing. The npu_tile wrapper's streaming interface does not match the compute_tile's buffer pre-load model. This must be fixed before any validation can succeed.

**Current Status**: All tests failing due to fundamental interface mismatch
**Recommended Fix**: Add S_LOAD_DATA state to npu_tile FSM (Option 1)
**Estimated Fix Time**: 2-3 hours
**Risk**: Medium (FSM changes require careful testing)

---

**Next Action**: Awaiting user decision on fix approach, then implement and re-validate.
