# NPU V0 Firmware Build System

# Toolchain (adjust if your install path differs)
CC = riscv64-unknown-elf-gcc
OBJCOPY = riscv64-unknown-elf-objcopy
OBJDUMP = riscv64-unknown-elf-objdump

# Flags
CFLAGS = -march=rv32im -mabi=ilp32 -O2 -g -Wall
CFLAGS += -I./drivers
LDFLAGS = -nostartfiles -Wl,-Tlink.ld

# Source Files
SRCS = app/hello_npu.c drivers/npu_driver.c
OBJS = $(SRCS:.c=.o)

# Targets
TARGET = hello_npu

.PHONY: all clean hex dump

all: $(TARGET).elf hex dump

$(TARGET).elf: $(OBJS) crt0.s link.ld
	$(CC) $(CFLAGS) -c crt0.s -o crt0.o
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ crt0.o $(OBJS)

%.o: %.c
	$(CC) $(CFLAGS) -c $< -o $@

hex: $(TARGET).elf
	# Convert ELF to Verify-ready Hex format (for Verilog $readmemh)
	$(OBJCOPY) -O verilog $(TARGET).elf $(TARGET).hex

dump: $(TARGET).elf
	# Disassembly for debugging
	$(OBJDUMP) -D $(TARGET).elf > $(TARGET).asm

clean:
	rm -f $(OBJS) *.o *.elf *.hex *.asm

# Minimal startup code (Inline generation if missing)
crt0.s:
	@echo ".section .text" > crt0.s
	@echo ".global _start" >> crt0.s
	@echo "_start:" >> crt0.s
	@echo "  la sp, _stack_top" >> crt0.s
	@echo "  call main" >> crt0.s
	@echo "  ebreak" >> crt0.s

link.ld:
	@echo "OUTPUT_ARCH(riscv)" > link.ld
	@echo "ENTRY(_start)" >> link.ld
	@echo "MEMORY { " >> link.ld
	@echo "  BRAM (rwx) : ORIGIN = 0x00000000, LENGTH = 256K" >> link.ld
	@echo "}" >> link.ld
	@echo "SECTIONS {" >> link.ld
	@echo "  .text : { *(.text*) } > BRAM" >> link.ld
	@echo "  .data : { *(.data*) } > BRAM" >> link.ld
	@echo "  .bss  : { *(.bss*)  } > BRAM" >> link.ld
	@echo "  _stack_top = ORIGIN(BRAM) + LENGTH(BRAM);" >> link.ld
	@echo "}" >> link.ld
