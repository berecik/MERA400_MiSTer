# Tests

[Wersja polska](TESTS.pl.md)

Almost everything below was done in simulation (Verilator 5.054). The one check on a real MiSTer is in the
last section.

## The em400 test programs

The [em400](https://github.com/jakubfi/em400) emulator has 375 small programs (`tests/functional`, version
of 2026-11-20) that end with `HLT 077` when the machine behaves as expected, and state what the registers
and memory must hold. `sim/run_tests.py` assembles each one with emas, runs it on the simulated core
(CPU, memory, character channel with a terminal and floppies) the way the em400 runner does (CLEAR, load at
address 0, START), and checks the same conditions.

Result on 2026-12-27: **353 passed, 5 failed, 17 not run.**

Among those that pass are the manufacturer's own tests, disassembled by the em400 author: TP (processor), TPZ
(processor with interrupts) and T8K (memory), the 4 tests of the UZ-DAT terminal controller, the 16 tests
of the UZ-FX floppy controller, the 6 tests of the MECLO real-time clock, the 7 tests of MEGA memory that need no I/O tester, 9 of the 10 tests of the
MX-16 processor changes and all 35 tests of MULTIX and the Winchester disk.

The simulator is built with `--public-flat-rw`. Without it Verilator orders the feedback loops of the
gate-level CPU differently, runs four times faster, and some floating-point tests then fail or do not settle,
so that build is not used.

### The 5 that fail

`awp/af-align-round`, `awp/sf-align-round`, `awp/sf-borrow`, `awp/sf-round-pow2`: floating-point addition and
subtraction of numbers whose exponents are far apart. They check what happens to the bits of the smaller number
that are shifted out when the two are aligned: rounding of the result and the C flag. The CPU in this core
(mera400f, from 2018) gives a result that differs in the last bit of the mantissa or in the C flag from what
the tests expect; the tests were added to em400 in November 2026 together with fixes to its arithmetic "to
match hardware". The other 64 floating-point tests that run here pass. Which of the two is right for the real
machine has not been checked here, and the CPU was left as its author wrote it.

`mod/zc17-user`: the test program sets its stack pointer to 0x5D, so the second EXL instruction writes the
four words of the saved state over the EXL vector at 0x60. em400 reads the vector before it writes the stack,
the gate-level CPU reads it after, takes the overwritten vector and never reaches the end. The thing the test
is about (17-bit byte addresses in user mode only with BS = 0) gives the expected values in both passes.

### The 17 that were not run

| Tests | Why |
|---|---|
| 10 | need the I/O tester device of em400 (one of them with MEGA memory) |
| 2 | are for a machine without the floating-point unit |
| 2 | need other CPU options (IN/OU illegal for users; no stop on missing memory) |
| 2 | need another memory layout (one system page; no user memory) |
| 1 | needs an emulator command (set an interrupt by hand) |

The MEGA and MULTIX tests run on a simulated machine with 4 Elwro and 16 MEGA modules, as the em400 test
configurations have; the FPGA has 2 and 2.

## CROOK-5

`sim/obj_mx/test_cpu` is the machine as it is in the FPGA (50 MHz, 2 Elwro and 2 MEGA modules, MULTIX with
its start-up delay shortened from 0.7 s to 30 ms) with a model of the Winchester image and a terminal that types after the
machine has been quiet for a while. Started as an MX-16 (IC = F000, the MEGA PROM, timer on) with the disk
image `crook5-p8f-1.1.1.img` of mera400.pl, it was compared with em400 1.0.1 running the same image and typing
the same answers:

| Typed | Printed by both |
|---|---|
| | `SET TIME ,PLEASE : ` |
| `12 00` | `1992 JAN  1  ? ` |
| Enter | `< INI-22F >`, `I'M CROOK-5 AND WHO ARE YOU ? ` |
| `BOSS` | `OSL-45Q     (CROOK-5 MP8/15)` and the prompt `` ` `` |
| `DIR` | the prompt `` ` `` |

Both also refuse `12.00.00`, `12:00:00`, `1200` and an empty line as the time, and ask again. A character
typed 0.1 s after the prompt was lost in the simulated machine (the answer was `WRONG COMMAND`); with 0.4 s
between characters, as in the em400 run, it was not. Nothing more of CROOK-5 was tried: no programs were run
and no files were written.

## The whole machine

`sim/obj_sys/test_sys` runs the machine with the terminal, the keyboard and the panel at the real clock rate,
feeds it PS/2 key codes and saves the picture. Checked this way:

