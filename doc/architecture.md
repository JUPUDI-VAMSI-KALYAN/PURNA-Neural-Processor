# NPU V0 Architecture

## Overview

ThinkArc NPU-1 (V0) is an edge AI accelerator optimized for transformer model inference. The architecture consists of 4 compute tiles interconnected via a 2D mesh NoC, providing 16 TOPS INT8 and 32 TOPS INT4 performance.

## Block Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                        NPU Top                               │
│  ┌──────────────┐    ┌──────────────┐                       │
│  │   Tile 0     │────│   Tile 1     │                       │
│  │   (0,0)      │    │   (1,0)      │                       │
│  │   64x64 SA   │    │   64x64 SA   │                       │
│  └──────────────┘    └──────────────┘                       │
│         │                  │                                 │
│         │      NoC Mesh    │                                 │
│         │       (2x2)      │                                 │
│         │                  │                                 │
│  ┌──────────────┐    ┌──────────────┐                       │
│  │   Tile 2     │────│   Tile 3     │                       │
│  │   (0,1)      │    │   (1,1)      │                       │
│  │   64x64 SA   │    │   64x64 SA   │                       │
│  └──────────────┘    └──────────────┘                       │
│                                                              │
│  ┌──────────────────────────────────────────────────────┐   │
│  │                   Memory Controller                    │   │
│  │                      LPDDR5X                          │   │
│  └──────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────┘
```

## Compute Tile Architecture

Each tile contains:

### Systolic Array (64x64)
- 4,096 MACs per tile
- Weight-stationary dataflow
- INT8: 1 MAC/cycle/PE
- INT4: 2 MACs/cycle/PE

### Local Memory
- Weight Buffer: 3MB per tile (12MB total)
- Activation Buffer: 2MB per tile (8MB total)
- KV Cache: 3MB per tile (12MB total)
- Total: 8MB per tile (32MB total)

### Post-Processing Units
- Online Softmax (Flash Attention style)
- RMSNorm with LOD rsqrt
- GELU/SiLU LUT
- INT32→INT8/INT4 requantization

## Dataflow

### Weight-Stationary GEMM

```
Cycle 0:  Load weights into PE registers (broadcast)
Cycle 1+: Stream activations through array
          Accumulate partial sums vertically
          Drain results from bottom edge
```

### Matrix Tiling

For matrices larger than 64x64:
- Split into 64x64 tiles
- Process tiles sequentially
- Accumulate across tiles

## Memory Hierarchy

```
┌─────────────────────────┐
│     LPDDR5X (8GB)       │  External
│     128 GB/s            │
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│   DMA Engine            │  Data movement
│   Scatter-gather        │
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│   Weight Buffer (12MB)  │  On-chip
│   Act Buffer (8MB)      │  32MB total
│   KV Cache (12MB)       │
└───────────┬─────────────┘
            │
┌───────────▼─────────────┐
│   PE Registers          │  Per-PE
│   Weight stationary     │
└─────────────────────────┘
```

## NoC Architecture

### 2D Mesh Topology
- 4 routers (one per tile)
- XY dimension-ordered routing
- 256-bit flit width
- 128 GB/s per link

### Packet Types
- DATA: Weight/activation/result transfers
- REQ: Memory requests
- ACK: Acknowledgments
- CTRL: Synchronization signals

## Power Domains

1. **Compute Domain**: Systolic arrays, post-proc
2. **Memory Domain**: SRAM banks
3. **NoC Domain**: Routers, links
4. **Always-On**: Configuration, control

## Clock Domains

- Core clock: 1 GHz
- NoC clock: 1 GHz (synchronous)
- Memory clock: External LPDDR5X timing

## Performance Targets

| Metric | INT8 | INT4 |
|--------|------|------|
| Peak TOPS | 16 | 32 |
| MACs/cycle | 16,384 | 32,768 |
| Efficiency target | >80% | >70% |
