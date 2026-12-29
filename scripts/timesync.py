#!/usr/bin/env python3
"""Set the simulator's clock to the Mac's, to within a few milliseconds.
  timesync.py SSH_COMMAND...      e.g. timesync.py ssh -p 2223 -i KEY root@127.0.0.1

The guest RTC only counts whole seconds, and a resumed phone's clock stopped when it was saved.
This runs a small Python loop in the guest (as root) over one ssh session and does an NTP-style
exchange: the Mac notes its time before (t0) and after (t1) asking for the guest's time g; with
the fastest of several round trips, the guest is off by g - (t0 + t1) / 2. The guest then shifts
its clock by that much. Prints the correction and the round trip.
"""
import base64, subprocess, sys, time

GUEST = r'''
import sys, time
for line in sys.stdin:
    if line.startswith("set "):
        time.clock_settime(time.CLOCK_REALTIME, time.time() + float(line[4:]))
        print("ok", flush=True)
        break
    print("%.6f" % time.time(), flush=True)
'''


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    code = base64.b64encode(GUEST.encode()).decode()
    cmd = sys.argv[1:] + ["python3 -u -c 'exec(__import__(\"base64\").b64decode(\"%s\"))'" % code]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    best = None
    for _ in range(8):
        t0 = time.time()
        p.stdin.write("t\n"); p.stdin.flush()
        line = p.stdout.readline()
        t1 = time.time()
        if not line:
            sys.exit("timesync: no answer from the guest")
        rtt, off = t1 - t0, float(line) - (t0 + t1) / 2
        if best is None or rtt < best[0]:
            best = (rtt, off)
    p.stdin.write("set %.6f\n" % -best[1]); p.stdin.flush()
    ok = p.stdout.readline().strip() == "ok"
    p.stdin.close(); p.wait(timeout=5)
    if not ok:
        sys.exit("timesync: the guest did not set its clock")
    print("corrected %+.3f s (round trip %.1f ms)" % (-best[1], best[0] * 1000))


if __name__ == "__main__":
    main()
