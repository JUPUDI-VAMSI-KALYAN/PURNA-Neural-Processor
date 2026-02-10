# PURNA Neural Processor - Tape-Out Checklist

**Version:** V0 Pre-Tape-Out  
**Target Process:** TBD (Recommended: 28nm, 22nm, or 14nm)  
**Date:** February 2026  
**Owner:** Design Team Lead

---

## Document Purpose

This checklist ensures all critical tasks are completed before submitting the PURNA Neural Processor design for chip fabrication (tape-out). Each item must be verified and signed off by the responsible engineer before proceeding.

**Status Legend:**
- ✅ **COMPLETE** - Task finished and verified
- 🚧 **IN PROGRESS** - Task started but not complete
- ❌ **NOT STARTED** - Task not yet begun
- 🔴 **BLOCKING** - Must be complete before tape-out

---

## 1. RTL Design Completion

### 1.1 Module Implementation
- [x] ✅ All 41 RTL modules present
- [x] ✅ Dual-port SRAM implementation complete (previously stub)
- [ ] 🔴 **BLOCKING:** Resolve TODO in `npu_top.sv` (sequencer control mapping)
- [ ] 🔴 **BLOCKING:** Resolve TODO in `weight_buffer.sv` (fill_level tracking)
- [ ] Verify all modules synthesizable (no behavioral code)

**Sign-off:** _________________ Date: _______

### 1.2 Parameter Consistency
- [ ] 🔴 **BLOCKING:** Resolve clock frequency discrepancy (1 GHz SDC vs 200 MHz README)
- [ ] Verify all module parameters match system spec
- [ ] Check data width consistency across interfaces
- [ ] Verify address width calculations ($clog2)

**Sign-off:** _________________ Date: _______

### 1.3 Code Quality
- [ ] Remove all TODO/FIXME/XXX/HACK comments or document as deferred
- [ ] Run lint and resolve all errors and critical warnings
- [ ] Code review completed by 2+ engineers
- [ ] Naming conventions consistent (IEEE 1800-2017)

**Sign-off:** _________________ Date: _______

---

## 2. Verification Closure

### 2.1 Unit Tests
- [x] ✅ MAC unit test passing
- [x] ✅ PE test passing
- [x] ✅ Systolic array test passing
- [x] ✅ Dual-port SRAM test passing (7/7 tests)
- [x] ✅ Online softmax test passing
- [x] ✅ RMSNorm test passing
- [ ] All other unit tests passing
- [ ] 🔴 **BLOCKING:** >90% line coverage on all modules

**Coverage Report:** _________________ Coverage: ______%  
**Sign-off:** _________________ Date: _______

### 2.2 Integration Tests
- [x] ✅ Single tile end-to-end test passing
- [x] ✅ Sequencer integration test passing
- [x] ✅ SoC contention test passing
- [ ] Multi-tile coordination test (4 tiles)
- [ ] NoC routing test (all paths)
- [ ] Memory hierarchy stress test
- [ ] 🔴 **BLOCKING:** Full system regression with zero failures

**Test Report:** _________________ Pass Rate: ______%  
**Sign-off:** _________________ Date: _______

### 2.3 Formal Verification
- [ ] 🔴 **BLOCKING:** AXI protocol compliance (formal or VIP)
- [ ] Deadlock freedom proof
- [ ] Safety properties verified (no X-propagation)
- [ ] Critical FSM transitions verified
- [ ] Reset propagation verified

**Formal Report:** _________________  
**Sign-off:** _________________ Date: _______

### 2.4 Coverage Analysis
- [ ] 🔴 **BLOCKING:** Line coverage >90%
- [ ] 🔴 **BLOCKING:** Branch coverage >85%
- [ ] 🔴 **BLOCKING:** FSM state coverage 100%
- [ ] 🔴 **BLOCKING:** FSM transition coverage >90%
- [ ] Functional coverage >85%

**Coverage Dashboard:** _________________  
**Sign-off:** _________________ Date: _______

