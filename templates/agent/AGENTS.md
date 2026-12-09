# @NAME@: a Sailfish OS app

This is a Sailfish OS app. It runs in the Sailfish simulator on this Mac and on real Sailfish phones. Sailfish OS is a Linux phone OS whose UI toolkit is **Silica** on **Qt 5.6 / QML**. Most of what you know about Qt 6, QtQuick Controls or web JavaScript does not apply. Read the rules below before writing code.

## The loop: change, run, look

After every change:

1. **Run it**: call the `sailfish_run` tool (or `sfsim run` in a terminal). This lints the QML, packages the app, installs it in the simulator, launches it, and returns build errors, QML errors from the app's log, and a screenshot.
2. **Look**: check the screenshot. Use `sailfish_ui` to see what is on screen and where, `sailfish_tap_text` / `sailfish_tap` / `sailfish_swipe` / `sailfish_type` to click through the feature you changed, and `sailfish_screenshot` to see the result.
3. **Read the log**: `sailfish_logs` (or `sfsim logs`). QML errors such as `ReferenceError`, `Type ... unavailable` or `Cannot assign to non-existent property` only show up there, never at build time.

Do not tell the user a feature works until you have seen it working in a screenshot.

## Tools

| MCP tool | Terminal | What it does |
|---|---|---|
| `sailfish_run` | `sfsim run` | lint, build, install, launch; returns errors, log and screenshot |
| `sailfish_screenshot` | `sfsim shot out.png` | screenshot in the phone's pixels (720x1600, a Jolla C2) |
| `sailfish_ui` | `sfsim ui` | every visible text, button, menu item and field with its tap position |
| `sailfish_tap_text` label | `sfsim tap-text "Save"` | tap the item with that text |
| `sailfish_tap` x y | `sfsim tap X Y` | tap at pixel coordinates of the screenshot |
| `sailfish_swipe` x1 y1 x2 y2 | `sfsim swipe X1 Y1 X2 Y2` | swipe or drag |
| `sailfish_type` text | `sfsim type "text"` | type into the focused text field (US keyboard characters) |
| `sailfish_paste` text | `sfsim paste "text"` | paste any text (accents, emoji, several lines) into the focused field |
| `sailfish_key` name | `sfsim key ret` | press a key (`ret`, `esc`, `backspace`, `tab`, `up`, ...) |
| `sailfish_gesture` name | `sfsim gesture home` | `home`, `close-app` (quit the app, e.g. to test a restart), `back`, `pulley` (open the pull-down menu), `top-menu` |
| `sailfish_rotate` | `sfsim rotate landscape` | turn the phone |
| `sailfish_location` | `sfsim location helsinki` | set the GPS position apps see; `walk_kmh` / `sfsim location walk` moves the phone |
| `sailfish_logs` | `sfsim logs` | this app's log since it was launched |
| `sailfish_docs` query | `sfsim docs "pull down menu"` | search the official Silica reference on the device |
| `sailfish_doc` page | `sfsim doc pulldownmenu` | read one reference page (properties, signals, examples) |
| `sailfish_icons` filter | `sfsim icons arrow` | built-in icon names for `image://theme/...` |
| `sailfish_shell` cmd | `sfsim ssh 'cmd'` | run a shell command in the simulator |
| `sailfish_check` | `sfsim check` | Jolla's Harbour store validator on the built package |
| `sailfish_phone_run` | `sfsim phone run` | install and launch on the real phone |

**Before using a Silica component you are not sure about, look it up with `sailfish_docs` / `sailfish_doc`.** Do not guess property names.

## Project layout

```
qml/@ID@.qml           ApplicationWindow: initial page, cover, the Python backend object
qml/pages/*.qml        one file per page
qml/cover/CoverPage.qml  the tile shown in the app switcher on the home screen
qml/sfsim/             simulator helper behind `sailfish_ui` (idle on phones; leave it, keep `Inspector {}` in the window)
python/app.py          backend logic in Python 3.11 (via PyOtherSide)
@ID@.desktop           launcher entry (name, icon) and sandbox permissions ([X-Sailjail])
rpm/@ID@.spec          packaging; add Requires: lines for extra system packages
icons/                 launcher icon in 86, 108, 128 and 172 px
```

## Hard rules (these break the app if ignored)

### JavaScript in QML is ES5 only

The QML engine is Qt 5.6. All of these are **syntax errors** or undefined:

