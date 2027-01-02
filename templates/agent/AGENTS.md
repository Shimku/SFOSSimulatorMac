# @NAME@: a Sailfish OS app

Silica, Qt 5.6 / QML. ES5 in the QML files; put logic in `python/app.py`. Runs in the simulator and on phones.

## After a change

`sailfish_run` (or `sfsim run`): lint, package, install, launch. You get build errors, the app log, and a screenshot.

Then look. `sailfish_ui` lists what's on screen. `sailfish_tap_text` / `sailfish_tap` / `sailfish_swipe` / `sailfish_type`. `sailfish_screenshot`.

`sailfish_logs` (or `sfsim logs`) for `ReferenceError`, `Type ... unavailable`, `Cannot assign to non-existent property`. Those never appear at build time. The replies of `sailfish_tap`, `sailfish_tap_text`, `sailfish_swipe`, `sailfish_type` and `sailfish_key` list the errors the app logged after that action.

Do not say a feature works until a screenshot shows it.

## Tools

| MCP tool | Terminal | What it does |
|---|---|---|
| `sailfish_run` | `sfsim run` | lint, build, install, launch; returns errors, log and screenshot |
| `sailfish_screenshot` | `sfsim shot out.png` | screenshot in the phone's pixels (720x1600 on the default Jolla C2) |
| `sailfish_ui` | `sfsim ui` | every visible text, button, menu item, switch (on or off) and field with its tap position |
| `sailfish_tap_text` text | `sfsim tap-text "Save"` | tap the item with that text |
| `sailfish_tap` x y | `sfsim tap X Y` | tap at pixel coordinates of the screenshot |
| `sailfish_swipe` x1 y1 x2 y2 | `sfsim swipe X1 Y1 X2 Y2` | swipe or drag |
| `sailfish_type` text | `sfsim type "text"` | type into the focused text field (US keyboard characters) |
| `sailfish_paste` text | `sfsim paste "text"` | paste any text (accents, emoji, several lines) into the focused field |
| `sailfish_key` keys | `sfsim key ret` | press a key (`ret`, `esc`, `backspace`, `tab`, `up`, ...) |
| `sailfish_gesture` name | `sfsim gesture home` | `home`, `close-app` (quit the app, e.g. to test a restart), `back`, `pulley` (open the pull-down menu), `top-menu` |
| `sailfish_rotate` | `sfsim rotate landscape` | turn the phone |
| `sailfish_location` | `sfsim location helsinki` | set the GPS position apps see; `walk_kmh` / `sfsim location walk` moves the phone |
| `sailfish_record` seconds | `sfsim record clip.mov 10` | record the screen to a video |
| `sailfish_call` | `sfsim call +447700900123` | the simulated network calls the phone; `end` / `sfsim call end` hangs up |
| `sailfish_sms` number text | `sfsim sms +447700900123 "text"` | an SMS arrives |
| `sailfish_network` | `sfsim signal 20`, `sfsim sim out`, `sfsim internet off` | signal, registration, operator, SIM in/out, USSD message, internet on/off; no arguments: the state |
| `sailfish_logs` | `sfsim logs` | this app's log since it was launched |
| `sailfish_lint` | `sfsim lint` | check the QML for syntax Qt 5.6 does not support, without building |
| `sailfish_docs` query | `sfsim docs "pull down menu"` | search the official Silica reference on the device |
| `sailfish_doc` page | `sfsim doc pulldownmenu` | read one reference page (properties, signals, examples) |
| `sailfish_icons` filter | `sfsim icons arrow` | built-in icon names for `image://theme/...` |
| `sailfish_battery` | `sfsim battery 15 charging` | battery level and charger (`charging`, `discharging`, `full`); no arguments: the state |
| `sailfish_keyboard` | `sfsim keyboard on-screen` | show Sailfish's on-screen keyboard for text fields, or keep it hidden; no arguments: which |
| `sailfish_clipboard` | `sfsim copy --print` | what the phone's clipboard holds (after testing your app's Copy) |
| `sailfish_shell` command | `sfsim ssh 'cmd'` | run a shell command in the simulator |
| `sailfish_apps` / `sailfish_launch` | `sfsim apps`, `sfsim launch ID` | installed apps; start one |
| `sailfish_status` | `sfsim status` | is the simulator running; its screen, internet and keyboard; your apps, open or not |
| `sailfish_check` | `sfsim check` | Jolla's Harbour store validator on the built package |
| `sailfish_uninstall` | `sfsim uninstall ID` | stop an app and remove it with its data (`keep_data` keeps it) |
| `sailfish_phone_run` | `sfsim phone run` | install and launch on the real phone |

