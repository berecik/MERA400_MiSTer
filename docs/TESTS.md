# Tests

[Wersja polska](TESTS.pl.md)

Everything below was done in simulation (Verilator 5.054). **Nothing has been tested on a real MiSTer yet.**

## The em400 test programs

The [em400](https://github.com/jakubfi/em400) emulator has 375 small programs (`tests/functional`, version
of 2026-11-20) that end with `HLT 077` when the machine behaves as expected, and state what the registers
and memory must hold. `sim/run_tests.py` assembles each one with emas, runs it on the simulated core
(CPU, memory, character channel with a terminal and floppies) the way the em400 runner does (CLEAR, load at
address 0, START), and checks the same conditions.

Result on 2026-12-26: **292 passed, 4 failed, 79 not run.**

Among those that pass are the manufacturer's own tests, disassembled by the em400 author: TP (processor), TPZ
(processor with interrupts) and T8K (memory), the 4 tests of the UZ-DAT terminal controller and the 16 tests
of the UZ-FX floppy controller.

### The 4 that fail

`awp/af-align-round`, `awp/sf-align-round`, `awp/sf-borrow`, `awp/sf-round-pow2`: floating-point addition and
subtraction of numbers whose exponents are far apart. They check what happens to the bits of the smaller number
that are shifted out when the two are aligned: rounding of the result and the C flag. The CPU in this core
(mera400f, from 2018) gives a result that differs in the last bit of the mantissa or in the C flag from what
the tests expect; the tests were added to em400 in November 2026 together with fixes to its arithmetic "to
match hardware". The other 64 floating-point tests that run here pass. Which of the two is right for the real
machine has not been checked here, and the CPU was left as its author wrote it.

### The 79 that were not run

| Tests | Why |
|---|---|
| 35 | need the MULTIX peripheral processor or a Winchester disk |
| 14 | need MEGA memory (some of them also MX-16 or the I/O tester) |
| 8 | need the MX-16 processor changes |
| 9 | need the I/O tester device of em400 |
| 6 | need the real-time clock of the character channel |
| 2 | are for a machine without the floating-point unit |
| 2 | need other CPU options (IN/OU illegal for users; no stop on missing memory) |
| 2 | need another memory layout (one system page; no user memory) |
| 1 | needs an emulator command (set an interrupt by hand) |

## The whole machine

`sim/obj_sys/test_sys` runs the machine with the terminal, the keyboard and the panel at the real clock rate,
feeds it PS/2 key codes and saves the picture. Checked this way:

- `software/hello.bin` loaded through the program port: greeting, prompt, echo of typed text;
- the same program in em400 1.0.1 (`sim/compare_em400.py`): both print the same bytes;
- the echo program from the mera400-asm collection on device 15:0;
- panel keys from the keyboard: hex digits into the data keys, the register selector, F1;
- "Boot from floppy 0" with the manufacturer's test floppy `tp-t8k.img`: 189 sectors go to memory through
  BIN, the program starts and runs its test loop.

Not checked: the SD card side of the floppies (`rtl/floppy_sd.sv`) and the MiSTer frame, which only run on
the real hardware; writing to floppies outside the em400 tests; sound.

## Quartus

Quartus 17.0.2, DE10-Nano. The numbers of the last build are in the release notes.
