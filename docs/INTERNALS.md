# Internals

How the simulator is put together, and what the guest needed that a phone normally provides.

## Layout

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

`setup.sh` boots a throwaway Debian arm64 VM (the builder) for the Linux-only work (unpack the SDK target, install packages into a new root, build the kernel, pack the image) and deletes it afterwards.

| Piece | Where |
|---|---|
| One-step install | `setup.sh` |
| CLI | `sfsim` |
| MCP server | `scripts/mcp_server.py` |
| Mac app | `app/*.swift`, built by `scripts/build-app.sh` |
| Image build | `scripts/build-image.sh` driving `scripts/guest/*.sh` in the builder |
| Package list | `scripts/guest/mkrootfs.sh` |
| Guest config and helpers | `guest/overlay/`, `guest/src/sfsim-inputd.c`, `guest/src/sfsim-gps.c` |
| Kernel config | `kernel/sailfish-virt.config` |
| Project templates | `templates/` (`qml`, `cpp`, `agent`, `common`) |

## What the guest needed, and why

Things a phone's hardware adaptation normally provides, replaced for QEMU:

- Lipstick on `eglfs_kms` with Mesa instead of hwcomposer/libhybris (`/var/lib/environment/compositor/60-sailfish-sim.conf`).
- mce never blanks or suspends (`/etc/mce/60-sailfish-sim.conf`); the kernel has no `CONFIG_SUSPEND`, because a suspended guest has no wake source.
- Rotation: a uinput accelerometer, `sensord.conf.d` entries, and `/etc/xdg/QtProject/Sensors.conf`, without which Qt registers no sensorfw backends.
- `ssu re 5.1.0.11`: the image ships with release `latest`, which does not exist on Jolla's server, so nothing could be installed in the guest.
- Docs are kept (`rpm.install.excludedocs = no`) so AI tools can search the Silica reference.
- Sound: QEMU's virtio-sound device plays through Core Audio. QtMultimedia's resource-policy plugin is removed, because it asks ohmd for permission to play and ohmd needs a phone's policy package; without it nothing ever plays.
- GPS: Sailfish apps get positions from geoclue-master (Geoclue 0.12) through QtPositioning. `sfsim-gps` is a Geoclue provider that reads `/run/sailfish-sim/location` every second and computes speed and heading; location services are switched on with the agreement accepted.
- Screen profiles: `sfsim device` picks a resolution, Silica pixel ratio and icon set; `sfsim-device.service` applies them from the kernel command line before the session starts.
- Clipboard: Lipstick shows the current clipboard only to the keyboard and the app in front, so a background service can set it (Mac to phone) but not read it; reading goes through the Inspector in `sfsim new` projects.
- `defaultuser` is created at build time the way `start-autologin` would, with the first-run wizard marked done and connman's Wired technology on.

## Developer notes

- Rebuild the image after changing the overlay, packages or kernel: `./setup.sh --keep-builder` once, later `scripts/builder-vm.sh` and `scripts/build-image.sh`. Stop the simulator first: the user disk is a qcow2 overlay on the base image.
- QEMU sockets live in `/tmp/sfsim-$UID/` because macOS caps Unix socket paths at 104 bytes.
- The builder disk uses `discard=unmap` and is trimmed after each build; without that its qcow2 grows to tens of GB.
- On managed Macs, an enterprise Claude Code policy can block project MCP servers; agents then fall back to the `sfsim` CLI, which `AGENTS.md` documents too.
