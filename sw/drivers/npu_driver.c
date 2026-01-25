#include "npu_driver.h"

// Helper macros for MMIO
#define REG32(addr) (*(volatile uint32_t *)(uintptr_t)(addr))

int npu_init(void) {
    // Check if NPU is responsive
    uint32_t status = REG32(NPU_REG_STATUS);
    // Simple check: Status should not be all 1s (bus error)
    if (status == 0xFFFFFFFF) {
        return -1;
    }
    return 0;
}

int npu_submit_job(layer_desc_t *job) {
    // 1. Check if NPU is busy
    if (REG32(NPU_REG_STATUS) & NPU_STATUS_BUSY) {
        return -1; // Busy
    }

    // 2. The NPU in V0 reads descriptors from DRAM via DMA.
    // So we don't write the struct to registers directly (it's too big).
    // Instead, we give the NPU the ADDRESS of the descriptor in DRAM.
    // NOTE: RTL change might be needed if we originally planned to push struct via registers.
    // For V0, let's assume we pass the pointer address to the Command Register.
    
    // We cast the pointer to a 64-bit integer
    uint64_t desc_addr = (uint64_t)(uintptr_t)job;

    // Write Lower 32 bits
    REG32(NPU_REG_LAYER_DESC_LO) = (uint32_t)(desc_addr & 0xFFFFFFFF);
    // Write Upper 32 bits
    REG32(NPU_REG_LAYER_DESC_HI) = (uint32_t)((desc_addr >> 32) & 0xFFFFFFFF);

    // 3. Trigger Start (Write 1 to Control Register)
    REG32(NPU_REG_CONTROL) = 1;

    return 0;
}

void npu_wait_idle(void) {
    while (REG32(NPU_REG_STATUS) & NPU_STATUS_BUSY) {
        // Spin lock
        // In a real OS, we would yield/sleep here
        __asm__ volatile ("nop");
    }
}

uint32_t npu_read_status(void) {
    return REG32(NPU_REG_STATUS);
}
