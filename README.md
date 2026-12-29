# SFOSSimulatorMac

**Sailfish OS 5.1 in a native window on an M-series Mac.**

<p>
  <img src="docs/screenshots/lockscreen.png" width="150" alt="Lock screen">
  <img src="docs/screenshots/app-grid.png" width="150" alt="App grid">
  <img src="docs/screenshots/settings.png" width="150" alt="Settings">
  <img src="docs/screenshots/app-tip-split.png" width="150" alt="A tip splitting app built with the template">
  <img src="docs/screenshots/jolla-c-app-grid.png" width="150" alt="The Jolla C screen size">
</p>

Click to tap, drag to swipe, Alt-drag to pinch. Type on the Mac keyboard, paste with Cmd+V, rotate with Cmd+Left / Cmd+Right, screenshot with Cmd+S. Lipstick, Silica and Jolla's own apps. QEMU with Apple's Hypervisor framework: no x86 emulation, no VirtualBox. Boot is about 10 seconds on an M4 Pro.

Jolla's SDK emulator is an x86 VM and has no Apple Silicon build. This is what I use on a Mac, and it is handy for workshops or hack days where people bring Macs but not Sailfish phones.

> Unofficial community project. Not affiliated with, endorsed by or supported by Jolla. See [Jolla's terms](#disclaimer-and-licence).

## Before you start

- An M1 or newer, macOS 14 or later, [Homebrew](https://brew.sh), about 12 GB free while building.
- Apple's command line tools (`xcode-select --install`) for the Swift compiler. Without them the window app is skipped and `sfsim` still works.
- Intel Macs, Windows and Linux: use Jolla's official Sailfish SDK (x86 emulator).

## Quick start

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git && cd SFOSSimulatorMac
./setup.sh                 # once: 10 to 12 minutes, builds everything on your Mac
sfsim selftest             # about a minute, should say 19 passed, 0 failed
sfsim new "My App"         # starter app, with AGENTS.md and MCP config
cd my-app && sfsim run     # lint, build, install and launch it in the simulator
```

`setup.sh` shows Jolla's Sailfish OS Terms of Use and asks you to type `accept` before it builds anything. Then it puts **Sailfish Simulator** in `~/Applications`.

`sfsim device` switches screens (Jolla C2 720 x 1600 by default, Jolla C, Jolla Phone 2026). Sound plays on the Mac. GPS is simulated: `sfsim location helsinki`, or `sfsim location walk` to move at 5 km/h. `sfsim check` is Jolla's Harbour validator. `sfsim phone setup` once, then `sfsim phone run` puts the same app on a real phone. `sfsim watch` reloads QML when you save.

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

`setup.sh` boots a throwaway Debian arm64 VM, unpacks the Sailfish SDK target, installs Sailfish OS from Jolla's public repositories, builds the kernel and packs the disk image, then deletes the VM. Everything stays on your Mac. Longer notes, including what a phone's hardware adaptation normally does: [docs/INTERNALS.md](docs/INTERNALS.md).

Timed on an M4 Pro (macOS 26.6.1): setup about 11.5 minutes (~2 GB download); boot 8 to 11 s warm (20 s on the first boot of a self-test); build, install and launch an app 5 to 7 s. Rendering is Mesa llvmpipe: fine for normal apps, slow for 3D and video.

## Agents

`sfsim new` writes an `AGENTS.md` (Silica, Qt 5.6 / ES5, the usual mistakes) and MCP config. `sfsim mcp` exposes 23 tools: build, install and launch; screenshots and a UI tree; tap, swipe, type, paste, rotate and GPS; logs; Silica docs; Harbour validator.

The fourth screenshot is a tip-splitting app an agent built from the template in about 5 minutes. Without MCP, the same things are `sfsim` commands; `AGENTS.md` lists both.

## Known limits

- Tested on one Mac so far (M4 Pro).
- Phone commands have been tried against the simulator as a stand-in, not yet on a real Jolla phone.
- No GPU acceleration yet (that needs Mesa with virgl and a QEMU with virglrenderer), so 3D and video are slow. No camera, cellular, Bluetooth or NFC.
- The Jolla Phone 2026 screen is approximate: its 1080 x 2400 layout is drawn at 960 x 2134, because QEMU's VNC display stops at 2160 rows.
- Copying from the phone to the Mac works while an app made with `sfsim new` is in front. Pasting from the Mac works everywhere.
- No Jolla commercial extras: no Android app support, Exchange, predictive text or Maps.

## Docs

- [User guide](docs/ATTENDEE-GUIDE.md): install, build an app, use an agent
- [Workshop notes](docs/ORGANISER.md): running a session with it, pairing phones, help desk
- [Internals](docs/INTERNALS.md): what the guest needed and why

## Disclaimer and licence

This is an unofficial community project. It is not affiliated with, endorsed by or supported by Jolla. "Sailfish", "Sailfish OS" and "Jolla" are trademarks of Jollyboys Ltd and are used here only to describe compatibility.

There is no Jolla software in this repository, and nothing it builds is redistributed. `setup.sh` downloads Sailfish OS packages and the Sailfish SDK target straight from Jolla's public servers (`releases.jolla.com`, `releases.sailfishos.org`) onto your own Mac. That software stays under Jolla's terms, the [Sailfish OS Terms of Use](https://jolla.com/sailfish-eula/) (personal, non-commercial use) and the Sailfish SDK developer agreement (development and testing of your own apps), which you read and accept yourself. Don't share the images it builds. The screenshots above show Jolla's interface and wallpaper running in the simulator.

My own code is [Apache-2.0](LICENSE) (see [NOTICE](NOTICE)). What `sfsim new` copies into your project (`templates/`) is [MIT No Attribution](templates/LICENSE), so your app can use any licence.

If you are from Jolla and want anything changed, open an issue.
