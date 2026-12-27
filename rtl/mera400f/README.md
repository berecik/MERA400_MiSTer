# mera400f: the MERA-400 CPU

These files are the CPU of [mera400f](https://github.com/jakubfi/mera400f) by Jakub Filipowicz
(commit d08989f, 2018-05-05), a reimplementation of the MERA-400 processor that follows the original
schematics signal by signal. License: GNU GPL version 2 (`COPYING`). The author's description is in
`README.upstream.md`.

Changes made for this core (2026-12-26):

- Only the CPU, the control panel logic (`pk.v`, `timer.v`, `rot_dec.v`) and the power-on circuit (`puks.v`)
  are here. The top level, the serial control panel and I/O bridge, the 7-segment display, the SRAM memory
  and the bus module (`isk.v`, `memcfg.v`) are not used; the core has its own in `rtl/`.
- Parameters without a value got default values (`parameter X;` is refused by Verilator).
- Signals assigned inside `always` blocks are declared `reg` (they were nets, which Quartus accepted in its
  SystemVerilog-2005 mode and Verilator refuses). The script `tools/fix_procwire.py` made these edits.

Up to here the logic is unchanged.

Changes of 2026-12-27, the MX-16 processor modifications. They follow the behaviour of the
[em400](https://github.com/jakubfi/em400) emulator, not a schematic, and do nothing while the new input
`mod_present` of `cpu.v` is 0:

- `cpu.v`: the modifications are switched on by the CRON instruction in system mode (register `mod_active`)
  and off by CLEAR and MCL. Register `zc17` keeps the carry of the last address calculation (pre-modification
  or B-modification); with the modifications on, it becomes the top bit of the word address of byte
  instructions (17-bit byte addresses), except in user mode with the BS bit set.
- `pp.v`: with the modifications on, the timer raises interrupt 11 instead of 5, and serving a channel
  interrupt also masks the "extra" interrupt group (bit 4 of RM). New inputs `mod_present`, `mod_active`, `ir13`.
- `pr.v`: new output `sr_bs` (the BS bit of the status register).

Change of 2026-12-27, a fault found with BASIC under CROOK-5 on a real MiSTer:

- `fps.v`: an AWP instruction that came right after another AWP instruction (for example NRF then AF) never
  finished and the CPU could not be stopped. The state machine that gives the "AWP has done its job" pulse
  waited for `puf` to go down before it could give the next one, and `puf` stays up when the next
  instruction is an AWP one too. It now also gets ready when a new AWP job starts. `software/awptest.asm`
  has such a chain; the tests of em400 always have another instruction after each AWP instruction.
