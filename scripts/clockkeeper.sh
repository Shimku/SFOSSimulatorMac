#!/bin/bash
# Keeps the running simulator's clock on the Mac's. The phone's clock stands still while the Mac
# sleeps (as when QEMU pauses), so after the lid has been closed it would lag by the nap's length;
# this checks every 20 s and corrects it once it is off by more than half a second.
# Started by sfsim start, next to QEMU; ends with it.   clockkeeper.sh QEMU_PID SSH_COMMAND...
pid="$1"; shift
HERE="$(cd "$(dirname "$0")" && pwd)"
while kill -0 "$pid" 2>/dev/null; do
  sleep 20
  kill -0 "$pid" 2>/dev/null || break
  python3 "$HERE/timesync.py" --if-off 0.5 "$@" >/dev/null 2>&1 || true
done
