# SFOSSimulatorMac

A Sailfish OS simulator for Apple Silicon Macs. It runs the real OS (Sailfish OS 5.1) in a window.

<p>
  <img src="docs/screenshots/lockscreen.png" width="130" alt="Lock screen">
  <img src="docs/screenshots/app-grid.png" width="130" alt="App grid">
  <img src="docs/screenshots/incoming-call.png" width="130" alt="An incoming call from sfsim call">
  <img src="docs/screenshots/messages.png" width="130" alt="An SMS from sfsim sms and a reply">
  <img src="docs/screenshots/app-tip-split.png" width="130" alt="A tip splitting app built with the template">
  <img src="docs/screenshots/jolla-c-app-grid.png" width="130" alt="The Jolla C screen size">
</p>

Click is a tap, drag is a swipe, and Alt-drag is a pinch. Type on the Mac keyboard. Cmd+V pastes, Cmd+Left / Cmd+Right rotate, Cmd+S saves a screenshot, Cmd+Shift+R records the screen. Lipstick, Silica and Jolla's own apps run on QEMU with Apple's Hypervisor framework.

Jolla's SDK emulator is an x86 VirtualBox image and does not run on Apple Silicon.

> Unofficial community project. Not affiliated with, endorsed by or supported by Jolla. See [Jolla's terms](#disclaimer-and-licence).

## Before you start

- M1 or newer, macOS 13 or later, [Homebrew](https://brew.sh), about 12 GB free while building.
- The window app needs Apple's command line tools (`xcode-select --install`) for the Swift compiler.
- On Intel Macs, Windows and Linux, use Jolla's official Sailfish SDK.

## Quick start

```sh
git clone https://github.com/Shimku/SFOSSimulatorMac.git && cd SFOSSimulatorMac
./setup.sh                 # once: about 12 minutes, builds everything on your Mac
sfsim selftest             # about two minutes, should say 38 passed, 0 failed
sfsim new "My App"
cd my-app && sfsim run
```

`setup.sh` shows Jolla's Sailfish OS Terms of Use. Type `accept`. **Sailfish Simulator** goes in `~/Applications`.

`sfsim device` switches the screen: Jolla C2 (720x1600, the default), Jolla C (720x1280), or Jolla Phone 2026. Sound plays through the Mac speakers. `sfsim location helsinki` sets the GPS; `sfsim location walk LAT LON` walks there at 5 km/h. `sfsim check` is Jolla's Harbour validator. `sfsim phone setup` then `sfsim phone run` puts the same app on a real phone. `sfsim watch` reloads the app when you save. `sfsim battery 15 charging` sets the battery. `sfsim record` records the screen to a video.

The Jolla Store works: sign in with your Jolla account in Settings > Accounts, then open Store.

Phone and Messages work on a simulated SIM and network. `sfsim call` rings the phone, `sfsim sms +447700900123 "hi"` sends it an SMS, and calls you dial ring for 3 s, then answer. `sfsim signal`, `sfsim network` and `sfsim sim out` change the signal, the registration and the SIM. `sfsim internet off` takes the internet away (the phone stays connected, but nothing beyond it answers), to see how an app copes offline.

## How it works

```
macOS (Apple Silicon)
 ├─ Sailfish Simulator.app (Swift, built locally) ── VNC over a Unix socket ─┐
 ├─ sfsim CLI / sfsim mcp ── ssh, QMP ───────────────────────────────────────┤
 └─ QEMU (Homebrew), -M virt -accel hvf ◄────────────────────────────────────┘
     ├─ kernel: Linux 6.12 LTS, generic arm64
     └─ rootfs: Jolla's aarch64 repos, installed with zypper from the SDK target
         ├─ graphics: Mesa llvmpipe on virtio-gpu, no libhybris
         ├─ input: a touchscreen and accelerometer made from QEMU's tablet
         ├─ sound, GPS, battery, clipboard, screen profiles, Jolla Store, app launcher, docs search
         ├─ mobile network: ofono's phonesim as modem and SIM (calls, SMS, signal, USSD)
         └─ dev: Jolla's gcc, SDK devel packages, sshd, a shared folder
```

`setup.sh` boots a Debian arm64 VM, unpacks the SDK target, installs Sailfish OS from Jolla's public repositories, builds the kernel, packs the disk image, then deletes the VM. [docs/INTERNALS.md](docs/INTERNALS.md)

Timed on an M4 Pro (macOS 26): setup about 11.5 minutes, ~2 GB download. Boot 8 to 11 s. `sfsim stop` saves the phone and `sfsim start` resumes it in about 3 s, with apps still open. Build, install and launch an app takes 5 to 7 s. Graphics are Mesa llvmpipe, which is slow for 3D and video.

## MCP

`sfsim new` writes an `AGENTS.md` and MCP configs for Claude Code and Cursor. `sfsim mcp` exposes 30 tools. The same actions are also `sfsim` commands.

## Limits

- Tested on one Mac (M4 Pro).
- `sfsim phone` has only been tried against the simulator so far.
- Graphics are software-rendered. No camera, Bluetooth or NFC.
- Calls and SMS are simulated: no call audio, MMS or mobile data. The internet comes through the Mac.
- The Jolla Phone 2026 screen is approximate: its 1080x2400 layout is drawn at 960x2134, because QEMU's VNC display stops at 2160 rows.
- Copying to the Mac works while an app from `sfsim new` is in front. Pasting from the Mac works everywhere.
- No Android apps, Exchange, predictive text or Maps.

## Docs

- [docs/GUIDE.md](docs/GUIDE.md)
- [docs/PHONE.md](docs/PHONE.md)
- [docs/INTERNALS.md](docs/INTERNALS.md)

## Disclaimer and licence

This is an unofficial community project. It is not affiliated with, endorsed by or supported by Jolla. "Sailfish", "Sailfish OS" and "Jolla" are trademarks of Jolla Mobile Ltd and are used here only to describe compatibility.

There is no Jolla software in this repository, and nothing it builds is redistributed. `setup.sh` downloads Sailfish OS packages and the Sailfish SDK target straight from Jolla's public servers (`releases.jolla.com`, `releases.sailfishos.org`) onto your own Mac. That software stays under Jolla's terms, the [Sailfish OS Terms of Use](https://jolla.com/sailfish-eula/) (personal, non-commercial use) and the Sailfish SDK developer agreement (development and testing of your own apps), which you read and accept yourself. Don't share the images it builds. The screenshots above show Jolla's interface and wallpaper running in the simulator.

My own code is [Apache-2.0](LICENSE) (see [NOTICE](NOTICE)). The simulated mobile network is ofono's [phonesim](https://git.kernel.org/pub/scm/network/ofono/phonesim.git) (GPL-2.0), downloaded and built on your Mac; this repository only holds a patch to it, under the same licence. What `sfsim new` copies into your project (`templates/`) is [MIT No Attribution](templates/LICENSE).
