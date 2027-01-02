# Internals

```
macOS (Apple Silicon)
 ├─ Sailfish Simulator.app (Swift, built locally) ── VNC over a Unix socket ─┐
 ├─ sfsim CLI / sfsim mcp ── ssh, QMP ───────────────────────────────────────┤
 └─ QEMU (Homebrew), -M virt -accel hvf, 4 to 8 CPUs ◄───────────────────────┘
     ├─ kernel: Linux 6.12 LTS, generic arm64, everything built in (no modules, no suspend)
     └─ rootfs: Jolla's aarch64 repos, installed with zypper --root from the SDK target
         ├─ graphics: Mesa llvmpipe (kms_swrast) + Qt eglfs_kms on virtio-gpu, no libhybris
         ├─ input: sfsim-inputd turns QEMU's tablet into a touchscreen and adds an accelerometer
         ├─ sound: Intel HD Audio to Core Audio, PulseAudio in the guest
         ├─ GPS: sfsim-gps, a Geoclue position provider fed by sfsim location
         ├─ battery: the kernel's test battery and charger, set by sfsim battery
         ├─ mobile network: ofono's phonesim as modem and SIM, sfsim-slot as its SIM slot
         ├─ clipboard: a session service that sfsim paste puts Mac text through
         ├─ screen: sfsim-device sets resolution, pixel ratio and artwork from the kernel command line
         ├─ sfsim-guest: launch apps, per-app logs, qmllint, docs/icon search
         └─ dev: gcc, SDK devel packages, Silica docs, sshd, 9p shared folder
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
| Guest | `guest/overlay/`, `guest/src/` (touchscreen and accelerometer, GPS, SIM slot, phonesim patch) |
| Kernel | `kernel/sailfish-virt.config` |
| Templates | `templates/` (`qml`, `cpp`, `agent`, `common`) |

## Guest

- Lipstick on `eglfs_kms` with Mesa (`/var/lib/environment/compositor/60-sailfish-sim.conf`). Phones use hwcomposer/libhybris.
- mce does not blank or suspend (`/etc/mce/60-sailfish-sim.conf`). Kernel has no `CONFIG_SUSPEND`. A suspended guest has no wake source.
- Rotation: uinput accelerometer, `sensord.conf.d`, `/etc/xdg/QtProject/Sensors.conf`. Qt registers no sensorfw backends if those are missing.
- `ssu re 5.1.0.11`. The image ships with release `latest`, which is not on Jolla's server.
- Docs kept: `rpm.install.excludedocs = no`.
- The journal keeps 32 MB in RAM, not a phone's 1 MB, which a busy app filled in minutes (`sfsim logs` then lost its start). `sfsim start` writes `/etc/systemd/journald.conf.d/50-sailfish-sim.conf` if it is missing and restarts journald, which keeps its log streams over the restart (systemd 238's file descriptor store).
- Sound: QEMU's Intel HD Audio (`intel-hda` + `hda-output`, no microphone) through Core Audio. Not virtio-sound: QEMU cannot save a VM that has it, which quick boot needs. QtMultimedia's resource-policy plugin is removed. It asks ohmd, and ohmd wants a phone policy package. Audio/MediaPlayer/SoundEffect then play.
- GPS: geoclue-master (Geoclue 0.12) via QtPositioning. `sfsim-gps` reads `/run/sailfish-sim/location` every second, computes speed and heading. Location services on, agreement accepted.
- `sfsim device` picks resolution, Silica pixel ratio, icon set. `sfsim-device.service` applies them from the kernel command line before the session.
- Clipboard: Lipstick shows it to the keyboard and the app in front. A background service can set it. Reading goes through the Inspector in `sfsim new` projects.
- `defaultuser` created at build the way `start-autologin` would. First-run wizard marked done. connman Wired on.

## Apps

- `sfsim run` copies the project into the guest (`~/build/ID`), lints its QML with `qmllint`, builds it there with `rpmbuild --build-in-place` (Jolla's gcc and devel packages, so C++ apps compile for aarch64 on the phone's own libraries), installs the RPM with zypper, grants its sandbox permissions over D-Bus, and launches it through `sfsim-guest launch` (invoker, as the launcher does, without its single-instance check). One build per app at a time: a lock in `/tmp/sfsim-$UID/build-ID.lock` holds the others back.
- After the launch it reads the app's log until the log has been quiet for about a second (a broken app's errors come within a fifth of a second), and exits with 2 on errors or when the app is no longer running.
- Logs come from the journal, by the app's process ids (`/tmp/sfsim-launch-ID` in the guest: launch time and pids). The journal is kept in RAM; `sfsim start` raises its size from a phone's 1 MB to 32 MB (`/etc/systemd/journald.conf.d/50-sailfish-sim.conf`). `sfsim logs -f` starts following again when that file names a new process.
- `sfsim watch` copies `qml/` and `python/` straight into the installed app and relaunches it; other changes (C++, the `.desktop` file, the spec, icons) go through `sfsim run`.
- `sfsim ui`, `tap-text` and `copy` talk to the `Inspector` in `sfsim new` projects: a request file in the guest's `/tmp`, polled by the app's Python side while it is in front.

## Battery and recording

- Battery: the kernel's test battery and charger (`CONFIG_TEST_POWER`), full and unplugged at boot (`test_power.*` on the kernel command line). `sfsim battery` writes `/sys/module/test_power/parameters`; mce and the status bar pick up the change.
- Recording: the window app (and `sfsim record`, which runs the app binary with `--record`) samples QEMU's VNC framebuffer 30 times a second into H.264 with AVFoundation. The video keeps the orientation the recording started in.

## Mobile network

- phonesim (ofono's modem simulator, GPL-2.0) is downloaded from git.kernel.org at build time, checked against a hash of its files (the tarball is generated on the fly), patched (`guest/src/phonesim-sailfish.patch`: Qt 5.6, scripts, defaults, an SMS time zone fix, outgoing calls that answer) and built in the rootfs.
- `sailfish-sim-phonesim.service` runs it on 127.0.0.1:12345 with Qt's minimal platform, its script interface on a private D-Bus (`/run/sailfish-sim/phonesim-bus`). ofono's built-in phonesim driver connects to it (`/etc/ofono/phonesim.conf`). Only root may power ofono modems, so `sfsim-modem-up` powers it once phonesim listens.
- `sfsim-slot.so`, an external ofono plugin (`guest/src/sfsim-slot.c`), registers `/phonesim` as a SIM slot. Without a slot, `org.nemomobile.ofono.ModemManager` lists no modems: calls work, but Messages says the SIM cannot send SMS and Settings shows no SIM.
- `patterns-sailfish-cellular-apps` adds Phone, telepathy-ring, mms-engine and the cellular settings. The `radio` user, which a phone's adaptation creates, is made at build for the provisioning service. telepathy-ring's mission-control plugin enables the `ring/tel/phonesim` account when ofono announces the modem.
- `sfsim call|sms|signal|network|sim|ussd` run `sfsim-guest net`, which scripts phonesim's control panel (with JSON-quoted strings; phonesim answers bad input with a modal dialog, so input is checked first).
- `sfsim launch` opens apps with `X-Maemo-Service` by calling that method, the way the launcher does: the call reaches the running or prestarted instance. Starting a second copy (the Phone app is prestarted) made the duplicate hang up outgoing calls.

## Quick boot

`sfsim stop` saves the running phone (RAM, devices and disk) as an internal snapshot in `user.qcow2` (`savevm`), and `sfsim start` starts QEMU with `-loadvm`. About 3 s instead of 8-11 s, with apps where they were.

- The 9p shared folder blocks saving while mounted, so it is unmounted first and mounted again after the resume. A folder in use (a shell inside it) means a normal shutdown instead.
- A save is used once: resuming deletes it (`delvm`). After a crash or a forced quit, the next start boots the disk as it is, like a phone after a power cut, never an older saved state.
- `work/vm/user.quickboot` records what the save was made with: QEMU binary, kernel, base image, screen profile, sound setting and `run-vm.sh`. If any differs, the start boots fresh. So does a failed restore.
- The clock: the guest RTC counts whole seconds and a resumed clock stopped at the save. `scripts/timesync.py` runs a short NTP-style exchange over one ssh session after every start, so the phone matches the Mac to a few ms. The phone's clock also stands still while the Mac sleeps (as while QEMU pauses), so `scripts/clockkeeper.sh`, started next to QEMU, checks every 20 s and corrects it once it is more than half a second off.
- By the phone's own clock, the last mount was seconds ago, which trips systemd's start limit after a few resumes: the mount unit has `StartLimitIntervalSec=0`, and `sfsim` runs `reset-failed` before mounting.
- While saved, `user.qcow2` holds about 1 GB more. `sfsim stop --shutdown` powers off instead, `sfsim start --cold` drops the save, `SFSIM_QUICKBOOT=0` turns it off.
- The phone gets as many CPUs as the Mac has performance cores, 4 to 8 (`SFSIM_CPUS=N` for another number). Graphics are drawn in software (llvmpipe), which uses all of them: an app opening animated at 35 frames a second on 4 CPUs, 44 on 8 and 46 on 10, at the same cost when idle.

## Notes

- Overlay / packages / kernel: `./setup.sh --keep-builder` once, later `scripts/builder-vm.sh` and `scripts/build-image.sh`. Stop the simulator first. User disk is a qcow2 overlay on the base image.
- QEMU sockets: `/tmp/sfsim-$UID/`. macOS Unix socket paths cap at 104 bytes.
- Builder disk: `discard=unmap`, trimmed after each build. Otherwise the qcow2 grows to tens of GB.
- Managed Macs: an enterprise Claude Code policy can block project MCP. `sfsim` CLI is in `AGENTS.md`.
