# SFOSSimulatorMac

**Sailfish OS on your M-series Mac. Like the iOS Simulator, but for Jolla phones, and built for AI coding agents.**

<p>
  <img src="docs/screenshots/lockscreen.png" width="150" alt="Lock screen">
  <img src="docs/screenshots/app-grid.png" width="150" alt="App grid">
  <img src="docs/screenshots/settings.png" width="150" alt="Settings">
  <img src="docs/screenshots/app-tip-split.png" width="150" alt="A tip splitting app built with the template">
  <img src="docs/screenshots/jolla-c-app-grid.png" width="150" alt="The Jolla C screen size">
</p>

Real Sailfish OS 5.1 (Lipstick home screen, Silica, Jolla's own apps) runs in a native Mac window. It uses QEMU with Apple's Hypervisor framework, so there is no x86 emulation and no VirtualBox, and it boots in about 10 seconds. Click to tap, drag to swipe, type on your Mac keyboard, paste with Cmd+V.

I built it for the London Sailfish hack day (16 January 2027), where most people will arrive with an M-series Mac and no Sailfish phone. Jolla's official SDK emulator is an x86 virtual machine, and it has no Apple Silicon version.

> Unofficial community project. Not affiliated with, endorsed by or supported by Jolla. See [Jolla's terms](#disclaimer-and-licence).

## Quick start

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git && cd SFOSSimulatorMac
./setup.sh                 # once: 10 to 12 minutes, builds everything on your Mac
sfsim selftest             # about a minute, should say 19 passed, 0 failed
sfsim new "My App"         # a working starter app, with AGENTS.md and MCP config
cd my-app && sfsim run     # lint, build, install and launch it in the simulator
```

`setup.sh` shows Jolla's Sailfish OS Terms of Use and asks you to type `accept` before it builds anything. Then it opens **Sailfish Simulator** in `~/Applications`.

## What you get

- **A phone in a window.** Click is a tap, drag is a swipe, Alt-drag is a pinch. Your Mac keyboard types into the phone, Cmd+V pastes any text, Cmd+Left and Cmd+Right rotate it, Cmd+S saves a screenshot.
- **Three screens.** Jolla C2 (720 x 1600, the default), Jolla C (720 x 1280) and Jolla Phone 2026 (approximate and slower). Switch with `sfsim device`.
- **Sound and GPS.** Audio plays on your Mac's speakers. The location is simulated: pick London, Helsinki or Tokyo, or `sfsim location walk` to move along at 5 km/h for navigation and fitness apps.
- **Starter projects.** `sfsim new` makes a QML and Python app (runs on every Sailfish phone) or `--cpp` for aarch64. A build, install and launch takes about 5 seconds, and `sfsim watch` reloads QML when you save.
- **Jolla's store validator** (`sfsim check`), so you know an app is Harbour-ready before you submit it.
- **Real phone.** `sfsim phone setup` once, then `sfsim phone run` puts the same app on a Jolla phone for a demo.

## Built for AI agents

Every project from `sfsim new` comes with an `AGENTS.md` that teaches the agent how Sailfish apps work (Silica components, the old Qt 5.6 JavaScript rules, the usual mistakes) and a ready MCP config. `sfsim mcp` serves 23 tools, so Claude Code, Cursor or Codex can:

- build, install and launch the app
- see it: screenshots and a UI tree with positions
- tap, swipe, type, paste, rotate and move the GPS
- read the app's logs, search Silica's own docs, run the store validator

An agent built and checked a tip splitting app (the fourth screenshot above) from the template, unaided, in about 5 minutes. Terminal only, no MCP? Everything also works as `sfsim` commands, and `AGENTS.md` documents both.

## How fast

Timed on an M4 Pro (macOS 26.6.1):

| | |
|---|---|
| Setup, from scratch | about 11.5 minutes, about 2 GB download |
| Boot to home screen | 8 to 11 s warm, 20 s on the first boot of a self-test |
| Build, install and launch an app | 5 to 7 s |
| Rendering | software (Mesa llvmpipe): smooth for normal apps, slow for 3D and video |

## How it works

```
macOS (Apple Silicon)
 ├─ Sailfish Simulator.app (Swift, built locally) ── VNC over a Unix socket ─┐
 ├─ sfsim CLI / sfsim mcp ── ssh, QMP ──────────────────────────────────────┤
 └─ QEMU (Homebrew), -M virt -accel hvf ◄──────────────────────────────────┘
     ├─ kernel: Linux 6.12 LTS, generic arm64
     └─ rootfs: Jolla's aarch64 repos, installed with zypper from the SDK target
         ├─ graphics: Mesa llvmpipe on virtio-gpu, no libhybris
         ├─ input: a touchscreen and accelerometer made from QEMU's tablet
         ├─ sound, GPS, clipboard, screen profiles, app launcher, docs search
         └─ dev: Jolla's native gcc 13, SDK devel packages, sshd, a shared folder
```

`setup.sh` boots a throwaway Debian arm64 VM, uses it to unpack the Sailfish SDK target, install Sailfish OS from Jolla's public repositories, build the kernel and pack the disk image, then deletes it. Everything stays on your Mac. The long version, including what a phone's hardware adaptation normally does and how each piece is replaced for QEMU, is in [docs/INTERNALS.md](docs/INTERNALS.md).

## Self-test

`sfsim selftest` boots a throwaway copy and checks the lot:

```
PASS  ssh as defaultuser            PASS  UI inspector (sfsim ui)
PASS  lipstick running              PASS  tap by label + Python backend
PASS  touchscreen present           PASS  sound card (PulseAudio output)
PASS  accelerometer present         PASS  simulated GPS (sfsim location)
PASS  network (Jolla repo reachable)PASS  clipboard Mac to phone and back
PASS  Jolla repos usable (zypper)   PASS  Harbour validator passes
PASS  shared folder mounted         PASS  launch a Jolla app (Notes)
PASS  Silica docs searchable        PASS  rotate to landscape
PASS  new project from template     PASS  app running
PASS  build + install + launch app
19 passed, 0 failed.
```

## Before you start

- A Mac with an M1 or newer, macOS 14 or later, [Homebrew](https://brew.sh) and about 12 GB free while building.
- Apple's command line tools (`xcode-select --install`) for the Swift compiler. Without it the app is skipped and `sfsim` still works.
- Intel Macs, Windows and Linux: use Jolla's official Sailfish SDK, which has an x86 emulator.

## Known limits

- Tested on one Mac so far (M4 Pro). More Macs and macOS versions to come.
- The phone commands are rehearsed against the simulator as a stand-in phone, but not yet on a real Jolla phone.
- No GPU acceleration yet (it needs Mesa with virgl and a QEMU with virglrenderer), so 3D and video are slow. No camera, cellular, Bluetooth or NFC.
- The Jolla Phone 2026 screen is approximate: its 1080 x 2400 layout is drawn at 960 x 2134, because QEMU's VNC display stops at 2160 rows.
- Copying from the phone to the Mac works while an app made with `sfsim new` is in front. Pasting from the Mac works everywhere.
- Free of Jolla's commercial extras: no Android app support, Exchange, predictive text or Maps.

## Docs

- [Attendee guide](docs/ATTENDEE-GUIDE.md): install at home, build an app, build it with AI
- [Organiser notes](docs/ORGANISER.md): running a hack day with it, pairing phones, help desk tips
- [Internals](docs/INTERNALS.md): what the guest needed and why

## Disclaimer and licence

This is an unofficial community project. It is not affiliated with, endorsed by or supported by Jolla. "Sailfish", "Sailfish OS" and "Jolla" are trademarks of Jollyboys Ltd and are used here only to describe compatibility.

There is no Jolla software in this repository, and nothing it builds is redistributed. `setup.sh` downloads Sailfish OS packages and the Sailfish SDK target straight from Jolla's public servers (`releases.jolla.com`, `releases.sailfishos.org`) onto your own Mac. That software stays under Jolla's terms, the [Sailfish OS Terms of Use](https://jolla.com/sailfish-eula/) (personal, non-commercial use) and the Sailfish SDK developer agreement (development and testing of your own apps), which you read and accept yourself. Don't share the images it builds. The screenshots above show Jolla's interface and wallpaper running in the simulator.

My own code is [Apache-2.0](LICENSE) (see [NOTICE](NOTICE)). What `sfsim new` copies into your project (`templates/`) is [MIT No Attribution](templates/LICENSE), so your app can use any licence.

If you are from Jolla and want anything changed, open an issue and I will sort it out promptly.
