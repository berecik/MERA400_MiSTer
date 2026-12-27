# Builds the program of the MULTIX processor (RV32I, no multiply) and the four byte-lane
# files that rtl/multix.sv loads into its memory. Needs clang, ld.lld, llvm-objcopy, python3.
CC = clang --target=riscv32-unknown-elf -march=rv32i -mabi=ilp32
CFLAGS = -Os -ffreestanding -fno-builtin -nostdlib -Wall -Wextra -Wno-unused-parameter

all: ../rtl/multix_fw0.hex
multix.elf: start.S multix.c multix.ld
	$(CC) $(CFLAGS) -c start.S -o start.o
	$(CC) $(CFLAGS) -c multix.c -o multix.o
	ld.lld -T multix.ld start.o multix.o -o multix.elf
multix.bin: multix.elf
	llvm-objcopy -O binary multix.elf multix.bin
../rtl/multix_fw0.hex: multix.bin
	python3 -c "import sys; d=open('multix.bin','rb').read(); d+=bytes(16384-len(d)); [open('../rtl/multix_fw%d.hex'%k,'w').write(''.join('%02x\n'%b for b in d[k::4])) for k in range(4)]; print(len(open('multix.bin','rb').read()),'bytes')"
clean:
	rm -f *.o multix.elf multix.bin
