#!/bin/bash
#------------------------------------------------------------------------------
# Format SystemVerilog files (placeholder for svformat/verible)
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "Formatting SystemVerilog files..."

# Check if verible-verilog-format is available
if command -v verible-verilog-format &> /dev/null; then
    find "$PROJECT_ROOT/rtl" -name "*.sv" -exec verible-verilog-format --inplace {} \;
    find "$PROJECT_ROOT/tb" -name "*.sv" -exec verible-verilog-format --inplace {} \;
    echo "Done."
else
    echo "WARNING: verible-verilog-format not found."
    echo "Install with: brew install verible (on macOS)"
    echo "Skipping formatting."
fi
