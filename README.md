# MERA-400 for MiSTer FPGA

[Wersja polska](README.pl.md)

A core for the [MERA-400](https://mera400.pl), a Polish 16-bit minicomputer made from 1976 to 1987.
The processor is [mera400f](https://github.com/jakubfi/mera400f) by Jakub Filipowicz, a signal-level
reimplementation of the original CPU from its schematics. This project adds what a MiSTer needs around it:
memory, a character channel with an operator terminal and 8" floppy drives, a picture of the control panel,
and a keyboard.

![The terminal and the control panel](docs/img/hello.png)

## State

**Tested in simulation only. The core has not been run on a real MiSTer yet.**

| Part | State |
|---|---|
| CPU with floating-point unit (AWP) | 292 of the 296 em400 test programs that this machine can run pass in simulation, with the manufacturer's CPU tests TP, TPZ and T8K among them. The 4 that fail are rounding cases of floating-point add and subtract. 79 more need hardware that is not here ([details](docs/TESTS.md)). |
| Memory | 64k words (two Elwro modules of 32k), page map set by the program |
| Character channel 15 | UZ-DAT terminal controller (device 4 or 0), UZ-FX controller with four SP45DE 8" floppy drives (device 2); all 20 em400 tests of them pass |
| Terminal | 80x25 characters on HDMI/VGA, PC keyboard |
| Control panel | lamps and keys on the screen, worked from the keyboard |
| Booting | the manufacturer's test floppy (TP/T8K) boots in simulation |
| Quartus build | compiles for the DE10-Nano, timing met |
| CROOK-5 operating system | not yet: its disk image needs the MULTIX peripheral processor with a Winchester disk, which this core does not have |

## Installation

Copy `MERA400_YYYYMMDD.rbf` (from [Releases](../../releases), or build it) to the `_Computer` folder of the
MiSTer SD card. Put programs and floppy images in `games/MERA400`.

## Use

The upper part of the screen is the operator terminal. Under it is the control panel: the data lamps (bus W),
the data keys, the state lamps and the register selector.

| Key | Action |
|---|---|
| F1 | keyboard to the control panel, and back to the terminal |
| F2 | START / STOP |
| F3 | STEP |
| F4 | MODE |
| F5 | CLEAR |
| F6 | LOAD (data keys to the selected register) |
| F7 / F8 | FETCH / STORE (memory word at the address in AR) |
| F9 | CYCLE |
| F10 | BIN (binary load from the device whose READ command is in IC) |
| F11 | OPRQ |
| F12 | MiSTer menu |

With the keyboard on the panel (F1): `0`-`9`, `A`-`F` enter a hex digit into the data keys, Backspace clears
them, the arrow keys turn the register selector, `K` switches the timer (CLOCK), `N` is STOP\*N.

On the terminal, Caps Lock is on at the start (most MERA-400 programs expect capital letters), Ctrl with
a letter sends a control character, Delete sends DEL.

Menu (F12):

- **Floppy 0-3**: raw images of 8" floppies, 256 256 bytes (77 tracks of 26 sectors of 128 bytes).
- **Boot from floppy 0**: does what the operator did: CLEAR, the READ command of the floppy into IC, BIN,
  then IC = 0 and START.
- **Load program**: a `.bin` file goes to memory from address 0 (two bytes a word, the high byte first: the
  "raw" output of the emas assembler) and is started.
- **Terminal device**: 15:4 (as CROOK-5 and em400 have it) or 15:0 (as some small programs have it).
- **Speed**: Fastest (about 5 times the original) or Original (close to the real machine: about 2.6 µs for a simple instruction).
- **Timer after reset**, **Terminal speed**, **Screen colour**.

`software/hello.bin` is a first program to try: it greets and echoes what you type.

## Programs

- [mera400.pl](https://mera400.pl) has documentation, and the processor and memory test floppy
  [tp-t8k.img](https://mera400.pl/img/tp-t8k.img).
- [emas](https://github.com/jakubfi/emas) is an assembler for the MERA-400; `software/hello.asm` shows how
  a program talks to the terminal.

No MERA-400 software is in this repository, except the example in `software/`.

## Folders

| Folder | Contents |
|---|---|
| `rtl/` | the core (SystemVerilog) |
| `rtl/mera400f/` | the CPU by Jakub Filipowicz, with the [changes](rtl/mera400f/README.md) listed |
| `sys/` | the MiSTer frame |
| `sim/` | simulation in C++ (Verilator) and the test runner |
| `software/` | example program |
| `tools/` | build script, font and panel picture generators |
| `docs/` | [tests](docs/TESTS.md), [hardware](docs/HARDWARE.md) |
| `zrodla/` | other people's sources, fetched by `tools/get_sources.sh`, not in the repository |

## Building and testing

- `tools/compile.sh` compiles the core in Docker (image `theypsilon/quartus-lite-c5:17.0.2`) and leaves
  `build/MERA400_YYYYMMDD.rbf`.
- `tools/get_sources.sh` fetches the em400 tests and builds the emas assembler.
- `make -C sim obj_cpu/test_cpu && sim/run_tests.py` runs the em400 test programs on the simulated machine.
- `make -C sim obj_sys/test_sys`, then from the main folder
  `sim/obj_sys/test_sys -bin software/hello.bin -ms 150 -type "Hello" -ms 30 -shot screen.ppm`
  runs the whole machine with terminal and keyboard and saves the screen.
- `sim/compare_em400.py em400 software/hello.bin "text"` runs a program in the
  [em400](https://github.com/jakubfi/em400) emulator and in the simulated core, types the same text into both
  and compares what they print.

## Licence and credits

GNU GPL version 2 or later for the files of this project; `rtl/mera400f/` is GPL version 2; the MiSTer frame
in `sys/` has its own notices.

- CPU: [mera400f](https://github.com/jakubfi/mera400f), Jakub Filipowicz.
- The I/O controllers follow the behaviour of the [em400](https://github.com/jakubfi/em400) emulator, also
  by Jakub Filipowicz, and are checked with its tests.
- Font: Terminus Font, SIL Open Font License 1.1.
- MiSTer frame: the MiSTer project.
