# Mac Development Setup Guide (2026 Edition)

Since you are running on macOS (Apple Silicon M-Series), setting up chip design tools requires specific steps.

## 1. Install Simulation Tools (Native)

We use open-source tools for simulation. These run natively on Apple Silicon.

### Step 1.1: Install Homebrew (if missing)
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

### Step 1.2: Install Verilator & GTKWave
```bash
brew install verilator gtkwave
```

### Step 1.3: Install RISC-V Toolchain
This is required to compile your C firmware (`sw/app/hello_npu.c`).
```bash
brew tap riscv/riscv
brew install riscv-tools
```
*Verification*: Run `riscv64-unknown-elf-gcc --version` to confirm.

---

## 2. Compile and Run the Project

Now that you have the tools, here is the command sequence to verify everything:

### Step 2.1: Compile Firmware
```bash
cd sw
make
# This generates 'hello_npu.hex'
```

### Step 2.2: Run Hardware Simulation
```bash
cd ../sim
make sim_soc_contention
# This compiles the Verilog (NPU + Virtual CPU) and runs the stress test.
```

---

## 3. FPGA Synthesis (Vivado)

**Note**: Xilinx Vivado *does not* run natively on macOS. You must use a Virtual Machine or Docker Container with Rosetta 2 emulation.

### Option A: Docker (Community Project)
The project `ichi4096/vivado-on-silicon-mac` is a set of scripts to **build** a Docker image, not a pre-built image you can pull.

1.  **Clone the Repo**:
    ```bash
    git clone https://github.com/ichi4096/vivado-on-silicon-mac.git
    cd vivado-on-silicon-mac
    ```
2.  **Download Vivado**:
    Download the **Vivado Linux Self-Extracting Web Installer** from AMD/Xilinx and place it in the folder.
3.  **Build**:
    Run the build script (e.g., `./build.sh` or as per their README). This takes time (~1 hour).
4.  **Run**:
    Once built, start the container:
    ```bash
    # Mount your repo to /workspace
    docker run -it -v /Users/jupudivamsikalyan/npu_v0_workspace/projects/npu_v0:/workspace -w /workspace <image_name_you_built>
    ```
5.  **Synthesize**:
    Inside the container:
    ```bash
    vivado -mode batch -source scripts/synth.tcl
    ```

### Option B: Parallels Desktop
1.  Install Windows 11 ARM on Parallels.
2.  Install Vivado 2025.2 for Windows.
3.  Windows 11's x64 emulation layer will handle the translation.

---

## 4. Summary Checklist

- [ ] **Homebrew** installed?
- [ ] **Verilator** installed? (`verilator --version`)
- [ ] **RISC-V GCC** installed? (`riscv64-unknown-elf-gcc --version`)
- [ ] **Docker** installed? (For synthesis only)
