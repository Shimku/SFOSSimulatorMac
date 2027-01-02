#!/usr/bin/env python3
"""Drive the Sailfish VM through QMP: screenshots and absolute touch input.
  qmp.py SOCK tap X Y            (pixel coords on the current screen)
  qmp.py SOCK swipe X1 Y1 X2 Y2 [ms]
  qmp.py SOCK key KEY [KEY...]   (QEMU qcode names, e.g. ret, esc, a, ctrl+a)
  qmp.py SOCK type TEXT          (types TEXT on a US keyboard layout)
  qmp.py SOCK shot OUT.png
  qmp.py SOCK cmd JSON
"""
import json, os, socket, subprocess, sys, time

W, H = 720, 1600   # replaced by the running screen profile (sfsim writes it next to the socket)

class QMP:
    def __init__(self, path):
        self.s = socket.socket(socket.AF_UNIX); self.s.connect(path)
        self.f = self.s.makefile('rw')
        json.loads(self.f.readline())
        self.call('qmp_capabilities')
    def call(self, cmd, **args):
        self.f.write(json.dumps({'execute': cmd, 'arguments': args}) + '\n'); self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if 'event' in r: continue
            if 'error' in r: raise SystemExit(f"QMP {cmd}: {r['error']}")
            return r.get('return')
    def events(self, evs): self.call('input-send-event', events=evs)
    def move(self, x, y):
        self.events([{'type': 'abs', 'data': {'axis': 'x', 'value': int(x * 32767 / (W - 1))}},
                     {'type': 'abs', 'data': {'axis': 'y', 'value': int(y * 32767 / (H - 1))}}])
    def btn(self, down): self.events([{'type': 'btn', 'data': {'down': down, 'button': 'left'}}])

# US keyboard: character -> QEMU qcodes
_PLAIN = {' ': 'spc', '-': 'minus', '=': 'equal', '[': 'bracket_left', ']': 'bracket_right',
          ';': 'semicolon', "'": 'apostrophe', '`': 'grave_accent', '\\': 'backslash',
          ',': 'comma', '.': 'dot', '/': 'slash', '\n': 'ret', '\t': 'tab'}
_SHIFT = {'!': '1', '@': '2', '#': '3', '$': '4', '%': '5', '^': '6', '&': '7', '*': '8',
          '(': '9', ')': '0', '_': 'minus', '+': 'equal', '{': 'bracket_left', '}': 'bracket_right',
          ':': 'semicolon', '"': 'apostrophe', '~': 'grave_accent', '|': 'backslash',
          '<': 'comma', '>': 'dot', '?': 'slash'}

def typekey(ch):
    if 'a' <= ch <= 'z' or '0' <= ch <= '9': return [ch]
    if 'A' <= ch <= 'Z': return ['shift', ch.lower()]
    if ch in _PLAIN: return [_PLAIN[ch]]
    if ch in _SHIFT: return ['shift', _SHIFT[ch]]
    return None

def main():
    global W, H
    try:
        W, H = map(int, open(os.path.join(os.path.dirname(sys.argv[1]), "screen")).read().split())
    except (OSError, ValueError):
        pass
    q = QMP(sys.argv[1]); op = sys.argv[2]; a = sys.argv[3:]
    if op == 'tap':
        q.move(float(a[0]), float(a[1])); time.sleep(0.03); q.btn(True); time.sleep(0.08); q.btn(False)
    elif op == 'swipe':
        x1, y1, x2, y2 = map(float, a[:4]); ms = int(a[4]) if len(a) > 4 else 300; n = max(8, ms // 16)
        q.move(x1, y1); time.sleep(0.03); q.btn(True)
        for i in range(1, n + 1):
            q.move(x1 + (x2 - x1) * i / n, y1 + (y2 - y1) * i / n); time.sleep(ms / 1000 / n)
        q.btn(False)
    elif op == 'type':
        for ch in ' '.join(a):
            k = typekey(ch)
            if k is None:
                print(f"skipping {ch!r}: no US-keyboard key for it", file=sys.stderr); continue
            q.call('send-key', keys=[{'type': 'qcode', 'data': x} for x in k]); time.sleep(0.03)
    elif op == 'key':
        # QEMU's names (qcodes), and the ones people type for them
        alias = {'enter': 'ret', 'return': 'ret', 'escape': 'esc', 'space': 'spc', 'del': 'delete',
                 'pageup': 'pgup', 'pagedown': 'pgdn', 'control': 'ctrl', 'option': 'alt', 'opt': 'alt',
                 'cmd': 'meta_l', 'command': 'meta_l', 'super': 'meta_l', 'meta': 'meta_l', 'win': 'meta_l'}
        for k in a:
            codes = [alias.get(x.lower(), x.lower()) for x in k.split('+')]
            try:
                q.call('send-key', keys=[{'type': 'qcode', 'data': x} for x in codes]); time.sleep(0.05)
            except SystemExit as e:
                if 'does not accept value' not in str(e):
                    raise
                raise SystemExit(f"unknown key {k!r}: try ret, esc, backspace, tab, spc, delete, up, down, left, right, "
                                 "home, end, pgup, pgdn, f1-f12, a-z, 0-9, or combinations like ctrl+a, shift+tab")
    elif op == 'shot':
        # QEMU writes the PNG itself (7.1 and later), so no imaging library is needed on the Mac
        out = os.path.abspath(a[0])
        try:
            q.call('screendump', filename=out, format='png')
        except SystemExit:   # an older QEMU: its PPM, converted
            ppm = out[:-4] + '.ppm'
            q.call('screendump', filename=ppm)
            subprocess.run(['sips', '-s', 'format', 'png', ppm, '--out', out], capture_output=True)
            os.remove(ppm)
        print(out)
    elif op == 'cmd':
        print(json.dumps(q.call(**json.loads(a[0])), indent=1))

main()
