#!/usr/bin/env python3
"""Runs the em400 functional tests on the simulated FPGA machine (obj_cpu/test_cpu).
usage: run_tests.py [-v] [test.asm or directory ...]   (default: the whole em400 suite)"""
import os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
Z = os.path.join(HERE, '..', 'zrodla')
TESTS = os.path.join(Z, 'em400', 'tests')
EMAS = os.path.join(Z, 'prefix', 'bin', 'emas')
ENV = dict(os.environ, LD_LIBRARY_PATH=os.path.join(Z, 'prefix', 'lib'))
SIM = os.path.join(HERE, 'obj_cpu', 'test_cpu')
MAX = os.environ.get('MAXCYCLES', '40000000')
PROM = os.path.join(Z, 'boot.rom')
MEGA = ['-mega', '-prom', PROM]
CONFIGS = {'configs/minimal.ini': ['-elwro', '2'], 'configs/meclo.ini': ['-termdev', '4', '-prom', PROM, '-rtc', '1227193700'], 'configs/uzdat.ini': [], 'configs/flop8_empty.ini': ['-floppy', 'empty'],
           'configs/flop8_prewrite.ini': ['-floppy', 'prewrite'], 'configs/flop8-no-floppy.ini': [],
           'configs/mega_max.ini': MEGA, 'configs/mod_mega_max.ini': MEGA + ['-mod'],
           'configs/mod-noclock.ini': ['-mod', '-elwro', '3'], 'configs/mod.ini': ['-mod', '-elwro', '3', '-multix'],
           'configs/multix.ini': ['-mod', '-multix'], 'configs/multix-timing-all.ini': ['-mod', '-multix', '-mxslow'],
           'configs/winchester0.ini': ['-mod', '-multix', '-hdline', '0', '-winch', 'fill'],
           'configs/winchester1.ini': ['-mod', '-multix', '-hdline', '0', '-winch', 'new']}

def num(t):
    t = t.group(0)
    return str(int(t, 8)) if re.fullmatch(r'0[0-7]+', t) else t

def evaluate(expr, st, mem, raw):
    def m(seg, a):
        page = (seg << 4 | a >> 12) & 255
        if page not in mem: raise ValueError('no memory')
        o = mem[page] + 2 * (a & 0xfff)
        return raw[o] << 8 | raw[o + 1]
    e = re.sub(r'\b0[xX][0-9a-fA-F]+\b|\b0[bB][01]+\b|\b\d+\b', num, expr.strip())
    e = re.sub(r'\brz\s*\[\s*(\d+)\s*\]', lambda g: '((rz32 >> (31-%s)) & 1)' % g.group(1), e, flags=re.I)
    e = re.sub(r'\[\s*([^\]:]+):([^\]]+)\]', r'M(\1,\2)', e)
    e = re.sub(r'\[\s*([^\]]+)\]', r'M(0,\1)', e)
    env = {k.lower(): v for k, v in st.items()}
    r0 = env['r0']
    env['rz32'] = env['rz']; env['rz'] = (env['rz'] >> 16 & 0xfff0) | (env['rz'] & 15)
    env.update(sr=env['rm'] << 6 | env['q'] << 5 | env['bs'] << 4 | env['nb'], M=m,
               z=r0 >> 15 & 1, m=r0 >> 14 & 1, v=r0 >> 13 & 1, c=r0 >> 12 & 1)
    names = dict(env); names.update({k.upper(): v for k, v in env.items() if k != 'm'}); names['M'] = m
    if re.fullmatch(r'\s*[Mm]\s*', expr): return r0 >> 14 & 1
    return int(eval(e, {'__builtins__': {}}, names)) & 0xffff

