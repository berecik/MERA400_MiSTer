# Builds the example programs with the emas assembler (see tools/get_sources.sh).
Z = ../zrodla/prefix
%.bin: %.asm
	LD_LIBRARY_PATH=$(Z)/lib $(Z)/bin/emas -I ../zrodla/em400/tests/include -O raw -o $@ $<
all: hello.bin floptest.bin awptest.bin
