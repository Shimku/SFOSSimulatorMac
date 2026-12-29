# Pairing a phone

`sfsim phone setup <ip>` once. Then from a project folder: `sfsim phone run`.

## Which phones

| Phone | QML + Python | `--cpp` |
|---|---|---|
| Jolla C2, Jolla Phone (2026) | yes | yes (aarch64) |
| Jolla C, original Jolla | yes, if the Sailfish version has the components | no (32-bit) |

1. Phone: Settings > Developer tools. Developer mode, Remote connection, a password. IP on Wi-Fi, or `192.168.2.15` over USB.
2. Mac: `sfsim phone setup <ip>` (asks for that password, up to twice).
3. `sfsim new "Phone Test" && cd phone-test && sfsim phone run`.

Venue Wi-Fi often has client isolation, so the laptop cannot talk to the phone. USB cable (developer mode is a network link at 192.168.2.15), or a travel router / hotspot.

## If it breaks

`sfsim selftest`. Then `sfsim stop && sfsim start`. Then `sfsim reset` (wipes the simulator, not project folders).

Claude Code: trust the folder, or the MCP tools stay off. Restart `claude` in the project and say yes. Company laptops sometimes block project MCP. Use `sfsim` on the command line.

Mistakes that show up: ES6 in QML (Qt 5.6 is ES5), Qt Quick Controls, invented Silica properties. `sfsim run` runs `qmllint`. The rest is in the app log. `AGENTS.md` has the list.

## Showing it

`sfsim phone run` from the project folder, about 30 seconds. Or the Sailfish Simulator window. View > Zoom In. Cmd+S for a screenshot.

People should run `./setup.sh` and `sfsim selftest` on their own Mac first. Twenty people pulling 2 GB on venue Wi-Fi will not work. Test on more than one Mac if you can (M1, M2/M3, M4; different macOS). Keep `logs/selftest-*/report.txt`.

Windows, Linux, Intel Mac: Jolla's Sailfish SDK.

## Limits

- No camera, cellular, Bluetooth, NFC. Sound and GPS work (Device > Location).
- Default screen is Jolla C2 (720x1600). Jolla Phone 2026: 1080x2400 layout at 960x2134. VNC max 2160 rows. Software rendering, so that profile is slower.
- Cmd+C to the Mac: `sfsim new` app in front. Paste from the Mac: everywhere.
- Tested on one Mac (M4 Pro, macOS 26.6.1).
- Unofficial. Downloads Sailfish OS from Jolla onto each Mac. Does not redistribute it. Jolla has not commented.
