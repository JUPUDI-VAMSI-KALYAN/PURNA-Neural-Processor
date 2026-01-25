#include <stdio.h>
#include <string.h>
#include "../drivers/npu_driver.h"

// Define some dummy addresses for simulation
#define WEIGHT_BASE     0x80000000
#define ACT_BASE        0x80100000
#define OUTPUT_BASE     0x80200000

// Helper to print descriptor
void print_job(layer_desc_t *job) {
    printf("[APP] Job: Layer %d, Op %d, Dim %dx%dx%d\n", 
           job->layer_id, job->op_type, job->m_dim, job->n_dim, job->k_dim);
}

int main() {
    printf("========================================\n");
    printf("   Hello PURNA NPU! (C Driver Demo)     \n");
    printf("========================================\n");

    // 1. Initialize Driver
    if (npu_init() != 0) {
        printf("[ERROR] NPU Initialization Failed!\n");
        return -1;
    }
    printf("[INFO] NPU Initialized.\n");

    // 2. Define a GEMM Layer (Matrix Multiplication)
    // Batch=1, Seq=128, InChan=64, OutChan=64
    layer_desc_t layer1;
    memset(&layer1, 0, sizeof(layer_desc_t));
    
    layer1.layer_id = 1;
    layer1.dependency_id = 0xFF; // No dependency
    layer1.op_type = OP_MATMUL;
    layer1.precision = PREC_INT8;
    layer1.m_dim = 128;
    layer1.k_dim = 64;
    layer1.n_dim = 64;
    
    // Set pointers to buffers
    layer1.weight_base_addr = WEIGHT_BASE;
    layer1.act_base_addr = ACT_BASE;
    layer1.output_base_addr = OUTPUT_BASE;
    layer1.last_layer = 1;

    print_job(&layer1);

    // 3. Submit Job
    printf("[INFO] Submitting job to NPU...\n");
    if (npu_submit_job(&layer1) != 0) {
        printf("[ERROR] Failed to submit job (NPU Busy)\n");
        return -1;
    }

    // 4. Wait for Completion
    printf("[INFO] Waiting for result...\n");
    npu_wait_idle();

    // 5. Verify (Stubbed for now, normally we'd check DRAM)
    uint32_t status = npu_read_status();
    if (status & NPU_STATUS_DONE) {
         printf("[SUCCESS] NPU Job Complete! 🚀\n");
    } else {
         printf("[ERROR] NPU finished with unexpected status: 0x%08x\n", (unsigned int)status);
    }

    return 0;
}
