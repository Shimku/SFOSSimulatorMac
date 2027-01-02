# Using the Sailfish simulator

## Install

You need an M1 or newer, macOS 13 or later, [Homebrew](https://brew.sh), about 12 GB free, and internet. Setup takes about 12 minutes.

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git ~/SFOSSimulatorMac
~/SFOSSimulatorMac/setup.sh
```

This downloads Sailfish OS from Jolla and asks you to accept Jolla's terms. When it says **Done**:

```sh
sfsim selftest
```

You should see `39 passed, 0 failed`. If it fails, look at the report it prints.

Running `setup.sh` again later builds the simulator afresh and erases its phone (installed apps, their data, accounts): it asks before it does.

## Make an app

```sh
sfsim new "My App"
cd my-app
sfsim run
```

**Sailfish Simulator** opens with your app on a Jolla C2-sized screen. Click to tap, drag to swipe. The Mac keyboard types into text fields.

| | |
|---|---|
| Home / close the app | toolbar, or Cmd+Shift+H / Cmd+Shift+W |
| Pull-down menu | drag down from the top of the page |
| Back | drag the page to the right |
| Rotate | Cmd+Left / Cmd+Right |
| Screenshot | Cmd+S (saved to the Desktop) |
| Paste from the Mac | Cmd+V |
| Copy to the Mac | Cmd+C, with your app in front |
| GPS | Device > Location |
| Screen | Device > Screen: Jolla C2, Jolla C, Jolla Phone 2026 |
| Run again | Cmd+R |
| Open another project | File > Open Project (Cmd+O) |
| Install an RPM | File > Install App (Cmd+I) |
| App log | File > App Log (Cmd+Shift+L) |
| Unlock the lock screen | Device > Unlock (Cmd+Shift+U) |
| Window size | View: Actual Size, Zoom In, Zoom Out (Cmd+0, Cmd++, Cmd+-) |

New projects use `org.example` as the organisation in their data folder. To use your own, run `SFSIM_ORG=com.yourname sfsim new "My App"`.

## Agent

```sh
cd my-app
claude
```

In Cursor, open the project folder. Codex (`codex` in the folder) reads `AGENTS.md` and uses the `sfsim` commands listed there.

> "Make this a shared shopping list: add items, tick them off, swipe to delete. Store items in Python with SQLite. Check it works in the simulator."

When Claude Code asks whether you trust the folder, say yes. That turns on the project's MCP tools. `AGENTS.md` covers Silica and Qt 5.6 JavaScript.

You can also edit `qml/pages/MainPage.qml` and `python/app.py` yourself. `sfsim watch` reloads on save.

## Commands

| | |
|---|---|
| `sfsim run` | build, install, launch |
| `sfsim watch` | reload on save, showing any error the app then logs (C++ in `src/`, the `.desktop` file, `rpm/` or `icons/`: built again) |
| `sfsim logs -f` | app log, live (it carries on when the app starts again) |
| `sfsim docs pulldownmenu` | search the Silica docs |
| `sfsim ui` | what is on screen (switches with `[on]` or `[off]`) |
| `sfsim shot screen.png` | screenshot |
| `sfsim record` | record the screen to a .mov (`sfsim record clip.mov 10` for 10 s; Cmd+Shift+R in the window) |
| `sfsim check` | Harbour validator |
| `sfsim icon picture.png` | the launcher icon in the four sizes Harbour wants (PNG, JPEG or SVG) |
| `sfsim uninstall harbour-my-app` | stop and remove an app and its data (`--keep-data` keeps the data) |
| `sfsim keyboard` | show or hide the on-screen keyboard (Cmd+K; `status`: which it is) |
| `sfsim paste "text"` | paste (empty: Mac clipboard) |
| `sfsim copy` | the phone's clipboard to the Mac, with your app in front (`--print`: only show it) |
| `sfsim location helsinki` | GPS (`sfsim location 60.17 24.94`) |
| `sfsim location walk tampere 50` | move at 50 km/h |
| `sfsim call` / `sfsim call end` | someone calls (`sfsim call +44... "Name"`, `sfsim call private`) / hangs up |
| `sfsim sms +447700900123 "text"` | an SMS arrives |
| `sfsim signal 20` | signal strength in % |
| `sfsim network roaming` | `home`, `roaming`, `searching`, `denied`, `none`; no argument: the state |
| `sfsim sim out` | take the SIM out (`in` puts it back) |
| `sfsim internet off` | no internet: the phone stays connected, but nothing beyond it answers, to see how your app copes offline (`on`; no argument: the state; a resumed phone stays offline, a fresh boot is online) |
| `sfsim battery 15 charging` | battery level and charger (`discharging`, `full`); no argument: the state |
| `sfsim device c` | Jolla C (`c2`, `c`, `phone`); restart after |
| `sfsim stop` / `sfsim start` | stop saves the phone, start resumes it in about 3 s (`--cold`: boot fresh) |
| `sfsim reset` | wipe the simulator |
| `sfsim help` | every command (`sfsim run --help`: one) |

## Phone

```sh
sfsim phone run
```

This builds the app in the simulator, copies it to the phone and opens it. Pair once with `sfsim phone setup <phone-ip>`. QML and Python apps are not tied to a CPU. `--cpp` apps need a 64-bit phone (Jolla C2 or newer). More: [PHONE.md](PHONE.md).

## Harbour

```sh
sfsim check
```

When it says **Ready for the Harbour store**, upload the `.rpm` from `RPMS/` at [harbour.jolla.com](https://harbour.jolla.com). Jolla reviews it. For each later upload, raise `Version:` in `rpm/*.spec`.

## Calls and SMS

The simulator has a SIM on a simulated network (ofono's phonesim), so Phone, Messages and apps that use telephony work. A call you dial rings for 3 s, then answers. 155 is busy, and 199 calls you back 5 s later. The name in `sfsim call NUMBER NAME` is what the network sends; the Phone app shows the name from Contacts instead. There is no sound on calls.

## Jolla Store

Sign in with your Jolla account in Settings > Accounts, then open Store. `sfsim reset` signs you out and gives the simulator a new device ID.

## If something fails

Run `sfsim selftest` and read its report. Then try `sfsim stop --shutdown && sfsim start`, and last `sfsim stop && sfsim reset` (wipes the simulator, not your project folders).

In Claude Code, trust the folder or the MCP tools stay off: restart `claude` in the project and say yes. Some company Macs block project MCP; use the `sfsim` commands instead.

Common mistakes: ES6 in QML (Qt 5.6 is ES5), Qt Quick Controls, invented Silica properties. `sfsim run` runs `qmllint`, and the rest shows in the app log. `AGENTS.md` has the full list.

| If | Then |
|---|---|
| The app opens and closes at once, or a page stays empty | `sfsim logs` shows why: a QML error or a Python traceback. `sfsim run` prints them too, and exits with 2 |
| GPS, sound or pictures do nothing | the permission is missing: add `Location`, `Audio` or `Pictures` to `Permissions=` in the `.desktop` file |
| `sfsim ui` says "no answer from the app on screen" | it reads apps made with `sfsim new` (they have `qml/sfsim/Inspector.qml`) while they are in front. For other apps, use `sfsim shot` and `sfsim tap X Y` |
| "waiting for the other build" | `sfsim watch` or another `sfsim run` is building the same app; it goes on when that one is done |
| The lock screen is up | Device > Unlock (Cmd+Shift+U), or `sfsim gesture unlock` |
| Old test apps crowd the home screen | `sfsim uninstall harbour-old-app` |
| A port the simulator needs is taken | `sfsim start` names the program holding it; quit that, or stop the other simulator |

## Limits

- Graphics are software-rendered. 3D and video are slow.
- Sound plays through the Mac speakers. GPS is Device > Location. Apps that use those need `Location` or `Audio` in `Permissions=` in the `.desktop` file.
- No camera, Bluetooth or NFC. Cellular is simulated: calls and SMS, no call audio, MMS or mobile data.
- `~/SailfishShare` on the Mac is `/home/defaultuser/Shared` in the simulator.
- Sailfish OS is a trademark of Jolla. This simulator is unofficial.
