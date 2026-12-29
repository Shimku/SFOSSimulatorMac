# Build a Sailfish OS app on your Mac

A Sailfish OS phone in a window, a project template, and MCP tools if you use an agent. The same package can go on a real Jolla phone.

## Install (about 10 minutes, needs internet)

You need a Mac with an M1 or newer and macOS 14 or later, [Homebrew](https://brew.sh), and about 12 GB of free disk.

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git ~/SFOSSimulatorMac
~/SFOSSimulatorMac/setup.sh
```

Setup downloads Sailfish OS from Jolla's servers, asks you to accept Jolla's Sailfish OS terms, and builds the simulator on your Mac. When it says **Done**:

```sh
sfsim selftest
```

You should see `19 passed, 0 failed`. If not, the report it prints is the thing to look at.

## Make an app

```sh
sfsim new "My App"     # creates the folder my-app with a working starter app
cd my-app
sfsim run              # builds it and opens it in the simulator
```

The **Sailfish Simulator** window opens with your app on a Jolla C2-sized screen. Click to tap, click and drag to swipe. The Mac keyboard types into text fields.

| In the simulator | How |
|---|---|
| Go home / close the app | toolbar buttons, or Cmd+Shift+H / Cmd+Shift+W |
| Pull-down menu | drag down from the top of the page |
| Back | drag the page to the right |
| Rotate | Cmd+Left / Cmd+Right |
| Screenshot | Cmd+S (saved to your Desktop) |
| Paste from your Mac | Cmd+V pastes into the focused text field (any text, several lines) |
| Copy to your Mac | Cmd+C, while your own app is in front |
| GPS position | Device > Location (London, Helsinki, Tokyo, ... or your own) |
| Other phone sizes | Device > Screen: Jolla C2 (default), Jolla C, Jolla Phone 2026 |
| Run your project again | Cmd+R or the play button |

## Build it with an agent

Open the folder in your coding tool and describe what you want:

```sh
cd my-app
claude          # Claude Code; Cursor and Codex work too: open the folder
```

> "Make this a shared shopping list: add items, tick them off, swipe to delete. Store items in Python with sqlite. Check it works in the simulator."

When Claude Code asks whether you trust the folder, say yes: that switches on the simulator tools the project ships with. `AGENTS.md` covers Silica and Qt 5.6 JavaScript. The `sailfish` MCP connection lets the agent build, run, tap through and screenshot the app. Let it run the app and look at it, or it will miss its own mistakes.

Doing it by hand instead? Edit `qml/pages/MainPage.qml` and `python/app.py`, and use `sfsim watch` to reload the app every time you save.

## Useful commands

| | |
|---|---|
| `sfsim run` | build, install and launch the app in this folder |
| `sfsim watch` | reload the app whenever you save a QML or Python file |
| `sfsim logs -f` | follow your app's log (errors show up here) |
| `sfsim docs list view` | search the official Silica docs |
| `sfsim ui` | list what is on screen, with positions |
| `sfsim shot screen.png` | screenshot |
| `sfsim check` | is it ready for the Harbour store? |
| `sfsim keyboard` | show or hide Sailfish's on-screen keyboard (Cmd+K in the window) |
| `sfsim paste "text"` | paste text into the focused field (no text: your Mac clipboard) |
| `sfsim location helsinki` | set the GPS position (`sfsim location 60.17 24.94` works too) |
| `sfsim location walk tampere 50` | move the phone there at 50 km/h, for map and fitness apps |
| `sfsim device c` | switch the screen to a Jolla C (`c2`, `c`, `phone`), then restart |
| `sfsim stop` / `sfsim start` | stop / start the simulator |
| `sfsim reset` | wipe the simulator back to new |

## Run it on a real phone

If someone has a phone paired already, in your project folder:

```sh
sfsim phone run
```

That builds your app, installs it on the phone over Wi-Fi and opens it. Pair a phone once with `sfsim phone setup <phone-ip>`. Apps made with the default template run on every Jolla phone; apps made with `--cpp` need a 64-bit phone (Jolla C2 or newer).

## Publish it in Jolla's Harbour store (optional)

Projects from `sfsim new` follow the store's rules from the start: `harbour-` package name, the app sandbox, the right icons. Check yours with Jolla's own validator:

```sh
sfsim check
```

When it says **Ready for the Harbour store**, log in at [harbour.jolla.com](https://harbour.jolla.com) with a Jolla account and upload the `.rpm` from your project's `RPMS/` folder. Jolla reviews apps before they appear in the store.

## Good to know

- The simulator is real Sailfish OS 5.1, so what works there works on the phone.
- Graphics are software-rendered: fine for apps, slow for 3D or video.
- Sound plays on your Mac's speakers. GPS is simulated (Device > Location); apps need `Location` or `Audio` in the `Permissions=` line of their `.desktop` file, and agents know this from `AGENTS.md`.
- No camera, cellular, Bluetooth or NFC in the simulator; use the phone for those.
- `~/SailfishShare` on your Mac is `/home/defaultuser/Shared` in the simulator.
- Sailfish OS is a trademark of Jolla. This simulator is an unofficial community tool.