| Do not write | Write instead |
|---|---|
| `let x`, `const x` | `var x` |
| `(a) => a * 2` | `function (a) { return a * 2 }` |
| `` `Hi ${name}` `` | `"Hi " + name` |
| `obj?.field`, `a ?? b` | `obj ? obj.field : undefined`, `a !== null && a !== undefined ? a : b` |
| `for (var x of list)` | `for (var i = 0; i < list.length; i++)` |
| `class`, `async`/`await`, `...spread`, destructuring, default parameters | plain functions and callbacks |
| `fetch()`, `Promise`, `Map`, `Set` | `XMLHttpRequest`, callbacks, plain objects |
| `.includes()`, `.find()`, `.startsWith()`, `Object.assign()` | `indexOf() !== -1`, a loop, `indexOf() === 0`, copy keys in a loop |

Keep JavaScript in QML small. **Put real logic in `python/app.py`** (modern Python 3.11 is fine there).

### QML imports and versions

- `import QtQuick 2.6` (not 2.15, not 6), `import Sailfish.Silica 1.0`, `import io.thp.pyotherside 1.5`.
- Do **not** use `QtQuick.Controls` (1 or 2), Material, Qt 6 features (`required property`, inline `component`, `pragma ComponentBehavior`), or `QtQuick.Dialogs`.
- Use Silica components instead: `Page`, `SilicaFlickable`, `SilicaListView`, `SilicaGridView`, `PageHeader`, `SectionHeader`, `Label`, `Button`, `IconButton`, `TextField`, `TextArea`, `TextSwitch`, `Switch`, `Slider`, `ComboBox` + `ContextMenu` + `MenuItem`, `PullDownMenu`, `PushUpMenu`, `ListItem`, `BackgroundItem`, `Dialog` + `DialogHeader`, `BusyIndicator`, `BusyLabel`, `ViewPlaceholder`, `VerticalScrollDecorator`, `RemorsePopup`, `DockedPanel`, `ProgressBar`, `Image`, `HighlightImage`.

### Look and feel

- Sizes and colours come from `Theme`: `Theme.horizontalPageMargin`, `Theme.paddingSmall/Medium/Large`, `Theme.itemSizeSmall/Medium/Large`, `Theme.fontSizeSmall/Medium/Large/ExtraLarge`, `Theme.primaryColor`, `Theme.secondaryColor`, `Theme.highlightColor`, `Theme.secondaryHighlightColor`. Never hardcode pixel sizes or colours: the app must look right on phones with other screen densities.
- Text that can be long: `width: parent.width - 2 * x; x: Theme.horizontalPageMargin; wrapMode: Text.Wrap`.
- Built-in icons: `"image://theme/icon-m-add"`, `icon-m-delete`, `icon-m-search`, `icon-m-refresh`, `icon-m-share`, `icon-m-favorite`, `icon-m-play`, `icon-m-pause`, `icon-m-clear`, `icon-m-acknowledge`, `icon-m-right`, `icon-m-left`, ... Find others with `sailfish_icons` / `sfsim icons WORD` instead of searching the file system.
- Page actions go in a `PullDownMenu` (at the top of a `SilicaFlickable`/`SilicaListView`), not in toolbars or hamburger menus. There is no back button: users swipe right to go back, so `pageStack.push(Qt.resolvedUrl("Other.qml"))` is all you need.
- Every scrollable page: `SilicaFlickable` or `SilicaListView` with `anchors.fill: parent`, a `PageHeader` first, and `VerticalScrollDecorator {}`.
- Set `allowedOrientations: Orientation.All` on pages that should rotate.

### Python backend (PyOtherSide)

