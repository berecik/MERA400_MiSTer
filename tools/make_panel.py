#!/usr/bin/env python3
"""Builds rtl/panel.hex: the picture of the control panel shown under the terminal screen,
8 rows of 80 cells. A cell is 16 bits: kind (4), index (4), character (8).
kind: 0 text, 1 title, 2 data lamp, 3 key lamp, 4 indicator lamp, 5 register name,
6 lit with the keyboard on the panel, 7 lit with the keyboard on the terminal, 10 lit when the text is scrolled back,
11 text shown only with the help (keyboard on the panel, or Alt held). 12 hex digit idx of memory monitor word
number (character), 13 hex digit idx of the address of that word. Without the help only the first 5 rows are shown."""
rows = [[(0, 0, 3)] * 80 for _ in range(1)] + [[(0, 0, 32)] * 80 for _ in range(7)]
def put(r, c, s, kind=0, idx=0):
    assert c + len(s) <= 80, s
    for i, ch in enumerate(s): rows[r][c + i] = (kind, idx, ord(ch))
    return c + len(s)
c = put(0, 1, ' MERA-400 ', 1)
c = put(0, c + 1, ' F1 KEYBOARD:')
c = put(0, c, ' TYPING ', 7)
c = put(0, c, ' PANEL ', 6)
c = put(0, c, ' ')
c = put(0, c + 1, ' ALT+KEY: PANEL ')
c = put(0, c + 1, ' PGUP PGDN')
c = put(0, c, ' SCROLL ', 10)
put(1, 1, 'DATA'); put(2, 1, 'W'); put(3, 1, 'KEYS')
for i in range(16):
    c = 7 + 3 * i
    put(1, c, '%2d' % i)
    rows[2][c + 1] = (2, i, 1)
    rows[3][c] = (11, 0, ord('QWERTYUIASDFGHJK'[i]))     # the key that moves this switch
    rows[3][c + 1] = (3, i, 1)
for i, n in enumerate(['R0', 'R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7', 'IC', 'AC', 'AR', 'IR', 'SR', 'RZ', 'KB']):
    put(1 + i // 8, 56 + 3 * (i % 8), n, 5, i)
put(3, 56, 'ARROWS REG. BKSP KEYS=0', 11)
c = 1
for i, n in enumerate(['F4 MODE', 'N STOP*N', 'C CLOCK', 'Q', 'P', 'MC', 'IRQ', 'RUN', 'WAIT', 'ALARM']):
    if ' ' in n: put(4, c, n.split()[0], 11); c = put(4, c + len(n.split()[0]) + 1, n.split()[1]) + 1
    else: c = put(4, c, n) + 1
    rows[4][c] = (4, i, 1); c += 2
put(5, 1, 'F2 START F3 STEP F5 CLEAR F6 LOAD F7 FETCH F8 STORE F9 CYCLE F10 BIN F11 OPRQ', 11)
for r in range(2):
    put(6 + r, 1, 'MEM' if r == 0 else '', 11)
    for d in range(4): rows[6 + r][5 + d] = (13, d, 8 * r)
    for w in range(8):
        for d in range(4): rows[6 + r][11 + 5 * w + d] = (12, d, 8 * r + w)
put(6, 53, 'M: ADDRESS FROM KEYS', 11)
put(7, 53, ', AND . : BACK, FORWARD', 11)
with open('rtl/panel.hex', 'w') as f:
    for r in rows:
        for k, i, ch in r: f.write('%04x\n' % (k << 12 | i << 8 | ch))
    for _ in range(1024 - 640): f.write('0020\n')
for r in rows: print(''.join(chr(ch) if ch >= 32 else 'o-#'[min(ch,3)-1] if k < 12 else 'x' for k, _, ch in r))
