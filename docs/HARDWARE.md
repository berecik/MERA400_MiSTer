# Hardware of the core

[Wersja polska](HARDWARE.pl.md)

## The machine

| Part | In the core | File |
|---|---|---|
| CPU with AWP (floating point) | mera400f, unchanged logic | `rtl/mera400f/` |
| Control panel logic, timer | mera400f (`pk.v`, `timer.v`) | `rtl/mera400f/` |
| Interface (bus) | one CPU and one channel take the bus in turn | `rtl/mera400.sv` |
| Memory | 2 Elwro-like modules of 32k words in block RAM | `rtl/mem.sv` |
| Character channel, number 15 | channel commands, interrupts one at a time | `rtl/cchar.sv` |
| UZ-DAT with a terminal, device 4 (or 0) | half-duplex line, 2 ms to turn around | `rtl/uzdat.sv` |
| UZ-FX with SP45DE, device 2 | 4 drives of 8" floppies | `rtl/uzfx.sv`, `rtl/floppy_sd.sv` |
| Terminal | 80x25, 640x480 at 60 Hz | `rtl/terminal.sv` |
| Keyboard | PC keyboard to characters and panel keys | `rtl/keyboard.sv` |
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

- MULTIX and PLIX peripheral processors, Winchester and MERA 9425 disks, tape: so no CROOK-5 yet.
- MEGA memory and the MX-16 CPU changes.
- The second CPU.
- Memory parity errors and power failure interrupts never happen.
