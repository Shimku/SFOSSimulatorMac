# Internals

```
macOS (Apple Silicon)
 ├─ Sailfish Simulator.app (Swift, built locally) ── VNC over a Unix socket ─┐
 ├─ sfsim CLI / sfsim mcp ── ssh, QMP ──────────────────────────────────────┤
 └─ QEMU (Homebrew), -M virt -accel hvf ◄──────────────────────────────────┘
     ├─ kernel: Linux 6.12 LTS, generic arm64, everything built in (no modules, no suspend)
     └─ rootfs: Jolla's aarch64 repos, installed with zypper --root from the SDK target
         ├─ graphics: Mesa llvmpipe (kms_swrast) + Qt eglfs_kms on virtio-gpu, no libhybris
         ├─ input: sfsim-inputd turns QEMU's tablet into a touchscreen and adds an accelerometer
         ├─ sound: virtio-sound to Core Audio, PulseAudio in the guest
         ├─ GPS: sfsim-gps, a Geoclue position provider fed by sfsim location
         ├─ clipboard: a session service that sfsim paste puts Mac text through
         ├─ screen: sfsim-device sets resolution, pixel ratio and artwork from the kernel command line
         ├─ sfsim-guest: launch apps, per-app logs, qmllint, docs/icon search
         └─ dev: gcc 13, SDK devel packages, Silica docs, sshd, 9p shared folder
```

`setup.sh` boots a Debian arm64 VM, unpacks the SDK target, installs packages into a new root, builds the kernel, packs the image, deletes the VM.

| | |
|---|---|
| Install | `setup.sh` |
| CLI | `sfsim` |
| MCP | `scripts/mcp_server.py` |
| Mac app | `app/*.swift`, `scripts/build-app.sh` |
| Image | `scripts/build-image.sh`, `scripts/guest/*.sh` |
| Packages | `scripts/guest/mkrootfs.sh` |
| Guest | `guest/overlay/`, `guest/src/sfsim-inputd.c`, `guest/src/sfsim-gps.c` |
| Kernel | `kernel/sailfish-virt.config` |
| Templates | `templates/` (`qml`, `cpp`, `agent`, `common`) |

## Guest

- Lipstick on `eglfs_kms` with Mesa (`/var/lib/environment/compositor/60-sailfish-sim.conf`). Phones use hwcomposer/libhybris.
- mce does not blank or suspend (`/etc/mce/60-sailfish-sim.conf`). Kernel has no `CONFIG_SUSPEND`. A suspended guest has no wake source.
- Rotation: uinput accelerometer, `sensord.conf.d`, `/etc/xdg/QtProject/Sensors.conf`. Qt registers no sensorfw backends if those are missing.
- `ssu re 5.1.0.11`. The image ships with release `latest`, which is not on Jolla's server.
- Docs kept: `rpm.install.excludedocs = no`.
- Sound: virtio-sound through Core Audio. QtMultimedia's resource-policy plugin is removed. It asks ohmd, and ohmd wants a phone policy package. Audio/MediaPlayer/SoundEffect then play.
- GPS: geoclue-master (Geoclue 0.12) via QtPositioning. `sfsim-gps` reads `/run/sailfish-sim/location` every second, computes speed and heading. Location services on, agreement accepted.
- `sfsim device` picks resolution, Silica pixel ratio, icon set. `sfsim-device.service` applies them from the kernel command line before the session.
- Clipboard: Lipstick shows it to the keyboard and the app in front. A background service can set it. Reading goes through the Inspector in `sfsim new` projects.
- `defaultuser` created at build the way `start-autologin` would. First-run wizard marked done. connman Wired on.

## Notes

- Overlay / packages / kernel: `./setup.sh --keep-builder` once, later `scripts/builder-vm.sh` and `scripts/build-image.sh`. Stop the simulator first. User disk is a qcow2 overlay on the base image.
- QEMU sockets: `/tmp/sfsim-$UID/`. macOS Unix socket paths cap at 104 bytes.
- Builder disk: `discard=unmap`, trimmed after each build. Otherwise the qcow2 grows to tens of GB.
- Managed Macs: an enterprise Claude Code policy can block project MCP. `sfsim` CLI is in `AGENTS.md`.
