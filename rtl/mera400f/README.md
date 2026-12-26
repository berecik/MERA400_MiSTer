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

The logic is unchanged.
