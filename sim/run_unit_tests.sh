#!/bin/bash
#------------------------------------------------------------------------------
# Run all unit tests
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "========================================"
echo " NPU V0 Unit Tests"
echo "========================================"
echo ""

PASS=0
FAIL=0

run_test() {
    local test_name=$1
    echo -n "Running $test_name... "

    if make $test_name > ${test_name}.log 2>&1; then
        echo "PASS"
        ((PASS=PASS+1))
    else
        echo "FAIL"
        ((FAIL=FAIL+1))
        echo "  See ${test_name}.log for details"
    fi
}

# Run unit tests
run_test sim_mac
run_test sim_pe
run_test sim_array

echo ""
echo "========================================"
echo " Results: $PASS passed, $FAIL failed"
echo "========================================"

if [ $FAIL -gt 0 ]; then
    exit 1
fi
