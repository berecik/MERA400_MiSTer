#!/usr/bin/env python3
"""Makes boot.rom (the MEGA memory PROM of the MX-16, 4096 words, high byte first) from the copy
kept in the sources of the em400 emulator. The PROM itself is not part of this repository.
usage: make_prom.py zrodla/em400/src/mem/mega_prom.c boot.rom"""
import re, sys
src = open(sys.argv[1]).read()
body = src[src.index('{') + 1:src.rindex('}')]
words = [int(x, 16) for x in re.findall(r'0x([0-9a-fA-F]+)', body)]
assert len(words) <= 4096, len(words)
words += [0] * (4096 - len(words))
open(sys.argv[2], 'wb').write(b''.join(bytes([w >> 8, w & 255]) for w in words))
print('%s: %d words' % (sys.argv[2], len(words)))
