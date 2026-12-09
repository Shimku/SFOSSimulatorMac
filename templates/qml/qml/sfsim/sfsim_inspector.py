"""Python side of Inspector.qml: answers sfsim requests (screen contents, clipboard) in the
simulator only. Requests arrive in /tmp/sfsim-ui-request as JSON: {"token", "cmd", "text"}."""
import json
import os

REQUEST = "/tmp/sfsim-ui-request"
_last = None


def enabled():
    # /etc is hidden inside the app sandbox; this path is visible there
    return os.path.exists("/usr/libexec/sailfish-sim/sfsim-guest")


def pending():
    """A new, unanswered request as a dict, or None."""
    try:
        raw = open(REQUEST).read().strip()
    except OSError:
        return None
    if not raw:
        return None
    try:
        req = json.loads(raw)
    except ValueError:
        req = {"token": raw, "cmd": "ui"}
    if req.get("token") == _last:
        return None
    return req


def answer(token, data):
    global _last
    _last = token
    path = "/tmp/sfsim-ui-%s.json" % token
    with open(path + ".tmp", "w") as f:
        f.write(data)
    os.replace(path + ".tmp", path)