---

## 3. Memory Architecture

### 3.1 SRAM Macro Generation
- [ ] 🔴 **BLOCKING:** Foundry and process node selected
- [ ] 🔴 **BLOCKING:** Memory compiler available
- [ ] 🔴 **BLOCKING:** Generate all required SRAM macros:
  - [ ] Single-port: 512KB banks
  - [ ] Dual-port: Various sizes for buffers
  - [ ] Memory timing models (.lib)
  - [ ] Physical models (.lef, .gds)
- [ ] 🔴 **BLOCKING:** Replace behavioral SRAMs with black-box wrappers
- [ ] Verify all SRAM instantiations use correct parameters

**Memory Macro Report:** _________________  
**Sign-off:** _________________ Date: _______

### 3.2 Memory Timing
- [ ] 🔴 **BLOCKING:** SRAM setup/hold times in constraints
- [ ] 🔴 **BLOCKING:** SRAM clock-to-output delays in constraints
- [ ] Verify timing margins for all memory accesses
- [ ] Multi-corner simulation (SS, TT, FF)

**Timing Report:** _________________  
**Sign-off:** _________________ Date: _______

---

## 4. Synthesis and Timing

### 4.1 Constraint Files
- [x] ✅ SDC file exists (`constraints/npu_v0.sdc`)
- [ ] 🔴 **BLOCKING:** Fix clock period (align with system spec)
- [ ] 🔴 **BLOCKING:** Define all multicycle paths
- [ ] 🔴 **BLOCKING:** Define all false paths
- [ ] 🔴 **BLOCKING:** Define max delay constraints
- [ ] I/O timing constraints complete
- [ ] Clock domain crossing constraints (if applicable)
- [ ] Clock uncertainty defined
- [ ] Input/output delays defined

**Constraints Review:** _________________  
**Sign-off:** _________________ Date: _______

### 4.2 Synthesis
- [ ] 🔴 **BLOCKING:** Synthesis run with target library
- [ ] 🔴 **BLOCKING:** Zero timing violations (setup/hold)
- [ ] Area within budget (report actual: _______ mm²)
- [ ] Power within budget (report actual: _______ mW)
- [ ] No black boxes (except SRAM macros)
- [ ] No latches (unless intentional)
- [ ] No combinational loops

**Synthesis Report:** _________________  
**Area:** _______ mm² **Power:** _______ mW **Freq:** _______ MHz  
**Sign-off:** _________________ Date: _______

### 4.3 Static Timing Analysis (STA)
- [ ] 🔴 **BLOCKING:** Multi-corner STA (SS, TT, FF)
- [ ] 🔴 **BLOCKING:** Multi-voltage STA (if applicable)
- [ ] 🔴 **BLOCKING:** Setup slack > 0 (all paths)
- [ ] 🔴 **BLOCKING:** Hold slack > 0 (all paths)
- [ ] Clock skew < 5% of period
- [ ] Max transition time violations: 0
- [ ] Max capacitance violations: 0

**STA Report:** _________________  
**WNS (Setup):** _______ ps **WNS (Hold):** _______ ps  
**Sign-off:** _________________ Date: _______

---

## 5. Physical Design

### 5.1 Floorplan
- [ ] 🔴 **BLOCKING:** Floorplan created
- [ ] Die size defined (_______ mm × _______ mm)
- [ ] Aspect ratio acceptable (recommend 1:1 to 2:1)
- [ ] I/O pad ring defined
- [ ] Power ring/mesh defined
- [ ] Block placement (tiles, memories)
- [ ] Critical path placement optimized

**Floorplan Document:** _________________  
**Sign-off:** _________________ Date: _______

### 5.2 Place and Route
- [ ] 🔴 **BLOCKING:** Placement complete
- [ ] 🔴 **BLOCKING:** Clock tree synthesis complete
- [ ] 🔴 **BLOCKING:** Routing complete
- [ ] Routing congestion < 80% (all layers)
- [ ] Via count reasonable
- [ ] Metal usage within limits

