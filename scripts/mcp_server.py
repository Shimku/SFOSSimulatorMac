#!/usr/bin/env python3
"""MCP server for the Sailfish OS simulator (stdio, JSON-RPC 2.0, stdlib only).

`sfsim mcp`. `.mcp.json` from `sfsim new`. Tools call the sfsim CLI.
"""
import base64
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFSIM = os.path.join(HERE, "sfsim")
VERSION = "0.2"
PROJECT = os.environ.get("SFSIM_PROJECT") or os.getcwd()

INSTRUCTIONS = """Sailfish OS 5.1 in a VM on this Mac.
After edits, call sailfish_run (lint, build, install, launch; it returns errors, the app log, and a screenshot). Then tap, swipe or type: each reply has a screenshot and any errors the app logged after it. sailfish_logs has the whole log.
Coordinates are pixels of the current screen (720x1600 on the default Jolla C2). QML is Qt 5.6 / ES5: let/const, arrows, template strings, ?. and ?? are syntax errors. See AGENTS.md. Use sailfish_docs for Silica."""


def sfsim(*args, timeout=300):
    try:
        r = subprocess.run([SFSIM, *map(str, args)], cwd=PROJECT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        out = r.stdout.strip()
        if r.returncode and "is not a Sailfish project" in out:
            out += "\n(give project_dir: the app's folder, the one with rpm/ in it)"
        return r.returncode, out
    except subprocess.TimeoutExpired:
        return 124, "timed out after %d s" % timeout


def screenshot_content():
    fd, png = tempfile.mkstemp(suffix=".png")
    os.close(fd)
    jpg = png[:-4] + ".jpg"
    try:
        rc, out = sfsim("shot", png, timeout=30)
        if rc != 0:
            return [{"type": "text", "text": "screenshot failed: " + out}]
        # JPEG keeps the image small for the model; coordinates stay the phone's pixels
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "80", png, "--out", jpg],
                       capture_output=True)
        path, mime = (jpg, "image/jpeg") if os.path.exists(jpg) else (png, "image/png")
        with open(path, "rb") as f:
            data = base64.b64encode(f.read()).decode()
        return [{"type": "image", "data": data, "mimeType": mime}]
    finally:
        for p in (png, jpg):
            try:
                os.remove(p)
            except OSError:
                pass


def text(s):
    return [{"type": "text", "text": s or "(no output)"}]


def project_arg(a):
    """project_dir if given, else the project sailfish_run last ran, else the folder this server started in."""
    d = a.get("project_dir") or LAST["project"] or PROJECT
    return os.path.abspath(os.path.expanduser(d))


# what in an app's log means it is broken: the same as APP_ERRORS in sfsim
APP_ERRORS = re.compile(r"ReferenceError|TypeError|SyntaxError|is not a type|unavailable|Cannot assign|is not defined"
                        r"|Traceback|python error|QML [A-Za-z]+: ")
LAST = {"project": None}   # the project sailfish_run last ran
SEEN = {}                  # project -> the error lines of its log already reported


def app_project():
    """The project sailfish_run last ran, else the one this server was started in (or above it, as sfsim finds it)."""
    if LAST["project"]:
        return LAST["project"]
    d = os.path.abspath(PROJECT)
    while not glob.glob(os.path.join(d, "rpm", "*.spec")):
        if os.path.dirname(d) == d:
            return None
        d = os.path.dirname(d)
    return d


def app_errors(proj):
    """The error lines in the app's log since its launch, in order; None if there is no log."""
    rc, out = sfsim("logs", proj, 400, timeout=20)
    return [l for l in out.splitlines() if APP_ERRORS.search(l)] if rc == 0 else None


