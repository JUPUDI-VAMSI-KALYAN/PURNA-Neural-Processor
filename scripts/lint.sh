#!/bin/bash
#------------------------------------------------------------------------------
# Run Verilator lint on all RTL
# Author: ThinkArc
# Date: 2026-01
#------------------------------------------------------------------------------

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT/sim"
make lint
