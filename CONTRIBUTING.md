# Contributing to PURNA Neural Processor

Thank you for your interest in contributing to PURNA (पूर्ण) Neural Processor! This project is part of India's Atmanirbhar Bharat initiative, and we welcome contributions from the global community.

## Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Workflow](#development-workflow)
- [Coding Standards](#coding-standards)
- [Testing Guidelines](#testing-guidelines)
- [Pull Request Process](#pull-request-process)
- [Documentation](#documentation)
- [Community](#community)

---

## Code of Conduct

### Our Standards

- **Be respectful**: Treat everyone with respect and professionalism
- **Be collaborative**: Work together to solve problems
- **Be constructive**: Provide helpful feedback and criticism
- **Be inclusive**: Welcome contributors from all backgrounds

### Unacceptable Behavior

- Harassment, discrimination, or offensive comments
- Trolling or insulting/derogatory remarks
- Publishing private information without permission
- Any conduct that would be inappropriate in a professional setting

---

## Getting Started

### Prerequisites

Before contributing, ensure you have:

1. **Verilator** (v4.228 or later)
2. **SystemVerilog** knowledge (IEEE 1800-2017)
3. **Git** for version control
4. **Python 3.8+** for golden models
5. **Make** build system

### Setting Up Development Environment

```bash
# Fork and clone the repository
git clone https://github.com/yourusername/purna-chip-v0.git
cd purna-chip-v0

# Build the simulation environment
cd sim
make compile

# Run tests to verify setup
make test
```

---

## Development Workflow

### 1. Create a Feature Branch

```bash
# Update main branch
git checkout main
git pull origin main

# Create feature branch
git checkout -b feature/your-feature-name
```

**Branch Naming Conventions:**
- `feature/` - New features
- `bugfix/` - Bug fixes
- `docs/` - Documentation updates
- `test/` - Test additions/improvements
- `refactor/` - Code refactoring

### 2. Make Your Changes

- Write clean, well-documented code
- Follow SystemVerilog coding standards
- Add unit tests for new functionality
- Update documentation as needed

### 3. Commit Your Changes

```bash
# Stage your changes
git add <files>

# Commit with meaningful message
git commit -m "feature: Add INT4 quantization support

- Implement INT4 data path in systolic array
- Add requantization for INT4 outputs
- Update testbench with INT4 test cases
- Benchmark shows 2x throughput improvement

Closes #123"
```

**Commit Message Format:**
```
<type>: <subject>

<body>

<footer>
```

**Types:**
- `feature:` - New feature
- `bugfix:` - Bug fix
- `docs:` - Documentation
- `test:` - Test additions
- `refactor:` - Code refactoring
- `perf:` - Performance improvement
- `fix:` - Critical bug fix

### 4. Push and Create Pull Request

```bash
# Push to your fork
git push origin feature/your-feature-name

# Create pull request on GitHub
```

---

## Coding Standards

### SystemVerilog Style Guide

#### Module Structure

```systemverilog
//-----------------------------------------------------------------------------
// File: module_name.sv
// Description: Brief description of module functionality
// Author: Your Name
// Date: YYYY-MM
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module module_name
    import npu_pkg::*;
#(
    parameter int PARAM1 = 64,
    parameter int PARAM2 = 8
)(
    // Clock and reset
    input  logic clk,
    input  logic rst_n,

    // Input ports
    input  logic input_valid,
    input  logic [7:0] input_data,
    output logic input_ready,

    // Output ports
    output logic output_valid,
    output logic [7:0] output_data,
    input  logic output_ready
);

    // Local parameters
    localparam int LOCAL_CONST = PARAM1 * 2;

    // Signal declarations
    logic internal_signal;
    logic [7:0] counter;

    // Continuous assignments
    assign internal_signal = input_valid & input_ready;

    // Sequential logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= '0;
        end else begin
            if (internal_signal)
                counter <= counter + 1;
        end
    end

    // Combinational logic
    always_comb begin
        output_valid = (counter > 8'd10);
        output_data = counter;
    end

endmodule
```

#### Naming Conventions

- **Modules**: `snake_case` (e.g., `systolic_array`, `npu_tile`)
- **Parameters**: `UPPER_CASE` (e.g., `TILE_SIZE`, `DATA_WIDTH`)
- **Signals**: `snake_case` (e.g., `weight_valid`, `result_ready`)
- **Active-low signals**: `_n` suffix (e.g., `rst_n`, `cs_n`)
- **Types**: `_t` suffix (e.g., `tile_state_t`, `noc_flit_t`)

#### Best Practices

1. **Always use `logic` instead of `reg` or `wire`**
2. **Use `always_ff` for sequential, `always_comb` for combinational**
3. **Avoid `always @*` - use `always_comb` instead**
4. **Use parameterized widths** - never hardcode bit widths
5. **Add assertions** for critical invariants
6. **Comment complex logic** but keep code self-documenting
7. **Use functions** for repeated combinational logic
8. **Avoid latches** - ensure all variables assigned in all branches

#### Example: Good vs Bad

**❌ Bad:**
```systemverilog
reg [7:0] data;
always @(posedge clk) begin
    data = input_data;  // Blocking assignment in sequential
end
```

**✅ Good:**
```systemverilog
logic [7:0] data;
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        data <= '0;
    else
        data <= input_data;  // Non-blocking assignment
end
```

---

## Testing Guidelines

### Unit Tests

Every new module must have a corresponding unit test in `tb/unit/`.

**Unit Test Template:**
```systemverilog
//-----------------------------------------------------------------------------
// File: tb_module_name.sv
// Description: Unit test for module_name
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_module_name;

    localparam int CLK_PERIOD = 10;

    // DUT signals
    logic clk;
    logic rst_n;
    logic input_valid;
    logic [7:0] input_data;
    logic input_ready;

    // Clock generation
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // DUT instantiation
    module_name dut (.*);

    // Test stimulus
    initial begin
        $display("\n=== Module Name Unit Test ===\n");

        // Test 1: Reset behavior
        rst_n = 0;
        input_valid = 0;
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        assert(input_ready == 1'b1) else $error("Reset failed");

        // Test 2: Basic operation
        input_valid = 1;
        input_data = 8'h42;
        @(posedge clk);
        input_valid = 0;

        // Add more tests...

        $display("\n=== All Tests Passed ===\n");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $error("Test timeout!");
        $finish;
    end

endmodule
```

### Integration Tests

Integration tests in `tb/integration/` validate multiple modules working together.

### Running Tests

```bash
# Run specific unit test
make sim_module_name

# Run all unit tests
make test_unit

# Run integration tests
make test_integration

# Run full test suite
make test
```

### Test Coverage

- **Statement coverage**: >95%
- **Branch coverage**: >90%
- **FSM coverage**: 100% of states and transitions

---

## Pull Request Process

### Before Submitting

- [ ] Code follows SystemVerilog coding standards
- [ ] All unit tests pass (`make test_unit`)
- [ ] Integration tests pass (`make test_integration`)
- [ ] New features have corresponding tests
- [ ] Documentation updated (README, inline comments)
- [ ] Commit messages follow format guidelines
- [ ] Branch is up-to-date with `main`

### PR Description Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] Bug fix
- [ ] New feature
- [ ] Breaking change
- [ ] Documentation update

## Testing
Describe testing performed:
- Unit tests: ...
- Integration tests: ...
- Manual verification: ...

## Checklist
- [ ] Code follows style guidelines
- [ ] Self-reviewed code
- [ ] Commented complex logic
- [ ] Updated documentation
- [ ] Tests added/updated
- [ ] All tests pass

## Related Issues
Closes #<issue_number>
```

### Review Process

1. **Automated checks** run on PR submission
2. **Code review** by maintainers (1-2 reviewers)
3. **Address feedback** and update PR
4. **Approval** from at least one maintainer
5. **Merge** into main branch

### Review Criteria

- **Correctness**: Does it solve the problem?
- **Design**: Is the solution architecturally sound?
- **Testing**: Adequate test coverage?
- **Maintainability**: Is code readable and well-documented?
- **Performance**: Any performance impact?

---

## Documentation

### Inline Documentation

```systemverilog
// Brief comment explaining complex logic
if (complex_condition && another_condition) begin
    // Detailed explanation of this branch
    complex_operation();
end
```

### Module Documentation

Every module should have a header comment:
```systemverilog
//-----------------------------------------------------------------------------
// Module: systolic_array
// Description: 64×64 weight-stationary systolic array for matrix multiplication
//              Implements staggered weight loading and output deskewing
// Parameters:
//   ARRAY_SIZE - Dimension of square array (default: 64)
//   DATA_WIDTH - Input data width (default: 8)
//   ACC_WIDTH  - Accumulator width (default: 32)
// Author: Your Name
// Date: 2026-01
//-----------------------------------------------------------------------------
```

### Updating Documentation

When adding features, update:
- **README.md** - Feature list, status
- **doc/architecture.md** - Architecture details
- **Inline comments** - Complex logic
- **Test documentation** - New test cases

---

## Community

### Communication Channels

- **GitHub Issues**: Bug reports, feature requests
- **GitHub Discussions**: General questions, ideas
- **Pull Requests**: Code contributions

### Getting Help

- Check existing issues and discussions
- Read documentation in `doc/` directory
- Ask questions in GitHub Discussions

### Reporting Bugs

Use GitHub Issues with this template:

```markdown
**Describe the bug**
Clear description of the bug

**To Reproduce**
Steps to reproduce:
1. Run command '...'
2. Observe output '...'

**Expected behavior**
What should happen

**Actual behavior**
What actually happens

**Environment**
- Verilator version: ...
- OS: ...

**Additional context**
Any other relevant information
```

---

## Recognition

Contributors will be:
- Listed in CONTRIBUTORS.md
- Acknowledged in release notes
- Credited in documentation

---

## Questions?

If you have questions not covered here, please:
1. Check [README.md](README.md)
2. Browse [documentation](doc/)
3. Open a GitHub Discussion

---

<div align="center">

**Thank you for contributing to PURNA!**

*Building India's AI Future Together*

</div>
