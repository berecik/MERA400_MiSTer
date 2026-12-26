# Builds the example programs with the emas assembler (see tools/get_sources.sh).
Z = ../zrodla/prefix
%.bin: %.asm
	LD_LIBRARY_PATH=$(Z)/lib $(Z)/bin/emas -O raw -o $@ $<
all: hello.bin
