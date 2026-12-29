# Build a Sailfish OS app on your Mac

## Install

M1 or newer, macOS 14+, [Homebrew](https://brew.sh), about 12 GB free. Needs internet. About 10 minutes.

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git ~/SFOSSimulatorMac
~/SFOSSimulatorMac/setup.sh
```

Downloads Sailfish OS from Jolla. Asks you to accept Jolla's terms. When it says **Done**:

```sh
sfsim selftest
```

`19 passed, 0 failed`. If it fails, the report it prints.

## Make an app

```sh
sfsim new "My App"
cd my-app
sfsim run
```

**Sailfish Simulator** opens on a Jolla C2-sized screen. Click to tap, drag to swipe. Mac keyboard types into text fields.

| | |
|---|---|
| Home / close the app | toolbar, or Cmd+Shift+H / Cmd+Shift+W |
| Pull-down menu | drag down from the top of the page |
| Back | drag the page to the right |
| Rotate | Cmd+Left / Cmd+Right |
| Screenshot | Cmd+S (Desktop) |
| Paste from the Mac | Cmd+V |
| Copy to the Mac | Cmd+C, your app in front |
| GPS | Device > Location |
| Screen | Device > Screen: Jolla C2, Jolla C, Jolla Phone 2026 |
| Run again | Cmd+R |

## Agent

```sh
cd my-app
claude
```

Cursor and Codex: open the folder.

> "Make this a shared shopping list: add items, tick them off, swipe to delete. Store items in Python with sqlite. Check it works in the simulator."

Claude Code asks whether you trust the folder. Yes. That turns on the project's MCP tools. `AGENTS.md` is Silica and Qt 5.6 JavaScript.

Or edit `qml/pages/MainPage.qml` and `python/app.py`. `sfsim watch` reloads on save.

## Commands

| | |
|---|---|
| `sfsim run` | build, install, launch |
| `sfsim watch` | reload on save |
| `sfsim logs -f` | app log |
| `sfsim docs list view` | Silica docs |
| `sfsim ui` | what's on screen |
| `sfsim shot screen.png` | screenshot |
| `sfsim check` | Harbour validator |
| `sfsim keyboard` | on-screen keyboard (Cmd+K) |
| `sfsim paste "text"` | paste (empty: Mac clipboard) |
| `sfsim location helsinki` | GPS (`sfsim location 60.17 24.94`) |
| `sfsim location walk tampere 50` | move at 50 km/h |
| `sfsim device c` | Jolla C (`c2`, `c`, `phone`); restart after |
| `sfsim stop` / `sfsim start` | |
| `sfsim reset` | wipe the simulator |

## Phone

```sh
sfsim phone run
```

Builds, installs over Wi-Fi, opens it. Pair once: `sfsim phone setup <phone-ip>`. Default template: any Jolla phone. `--cpp`: 64-bit (Jolla C2 or newer).

## Harbour

```sh
sfsim check
```

**Ready for the Harbour store**: upload the `.rpm` from `RPMS/` at [harbour.jolla.com](https://harbour.jolla.com). Jolla reviews it.

## Limits

- Real Sailfish OS 5.1.
- Software rendering. 3D and video are slow.
- Sound on the Mac. GPS is Device > Location. Apps that need those: `Location` or `Audio` in `Permissions=` in the `.desktop` file.
- No camera, cellular, Bluetooth, NFC.
- `~/SailfishShare` is `/home/defaultuser/Shared`.
- Sailfish OS is a trademark of Jolla. Unofficial.