def after_action(a, msg, delay=0.8):
    """The action's message, errors the app logged because of it, and a screenshot."""
    if not a.get("screenshot", True):
        return text(msg)
    proj = app_project()
    before = SEEN.get(proj) if proj else None
    time.sleep(delay)
    got = {}
    t = threading.Thread(target=lambda: got.update(lines=app_errors(proj))) if proj else None
    if t:
        t.start()   # read the log while the screenshot is taken
    shot = screenshot_content()
    if t:
        t.join()
        after = got.get("lines")
        if after is not None:
            SEEN[proj] = after
            left, new = {}, []
            for l in before or []:
                left[l] = left.get(l, 0) + 1
            for l in after:
                if left.get(l):
                    left[l] -= 1
                else:
                    new.append(l)
            if new:
                msg += "\n\nThe app logged errors (sailfish_logs for the whole log):\n" + "\n".join("  " + l for l in new[-20:])
    return text(msg) + shot


SHOT = {"screenshot": {"type": "boolean", "description": "return a screenshot afterwards (default true)"}}
PROJ = {"project_dir": {"type": "string", "description": "project folder (default: the one sailfish_run last ran, else the folder this server was started in)"}}

TOOLS = [
    {"name": "sailfish_run",
     "description": "Lint, build, install, launch. Starts the simulator if needed. Returns build/lint errors, the app log after launch, and a screenshot. Call after every change.",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_screenshot", "description": "Screenshot of the simulator screen, in the phone's pixels (720x1600 on the default Jolla C2 screen).",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "sailfish_tap", "description": "Tap at pixel coordinates of the screenshot.",
     "inputSchema": {"type": "object", "required": ["x", "y"],
                     "properties": {"x": {"type": "number"}, "y": {"type": "number"}, **SHOT}}},
    {"name": "sailfish_swipe",
     "description": "Swipe/drag from (x1,y1) to (x2,y2) in screenshot pixels. Scroll a list: swipe from y=1000 to y=400. Fast swipes (100 ms) flick; slow ones (600 ms) drag.",
     "inputSchema": {"type": "object", "required": ["x1", "y1", "x2", "y2"],
                     "properties": {"x1": {"type": "number"}, "y1": {"type": "number"}, "x2": {"type": "number"},
                                    "y2": {"type": "number"}, "duration_ms": {"type": "integer", "default": 300}, **SHOT}}},
    {"name": "sailfish_ui",
     "description": "Visible text, buttons, menu items, switches (with [on] or [off]) and text fields, with the pixel position of each centre. Apps from `sfsim new`.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "sailfish_tap_text",
     "description": "Tap the visible item whose text or label matches (exact match first, then substring), e.g. a button, menu item or list entry; the top one if several match (the reply says where the others are). Open pull-down menus first with sailfish_gesture pulley.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_type", "description": "Type into the focused text field (tap it first). US keyboard characters. Accents, emoji, several lines: sailfish_paste.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_paste",
     "description": "Put text on the phone's clipboard and paste it into the focused text field (tap the field first). Any characters, several lines.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_location",
     "description": "GPS position apps see through PositionSource (QtPositioning). Place name or latitude/longitude. walk_kmh: move there, one fix per second. Needs Permissions=Location in the .desktop file.",
     "inputSchema": {"type": "object", "properties": {
         "place": {"type": "string", "enum": ["london", "helsinki", "tampere", "berlin", "paris", "new-york", "san-francisco", "tokyo"]},
         "latitude": {"type": "number"}, "longitude": {"type": "number"}, "altitude": {"type": "number"},
         "walk_kmh": {"type": "number", "description": "move there at this speed, one fix per second"}}}},
    {"name": "sailfish_record",
     "description": "Record the simulator screen to a video (H.264 .mov) for the given number of seconds, while you or the user use the app. Returns the file path.",
     "inputSchema": {"type": "object", "required": ["seconds"], "properties": {
         "seconds": {"type": "number", "minimum": 1, "maximum": 600},
         "file": {"type": "string", "description": "output path (default: the Desktop)"}}}},
    {"name": "sailfish_call",
     "description": "The simulated mobile network calls the phone (the Phone app rings), or hangs up. Calls the app dials ring for 3 s, then answer; 155 is busy, 199 calls back. Answer an incoming call by swiping its handle sideways.",
     "inputSchema": {"type": "object", "properties": {
         "number": {"type": "string", "description": "caller's number (default +447700900123), or 'private' for a withheld number"},
         "name": {"type": "string", "description": "caller name from the network (ofono's Name; the Phone app shows contact names instead)"},
         "end": {"type": "boolean", "description": "the other side hangs up every call instead"}}}},
    {"name": "sailfish_sms",
     "description": "An SMS arrives from the simulated mobile network (Messages shows it; apps see it through ofono/commhistory). Any characters.",
     "inputSchema": {"type": "object", "required": ["number", "text"],
                     "properties": {"number": {"type": "string"}, "text": {"type": "string"}}}},
    {"name": "sailfish_network",
     "description": "The simulated mobile network and SIM: signal strength, registration (home, roaming, searching, denied, none), operator name, SIM in or out, a network (USSD) message; and the phone's internet on or off (off: still connected, but nothing beyond the phone answers, to test how an app copes offline). No arguments: the current state.",
     "inputSchema": {"type": "object", "properties": {
         "signal": {"type": "integer", "minimum": 0, "maximum": 100},
         "registration": {"type": "string", "enum": ["home", "roaming", "searching", "denied", "none"]},
         "operator": {"type": "string", "description": "operator name (with registration)"},
         "sim": {"type": "string", "enum": ["in", "out"]},
         "ussd": {"type": "string", "description": "a network message shown as a Service message"},
         "internet": {"type": "string", "enum": ["on", "off"]}}}},
    {"name": "sailfish_key",
     "description": "Press keys: ret, esc, backspace, delete, tab, up, down, left, right, home, end, or chords like ctrl+a. Several keys separated by spaces.",
     "inputSchema": {"type": "object", "required": ["keys"], "properties": {"keys": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_gesture",
     "description": "System gestures: home (app stays as a cover), close-app (quit the app under development), back, pulley (pull-down menu), top-menu (quick settings), unlock (lock screen).",
     "inputSchema": {"type": "object", "required": ["name"],
                     "properties": {"name": {"type": "string", "enum": ["home", "close-app", "back", "pulley", "top-menu", "unlock"]}, **SHOT}}},
    {"name": "sailfish_rotate", "description": "Turn the simulated phone. Pages rotate only if they set allowedOrientations.",
     "inputSchema": {"type": "object", "required": ["orientation"],
                     "properties": {"orientation": {"type": "string", "enum": ["portrait", "landscape", "portrait-inverted", "landscape-inverted"]}, **SHOT}}},
    {"name": "sailfish_logs",
     "description": "The app's log since it was last launched: console.log output, QML warnings/errors, Python tracebacks, crashes.",
     "inputSchema": {"type": "object", "properties": {**PROJ, "lines": {"type": "integer", "default": 150}}}},
    {"name": "sailfish_check",
     "description": "Jolla's Harbour store validator on the built app (name, desktop file, sandbox permissions, allowed libraries and QML imports).",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_lint", "description": "Check the project's QML for syntax Qt 5.6 does not support (ES6+ JavaScript etc.). Does not build.",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_docs",
     "description": "Search the Sailfish Silica reference on the simulator (components, properties, examples).",
     "inputSchema": {"type": "object", "required": ["query"], "properties": {"query": {"type": "string"}}}},
    {"name": "sailfish_doc",
     "description": "Read one reference page in full: give the page name from sailfish_docs, or just the component name in lower case, e.g. 'silicalistview', 'pulldownmenu', 'textfield'.",
     "inputSchema": {"type": "object", "required": ["page"], "properties": {"page": {"type": "string"}}}},
    {"name": "sailfish_icons",
     "description": "List built-in theme icon names (use as image://theme/NAME), optionally filtered, e.g. 'add', 'share', 'arrow'.",
     "inputSchema": {"type": "object", "properties": {"filter": {"type": "string"}}}},
    {"name": "sailfish_shell",
     "description": "Run a shell command inside the simulator (as defaultuser, or root if as_root). For checking files, processes, installed packages (rpm -q), etc.",
     "inputSchema": {"type": "object", "required": ["command"],
                     "properties": {"command": {"type": "string"}, "as_root": {"type": "boolean", "default": False}}}},
    {"name": "sailfish_apps", "description": "List the apps installed in the simulator (ids and names).",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "sailfish_launch", "description": "Launch an installed app by id (see sailfish_apps).",
     "inputSchema": {"type": "object", "required": ["app"], "properties": {"app": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_uninstall",
     "description": "Stop an app of yours (harbour-...) and remove it from the simulator with its data (keep_data: keep the data). Default: the project's app. For a clean first start, or to tidy up test apps.",
     "inputSchema": {"type": "object", "properties": {"app": {"type": "string"}, "keep_data": {"type": "boolean"}, **PROJ}}},
    {"name": "sailfish_phone_run",
     "description": "Build the app and install and launch it on a real Sailfish phone (paired earlier with `sfsim phone setup`).",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_status", "description": "Is the simulator running, with which screen; internet and on-screen keyboard on or off; which of your apps are installed and open. Starts nothing.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "sailfish_battery",
     "description": "The simulated battery: set its level (0-100) and whether it is charging, discharging or full, to test how the app reacts (low-battery modes, charging icons). No arguments: the current state.",
     "inputSchema": {"type": "object", "properties": {
         "level": {"type": "integer", "minimum": 0, "maximum": 100},
         "charger": {"type": "string", "enum": ["charging", "discharging", "full"]}}}},
    {"name": "sailfish_keyboard",
     "description": "Show Sailfish's on-screen keyboard when a text field has focus (true), or keep it hidden because the Mac keyboard is attached (false), to see how a page looks with the keyboard up. No arguments: which it is.",
     "inputSchema": {"type": "object", "properties": {"on_screen": {"type": "boolean"}}}},
    {"name": "sailfish_clipboard",
     "description": "Read the phone's clipboard, as the app in front sees it (an app made with sfsim new), e.g. after testing a Copy action. To put text on it, use sailfish_paste.",
     "inputSchema": {"type": "object", "properties": {}}},
]


ACTIONS = {"sailfish_tap", "sailfish_swipe", "sailfish_tap_text", "sailfish_type", "sailfish_paste", "sailfish_key",
           "sailfish_gesture", "sailfish_rotate", "sailfish_launch"}


# argument names agents guess (or read in an older AGENTS.md) -> the real ones
ALIASES = {"sailfish_tap_text": {"label": "text"}, "sailfish_key": {"key": "keys", "name": "keys"},
           "sailfish_shell": {"cmd": "command"}, "sailfish_launch": {"id": "app", "app_id": "app"},
           "sailfish_gesture": {"gesture": "name"}, "sailfish_icons": {"query": "filter"}}


def with_aliases(name, a):
    a = dict(a)
    for wrong, right in ALIASES.get(name, {}).items():
        if wrong in a and right not in a:
            a[right] = a.pop(wrong)
    return a


def call(name, a):
    if name in ACTIONS and a.get("screenshot", True):
        proj = app_project()
        if proj and proj not in SEEN:   # the first action after a launch: what the log holds already
            SEEN[proj] = app_errors(proj)
    if name == "sailfish_run":
        rc, out = sfsim("run", project_arg(a), timeout=600)
        LAST["project"] = project_arg(a)
        SEEN.pop(LAST["project"], None)   # a new launch: its errors are in this reply, later actions report new ones
        content = text(("OK\n" if rc == 0 else "PROBLEMS (exit %d)\n" % rc) + out)
        if rc in (0, 2):  # 2: built and launched, but the app logged errors
            time.sleep(1.0)
            content += screenshot_content()
        return content, rc not in (0, 2)
    if name == "sailfish_screenshot":
        return screenshot_content(), False
    if name == "sailfish_tap":
        rc, out = sfsim("tap", int(a["x"]), int(a["y"]))
        return after_action(a, out or "tapped (%d, %d)" % (a["x"], a["y"])), rc != 0
    if name == "sailfish_swipe":
        rc, out = sfsim("swipe", int(a["x1"]), int(a["y1"]), int(a["x2"]), int(a["y2"]), int(a.get("duration_ms", 300)))
        return after_action(a, out or "swiped"), rc != 0
    if name == "sailfish_ui":   # its hint names these tools, not the terminal commands
        rc, out = sfsim("ui")
        out = out.replace('(tap with: sfsim tap X Y, or sfsim tap-text "label")', "(tap with sailfish_tap x y, or sailfish_tap_text)")
        return text(out), rc != 0
    if name == "sailfish_tap_text":
        rc, out = sfsim("tap-text", a["text"])
        out = out.replace("(sfsim tap X Y)", "(sailfish_tap x y)").replace("(see: sfsim ui)", "(see sailfish_ui)")
        return after_action(a, out), rc != 0
    if name == "sailfish_type":
        rc, out = sfsim("type", a["text"])
        return after_action(a, out or "typed %d characters" % len(a["text"]), 0.4), rc != 0
    if name == "sailfish_paste":
        rc, out = sfsim("paste", a["text"])
        return after_action(a, out, 0.5), rc != 0
    if name == "sailfish_record":   # an empty file means the default on the Desktop
        rc, out = sfsim("record", a.get("file") or "", "%g" % a["seconds"], timeout=int(a["seconds"]) + 60)
        return text(out), rc != 0
    if name == "sailfish_call":
        rc, out = sfsim("call", "end") if a.get("end") else sfsim("call", a.get("number") or "+447700900123", *([a["name"]] if a.get("name") else []))
        return text(out), rc != 0
    if name == "sailfish_sms":
        rc, out = sfsim("sms", a["number"], a["text"])
        return text(out), rc != 0
    if name == "sailfish_network":
        outs, failed = [], False
        steps = []
        if a.get("sim"): steps.append(("sim", a["sim"]))
        if a.get("registration"): steps.append(("network", a["registration"]) + ((a["operator"],) if a.get("operator") else ()))
        if a.get("signal") is not None: steps.append(("signal", str(a["signal"])))
        if a.get("ussd"): steps.append(("ussd", a["ussd"]))
        if a.get("internet"): steps.append(("internet", a["internet"]))
        for st in steps or [("network",), ("internet",)]:
            rc, out = sfsim(*st)
            outs.append(out.strip()); failed = failed or rc != 0
        return text("\n".join(outs)), failed
    if name == "sailfish_location":
        if a.get("place"):
            target = [a["place"]]
        elif a.get("latitude") is not None and a.get("longitude") is not None:
            target = ["%.6f" % a["latitude"], "%.6f" % a["longitude"]]
            if a.get("altitude") is not None and not a.get("walk_kmh"):
                target.append("%.1f" % a["altitude"])
        else:
            rc, out = sfsim("location")
            return text(out), rc != 0
        if a.get("walk_kmh"):
            subprocess.Popen([SFSIM, "location", "walk"] + target + ["%g" % a["walk_kmh"]],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return text("walking to %s at %g km/h in the background (one fix per second); call sailfish_location with no arguments to see where the phone is" % (" ".join(target), a["walk_kmh"])), False
        rc, out = sfsim("location", *target)
        return text(out), rc != 0
    if name == "sailfish_key":
        rc, out = sfsim("key", *a["keys"].split())
        return after_action(a, out or "pressed " + a["keys"], 0.5), rc != 0
    if name == "sailfish_gesture":
        rc, out = sfsim("gesture", a["name"])
        return after_action(a, out or a["name"], 1.2), rc != 0
    if name == "sailfish_rotate":
        rc, out = sfsim("rotate", a["orientation"])
        return after_action(a, out, 1.5), rc != 0
    if name == "sailfish_logs":
        rc, out = sfsim("logs", project_arg(a), int(a.get("lines", 150)))
        return text(out or "(the app has logged nothing since launch)"), rc != 0
    if name == "sailfish_check":
        rc, out = sfsim("check", project_arg(a), timeout=600)
        return text(out), False
    if name == "sailfish_lint":
        rc, out = sfsim("lint", project_arg(a))
        return text(out), rc != 0
    if name == "sailfish_docs":
        rc, out = sfsim("docs", a["query"])
        return text(out), rc != 0
    if name == "sailfish_doc":
        rc, out = sfsim("doc", a["page"])
        return text(out[:60000]), rc != 0
    if name == "sailfish_icons":
        rc, out = sfsim("icons", *(a.get("filter") or "").split())
        return text(out), rc != 0
    if name == "sailfish_shell":
        rc, out = sfsim("root" if a.get("as_root") else "ssh", a["command"], timeout=120)
        return text("exit %d\n%s" % (rc, out)), False
    if name == "sailfish_apps":
        rc, out = sfsim("apps")
        return text(out), rc != 0
    if name == "sailfish_launch":
        rc, out = sfsim("launch", a["app"])
        return after_action(a, out, 2.5), rc != 0
    if name == "sailfish_uninstall":
        rc, out = sfsim("uninstall", a.get("app") or project_arg(a), *(["--keep-data"] if a.get("keep_data") else []))
        return text(out.replace("(see sfsim apps)", "(see sailfish_apps)")), rc != 0
    if name == "sailfish_phone_run":
        rc, out = sfsim("phone", "run", project_arg(a), timeout=600)
        return text(out), rc != 0
    if name == "sailfish_status":
        rc, out = sfsim("status")
        return text(out), False
    if name == "sailfish_battery":
        args = ([str(a["level"])] if a.get("level") is not None else []) + ([a["charger"]] if a.get("charger") else [])
        rc, out = sfsim("battery", *args)
        return text(out), rc != 0
    if name == "sailfish_keyboard":
        rc, out = sfsim("keyboard", "status" if a.get("on_screen") is None else ("on-screen" if a["on_screen"] else "hidden"), timeout=60)
        return text(out), rc != 0
    if name == "sailfish_clipboard":
        rc, out = sfsim("copy", "--print")
        return text(out if rc != 0 else ("clipboard: " + out if out else "the clipboard is empty")), rc != 0
    raise KeyError(name)


def send(msg):
    sys.stdout.write(json.dumps(msg) + "\n")
    sys.stdout.flush()


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except ValueError:
            continue
        mid, method, params = req.get("id"), req.get("method"), req.get("params") or {}
        if mid is None:  # notification
            continue
        try:
            if method == "initialize":
                result = {"protocolVersion": params.get("protocolVersion", "2025-06-18"),
                          "capabilities": {"tools": {"listChanged": False}},
                          "serverInfo": {"name": "sailfish-simulator", "version": VERSION},
                          "instructions": INSTRUCTIONS}
            elif method == "ping":
                result = {}
            elif method == "tools/list":
                result = {"tools": TOOLS}
            elif method == "tools/call":
                name = params.get("name")
                if name not in {t["name"] for t in TOOLS}:
                    send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": "unknown tool: %s" % name}})
                    continue
                try:
                    content, is_error = call(name, with_aliases(name, params.get("arguments") or {}))
                except KeyError as e:
                    send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": "%s needs the argument %s" % (name, e)}})
                    continue
                result = {"content": content, "isError": bool(is_error)}
            else:
                send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": "method not found: %s" % method}})
                continue
            send({"jsonrpc": "2.0", "id": mid, "result": result})
        except Exception as e:  # never die on one bad request
            send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32603, "message": "%s: %s" % (type(e).__name__, e)}})


if __name__ == "__main__":
    main()
