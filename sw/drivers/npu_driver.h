#ifndef NPU_DRIVER_H
#define NPU_DRIVER_H

#include <stdint.h>
#include <stdbool.h>

//=============================================================================
// NPU Memory Map (AXI-Lite)
//=============================================================================
#define NPU_BASE_ADDR       0x10000000  // Base address of NPU
#define NPU_REG_STATUS      (NPU_BASE_ADDR + 0x00)
#define NPU_REG_CONTROL     (NPU_BASE_ADDR + 0x04)
#define NPU_REG_LAYER_DESC_LO (NPU_BASE_ADDR + 0x08)
#define NPU_REG_LAYER_DESC_HI (NPU_BASE_ADDR + 0x0C)

// Status Register Bits
#define NPU_STATUS_BUSY     (1 << 0)
#define NPU_STATUS_DONE     (1 << 1)
#define NPU_STATUS_ERROR    (1 << 2)

//=============================================================================
// Data Types
//=============================================================================

// Precision Modes
typedef enum {
    PREC_INT8  = 0,
    PREC_INT4  = 1,
    PREC_FP16  = 2,
    PREC_RSVD  = 3
} precision_mode_t;

// Operation Types
typedef enum {
    OP_NOP      = 0,
    OP_MATMUL   = 1,
    OP_CONV     = 2,
    OP_SOFTMAX  = 3,
    OP_RMSNORM  = 4,
    OP_GELU     = 5,
    OP_SILU     = 6,
    OP_REQUANT  = 7,
    OP_DMA_RD   = 8,
    OP_DMA_WR   = 9
} op_type_t;

// Layer Descriptor (Must match RTL 'layer_desc_t' layout exactly)
// Packed to ensure binary compatibility
typedef struct __attribute__((packed)) {
    // ID and Dependencies
    uint8_t                 layer_id;       
    uint8_t                 dependency_id;  

    // Operation
    uint8_t                 op_type;        // 4 bits used
    uint8_t                 precision;      // 2 bits used

    // Dimensions
    uint16_t                m_dim;
    uint16_t                n_dim;
    uint16_t                k_dim;

    // Memory Addresses (Global DRAM) - 64-bit to support >32-bit addr
    // RTL uses 40-bit, software uses 64-bit (upper bits ignored)
    uint64_t                weight_base_addr;
    uint64_t                act_base_addr;
    uint64_t                output_base_addr;

    // Control
    uint8_t                 last_layer;    
    uint8_t                 padding[7];     // Pad to 64-byte boundary if needed
} layer_desc_t;

//=============================================================================
// API Prototypes
//=============================================================================

// Initialize the NPU driver
int npu_init(void);

// Submit a layer job to the NPU
// Returns 0 on success, -1 if NPU is busy/error
int npu_submit_job(layer_desc_t *job);

// Wait for the NPU to become idle
void npu_wait_idle(void);

// Read NPU Status Register
uint32_t npu_read_status(void);

#endif // NPU_DRIVER_H