Unknown Silica component: `sailfish_docs` / `sailfish_doc`. Do not guess property names.

## Project layout

```
qml/@ID@.qml           ApplicationWindow: initial page, cover, the Python backend object
qml/pages/*.qml        one file per page
qml/cover/CoverPage.qml  the tile shown in the app switcher on the home screen
qml/sfsim/             simulator helper behind `sailfish_ui` (idle on phones; leave it, keep `Inspector {}` in the window)
python/app.py          backend logic in Python 3.11 (via PyOtherSide)
@ID@.desktop           launcher entry (name, icon) and sandbox permissions ([X-Sailjail])
rpm/@ID@.spec          packaging; add Requires: lines for extra system packages
icons/                 launcher icon in 86, 108, 128 and 172 px (`sfsim icon picture.png` makes all four)
```

## Rules that break the app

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

Keep JavaScript in QML small. **Put real logic in `python/app.py`** (Python 3.11).

### QML imports and versions

- `import QtQuick 2.6` (not 2.15, not 6), `import Sailfish.Silica 1.0`, `import io.thp.pyotherside 1.5`.
- Not `QtQuick.Controls` (1 or 2), Material, Qt 6 (`required property`, inline `component`, `pragma ComponentBehavior`), or `QtQuick.Dialogs`.
- Silica: `Page`, `SilicaFlickable`, `SilicaListView`, `SilicaGridView`, `PageHeader`, `SectionHeader`, `Label`, `Button`, `IconButton`, `TextField`, `TextArea`, `TextSwitch`, `Switch`, `Slider`, `ComboBox` + `ContextMenu` + `MenuItem`, `PullDownMenu`, `PushUpMenu`, `ListItem`, `BackgroundItem`, `Dialog` + `DialogHeader`, `BusyIndicator`, `BusyLabel`, `ViewPlaceholder`, `VerticalScrollDecorator`, `RemorsePopup`, `DockedPanel`, `ProgressBar`, `Image`, `HighlightImage`.

### Look and feel

- Sizes and colours from `Theme`: `Theme.horizontalPageMargin`, `Theme.paddingSmall/Medium/Large`, `Theme.itemSizeSmall/Medium/Large`, `Theme.fontSizeSmall/Medium/Large/ExtraLarge`, `Theme.primaryColor`, `Theme.secondaryColor`, `Theme.highlightColor`, `Theme.secondaryHighlightColor`. No hardcoded pixel sizes or colours.
- Text that can be long: `width: parent.width - 2 * x; x: Theme.horizontalPageMargin; wrapMode: Text.Wrap`.
- Icons: `"image://theme/icon-m-add"`, `icon-m-delete`, `icon-m-search`, `icon-m-refresh`, `icon-m-share`, `icon-m-favorite`, `icon-m-play`, `icon-m-pause`, `icon-m-clear`, `icon-m-acknowledge`, `icon-m-right`, `icon-m-left`, ... `sailfish_icons` / `sfsim icons WORD`.
- Page actions in a `PullDownMenu` at the top of a `SilicaFlickable`/`SilicaListView`. Swipe right to go back. `pageStack.push(Qt.resolvedUrl("Other.qml"))`.
- Every scrollable page: `SilicaFlickable` or `SilicaListView` with `anchors.fill: parent`, a `PageHeader` first, and `VerticalScrollDecorator {}`.
- Set `allowedOrientations: Orientation.All` on pages that should rotate.