**P&R Report:** _________________  
**Sign-off:** _________________ Date: _______

### 5.3 Clock Tree Synthesis (CTS)
- [ ] 🔴 **BLOCKING:** Clock tree built
- [ ] Clock skew < 5% of period
- [ ] Clock latency < 15% of period
- [ ] Clock insertion delay balanced
- [ ] Clock buffers inserted appropriately

**CTS Report:** _________________  
**Skew:** _______ ps **Latency:** _______ ps  
**Sign-off:** _________________ Date: _______

### 5.4 Power Grid
- [ ] 🔴 **BLOCKING:** Power grid designed
- [ ] IR drop analysis < 5% (dynamic)
- [ ] IR drop analysis < 2% (static)
- [ ] Electromigration (EM) violations: 0
- [ ] Power rings adequate width
- [ ] Power straps at correct pitch

**Power Analysis Report:** _________________  
**IR Drop:** _______ % **EM Violations:** _______  
**Sign-off:** _________________ Date: _______

---

## 6. Physical Verification

### 6.1 Design Rule Check (DRC)
- [ ] 🔴 **BLOCKING:** DRC clean (zero violations)
- [ ] Metal spacing rules met
- [ ] Via rules met
- [ ] Minimum width/area rules met
- [ ] Poly/Active rules met

**DRC Report:** _________________ Violations: _______  
**Sign-off:** _________________ Date: _______

### 6.2 Layout vs Schematic (LVS)
- [ ] 🔴 **BLOCKING:** LVS clean (zero errors)
- [ ] All nets match
- [ ] All devices match
- [ ] No shorts
- [ ] No opens

**LVS Report:** _________________ Status: _______  
**Sign-off:** _________________ Date: _______

### 6.3 Antenna Check
- [ ] 🔴 **BLOCKING:** Antenna violations fixed
- [ ] Diode insertion where needed
- [ ] Jumper insertion where needed

**Antenna Report:** _________________ Violations: _______  
**Sign-off:** _________________ Date: _______

### 6.4 Electrical Rule Check (ERC)
- [ ] 🔴 **BLOCKING:** ERC clean (zero violations)
- [ ] No floating nodes
- [ ] Power/ground connectivity verified
- [ ] Well/substrate taps adequate

**ERC Report:** _________________ Violations: _______  
**Sign-off:** _________________ Date: _______

---

## 7. Design for Test (DFT)

### 7.1 Scan Chain
- [ ] 🔴 **BLOCKING:** Scan chains inserted
- [ ] Scan chain length < 10,000 flops per chain
- [ ] Test mode signals connected
- [ ] Scan enable/shift connected
- [ ] Scan compression (if applicable)

**DFT Report:** _________________ Coverage: _______%  
**Sign-off:** _________________ Date: _______

### 7.2 ATPG
- [ ] 🔴 **BLOCKING:** ATPG patterns generated
- [ ] 🔴 **BLOCKING:** Stuck-at fault coverage >95%
- [ ] Transition fault coverage >90%
- [ ] Pattern count acceptable (<1M patterns)
- [ ] Test time acceptable

**ATPG Report:** _________________ Coverage: _______%  
**Sign-off:** _________________ Date: _______

### 7.3 Memory BIST
- [ ] 🔴 **BLOCKING:** BIST controllers inserted for all SRAMs
- [ ] BIST patterns comprehensive (March C or better)
- [ ] BIST control/status accessible
- [ ] BIST coverage >99%

**MBIST Report:** _________________ Coverage: _______%  
**Sign-off:** _________________ Date: _______

### 7.4 Boundary Scan (JTAG)
- [x] ✅ JTAG module exists (`debug_jtag.sv`)
- [ ] IEEE 1149.1 compliance verified
- [ ] JTAG chain tested
- [ ] TAP controller validated
- [ ] Boundary scan register complete

**JTAG Test Report:** _________________  
**Sign-off:** _________________ Date: _______

---

## 8. Power and Reliability