- Call Python from QML: `app.py.call("app.function_name", [arg1, arg2], function (result) { ... })`. Results come back asynchronously.
- Python returns plain values (str, int, float, bool, list, dict). Numbers from QML arrive as `float` (`1.0`): use `int(x)` for ids and counts.
- `print()` in Python ends up in `sailfish_logs` (the template's `app.py` routes it to the system log; keep that block). Lists of dicts work directly as a `ListView` model via a `ListModel` you fill in the callback, or as a JS array model.
- HTTP: use `urllib.request` (the `requests` package is not installed). JSON: `json`. Storage: `sqlite3` or files in `DATA_DIR` (defined in `app.py`).
- Long-running work: start a `threading.Thread` and push results with `pyotherside.send("event", data)`; handle them in `Python { onReceived: ... }`.
- Python exceptions show up in the log via `Python.onError`.

## The simulated phone

- Screen: 720x1600 pixels like a Jolla C2 (`sfsim device` switches to a Jolla C or the 2026 Jolla Phone). Size things with `Theme.*` values, never pixel numbers, so the app fits every phone.
- GPS: apps get a position from `PositionSource`; set it with `sailfish_location` (central London by default).
- Sound: plays on the Mac's speakers.
- Not simulated: camera, Bluetooth, NFC, calls and SMS. Test those on a phone.

## Common patterns (copy these)

A list filled from Python, with a context menu and a delayed delete (the user can cancel):

```qml
SilicaListView {
    id: list
    anchors.fill: parent
    header: PageHeader { title: "Items" }
    model: ListModel { id: items }

    function reload() {
        app.py.call("app.list_items", [], function (rows) {
            items.clear()
            for (var i = 0; i < rows.length; i++) items.append(rows[i])
        })
    }
    Component.onCompleted: if (app.py.ready) reload()
    Connections { target: app.py; onReadyChanged: if (app.py.ready) list.reload() }

    PullDownMenu {
        MenuItem { text: "Add"; onClicked: pageStack.push(Qt.resolvedUrl("AddPage.qml")) }
    }

    delegate: ListItem {
        id: item
        contentHeight: Theme.itemSizeMedium
        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            anchors.verticalCenter: parent.verticalCenter
            truncationMode: TruncationMode.Fade
            text: model.title
        }
        menu: ContextMenu {
            MenuItem {
                text: "Delete"
                onClicked: item.remorseDelete(function () {
                    app.py.call("app.delete_item", [model.id])
                    items.remove(index)
                })
            }
        }
    }

    ViewPlaceholder {
        enabled: items.count === 0
        text: "Nothing here yet"
        hintText: "Pull down to add an item"
    }
    VerticalScrollDecorator { }
}
```

Settings that survive restarts (no Python needed):

```qml
import Nemo.Configuration 1.0

ConfigurationValue {
    id: units
    key: "/apps/@ID@/units"
    defaultValue: "metric"
}
// read units.value, write units.value = "imperial"
```

The phone's position (needs `Location` in `Permissions=`; all lines below verified in this simulator):

```qml
import QtPositioning 5.4

PositionSource {
    id: gps
    active: true
    updateInterval: 1000
    onPositionChanged: console.log(position.coordinate.latitude, position.coordinate.longitude)
}
// gps.position.coordinate.latitude, gps.position.speed (m/s, check gps.position.speedValid)
```

A sound bundled with the app (needs `Audio` in `Permissions=`; put the file in `qml/sounds/`):

```qml
import QtMultimedia 5.6

Audio { id: ding; source: Qt.resolvedUrl("../sounds/ding.wav") }   // path from qml/pages/
// ding.play()
```

A system notification:

```qml
import Nemo.Notifications 1.0

Notification { id: done; appName: "@NAME@"; summary: "Saved"; body: "Your list is up to date" }
// done.publish()
```

HTTP and JSON in `python/app.py` (runs off the UI thread already; keep calls short or use a thread):

```python
import json, urllib.request

def fetch_json(url):
    with urllib.request.urlopen(url, timeout=10) as r:
        return json.load(r)
```

## If this project has C++ (`src/`, made with `sfsim new --cpp`)

- `src/main.cpp` starts the app; add `QObject` classes there and register them with `qmlRegisterType` (Qt 5.6 API; C++14 is safe).
- Add new `.cpp`/`.h` files to `SOURCES`/`HEADERS` in the `.pro` file, and new Qt modules to `QT +=` plus a `BuildRequires: pkgconfig(Qt5Xxx)` line in the spec.
- Compiled apps are built for 64-bit ARM (aarch64): they run on the Jolla C2 and newer phones, not on 32-bit phones such as the original Jolla or the Jolla C. Prefer QML + Python unless you really need C++.

## Sandbox and the Harbour store

The app is built to be accepted by Jolla's Harbour store: its package name starts with `harbour-` and it runs in Sailfish's app sandbox (sailjail), exactly as store apps do on a phone.

- **Files:** the app may only write inside `DATA_DIR` (`~/.local/share/@ORG@/@ID@`, defined in `python/app.py`) and read its own files. Writing anywhere else fails with `PermissionError`.
- **Permissions:** declared in `@ID@.desktop` under `[X-Sailjail]` as `Permissions=Internet` (semicolon-separated). Add what the app needs, for example `Internet;Location;Audio;Notifications;Pictures` (the full list is in /etc/sailjail/permissions on the device). Without the right permission the feature silently fails. The simulator grants them automatically on `sailfish_run`; on a phone the user is asked once.
- **Do not** change `OrganizationName` or `ApplicationName` without changing `DATA_DIR` to match, and never add `Sandboxing=Disabled` (Harbour rejects it).
- Before calling the app finished, run `sailfish_check` (`sfsim check`): it runs Jolla's own validator (names, desktop file, permissions, allowed libraries and QML imports) and must say "Ready for the Harbour store".

## Running on a real phone

`sailfish_phone_run` / `sfsim phone run` installs the same package on the user's phone. This app has no compiled code, so the same package works on every Sailfish phone that has the components it uses.

## Checklist before saying "done"

- `sailfish_run` reports no lint errors and no QML errors in the log.
- You tapped through the new feature and saw it working in a screenshot, in portrait (and landscape if the page allows it).
- No hardcoded colours or pixel sizes; ES5 only in QML.
