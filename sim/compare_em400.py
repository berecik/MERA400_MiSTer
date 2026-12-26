#!/usr/bin/env python3
"""Runs a program in the em400 emulator and in the simulated core (obj_sys/test_sys), types the
same text on the terminal of both, and compares what they print.
usage: compare_em400.py em400-binary program.bin ["text to type"]
The text is typed slowly: the terminal line is half-duplex, and a key pressed while the
computer prints is lost on the real machine too."""
import os, socket, subprocess, sys, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
PORT = 32104
INI = """[general]
machine = mera400
timing = all
[log]
enabled = false
[sound]
enabled = false
[machine.mera400]
name = MERA-400
memory.elwro_modules = 2
channel.15 = char
dev.15.4.type = terminal
dev.15.4.port = %d
dev.15.4.speed = 9600
""" % PORT

def em400(app, prog, text):
    with tempfile.NamedTemporaryFile('w', suffix='.ini', delete=False) as f: f.write(INI)
    p = subprocess.Popen([app, '-u', 'cmd', '-c', f.name], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                         bufsize=1, env=dict(os.environ, QT_QPA_PLATFORM='offscreen'))
    def cmd(c):
        p.stdin.write(c + '\n'); return p.stdout.readline()
    time.sleep(1)
    for c in ('CLEAR', 'LOAD 0 0 ' + os.path.abspath(prog), 'REG IC 0'): cmd(c)
    s = socket.create_connection(('127.0.0.1', PORT), timeout=5); s.settimeout(0.3)
    cmd('START')
    out = b''
    def rd(t):
        nonlocal out
        end = time.time() + t
        while time.time() < end:
            try: out += s.recv(4096)
            except socket.timeout: pass
    rd(1.5)
    for ch in text.encode():
        s.send(bytes([13 if ch == 10 else ch])); rd(0.3)
    rd(1)
    cmd('QUIT'); os.unlink(f.name)
    return out

def core(prog, text):
    a = [os.path.join(HERE, 'obj_sys', 'test_sys'), '-bin', os.path.abspath(prog), '-ms', '200']
    for ch in text: a += ['-type', ch, '-ms', '30']
    a += ['-ms', '100', '-text']
    return subprocess.run(a, capture_output=True, cwd=os.path.join(HERE, '..')).stdout

app, prog = sys.argv[1:3]; text = sys.argv[3] if len(sys.argv) > 3 else ''
a, b = em400(app, prog, text.upper()), core(prog, text)
print('em400:', a); print('core: ', b)
print('SAME' if a == b else 'DIFFERENT'); sys.exit(a != b)
