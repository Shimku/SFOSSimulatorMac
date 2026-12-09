#!/usr/bin/env python3
"""MCP server for the Sailfish OS simulator (stdio, JSON-RPC 2.0, standard library only).

Started by AI tools through `sfsim mcp` (see the .mcp.json that `sfsim new` writes).
Every tool shells out to the sfsim CLI, so the CLI and the AI see exactly the same behaviour.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFSIM = os.path.join(HERE, "sfsim")
VERSION = "0.2"
PROJECT = os.environ.get("SFSIM_PROJECT") or os.getcwd()

INSTRUCTIONS = """Tools for building and testing a Sailfish OS app in the Sailfish simulator (a real Sailfish OS 5.1 phone in a VM on this Mac).
Workflow: edit files, call sailfish_run (it lints, builds, installs, launches and returns errors, the app log and a screenshot), then tap/swipe/type to exercise the change and check screenshots and sailfish_logs.
Screen coordinates are pixels of the 720x1280 screenshot. QML here is Qt 5.6 with ES5 JavaScript only (no let/const, arrow functions, template strings, ?. or ??). Read AGENTS.md in the project for the full rules, and look up Silica components with sailfish_docs before guessing property names."""


def sfsim(*args, timeout=300):
    try:
        r = subprocess.run([SFSIM, *map(str, args)], cwd=PROJECT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return r.returncode, r.stdout.strip()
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
        # JPEG keeps the image small for the model; coordinates stay 720x1280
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
    d = a.get("project_dir") or PROJECT
    return os.path.abspath(os.path.expanduser(d))


def after_action(a, msg, delay=0.8):
    content = text(msg)
    if a.get("screenshot", True):
        time.sleep(delay)
        content += screenshot_content()
    return content


SHOT = {"screenshot": {"type": "boolean", "description": "return a screenshot afterwards (default true)"}}
PROJ = {"project_dir": {"type": "string", "description": "project folder (default: the folder the AI tool was started in)"}}

TOOLS = [
    {"name": "sailfish_run",
     "description": "Lint the QML, build the app, install it in the simulator and launch it (starts the simulator if needed). Returns build/lint errors, the app's log right after launch (QML errors show up here) and a screenshot. Call this after every change.",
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
     "description": "List what the app shows right now: every visible text, button, menu item and text field with the pixel position of its centre. Faster and more exact than reading a screenshot; use it to find what to tap. Works for apps made with `sfsim new`.",
     "inputSchema": {"type": "object", "properties": {}}},
    {"name": "sailfish_tap_text",
     "description": "Tap the visible item whose text or label matches (exact match first, then substring), e.g. a button, menu item or list entry. Open pull-down menus first with sailfish_gesture pulley.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_type", "description": "Type text into the focused text field (tap the field first). US keyboard characters only; for anything else (accents, emoji, several lines) use sailfish_paste.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_paste",
     "description": "Put text on the phone's clipboard and paste it into the focused text field (tap the field first). Any characters, several lines.",
     "inputSchema": {"type": "object", "required": ["text"], "properties": {"text": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_location",
     "description": "Set the simulated GPS position that apps see through PositionSource (QtPositioning). Give a place or latitude/longitude. With walk_kmh the phone moves there from where it is at that speed, one fix per second, in the background (for navigation and fitness apps). The app needs Permissions=Location in its .desktop file.",
     "inputSchema": {"type": "object", "properties": {
         "place": {"type": "string", "enum": ["london", "helsinki", "tampere", "berlin", "paris", "new-york", "san-francisco", "tokyo"]},
         "latitude": {"type": "number"}, "longitude": {"type": "number"}, "altitude": {"type": "number"},
         "walk_kmh": {"type": "number", "description": "move there at this speed instead of jumping"}}}},
    {"name": "sailfish_key",
     "description": "Press keys: ret, esc, backspace, delete, tab, up, down, left, right, home, end, or chords like ctrl+a. Several keys separated by spaces.",
     "inputSchema": {"type": "object", "required": ["keys"], "properties": {"keys": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_gesture",
     "description": "System gestures: home (leave the app, it keeps running as a cover on the home screen), close-app (quit the app being developed, e.g. to test a restart), back (go back one page), pulley (open the page's pull-down menu so you can tap an item), top-menu (system quick settings), unlock (dismiss the lock screen).",
     "inputSchema": {"type": "object", "required": ["name"],
                     "properties": {"name": {"type": "string", "enum": ["home", "close-app", "back", "pulley", "top-menu", "unlock"]}, **SHOT}}},
    {"name": "sailfish_rotate", "description": "Turn the simulated phone. Pages rotate only if they set allowedOrientations.",
     "inputSchema": {"type": "object", "required": ["orientation"],
                     "properties": {"orientation": {"type": "string", "enum": ["portrait", "landscape", "portrait-inverted", "landscape-inverted"]}, **SHOT}}},
    {"name": "sailfish_logs",
     "description": "The app's log since it was last launched: console.log output, QML warnings/errors, Python tracebacks, crashes.",
     "inputSchema": {"type": "object", "properties": {**PROJ, "lines": {"type": "integer", "default": 150}}}},
    {"name": "sailfish_check",
     "description": "Run Jolla's Harbour store validator on the built app (name, desktop file, sandbox permissions, allowed libraries and QML imports). Use before saying the app is ready to submit.",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_lint", "description": "Check the project's QML for syntax Qt 5.6 does not support (ES6+ JavaScript etc.) without building.",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_docs",
     "description": "Search the official Sailfish Silica reference documentation (on the simulator) for components, properties and examples. Use before guessing an API.",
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
    {"name": "sailfish_launch", "description": "Launch an installed app by id (see sailfish_apps), e.g. to compare with a built-in Jolla app.",
     "inputSchema": {"type": "object", "required": ["app"], "properties": {"app": {"type": "string"}, **SHOT}}},
    {"name": "sailfish_phone_run",
     "description": "Build the app and install + launch it on the user's real Sailfish phone (paired earlier with `sfsim phone setup`).",
     "inputSchema": {"type": "object", "properties": dict(PROJ)}},
    {"name": "sailfish_status", "description": "Is the simulator running? Starts nothing.",
     "inputSchema": {"type": "object", "properties": {}}},
]


def call(name, a):
    if name == "sailfish_run":
        rc, out = sfsim("run", project_arg(a), timeout=600)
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
    if name == "sailfish_ui":
        rc, out = sfsim("ui")
        return text(out), rc != 0
    if name == "sailfish_tap_text":
        rc, out = sfsim("tap-text", a["text"])
        return after_action(a, out), rc != 0
    if name == "sailfish_type":
        rc, out = sfsim("type", a["text"])
        return after_action(a, out or "typed %d characters" % len(a["text"]), 0.4), rc != 0
    if name == "sailfish_paste":
        rc, out = sfsim("paste", a["text"])
        return after_action(a, out, 0.5), rc != 0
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
    if name == "sailfish_phone_run":
        rc, out = sfsim("phone", "run", project_arg(a), timeout=600)
        return text(out), rc != 0
    if name == "sailfish_status":
        rc, out = sfsim("status")
        return text(out), False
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
                try:
                    content, is_error = call(params["name"], params.get("arguments") or {})
                except KeyError as e:
                    send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32602, "message": "unknown tool or missing argument: %s" % e}})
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
