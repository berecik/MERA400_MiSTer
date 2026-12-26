#!/usr/bin/env python3
"""Builds rtl/panel.hex: the picture of the control panel shown under the terminal screen,
5 rows of 80 cells. A cell is 16 bits: kind (4), index (4), character (8).
kind: 0 text, 1 title, 2 data lamp, 3 key lamp, 4 indicator lamp, 5 register name, 6 focus mark."""
rows = [[(0, 0, 3)] * 80 for _ in range(1)] + [[(0, 0, 32)] * 80 for _ in range(4)]
def put(r, c, s, kind=0, idx=0):
    for i, ch in enumerate(s): rows[r][c + i] = (kind, idx, ord(ch))
    return c + len(s)
put(0, 3, ' MERA-400 ', 1)
put(0, 56, ' F1: KEYS TO PANEL ', 6)
put(1, 2, 'DATA'); put(2, 2, 'W'); put(3, 2, 'KEYS')
for i in range(16):
    c = 8 + 3 * i + (i // 4 if False else 0)
    put(1, c, '%2d' % i)
    rows[2][c + 1] = (2, i, 1)
    rows[3][c + 1] = (3, i, 1)
for i, n in enumerate(['R0', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'IC', 'AC', 'AR', 'IR', 'SR', 'RZ', 'KB']):
    put(1 + i // 8, 57 + 3 * (i % 8), n, 5, i)
c = 2
for i, n in enumerate(['MODE', 'STOP*N', 'CLOCK', 'Q', 'P', 'MC', 'IRQ', 'RUN', 'WAIT', 'ALARM']):
    c = put(4, c, n) + 1
    rows[4][c] = (4, i, 1); c += 3
put(3, 57, 'F2 START  F3 STEP', 0)
with open('rtl/panel.hex', 'w') as f:
    for r in rows:
        for k, i, ch in r: f.write('%04x\n' % (k << 12 | i << 8 | ch))
    for _ in range(512 - 400): f.write('0020\n')
for r in rows: print(''.join(chr(ch) if ch >= 32 else 'o-#'[min(ch,3)-1] for _, _, ch in r))
