"""Backend for @NAME@. QML calls these through PyOtherSide:

    app.py.call("app.greet", ["Ada", 1], function (result) { ... })

Python 3.11, stdlib (json, sqlite3, urllib.request, datetime, ...). Return str,
int, float, bool, list or dict. For long work, use a thread and
pyotherside.send(); QML gets those in Python.onReceived.
"""
import datetime
import os
import sys
import syslog

# The app runs in Sailfish's sandbox: it may only write here (and read its own files).
DATA_DIR = os.path.expanduser("~/.local/share/@ORG@/@ID@")
os.makedirs(DATA_DIR, exist_ok=True)


class _Log:
    """Apps started from the home screen have no terminal, so print() would go nowhere.
    This sends print() output and Python errors to the system log (sfsim logs shows it)."""
    buf = ""

    def write(self, text):
        self.buf += text
        while "\n" in self.buf:
            line, self.buf = self.buf.split("\n", 1)
            if line.strip():
                syslog.syslog(line)

    def flush(self):
        pass


syslog.openlog("@ID@")
sys.stdout = sys.stderr = _Log()


def greet(name, taps):
    print("greet called with", repr(name), taps)
    name = (name or "").strip() or "stranger"
    now = datetime.datetime.now().strftime("%H:%M")
    return f"Hi {name}! It is {now}. You tapped {taps} time(s)."
