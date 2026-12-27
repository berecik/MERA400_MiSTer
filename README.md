# MERA-400 for MiSTer FPGA

[Wersja polska](README.pl.md)

A core for the [MERA-400](https://mera400.pl), a Polish 16-bit minicomputer made from 1976 to 1987,
the successor of Jacek Karpiński's [K-202](https://mera400.pl/K-202), designed in 1973/74 by the team that
had built the K-202.
The processor is [mera400f](https://github.com/jakubfi/mera400f) by Jakub Filipowicz, a signal-level
reimplementation of the original CPU from its schematics. This project adds what a MiSTer needs around it:
memory, a character channel with an operator terminal and 8" floppy drives, a picture of the control panel,
and a keyboard. As an MX-16 (the later version of the machine) it also has MEGA memory and a MULTIX
peripheral processor with a Winchester disk, which is what the CROOK-5 operating system needs.

![The terminal and the control panel](docs/img/hello.png)

## State

**Tested in simulation and on a real MiSTer (DE10-Nano).** On the MiSTer these were checked: program loading and the terminal, booting the test floppy, writing to a floppy and to the Winchester disk, the MX-16 machine booting CROOK-5 from the Winchester image, and CROOK-5 programs, BASIC among them (see [docs/TESTS.md](docs/TESTS.md)).

| Part | State |
|---|---|
| CPU with floating-point unit (AWP) | 353 of the 358 em400 test programs that this machine can run pass in simulation, with the manufacturer's CPU tests TP, TPZ and T8K among them. 4 of the 5 that fail are rounding cases of floating-point add and subtract. 17 more need hardware that is not here ([details](docs/TESTS.md)). |
| Memory | MERA-400: 64k words (two Elwro modules of 32k). MX-16: 32k words of Elwro and 128k words of MEGA (two modules) with its boot PROM. Page map set by the program. |
| MX-16 processor changes | 17-bit byte addressing, timer on interrupt 11, switched on by the CRON instruction; 9 of the 10 em400 tests pass, the tenth relies on an order of memory accesses that the gate-level CPU does not have ([details](docs/TESTS.md)) |
| MULTIX with a Winchester disk | a small RISC-V processor (PicoRV32) runs a program that does what the MULTIX of em400 does; all 35 em400 tests pass |
| Character channel 15 | UZ-DAT terminal controller (device 4 or 0), UZ-FX controller with four SP45DE 8" floppy drives (device 2; device 6 in the MX-16); all 20 em400 tests of them pass |
| Terminal | 80x24 characters on HDMI/VGA, PC keyboard; the last 200 lines can be scrolled back |
| Control panel | lamps and keys on the screen, worked from the keyboard, with a list of its keys and a memory monitor |
| Booting | the manufacturer's test floppy (TP/T8K) boots in simulation and on a real MiSTer |
| Quartus build | compiles for the DE10-Nano, timing met |
| CROOK-5 operating system | boots in simulation from the disk image of mera400.pl: time and date questions, login as BOSS, the command prompt. What it prints is the same as in em400. On a real MiSTer HELP, LIST, PINF, USR, TM, CHD, EXM, MTC, CEMMA and BASIC were run. |

## Installation

Copy the newest `releases/MERA400_YYYYMMDD.rbf` to the `_Computer` folder of the MiSTer SD card. Put programs
and floppy images in `games/MERA400`. With `downloader_MERA400_MiSTer.ini` next to `downloader.ini` the MiSTer
Downloader keeps the core up to date. The script `get_mera400_files.sh` (put it in `Scripts`) downloads the
MEGA PROM and the CROOK-5 disk image for the MX-16 machine and checks them.

## Use

The upper part of the screen is the operator terminal. Under it is the control panel: the data lamps (bus W),
the data keys, the state lamps and the register selector.

| Key | Action |
|---|---|
| F1 | keyboard mode: typing on the terminal, or the control panel; the panel shows the current mode |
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
| Page Up, Page Down, mouse wheel | move the terminal text back and forward (the last 200 lines are kept) |

With the keyboard on the panel (F1), or with Alt held down while typing: `Q W E R T Y U I` move data keys
0-7 and `A S D F G H J K` data keys 8-15 (the letter is shown next to each key on the panel), Backspace puts
all data keys down, the arrow keys turn the register selector, `C` switches the timer (CLOCK), `N` is STOP\*N.
`M` takes the address of the memory monitor from the data keys, `,` and `.` move it 16 words back and forward.
Typing a character returns the terminal to the newest text.

While typing the panel is small (5 rows under 25 rows of text). With the keyboard on the panel, or while Alt
is held, it grows to 8 rows: it then lists its keys and shows the memory monitor, 16 words of memory as they
are stored (address 0 is the first word of the first Elwro module; the first 64k words can be shown), read
live while the machine runs.

![The panel with its keys and the memory monitor](docs/img/panel-monitor-mister.png)

On the terminal, Caps Lock is on at the start (most MERA-400 programs expect capital letters), Ctrl with
a letter sends a control character, Delete sends DEL.

Menu (F12):

- **Machine**: MERA-400 or MX-16. Changing it restarts the machine. The MX-16 starts the program in the MEGA
  PROM, which loads the operating system from the Winchester disk.
- **Winchester (MX-16)**: a raw disk image of 20 152 320 bytes (615 cylinders, 4 heads, 16 sectors of
  512 bytes), as em400 uses. Choosing an image restarts the MX-16.
- **MEGA PROM (MX-16)**: loads another PROM file; `boot.rom` in `games/MERA400` is loaded at the start. The
  file holds the MEGA PROM and, after it, the PROM of the real-time clock.
- **Floppy 0-3**: raw images of 8" floppies, 256 256 bytes (77 tracks of 26 sectors of 128 bytes).
- **Boot from floppy 0**: does what the operator did: CLEAR, AR = 0, the READ command of the floppy into IC, BIN,
  then IC = 0 and START.
- **Load program**: a `.bin` file goes to memory from address 0 (two bytes a word, the high byte first: the
  "raw" output of the emas assembler) and is started.
- **Local echo**: shows what you type. CROOK-5 needs it (it does not send typed characters back); programs
  that echo by themselves, like `hello.bin`, do not. **Auto** switches it on in the MX-16 and off in the
  MERA-400.
- **Terminal device**: 15:4 (as CROOK-5 and em400 have it) or 15:0 (as some small programs have it).
- **Speed**: Fastest (about 5 times the original) or Original (close to the real machine: about 2.6 µs for a simple instruction).
- **Real-time clock**: the MECLO-400 clock as device 15:0. It takes the date and time of the MiSTer (its RTC
  board, or the network) and CROOK-5 starts with them and does not ask. It is there only when `boot.rom` has the
  clock PROM (CROOK-5 loads its clock driver from it) and the terminal is not device 15:0. The clock has no
  year: CROOK-5 shows the year it has on its disk.
- **Timer after reset**, **Terminal speed**, **Screen colour**.

`software/hello.bin` is a first program to try: it greets and echoes what you type.

## CROOK-5

1. Run `get_mera400_files.sh` on the MiSTer. It makes `boot.rom` (the MEGA PROM and the clock PROM, taken
   from the em400 sources; a `boot.rom` made by this script before 2026-12-27 has no clock PROM and is replaced) and fetches `crook5-p8f-1.1.1.img` from [mera400.pl](https://mera400.pl). Neither file is in this
   repository. On a PC `tools/get_sources.sh` does the same into `zrodla/`.
2. Both files must be in `games/MERA400` on the SD card (the script puts them there).
3. In the menu set **Machine: MX-16** and choose the image under **Winchester (MX-16)**. (Up to release
   20261229 also set **Local echo: On**, or what you type is not shown.)
4. With the real-time clock CROOK-5 takes the time from it. Without it (Real-time clock: Off, an older
   `boot.rom` or a release before 20261230) CROOK-5 asks `SET TIME ,PLEASE :`. Answer with hours and minutes
   separated by a space, for example `12 00`, then answer the date question with Enter (or a date in the form
   shown).
5. At `I'M CROOK-5 AND WHO ARE YOU ?` type `BOSS` (or `LIBRAR`); there is no password.

Type slowly at the questions: the system takes a character only when it is waiting for one. Changes are
written to the image file. In the MX-16 the floppy controller is device 15:6, not 15:2: this CROOK-5 reads 15:2
and 15:3 as terminals. `HELP` lists the commands; `LIF` lists the files.

## Programs

- [mera400.pl](https://mera400.pl) has documentation, and the processor and memory test floppy
  [tp-t8k.img](https://mera400.pl/img/tp-t8k.img).
- [emas](https://github.com/jakubfi/emas) is an assembler for the MERA-400; `software/hello.asm` shows how
  a program talks to the terminal.

- `software/floptest.bin` writes four sectors on Floppy 0, reads them back and prints `FLOPPY WRITE OK`.
- `software/awptest.bin` runs every instruction of the arithmetic unit (multiply, divide, 32-bit and
  floating-point arithmetic) and prints `ok` or `BAD` for each.
  It changes the floppy image.

No MERA-400 software is in this repository, except the examples in `software/`.

## Releases

| File | What changed |
|---|---|
| `MERA400_20261230.rbf` | Real-time clock (MECLO-400) set from the MiSTer: CROOK-5 starts with the real date and time; it needs a new `boot.rom` (run `get_mera400_files.sh` again). Local echo has an Auto setting, the default: on in the MX-16, so text typed in CROOK-5 is shown without a visit to the menu. |
| `MERA400_20261229.rbf` | Floating-point instructions in a row no longer hang the CPU (BASIC under CROOK-5 works). Alt+key works the panel, single data keys, the list of keys and the memory monitor on the panel, scrolling of the terminal text. |
| `MERA400_20261228.rbf` | In the MX-16 the floppy controller is device 15:6, so CROOK-5 starts with a disk in a drive. |
| `MERA400_20261227.rbf` | First release: MERA-400 and MX-16 with CROOK-5; booting a floppy after a program had run fixed. |

The number is a release number in the form of a date; all were built on 2026-12-27.

## Folders

| Folder | Contents |
|---|---|
| `rtl/` | the core (SystemVerilog) |
| `rtl/mera400f/` | the CPU by Jakub Filipowicz, with the [changes](rtl/mera400f/README.md) listed |
| `rtl/picorv32/` | the PicoRV32 processor by Claire Wolf, unchanged, used inside MULTIX |
| `firmware/` | the program of the MULTIX processor (C); `make -C firmware` builds it into `rtl/multix_fw*.hex` |
| `sys/` | the MiSTer frame |
| `sim/` | simulation in C++ (Verilator) and the test runner |
| `software/` | example program |
| `releases/` | compiled core |
| `tools/` | build script, font and panel picture generators, `make_db.py` for the Downloader database |
| `docs/` | [tests](docs/TESTS.md), [hardware](docs/HARDWARE.md) |
| `zrodla/` | other people's sources, fetched by `tools/get_sources.sh`, not in the repository |

## Building and testing

- `tools/compile.sh` compiles the core in Docker (image `theypsilon/quartus-lite-c5:17.0.2`) and leaves
  `build/MERA400_YYYYMMDD.rbf`.
- `tools/get_sources.sh` fetches the em400 tests, builds the emas assembler, makes `zrodla/boot.rom` and
  fetches the CROOK-5 disk image.
- `make -C sim obj_mx/test_cpu`, then from the main folder
  `sim/obj_mx/test_cpu - -ic 0xf000 -clock -elwro 1 -mega -mod -multix -prom zrodla/boot.rom -winch zrodla/images/crook/crook5-p8f-1.1.1.img -termdev 4 -nohlt -max 500000000 -quiet 20000000 -type $'12 00\r\rBOSS\r' -out out.txt`
  boots CROOK-5 on the simulated MX-16 (about an hour) and writes what the terminal printed to `out.txt`.
- `make -C sim obj_cpu/test_cpu && sim/run_tests.py` runs the em400 test programs on the simulated machine.
- `make -C sim obj_sys/test_sys`, then from the main folder
  `sim/obj_sys/test_sys -bin software/hello.bin -ms 150 -type "Hello" -ms 30 -shot screen.ppm`
  runs the whole machine with terminal and keyboard and saves the screen.
- `sim/compare_em400.py em400 software/hello.bin "text"` runs a program in the
  [em400](https://github.com/jakubfi/em400) emulator and in the simulated core, types the same text into both
  and compares what they print.

## Licence and credits

GNU GPL version 2 or later for the files of this project; `rtl/mera400f/` is GPL version 2; `rtl/picorv32/`
has the ISC licence; the MiSTer frame in `sys/` has its own notices.

- CPU: [mera400f](https://github.com/jakubfi/mera400f), Jakub Filipowicz.
- The I/O controllers follow the behaviour of the [em400](https://github.com/jakubfi/em400) emulator, also
  by Jakub Filipowicz, and are checked with its tests.
- MULTIX processor: [PicoRV32](https://github.com/YosysHQ/picorv32), Claire Xenia Wolf.
- Font: Terminus Font, SIL Open Font License 1.1.
- MiSTer frame: the MiSTer project.
