//-----------------------------------------------------------------------------
// File: tb_pkg.sv
// Description: Testbench utilities and common definitions
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

package tb_pkg;

    import npu_pkg::*;

    //=========================================================================
    // Testbench Parameters
    //=========================================================================
    parameter int TB_CLK_PERIOD_NS = 1;                     // 1ns = 1GHz
    parameter int TB_TIMEOUT_CYCLES = 100000;               // Default timeout
    parameter int TB_VERBOSITY = 1;                         // 0: quiet, 1: normal, 2: verbose

    //=========================================================================
    // Test Status
    //=========================================================================
    typedef enum {
        TEST_PASS,
        TEST_FAIL,
        TEST_TIMEOUT,
        TEST_ERROR
    } test_status_t;

    //=========================================================================
    // Random Stimulus Generation
    //=========================================================================

    // Generate random INT8 value
    function automatic logic [7:0] rand_int8();
        return $urandom_range(0, 255);
    endfunction

    // Generate random INT4 value
    function automatic logic [3:0] rand_int4();
        return $urandom_range(0, 15);
    endfunction

    // Generate random signed INT8 value
    function automatic logic signed [7:0] rand_sint8();
        return $urandom_range(-128, 127);
    endfunction

    //=========================================================================
    // Comparison Functions
    //=========================================================================

    // Compare two values with tolerance
    function automatic bit compare_with_tolerance(
        input logic [31:0] actual,
        input logic [31:0] expected,
        input logic [31:0] tolerance
    );
        logic [31:0] diff;
        diff = (actual > expected) ? (actual - expected) : (expected - actual);
        return (diff <= tolerance);
    endfunction

    //=========================================================================
    // Logging Functions
    //=========================================================================

    // Log info message
    function automatic void log_info(string msg);
        if (TB_VERBOSITY >= 1)
            $display("[INFO] %0t: %s", $time, msg);
    endfunction

    // Log error message
    function automatic void log_error(string msg);
        $display("[ERROR] %0t: %s", $time, msg);
    endfunction

    // Log pass message
    function automatic void log_pass(string test_name);
        $display("[PASS] %0t: %s", $time, test_name);
    endfunction

    // Log fail message
    function automatic void log_fail(string test_name, string reason);
        $display("[FAIL] %0t: %s - %s", $time, test_name, reason);
    endfunction

    //=========================================================================
    // Test Vector Structures
    //=========================================================================

    // MAC test vector
    typedef struct {
        logic [7:0]  weight;
        logic [7:0]  activation;
        logic [31:0] acc_in;
        logic [31:0] expected_out;
    } mac_test_vector_t;

    // Matrix test vector
    typedef struct {
        int m_dim;
        int n_dim;
        int k_dim;
        precision_mode_t precision;
    } matrix_test_config_t;

endpackage
