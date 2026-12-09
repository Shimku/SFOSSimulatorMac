#!/usr/bin/env python3
"""Run a shell command on the VM's serial root console: serial.py SOCK 'cmd' [timeout]"""
import socket, sys, time, uuid
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); s.settimeout(0.3)
tag = uuid.uuid4().hex[:8]
s.send(f"\nstty cols 4000 2>/dev/null; echo BEGIN-{tag}; {sys.argv[2]}; echo END-{tag}\n".encode())
buf = b""; end = time.time() + float(sys.argv[3] if len(sys.argv) > 3 else 20)
while time.time() < end:
    try: buf += s.recv(65536)
    except socket.timeout: pass
    lines = buf.decode(errors="replace").replace("\r", "").split("\n")
    if f"END-{tag}" in lines: break
lines = buf.decode(errors="replace").replace("\r", "").split("\n")
try: print("\n".join(lines[lines.index(f"BEGIN-{tag}") + 1:lines.index(f"END-{tag}")]))
except ValueError: print("\n".join(lines))
