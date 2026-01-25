# NPU V0 Interface Specification

## External Interfaces

### Host Interface (AXI4-Lite)

Configuration and control interface for CPU/host communication.

| Signal | Width | Direction | Description |
|--------|-------|-----------|-------------|
| s_axi_awaddr | 32 | in | Write address |
| s_axi_awvalid | 1 | in | Write address valid |
| s_axi_awready | 1 | out | Write address ready |
| s_axi_wdata | 32 | in | Write data |
| s_axi_wstrb | 4 | in | Write strobes |
| s_axi_wvalid | 1 | in | Write data valid |
| s_axi_wready | 1 | out | Write data ready |
| s_axi_bresp | 2 | out | Write response |
| s_axi_bvalid | 1 | out | Write response valid |
| s_axi_bready | 1 | in | Write response ready |
| s_axi_araddr | 32 | in | Read address |
| s_axi_arvalid | 1 | in | Read address valid |
| s_axi_arready | 1 | out | Read address ready |
| s_axi_rdata | 32 | out | Read data |
| s_axi_rresp | 2 | out | Read response |
| s_axi_rvalid | 1 | out | Read data valid |
| s_axi_rready | 1 | in | Read data ready |

### Memory Interface (AXI4)

High-bandwidth interface to LPDDR5X memory controller.

| Signal | Width | Direction | Description |
|--------|-------|-----------|-------------|
| m_axi_awaddr | 40 | out | Write address |
| m_axi_awlen | 8 | out | Burst length |
| m_axi_awsize | 3 | out | Burst size |
| m_axi_awburst | 2 | out | Burst type |
| m_axi_awvalid | 1 | out | Write address valid |
| m_axi_awready | 1 | in | Write address ready |
| m_axi_wdata | 256 | out | Write data |
| m_axi_wstrb | 32 | out | Write strobes |
| m_axi_wlast | 1 | out | Write last |
| m_axi_wvalid | 1 | out | Write data valid |
| m_axi_wready | 1 | in | Write data ready |
| m_axi_bresp | 2 | in | Write response |
| m_axi_bvalid | 1 | in | Write response valid |
| m_axi_bready | 1 | out | Write response ready |
| m_axi_araddr | 40 | out | Read address |
| m_axi_arlen | 8 | out | Burst length |
| m_axi_arsize | 3 | out | Burst size |
| m_axi_arburst | 2 | out | Burst type |
| m_axi_arvalid | 1 | out | Read address valid |
| m_axi_arready | 1 | in | Read address ready |
| m_axi_rdata | 256 | in | Read data |
| m_axi_rresp | 2 | in | Read response |
| m_axi_rlast | 1 | in | Read last |
| m_axi_rvalid | 1 | in | Read data valid |
| m_axi_rready | 1 | out | Read data ready |

## Internal Interfaces

### NoC Flit Format

256-bit flit structure:

```
[255:252] src_x       - Source X coordinate (4 bits)
[251:248] src_y       - Source Y coordinate (4 bits)
[247:244] dst_x       - Destination X coordinate (4 bits)
[243:240] dst_y       - Destination Y coordinate (4 bits)
[239:238] pkt_type    - Packet type (2 bits)
[237:0]   payload     - Data payload (238 bits)
```

### Tile Configuration

```systemverilog
typedef struct packed {
    precision_mode_t precision;     // 2 bits
    op_type_t        operation;     // 4 bits
    logic [15:0]     m_dim;         // M dimension
    logic [15:0]     n_dim;         // N dimension
    logic [15:0]     k_dim;         // K dimension
} tile_config_t;
```

### DMA Descriptor

```systemverilog
typedef struct packed {
    logic [7:0]                  tag;        // Completion tag
    logic                        direction;  // 0=DRAM→SRAM, 1=SRAM→DRAM
    logic [39:0]                 dram_addr;  // External memory address (40-bit)
    logic [19:0]                 sram_addr;  // On-chip SRAM address (20-bit)
    logic [23:0]                 length;     // Transfer length in bytes
    logic                        last;       // Last descriptor in chain
} dma_desc_t;
```

### Layer Descriptor (New Sequencer Interface)

The Parallel Layer Sequencer is programmed via these descriptors:

```systemverilog
typedef struct packed {
    // ID and Dependencies
    logic [7:0]                 layer_id;       // Unique ID for this layer
    logic [7:0]                 dependency_id;  // Layer ID to wait for

    // Operation
    op_type_t                   op_type;        // Main operation type
    precision_mode_t            precision;      // Precision

    // Dimensions
    logic [15:0]                m_dim;
    logic [15:0]                n_dim;
    logic [15:0]                k_dim;

    // Memory Addresses (Global DRAM)
    logic [39:0]                weight_base_addr;
    logic [39:0]                act_base_addr;
    logic [39:0]                output_base_addr;

    // Control
    logic                       last_layer;     // End of sequence
} layer_desc_t;
```

## Handshaking Protocols

### Valid/Ready Protocol

All streaming interfaces use valid/ready handshaking:

```
         ┌───┐   ┌───┐   ┌───┐
clk      │   │   │   │   │   │
      ───┘   └───┘   └───┘   └───

      ┌───────────────┐
valid ─┘               └─────────
              ┌───────┐
ready ────────┘       └─────────

        Data transferred on rising
        edge when both valid & ready
```

### Credit-Based Flow Control

NoC uses credit-based flow control:
- Sender tracks available credits
- Send only when credits > 0
- Receiver returns credits as buffers free