- `software/hello.bin` loaded through the program port: greeting, prompt, echo of typed text;
- the same program in em400 1.0.1 (`sim/compare_em400.py`): both print the same bytes;
- the echo program from the mera400-asm collection on device 15:0;
- panel keys from the keyboard: the data keys one by one (also with Alt while typing), the register selector, F1; Page Up, Page Down and the wheel move the text;
- "Boot from floppy 0" with the manufacturer's test floppy `tp-t8k.img`: 189 sectors go to memory through
  BIN, the program is in memory from address 0 and runs. The same after `hello.bin` has been running, and
  with the image going through the SD card side (`rtl/floppy_sd.sv`, option `-sdfloppy`) with 0.04 ms and
  10 ms for a block;
- `hello.bin` loaded a second time while it runs starts again;
- the small panel while typing and the large one with F1 or Alt; the memory monitor shows the first words of
  the loaded program and follows the address taken from the data keys;
- `software/awptest.bin` prints `ok` for every AWP instruction and for six of them in a row;
- BASIC under CROOK-5 (`sim/obj_mx/test_cpu` with `-type`): a numbered line typed into BASIC hung the CPU
  before the change in `fps.v`; `-tracekey` writes the instructions run from a given typed character on.

As an MX-16 (`-mx16 boot.rom image`), with the MULTIX start-up delay as in the FPGA: the panel sequence
loads the PROM address into IC, switches the timer on and starts; CROOK-5 boots from the Winchester image;
`12 00`, Enter and `BOSS` typed as PS/2 keys after each question bring the command prompt. With local echo on,
the typed text is on the screen:

![CROOK-5 on the simulated machine](img/crook5.png)

In a first try the keys were typed 1.5 s after the start, before the first question was out, and that answer
was lost.

Not checked in simulation: writing to floppies through the SD card side, the SD card side of the Winchester
disk, loading `boot.rom` and the MiSTer frame, which only run on the real hardware; writing to floppies and to the
Winchester disk outside the em400 tests; sound.

## Quartus

Quartus 17.0.2, DE10-Nano. Newest build: 11,888 ALMs (28 %), 3,925,787 block memory bits (69 %),
timing met (worst setup slack +0.40 ns, hold +0.25 ns). A build with 3 MEGA modules did not fit: a 16-bit word
uses only 8 of the 10 kbit of a memory block.

## On a real MiSTer

Done on 2026-12-27 on a DE10-Nano. `boot.rom`, the CROOK-5 image, `hello.bin` and `tp-t8k.img` were in
`games/MERA400`; the keys were typed by a script through a virtual keyboard on the MiSTer.

All of it with the released build `MERA400_20261227.rbf`, except where another build is named.

MX-16:

- With Machine set to MX-16 and the image mounted as Winchester, the machine started from the PROM and
  CROOK-5 asked for the time.
- With Local echo on, `12 00`, Enter, `BOSS` and `DIR` gave the same screen as in simulation.

![CROOK-5 on a real MiSTer](img/crook5-mister.png)

MERA-400:

- `hello.bin` loaded from the menu greeted and echoed the typed text.
- With `tp-t8k.img` as Floppy 0, "Boot from floppy 0" loaded the manufacturer's test program while
  `hello.bin` was running: the program runs (RUN lamp on, the IC lamps change) and `hello.bin` did not start
  again. What the test program itself reports was not looked at.
- `get_mera400_files.sh` made `boot.rom` and fetched the CROOK-5 image on the MiSTer; `boot.rom` was the same
  file as the one made on the PC.

![The test floppy running on a real MiSTer](img/floppy-mister.png)

This test found a mistake: an earlier build of the same day loaded the floppy to a wrong address when a program had run
before, because the boot sequence relied on CLEAR setting the AR register to 0. The sequence now sets AR
itself, and the simulation now does the same test.

Writing:

- Floppy: `software/floptest.bin` writes the first and the last sector of tracks 0 and 76 of Floppy 0, reads
  them back and printed `FLOPPY WRITE OK`. The image file taken back from the SD card is byte for byte the
  one the simulation makes from the same program (`-sdfloppy`, `-savefloppy`): 4 sectors changed, the rest
  untouched.
- Winchester: in CROOK-5 `COPY,STAT.BIN,MTEST`, `PER,MTEST` and `LIF,MTEST` copy a file of 69 blocks and keep
  it; the screen is the same as in em400. The image taken back from the SD card differs from the original in
  the same 54 sectors as the image em400 leaves after the same commands; 51 of them are identical and the
  other 3 differ in 4 bytes that hold the time. After a restart `LIF,MTEST` still shows the file.

![A file copied in CROOK-5 on a real MiSTer](img/crook5-copy-mister.png)