def run(path, verbose):
    src = open(path, encoding='latin-1').read()
    d = re.findall(r'^[ \t]*;[ \t]*(CONFIG|XPCT|PRECMD|TIMEOUT|RESUME|XPCT_ERR|XPCT_CMD)[ \t]+(.+?)[ \t]*$', src, re.M)
    args, xpct = [], []
    for k, v in d:
        if k == 'CONFIG':
            if v not in CONFIGS: return 'SKIP', 'needs ' + v
            args += CONFIGS[v]
        elif k == 'XPCT':
            e, _, val = v.rpartition(':'); xpct.append((e.strip(), int(val, 0) & 0xffff))
        elif k == 'PRECMD':
            u = v.upper().split()
            if u[:2] == ['CLOCK', 'ON']: args.append('-clock')
            elif u[:2] == ['CLOCK', 'OFF']: pass
            elif u[:2] == ['REG', 'KB']: args += ['-keys', u[2]]
            elif u[:2] == ['REG', 'IC']: args += ['-ic', u[2]]
            else: return 'SKIP', 'needs ' + v
        elif k == 'RESUME': args += ['-resume', v]
        elif k in ('XPCT_ERR', 'XPCT_CMD'): return 'SKIP', 'needs ' + k
    if not any(k == 'CONFIG' for k, _ in d): args += CONFIGS['configs/minimal.ini']
    with tempfile.TemporaryDirectory() as t:
        b, dump = os.path.join(t, 'a.bin'), os.path.join(t, 'dump')
        p = subprocess.run([EMAS, '-D', 'EM400', '-I', os.path.join(TESTS, 'include'), '-O', 'raw', '-o', b, path],
                           capture_output=True, text=True, env=ENV, cwd=TESTS)
        if p.returncode: return 'ERROR', 'emas: ' + (p.stdout + p.stderr).strip()[:200]
        p = subprocess.run([SIM, b, '-dump', dump, '-max', MAX] + args, capture_output=True, text=True, cwd=os.path.join(HERE, '..'))
        out = p.stdout
        if not os.path.exists(dump): return 'ERROR', 'simulator: exit code %d %s' % (p.returncode, p.stderr.strip()[-200:])
        st = {}
        for l in out.splitlines():
            k, _, v = l.partition(' '); st[k] = v
        raw = open(dump, 'rb').read()
    mem, o = {}, 0
    for pg in range(256):
        o += 1
        if raw[o - 1]: mem[pg] = o; o += 8192
    if verbose: print(out)
    finish = st.pop('finish', '?')
    st = {k: int(v) for k, v in st.items()}
    bad = []
    if finish not in ('hlt 077', 'stop'): bad.append('finish=' + finish)
    names = {re.sub(r'\s', '', e).lower() for e, _ in xpct}
    if 'alarm' not in names: xpct.append(('alarm', 0))
    if not names & {'rz', 'rz[6]'}: xpct.append(('rz[6]', 0))
    for e, want in xpct:
        try: got = evaluate(e, st, mem, raw)
        except Exception as x: got = 'ERR(%s)' % x
        if got != want: bad.append('%s=%s!=%s' % (e, got, want))
    return ('FAIL', ' '.join(bad)) if bad else ('PASS', '')

def main():
    a = sys.argv[1:]; verbose = '-v' in a; a = [x for x in a if x != '-v'] or [os.path.join(TESTS, 'functional')]
    files = []
    for x in a:
        x = os.path.abspath(x)
        if os.path.isdir(x):
            for r, _, fs in os.walk(x): files += [os.path.join(r, f) for f in fs if f.endswith('.asm')]
        else: files.append(os.path.abspath(x))
    count = {}
    from concurrent.futures import ThreadPoolExecutor
    files = sorted(files)
    with ThreadPoolExecutor(12) as ex: results = list(ex.map(lambda f: run(f, verbose), files))
    for f, (r, why) in zip(files, results):
        count[r] = count.get(r, 0) + 1
        if r != 'PASS' or verbose: print('%-7s %s %s' % (r, os.path.relpath(f, TESTS), why))
    print(' '.join('%s=%d' % kv for kv in sorted(count.items())))
    return 1 if count.get('FAIL') or count.get('ERROR') else 0
sys.exit(main())