### Python backend (PyOtherSide)

- Call Python from QML: `app.py.call("app.function_name", [arg1, arg2], function (result) { ... })`. Results come back asynchronously.
- Python returns plain values (str, int, float, bool, list, dict). Numbers from QML arrive as `float` (`1.0`): use `int(x)` for ids and counts.
- `print()` in Python ends up in `sailfish_logs` (the template's `app.py` routes it to the system log; keep that block). Lists of dicts work directly as a `ListView` model via a `ListModel` you fill in the callback, or as a JS array model.
- HTTP: `urllib.request`. JSON: `json`. Storage: `sqlite3` or files in `DATA_DIR`.
- Long-running work: start a `threading.Thread` and push results with `pyotherside.send("event", data)`; handle them in `Python { onReceived: ... }`.
- Python exceptions show up in the log via `Python.onError`.

## The simulated phone

- Screen: 720x1600, Jolla C2. `sfsim device` for Jolla C or Jolla Phone 2026. Size with `Theme.*`, not pixel numbers.
- GPS: apps get a position from `PositionSource`; set it with `sailfish_location` (central London by default).
- Mobile network: the simulator has a modem and SIM (ofono's phonesim). Calls the app dials ring for 3 s, then answer (155 is busy). Test incoming calls and SMS with `sailfish_call` / `sailfish_sms`, and no signal or no SIM with `sailfish_network`. Test the app offline with `sailfish_network` internet off (the phone stays connected, nothing beyond it answers), then on again.
- Sound plays through the Mac speakers.
- Not simulated: camera, Bluetooth, NFC, call audio, MMS and mobile data. Test those on a phone.

## Patterns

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

Settings that survive restarts:

```qml
import Nemo.Configuration 1.0

ConfigurationValue {
    id: units
    key: "/apps/@ID@/units"
    defaultValue: "metric"
}
// read units.value, write units.value = "imperial"
```

The phone's position (needs `Location` in `Permissions=`):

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
- Compiled apps are aarch64. Jolla C2 and newer. Original Jolla and Jolla C are 32-bit.

## Sandbox and the Harbour store

Package name starts with `harbour-`. Sandbox is sailjail.

- **Files:** the app may only write inside `DATA_DIR` (`~/.local/share/@ORG@/@ID@`, defined in `python/app.py`) and read its own files. Writing anywhere else fails with `PermissionError`.
- **Permissions:** declared in `@ID@.desktop` under `[X-Sailjail]` as `Permissions=Internet` (semicolon-separated). Add what the app needs, for example `Internet;Location;Audio;Pictures`. Harbour accepts only the ones in /usr/share/sdk-harbour-rpmvalidator/allowed_permissions.conf on the device. Notifications need no permission. Without the right permission the feature silently fails. The simulator grants them automatically on `sailfish_run`; on a phone the user is asked once.
- **Do not** change `OrganizationName` or `ApplicationName` without changing `DATA_DIR` to match, and never add `Sandboxing=Disabled` (Harbour rejects it).
- Before calling the app finished, run `sailfish_check` (`sfsim check`): it runs Jolla's own validator (names, desktop file, permissions, allowed libraries and QML imports) and must say "Ready for the Harbour store".

## Running on a real phone

`sailfish_phone_run` / `sfsim phone run` installs the same package on a phone. QML + Python: any Sailfish phone that has the components.

## Before done

- `sailfish_run`: no lint errors, no QML errors in the log.
- Tapped through the feature. Screenshot of it. Portrait, and landscape if the page allows it.
- No hardcoded colours or pixel sizes. ES5 in QML.