CROOK-5 with a disk in a floppy drive. With the build `MERA400_20261227.rbf` CROOK-5 did not start when an
image was in Floppy 0: it stopped once after the time question (ALARM lamp) and once before any text. The
I/O log of em400 shows why: this CROOK-5 sends read commands to devices 15:4, 15:2 and 15:3, its terminals.
The floppy controller was device 15:2, so with a disk in the drive it answered and its bytes were taken as
typed text. From `MERA400_20261228.rbf` the floppy controller is device 15:6 in the MX-16 (15:2 in the
MERA-400). With that build and an image in Floppy 0, CROOK-5 started, `TM` and `LIF,MTEST` worked; in the
MERA-400 machine `floptest.bin` and the floppy boot worked again. In simulation CROOK-5 with a disk in the
drive at 15:6 also starts and answers `TM`.

![CROOK-5 with an image in Floppy 0 on a real MiSTer](img/crook5-floppy-mister.png)

CROOK-5 programs, with `MERA400_20261228.rbf`: `HELP` (with its index), `LIST,COPL.MAC`, `PINF` (all error
counters 0), `USR`, `TM`, `CHD` and `CHD,D` (read both disk areas whole), the editor `EXM,COPL.MAC` (`L`, `Q`),
`MTC` and `CEMMA` gave the same screens as em400 1.0.1 with the same commands. BASIC did not: it took
commands without numbers (`LIST`, `BYE`) and stopped at the first program line, and the CPU could not be
stopped from the panel. The simulation showed the same and where: BASIC runs NRF and then AF, and an AWP
instruction right after another AWP instruction never finished (see `rtl/mera400f/README.md`). No test of
em400 has two AWP instructions in a row. With the fix, in `MERA400_20261229.rbf`, BASIC took a program of
four lines, listed it and ran it with the same output as em400, and `software/awptest.bin`, which runs each
AWP instruction and six in a row, printed `ok` for all of them. The em400 tests give the same result after
the fix as before it.

![BASIC under CROOK-5 on a real MiSTer](img/crook5-basic-mister.png)

Keyboard and panel, with `MERA400_20261229.rbf`: Alt with `Q`, `K`, `D` moved data keys 0, 15 and 10 while
the terminal took no character; F1 showed the large panel with the list of keys and the memory monitor,
which showed the memory of the running CROOK-5; `M` took the address from the data keys and Backspace put
them down; Page Up, Page Down and the mouse wheel (turned by a script) moved the text back and forward.

![The panel with its keys and the memory monitor on a real MiSTer](img/panel-monitor-mister.png)

EDIT, FORMA and FORTRAN, with `MERA400_20261229.rbf`, each compared with em400 typing the same:

- `FORCOM` alone answered `THE NAME OF SOURCE FILE IS MISSING`; `FORCOM COPL.MAC,XB` (a file that is not
  FORTRAN) printed `#COMPILATION BY XFOR-VF37/A`, `THERE WERE ERRORS IN YOUR FORTRAN PROGRAM`,
  `VAL=0734   WHE=-1   CON=LA` and `UNKNOWN FILE 0007703`.
- `EDIT,COPL.MAC,XX` answered `EDIT   DELETED 0000475`; `EDIT` printed `EDIT 30G` and its `:` prompt, and
  `A` there gave `ERROR COMMAND    1:A`.
- `FORMA` asked for the disk area and the first and last address; with three empty answers it printed
  `Sprawdzenie czytelnosci dysku.`, read the disk up to `0023120` and returned to the prompt. Formatting
  itself was not tried.
- A FORTRAN source of five lines was typed into the editor (`EXM,FT`, the text ended with Ctrl+T, `W`, `Q`):
  `LIST,FT` showed it, `LIF,FT` showed the new file `FT.CHR` of 1 sector, and `FORCOM FT,FB,FL` gave the
  compiler's error report with `VAL=04`.

The compiler rejects every source in em400 as well, even `STOP` and `END` alone, and writes no listing, so
no FORTRAN program was compiled and run on either machine.

![FORCOM and EDIT on a real MiSTer](img/crook5-fortran-edit-mister.png)
![A source typed in EXM, saved and compiled on a real MiSTer](img/crook5-exm-fortran-mister.png)

Local echo and the real-time clock, with `MERA400_20261230.rbf`: with nothing changed in the menu but the
machine and the disk image, the text typed in CROOK-5 was on the screen. `get_mera400_files.sh` replaced the
`boot.rom` of 8192 bytes with the one of 8448 bytes; CROOK-5 then started without its questions about the
time and `TM` showed the date and time of the MiSTer (`1992 DEC 27   19:59:16` at 19:59, the clock has no
year); 110 seconds later `TM` showed `20:1:5` while the MiSTer had 20:01:08, the difference being the time
the script took to type. With Real-time clock: Off and a restart CROOK-5 asked `SET TIME ,PLEASE :` again.

![CROOK-5 with the date and time of the MiSTer](img/crook5-clock-mister.png)

Not checked on the MiSTer: formatting a disk with FORMA, a compiled FORTRAN program, a real PS/2 or USB
keyboard and mouse, the analogue video output, the clock on a MiSTer without an RTC board and without a
network.