### 8.1 Power Analysis
- [ ] 🔴 **BLOCKING:** Dynamic power analysis complete
- [ ] 🔴 **BLOCKING:** Leakage power analysis complete
- [ ] Total power < target (target: _______ mW, actual: _______ mW)
- [ ] Peak current < limit
- [ ] Power domains verified (if applicable)

**Power Report:** _________________  
**Dynamic:** _______ mW **Leakage:** _______ mW **Total:** _______ mW  
**Sign-off:** _________________ Date: _______

### 8.2 Power Management
- [x] ✅ Power gating controller exists (`power_gating_ctrl.sv`)
- [ ] Power gating verified
- [ ] Isolation cells inserted
- [ ] Level shifters inserted (if multi-voltage)
- [ ] Retention registers (if applicable)
- [ ] UPF (Unified Power Format) file complete

**UPF Review:** _________________  
**Sign-off:** _________________ Date: _______

### 8.3 Reliability Analysis
- [ ] Electromigration (EM) analysis clean
- [ ] Self-heating analysis acceptable
- [ ] Voltage drop analysis acceptable
- [ ] Temperature gradient analysis acceptable

**Reliability Report:** _________________  
**Sign-off:** _________________ Date: _______

---

## 9. Documentation

### 9.1 Design Documentation
- [x] ✅ Architecture document (`doc/architecture.md`)
- [x] ✅ Interface specification (`doc/interfaces.md`)
- [x] ✅ Verification plan (`doc/verification_plan.md`)
- [x] ✅ Synthesis guide (`doc/synthesis_guide.md`)
- [x] ✅ Production readiness report (`doc/production_readiness_report.md`)
- [ ] Integration guide (SoC integration)
- [ ] Physical design spec (floorplan, power grid)

**Documentation Review:** _________________  
**Sign-off:** _________________ Date: _______

### 9.2 Manufacturing Documentation
- [ ] 🔴 **BLOCKING:** GDS II file generated
- [ ] 🔴 **BLOCKING:** GDS validation complete
- [ ] Metal stack specification
- [ ] Pad coordinate file
- [ ] Bond diagram
- [ ] Package specification

**Manufacturing Package:** _________________  
**Sign-off:** _________________ Date: _______

### 9.3 Test Documentation
- [x] ✅ Validation results (`doc/validation_results.md`)
- [ ] 🔴 **BLOCKING:** Manufacturing test plan
- [ ] 🔴 **BLOCKING:** Test vector files
- [ ] Test coverage report
- [ ] Bring-up procedure
- [ ] Characterization plan

**Test Package:** _________________  
**Sign-off:** _________________ Date: _______

---

## 10. Software and Firmware

### 10.1 Firmware
- [x] ✅ Firmware directory exists (`sw/`)
- [ ] Boot code validated
- [ ] Layer sequencer programming validated
- [ ] Firmware loading mechanism tested
- [ ] Example programs documented

**Firmware Sign-off:** _________________  
**Sign-off:** _________________ Date: _______

### 10.2 Driver Software
- [ ] Basic driver (register access)
- [ ] DMA driver
- [ ] Interrupt handler
- [ ] Example applications
- [ ] Programming guide

**Software Sign-off:** _________________  
**Sign-off:** _________________ Date: _______

---

## 11. Known Limitations

### 11.1 Documented Limitations
- [x] ✅ Tile 2/3 not fully integrated (2-tile configuration only)
- [x] ✅ INT4 support not fully enabled
- [ ] Document any other known limitations
- [ ] Provide workarounds where possible
- [ ] Label as V0 limitations vs fundamental issues

**Limitations Document:** _________________  
**Sign-off:** _________________ Date: _______

---

## 12. Final Checks

### 12.1 Design Freeze
- [ ] 🔴 **BLOCKING:** Design freeze declared
- [ ] 🔴 **BLOCKING:** No RTL changes allowed after freeze
- [ ] ECO (Engineering Change Order) process defined
- [ ] Version control tag created (e.g., `v0-tapeout-candidate`)
- [ ] All design files archived

