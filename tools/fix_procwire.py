#!/usr/bin/env python3
# Makes the mera400f sources legal for strict tools: a signal assigned in an always block
# must be a variable ("reg"), not a net. Reads the Verilator PROCASSWIRE errors and fixes the declarations.
import re, subprocess, sys, glob, collections
files = [f for f in sorted(glob.glob('rtl/mera400f/*.v'))] + sorted(glob.glob('rtl/*.sv'))
for round in range(10):
    out = subprocess.run(['verilator', '--lint-only', '-Wno-fatal', '-Wno-ASCRANGE', '-Wno-WIDTH', '-Wno-style',
                          '--error-limit', '5000', '--top-module', 'mera400'] + files, capture_output=True, text=True).stderr
    todo = collections.defaultdict(set)
    for m in re.finditer(r"PROCASSWIRE: (\S+?):\d+:\d+: .*?: '([^']+)'", out):
        todo[m.group(1)].add(m.group(2))
    if not todo:
        break
    for f, names in todo.items():
        src = open(f).read().split('\n'); left = set(names)
        for i, line in enumerate(src):
            m = re.match(r'^(\s*)(output|wire)(\s+)((?:\[[^\]]+\]\s*)?)(.*)$', line)
            if not m or 'reg' in line.split('//')[0].split(): continue
            ind, kind, sp, rng, rest = m.groups()
            code = rest.split('//')[0]
            ids = [x.strip() for x in re.sub(r'[;,)]\s*$', '', code.strip()).split(',')]
            if kind == 'wire' and '=' in code: continue
            if not all(re.fullmatch(r'[A-Za-z_$][\w$]*', x) for x in ids): continue
            hit = [x for x in ids if x in left]
            if not hit: continue
            if len(hit) == len(ids):
                src[i] = f'{ind}{"output reg" if kind == "output" else "reg"}{sp}{rng}{rest}'
            elif kind == 'wire':
                keep = [x for x in ids if x not in hit]
                src[i] = f'{ind}wire {rng}{", ".join(keep)}; reg {rng}{", ".join(hit)};'
            else:
                continue
            left -= set(hit)
        open(f, 'w').write('\n'.join(src))
        if left: print('not fixed in', f, sorted(left))
print(out[-3000:] if 'Error' in out else 'clean of errors')
