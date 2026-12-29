# SFOSSimulatorMac

Sailfish OS 5.1 on an M-series Mac.

<p>
  <img src="docs/screenshots/lockscreen.png" width="150" alt="Lock screen">
  <img src="docs/screenshots/app-grid.png" width="150" alt="App grid">
  <img src="docs/screenshots/settings.png" width="150" alt="Settings">
  <img src="docs/screenshots/app-tip-split.png" width="150" alt="A tip splitting app built with the template">
  <img src="docs/screenshots/jolla-c-app-grid.png" width="150" alt="The Jolla C screen size">
</p>

Click is a tap. Drag is a swipe. Alt-drag pinches. Type on the Mac keyboard, Cmd+V pastes, Cmd+Left / Cmd+Right rotate, Cmd+S screenshot. Lipstick, Silica, Jolla's apps. QEMU + HVF. About 10 seconds to boot on an M4 Pro.

Jolla's SDK emulator is x86.

> Unofficial community project. Not affiliated with, endorsed by or supported by Jolla. See [Jolla's terms](#disclaimer-and-licence).

## Before you start

- M1 or newer, macOS 14+, [Homebrew](https://brew.sh), about 12 GB free while building.
- Swift compiler: `xcode-select --install`. The window app needs it.
- Intel Mac, Windows, Linux: Jolla's Sailfish SDK.

## Quick start

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git && cd SFOSSimulatorMac
./setup.sh                 # once: 10 to 12 minutes, builds everything on your Mac
sfsim selftest             # about a minute, should say 19 passed, 0 failed
sfsim new "My App"
cd my-app && sfsim run
```

`setup.sh` shows Jolla's Sailfish OS Terms of Use. Type `accept`. **Sailfish Simulator** goes in `~/Applications`.

`sfsim device`: Jolla C2 (720 x 1600), Jolla C, Jolla Phone 2026.

Sound on the Mac speakers. `sfsim location helsinki`. `sfsim location walk` at 5 km/h.

`sfsim check` is Jolla's Harbour validator. `sfsim phone setup` then `sfsim phone run`. `sfsim watch` reloads QML on save.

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

`setup.sh` boots a Debian arm64 VM, unpacks the SDK target, installs Sailfish OS from Jolla's public repositories, builds the kernel, packs the disk image, deletes the VM. [docs/INTERNALS.md](docs/INTERNALS.md)

M4 Pro, macOS 26.6.1. Setup about 11.5 minutes, ~2 GB download. Boot 8 to 11 s warm, 20 s on the first boot of a self-test. Build, install and launch an app: 5 to 7 s. Mesa llvmpipe. 3D and video are slow.

## MCP

`sfsim new` writes `AGENTS.md` and an MCP config. `sfsim mcp` is 23 tools.

Fourth screenshot is a tip splitter from the template.

## Limits

- One Mac tested (M4 Pro).
- `sfsim phone` only against the simulator so far.
- Software rendering. No camera, cellular, Bluetooth, NFC.
- Jolla Phone 2026: 1080 x 2400 layout drawn at 960 x 2134. QEMU's VNC display stops at 2160 rows.
- Copy to the Mac: an app from `sfsim new` has to be in front. Paste from the Mac works everywhere.
- No Android apps, Exchange, predictive text or Maps.

## Docs

- [docs/ATTENDEE-GUIDE.md](docs/ATTENDEE-GUIDE.md)
- [docs/ORGANISER.md](docs/ORGANISER.md)
- [docs/INTERNALS.md](docs/INTERNALS.md)

## Disclaimer and licence

This is an unofficial community project. It is not affiliated with, endorsed by or supported by Jolla. "Sailfish", "Sailfish OS" and "Jolla" are trademarks of Jollyboys Ltd and are used here only to describe compatibility.

There is no Jolla software in this repository, and nothing it builds is redistributed. `setup.sh` downloads Sailfish OS packages and the Sailfish SDK target straight from Jolla's public servers (`releases.jolla.com`, `releases.sailfishos.org`) onto your own Mac. That software stays under Jolla's terms, the [Sailfish OS Terms of Use](https://jolla.com/sailfish-eula/) (personal, non-commercial use) and the Sailfish SDK developer agreement (development and testing of your own apps), which you read and accept yourself. Don't share the images it builds. The screenshots above show Jolla's interface and wallpaper running in the simulator.

My own code is [Apache-2.0](LICENSE) (see [NOTICE](NOTICE)). What `sfsim new` copies into your project (`templates/`) is [MIT No Attribution](templates/LICENSE).