**Freeze Date:** _________________ Tag: _________________  
**Sign-off:** _________________ Date: _______

### 12.2 Sign-Off Meeting
- [ ] 🔴 **BLOCKING:** Design review meeting held
- [ ] All section owners present
- [ ] All BLOCKING items resolved
- [ ] Risk assessment presented
- [ ] Go/No-Go decision documented

**Meeting Date:** _________________ Decision: GO / NO-GO  
**Attendees:** _________________________________________________  
**Sign-off:** _________________ Date: _______

### 12.3 Foundry Submission
- [ ] 🔴 **BLOCKING:** GDS II file validated
- [ ] 🔴 **BLOCKING:** Technology file compatible
- [ ] 🔴 **BLOCKING:** All required formats provided (.gds, .lef, .lib)
- [ ] Foundry design rule manual (DRM) version confirmed
- [ ] Submission checklist complete (foundry-specific)
- [ ] Payment processed / PO issued

**Submission Date:** _________________ PO#: _________________  
**Sign-off:** _________________ Date: _______

---

## 13. Post-Tape-Out Planning

### 13.1 Silicon Bring-Up Plan
- [ ] Test setup identified (ATE, bench setup)
- [ ] Bring-up sequence documented
- [ ] First silicon debug plan
- [ ] Failure analysis plan (if needed)

**Bring-Up Plan:** _________________  
**Sign-off:** _________________ Date: _______

### 13.2 Characterization Plan
- [ ] Frequency sweep plan
- [ ] Voltage sweep plan
- [ ] Temperature characterization plan
- [ ] Power measurement plan
- [ ] Performance benchmarking plan

**Characterization Plan:** _________________  
**Sign-off:** _________________ Date: _______

---

## Summary Status

| Category | Items Complete | Items Remaining | Status |
|----------|----------------|-----------------|--------|
| RTL Design | 3/5 | 2 | 🚧 In Progress |
| Verification | 8/20 | 12 | 🚧 In Progress |
| Memory Architecture | 0/7 | 7 | ❌ Not Started |
| Synthesis & Timing | 1/15 | 14 | ❌ Not Started |
| Physical Design | 0/15 | 15 | ❌ Not Started |
| Physical Verification | 0/14 | 14 | ❌ Not Started |
| DFT | 1/10 | 9 | ❌ Not Started |
| Power & Reliability | 1/9 | 8 | ❌ Not Started |
| Documentation | 6/13 | 7 | 🚧 In Progress |
| Software | 1/9 | 8 | ❌ Not Started |
| Known Limitations | 2/3 | 1 | 🚧 In Progress |
| Final Checks | 0/10 | 10 | ❌ Not Started |
| Post-Tape-Out | 0/6 | 6 | ❌ Not Started |
| **TOTAL** | **23/136** | **113** | **17% Complete** |

---

## Risk Assessment

### Critical Path Items (Must Complete Before Tape-Out)
1. **SRAM Macro Generation** - 6-8 weeks
2. **Full Verification Closure** - 8-12 weeks
3. **Physical Design (P&R)** - 10-14 weeks
4. **DFT Implementation** - 4-6 weeks
5. **Physical Verification** - 2-4 weeks

**Estimated Time to Tape-Out:** 20-30 weeks (5-7 months)

### Recommended Actions
1. **Immediate:** Resolve all RTL TODOs and fix clock constraint
2. **Week 1-2:** Complete verification plan and run full regression
3. **Week 2-4:** Select foundry and generate SRAM macros
4. **Week 4-8:** FPGA prototype for early software development
5. **Week 8-20:** Physical design and verification
6. **Week 20-24:** Final checks and tape-out

---

**Document Version:** 1.0  
**Last Updated:** February 10, 2026  
**Next Review:** [Set review cadence - recommend weekly during active development]

---

**IMPORTANT:** This is a living document. Update status regularly and maintain detailed notes in section-specific tracking documents.
