# Hardware of the core

[Wersja polska](HARDWARE.pl.md)

## The machine

| Part | In the core | File |
|---|---|---|
| CPU with AWP (floating point) | mera400f, unchanged logic | `rtl/mera400f/` |
| Control panel logic, timer | mera400f (`pk.v`, `timer.v`) | `rtl/mera400f/` |
| MX-16 CPU changes (menu: Machine) | after em400, see `rtl/mera400f/README.md` | `rtl/mera400f/` |
| Interface (bus) | the CPU, the character channel and MULTIX take the bus in turn | `rtl/mera400.sv` |
| Memory | 2 Elwro-like modules of 32k words and 2 MEGA modules of 64k words in block RAM, MEGA PROM | `rtl/mem.sv` |
| MULTIX, channel 1 (MX-16 only) | PicoRV32 processor with 16 kB of memory and a program in C | `rtl/multix.sv`, `firmware/` |
| Winchester disk, MULTIX line 28 | 615 x 4 x 16 sectors of 512 bytes in an image file | `rtl/multix.sv` |
| Character channel, number 15 | channel commands, interrupts one at a time | `rtl/cchar.sv` |
| UZ-DAT with a terminal, device 4 (or 0) | half-duplex line, 2 ms to turn around | `rtl/uzdat.sv` |
| MECLO-400 real-time clock, device 0 | month, day, hour, minute, second, set from the MiSTer; 2 Hz interrupt; its 256-byte PROM comes from `boot.rom` | `rtl/meclo.sv` |
| UZ-FX with SP45DE, device 2 (device 6 in the MX-16) | 4 drives of 8" floppies | `rtl/uzfx.sv`, `rtl/floppy_sd.sv` |
| Terminal | 80x24 with 200 lines kept for scrolling back, the panel picture and the memory monitor, 640x480 at 60 Hz | `rtl/terminal.sv` |
| Keyboard | PC keyboard to characters and panel keys (F1 or Alt), scrolling with Page Up, Page Down and the mouse wheel | `rtl/keyboard.sv` |
| Local echo (menu) | typed characters go to the screen between printed ones | `rtl/echo.sv` |
| Panel key sequences | reset, program load, boot | `rtl/panel_seq.sv` |

Everything runs on one 50 MHz clock. The CPU options are those of the em400 emulator's default machine:
IN and OU are legal in user programs, the CPU stops when the operating system touches memory that is not
there, the timer period is 10 ms.

## Speed

A simple instruction takes about 24 clocks, 0.47 µs: about 5 times faster than the real machine (2.6 µs).
With **Speed: Original** the memory answers 105 clocks later, and a simple instruction takes about 2.6 µs.
Instructions that read or write memory more than once are then slower than they were on the real machine
(by about a fifth for one more access), so this is close to the original speed, not equal to it.

## Memory

Each 4k-word frame has a register with the page (block and page number) that it answers to. `OU r, n` with
bit 15 of `n` set writes it: `r` holds the page in bits 0-3 and the block in bits 12-15; `n` holds the frame
in bits 8-10 and the module in bits 11-14. Frames 0 and 1 of module 0 are pages 0 and 1 of block 0 for good.
CLEAR and the MCL instruction take all other pages away. Memory is not cleared at reset.

### MEGA memory (MX-16)

`OU r, n` with bits 15 and 6 of `n` set configures MEGA, as in em400: the page and block in `r` as above,
the frame (0-15) in bits 7-10 of `n`, the module in bits 11-14, and flags in bits 0-5: free the page, show or hide the PROM, end of allocation. The modules have the numbers
15 and 14. The PROM (4096 words, from `boot.rom`) is page 15 of block 0 until the program hides it; only
CLEAR on the panel shows it again. A page that both an Elwro and a MEGA module answer to is served by Elwro.
As an MX-16 the machine has one Elwro module, as a MERA-400 two, and no MEGA.

## MULTIX

The real MULTIX is a peripheral processor with its own program in ROM. Here a PicoRV32 processor (RV32I)
runs a program written in C (`firmware/multix.c`, about 4 kB) that follows the MULTIX of em400: the
configuration command with its checks, the interrupt queue, attach, detach, status, transmit, abort, and
the Winchester protocol (read, write, format, park). The channel commands that must answer at once
(reset, interrupt specification, existence test) are in logic; other commands go through a 16-entry queue
to the program. The program reads and writes the memory of the machine as a bus master.
Lines other than the Winchester can be configured, but have no devices: a transmission to a floppy line
ends with "no disk", to a terminal line with "transmission finished". Initialisation after a reset takes
0.7 s, as in em400.

## I/O addresses

The argument `n` of IN and OU: command in bits 0-5, device in bits 8-10, channel in bits 11-14, bit 15 = 0.
A device that is not there gives no answer, and the CPU raises ALARM after 10 µs.

## Terminal

A plain glass teletype: printable characters, CR, LF, BS, TAB, FF (clears the screen) and BEL. Bit 7 of
a character (parity) is ignored. At the end of a line the cursor goes to the next one.

## Floppies

An image is 256 256 bytes: 77 tracks x 26 sectors x 128 bytes, one side, sector 1 of track 0 first. This is
the format of the em400 emulator. Sectors are read and written on the SD card as they are used.

The boot program is on track 1 from sector 1, in the binary load format: three bytes a word, with data in
the low 4, 6 and 6 bits, bit 6 marking a byte that counts, and bits 6 and 4 together in the first byte of a word marking the end.

## What is missing

- Devices on the other MULTIX lines (terminals, floppies, printers), the PLIX peripheral processor,
  MERA 9425 disks, tape.
- More than 2 MEGA modules (the block RAM of the FPGA is full with them).
- The second CPU.
- Memory parity errors and power failure interrupts never happen.
