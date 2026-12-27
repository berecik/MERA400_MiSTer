RTL = $(filter-out ../rtl/mera400f/isk.v, $(wildcard ../rtl/mera400f/*.v)) ../rtl/dpram.sv ../rtl/mem.sv ../rtl/cchar.sv ../rtl/uzdat.sv ../rtl/uzfx.sv ../rtl/meclo.sv ../rtl/picorv32/picorv32.v ../rtl/multix.sv ../rtl/mera400.sv
VFLAGS = --cc --exe --build -j 8 -O3 --x-assign 0 --x-initial 0 -Wno-fatal -Wno-lint -Wno-style -CFLAGS "-O2 -std=c++20"
# CPU and device tests: a short "second" (CLK_HZ) makes the 2 ms timer and line delays quick to simulate
obj_cpu/test_cpu: $(RTL) test_cpu.cpp Makefile
	verilator $(VFLAGS) --public-flat-rw --top-module mera400 -GCLK_HZ=1000000 -GTIMER_MS=2 -GCCHAR_CHAN=7 -GELWRO_MODULES=4 -GMEGA_MODULES=16 -CFLAGS "-DELWRO_MODULES=4 -DMEGA_MODULES=16" -Mdir obj_cpu -o test_cpu $(RTL) test_cpu.cpp
# the MX-16 as built for the FPGA (2 Elwro and 3 MEGA modules, real clock rate), to boot CROOK-5 from a disk image
obj_mx/test_cpu: $(RTL) test_cpu.cpp Makefile
	verilator $(VFLAGS) --public-flat-rw --top-module mera400 -GCLK_HZ=50000000 -GTIMER_MS=10 -GCCHAR_CHAN=15 -GELWRO_MODULES=2 -GMEGA_MODULES=2 -CFLAGS "-DELWRO_MODULES=2 -DMEGA_MODULES=2" -Mdir obj_mx -o test_cpu $(RTL) test_cpu.cpp
clean:
	rm -rf obj_*
# the whole machine with terminal and keyboard, at the real clock rate
SYS = $(filter-out ../rtl/mera400.sv, $(RTL)) ../rtl/mera400.sv ../rtl/terminal.sv ../rtl/keyboard.sv ../rtl/panel_seq.sv ../rtl/echo.sv ../rtl/floppy_sd.sv sim_top.sv
obj_sys/test_sys: $(SYS) test_sys.cpp ../rtl/font.hex ../rtl/panel.hex
	verilator $(VFLAGS) --public-flat-rw --top-module sim_top -Mdir obj_sys -o test_sys $(SYS) test_sys.cpp
