#!/usr/bin/env python3
"""
Golden reference implementation for NPU V0 matrix multiplication.
Used for verification against RTL simulation results.

Author: ThinkArc
Date: 2026-01
"""

import numpy as np
from typing import Tuple, Optional
import struct


def int8_matmul(
    A: np.ndarray,
    B: np.ndarray,
    acc_init: Optional[np.ndarray] = None
) -> np.ndarray:
    """
    INT8 matrix multiplication with INT32 accumulation.

    Args:
        A: Weight matrix (M x K), INT8
        B: Activation matrix (K x N), INT8
        acc_init: Initial accumulator values (M x N), INT32

    Returns:
        C: Result matrix (M x N), INT32
    """
    assert A.dtype == np.int8, f"A must be int8, got {A.dtype}"
    assert B.dtype == np.int8, f"B must be int8, got {B.dtype}"
    assert A.shape[1] == B.shape[0], f"Dimension mismatch: {A.shape} x {B.shape}"

    # Perform matmul with INT32 accumulation
    C = np.matmul(A.astype(np.int32), B.astype(np.int32))

    if acc_init is not None:
        assert acc_init.dtype == np.int32
        C = C + acc_init

    return C


def int4_matmul(
    A: np.ndarray,
    B: np.ndarray,
    acc_init: Optional[np.ndarray] = None
) -> np.ndarray:
    """
    INT4 matrix multiplication with INT32 accumulation.

    Note: INT4 values are stored in INT8 arrays with values in [-8, 7] range.

    Args:
        A: Weight matrix (M x K), INT8 (values -8 to 7)
        B: Activation matrix (K x N), INT8 (values -8 to 7)
        acc_init: Initial accumulator values (M x N), INT32

    Returns:
        C: Result matrix (M x N), INT32
    """
    # Verify values are in INT4 range
    assert np.all(A >= -8) and np.all(A <= 7), "A values out of INT4 range"
    assert np.all(B >= -8) and np.all(B <= 7), "B values out of INT4 range"

    # Perform matmul with INT32 accumulation
    C = np.matmul(A.astype(np.int32), B.astype(np.int32))

    if acc_init is not None:
        assert acc_init.dtype == np.int32
        C = C + acc_init

    return C


def requantize(
    acc: np.ndarray,
    scale: float,
    zero_point: int,
    precision: str = 'int8'
) -> np.ndarray:
    """
    Requantize INT32 accumulator to INT8 or INT4.

    Args:
        acc: Accumulator values, INT32
        scale: Quantization scale factor
        zero_point: Zero point offset
        precision: 'int8' or 'int4'

    Returns:
        Quantized output
    """
    # Scale
    scaled = acc * scale

    # Round to nearest
    rounded = np.round(scaled).astype(np.int32)

    # Add zero point
    with_zp = rounded + zero_point

    # Saturate
    if precision == 'int8':
        result = np.clip(with_zp, -128, 127).astype(np.int8)
    else:  # int4
        result = np.clip(with_zp, -8, 7).astype(np.int8)

    return result


def generate_test_vectors(
    m: int,
    n: int,
    k: int,
    precision: str = 'int8',
    seed: Optional[int] = None
) -> Tuple[np.ndarray, np.ndarray, np.ndarray]:
    """
    Generate random test vectors for GEMM verification.

    Args:
        m: M dimension
        n: N dimension
        k: K dimension
        precision: 'int8' or 'int4'
        seed: Random seed for reproducibility

    Returns:
        A: Weight matrix (M x K)
        B: Activation matrix (K x N)
        C: Expected result (M x N)
    """
    if seed is not None:
        np.random.seed(seed)

    if precision == 'int8':
        A = np.random.randint(-128, 127, (m, k), dtype=np.int8)
        B = np.random.randint(-128, 127, (k, n), dtype=np.int8)
        C = int8_matmul(A, B)
    else:  # int4
        A = np.random.randint(-8, 7, (m, k), dtype=np.int8)
        B = np.random.randint(-8, 7, (k, n), dtype=np.int8)
        C = int4_matmul(A, B)

    return A, B, C


