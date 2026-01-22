#!/bin/bash
#------------------------------------------------------------------------------
# Run all integration tests
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "========================================"
echo " NPU V0 Integration Tests"
echo "========================================"
echo ""

PASS=0
FAIL=0

run_test() {
    local test_name=$1
    echo -n "Running $test_name... "

    if make $test_name > ${test_name}.log 2>&1; then
        echo "PASS"
        ((PASS++))
    else
        echo "FAIL"
        ((FAIL++))
        echo "  See ${test_name}.log for details"
    fi
}

# Run integration tests
run_test sim_tile

echo ""
echo "========================================"
echo " Results: $PASS passed, $FAIL failed"
echo "========================================"

if [ $FAIL -gt 0 ]; then
    exit 1
fi
