#!/usr/bin/env python3
"""Builds rtl/font.hex (256 glyphs of 8x16, one byte per line of a glyph) from the console
font Lat2-Terminus16 (Terminus Font, SIL Open Font License 1.1) and adds the lamp glyphs
of the control panel: 0x01 lamp, 0x02 lamp rim, 0x03-0x06 frame pieces."""
import gzip, struct, sys
src = sys.argv[1] if len(sys.argv) > 1 else '/usr/share/kbd/consolefonts/Lat2-Terminus16.psfu.gz'
d = gzip.open(src, 'rb').read()
if d[:2] == b'\x36\x04':                        # PSF1
    mode, h = d[2], d[3]; n = 512 if mode & 1 else 256; off = 4; w = 8
    glyphs = [d[off + i*h: off + (i+1)*h] for i in range(n)]
    table = d[off + n*h:]; uni = {}; i = g = 0
    while i + 1 < len(table) and g < n:
        c = struct.unpack_from('<H', table, i)[0]; i += 2
        if c == 0xffff: g += 1
        elif c != 0xfffe: uni.setdefault(c, g)
else:                                             # PSF2
    magic, ver, hdr, flags, n, size, h, w = struct.unpack_from('<IIIIIIII', d, 0)
    glyphs = [d[hdr + i*size: hdr + (i+1)*size] for i in range(n)]
    uni = {}; g = 0; cur = b''
    for b in d[hdr + n*size:]:
        if b == 0xff:
            for part in cur.split(b'\xfe')[:1]:
                for ch in part.decode('utf-8', 'ignore'): uni.setdefault(ord(ch), g)
            g += 1; cur = b''
        else: cur += bytes([b])
assert h == 16 and w == 8, (w, h)
font = [bytes(16)] * 256
for c in range(0x20, 0x7f): font[c] = glyphs[uni[c]]
def art(rows): return bytes(int(r.replace('.', '0').replace('#', '1'), 2) for r in rows)
font[1] = art(['........', '........', '..####..', '.######.', '.######.', '########', '########', '########',
               '########', '########', '########', '.######.', '.######.', '..####..', '........', '........'])
font[2] = art(['........', '........', '..####..', '.#....#.', '.#....#.', '#......#', '#......#', '#......#',
               '#......#', '#......#', '#......#', '.#....#.', '.#....#.', '..####..', '........', '........'])
font[3] = art(['........'] * 7 + ['########', '########'] + ['........'] * 7)       # horizontal line
font[4] = art(['...##...'] * 16)                                                  # vertical line
font[5] = art(['########'] * 16)                                                  # full block
with open('rtl/font.hex', 'w') as f:
    for g in font:
        for b in g: f.write('%02x\n' % b)
print('rtl/font.hex written')