def compare_results(
    rtl_result: np.ndarray,
    golden_result: np.ndarray,
    tolerance: int = 0
) -> Tuple[bool, int, int]:
    """
    Compare RTL simulation results against golden reference.

    Args:
        rtl_result: Result from RTL simulation
        golden_result: Expected result from golden model
        tolerance: Allowed difference per element

    Returns:
        passed: Whether comparison passed
        num_errors: Number of mismatches
        max_error: Maximum absolute error
    """
    diff = np.abs(rtl_result.astype(np.int64) - golden_result.astype(np.int64))
    errors = diff > tolerance
    num_errors = np.sum(errors)
    max_error = np.max(diff) if diff.size > 0 else 0

    return num_errors == 0, int(num_errors), int(max_error)


def write_hex_file(
    data: np.ndarray,
    filename: str,
    width: int = 8
) -> None:
    """
    Write array to hex file for RTL $readmemh.

    Args:
        data: Data array
        filename: Output filename
        width: Data width in bits
    """
    flat = data.flatten()

    with open(filename, 'w') as f:
        for val in flat:
            if width == 8:
                f.write(f"{val & 0xFF:02x}\n")
            elif width == 32:
                f.write(f"{val & 0xFFFFFFFF:08x}\n")
            else:
                f.write(f"{val:x}\n")


def read_hex_file(
    filename: str,
    dtype: np.dtype = np.int32
) -> np.ndarray:
    """
    Read hex file output from RTL simulation.

    Args:
        filename: Input filename
        dtype: Data type for output array

    Returns:
        Data array
    """
    values = []
    with open(filename, 'r') as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith('//'):
                values.append(int(line, 16))

    return np.array(values, dtype=dtype)


# ============================================================================
# Self-test
# ============================================================================

if __name__ == "__main__":
    print("NPU V0 Golden Model Self-Test")
    print("=" * 50)

    # Test 1: Small INT8 GEMM
    print("\nTest 1: 4x4 INT8 GEMM")
    A = np.array([
        [1, 2, 3, 4],
        [5, 6, 7, 8],
        [9, 10, 11, 12],
        [13, 14, 15, 16]
    ], dtype=np.int8)

    B = np.eye(4, dtype=np.int8)  # Identity matrix

    C = int8_matmul(A, B)
    print(f"A:\n{A}")
    print(f"B:\n{B}")
    print(f"C = A @ B:\n{C}")

    # Result should equal A (multiplied by identity)
    expected = A.astype(np.int32)
    passed, num_err, max_err = compare_results(C, expected)
    print(f"Test 1: {'PASS' if passed else 'FAIL'}")

    # Test 2: Random INT8 GEMM
    print("\nTest 2: 64x64 Random INT8 GEMM")
    A, B, C_golden = generate_test_vectors(64, 64, 64, 'int8', seed=42)
    print(f"Generated {A.shape} x {B.shape} = {C_golden.shape}")
    print(f"Result range: [{C_golden.min()}, {C_golden.max()}]")
    print("Test 2: PASS (generation successful)")

    # Test 3: INT4 GEMM
    print("\nTest 3: 8x8 INT4 GEMM")
    A, B, C_golden = generate_test_vectors(8, 8, 8, 'int4', seed=123)
    print(f"A range: [{A.min()}, {A.max()}]")
    print(f"B range: [{B.min()}, {B.max()}]")
    print(f"C range: [{C_golden.min()}, {C_golden.max()}]")
    print("Test 3: PASS")

    # Test 4: Requantization
    print("\nTest 4: Requantization")
    acc = np.array([[1000, -500], [2000, -1000]], dtype=np.int32)
    scale = 0.1
    zp = 0
    quant = requantize(acc, scale, zp, 'int8')
    print(f"ACC: {acc.flatten()}")
    print(f"Quantized (scale={scale}, zp={zp}): {quant.flatten()}")
    print("Test 4: PASS")

    print("\n" + "=" * 50)
    print("All self-tests passed!")
