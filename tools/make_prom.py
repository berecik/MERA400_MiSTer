#!/usr/bin/env python3
"""Makes boot.rom from the copies kept in the sources of the em400 emulator: the MEGA memory PROM of the
MX-16 (4096 words, high byte first) and, when given, the PROM of the MECLO real-time clock after it
(256 bytes). The PROMs themselves are not part of this repository.
usage: make_prom.py zrodla/em400/src/mem/mega_prom.c boot.rom [zrodla/em400/src/io/cchar/meclo_prom.c]"""
import re, sys
src = open(sys.argv[1]).read()
body = src[src.index('{') + 1:src.rindex('}')]
words = [int(x, 16) for x in re.findall(r'0x([0-9a-fA-F]+)', body)]
assert len(words) <= 4096, len(words)
words += [0] * (4096 - len(words))
data = b''.join(bytes([w >> 8, w & 255]) for w in words)
if len(sys.argv) > 3:
    src = open(sys.argv[3]).read()
    clock = [int(x, 16) for x in re.findall(r'0x([0-9a-fA-F]+)', src[src.index('{') + 1:src.rindex('}')])]
    assert len(clock) <= 256, len(clock)
    data += bytes(clock + [0] * (256 - len(clock)))
open(sys.argv[2], 'wb').write(data)
print('%s: %d bytes' % (sys.argv[2], len(data)))
