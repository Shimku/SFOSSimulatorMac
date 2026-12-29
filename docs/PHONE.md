# Pairing a real phone

Pair once with `sfsim phone setup <ip>`. From a project folder, `sfsim phone run` starts the simulator if needed, builds the app there, copies the RPM to the phone and launches it.

## Which phones

| Phone | QML + Python | `--cpp` |
|---|---|---|
| Jolla C2, Jolla Phone (2026) | yes | yes (aarch64) |
| Jolla C, original Jolla | yes, if that Sailfish version has the components | no (32-bit) |

1. On the phone: Settings > Developer tools. Turn on Developer mode and Remote connection, set a password. Note the Wi-Fi IP, or use `192.168.2.15` over USB.
2. On the Mac: `sfsim phone setup <ip>` (asks for that password, up to twice).
3. `sfsim new "Phone Test" && cd phone-test && sfsim phone run`.

Some Wi-Fi networks isolate clients, so the laptop cannot reach the phone. Use a USB cable (developer mode presents USB as a network at 192.168.2.15), or a travel router / hotspot.

## If something fails

`sfsim selftest`. Then `sfsim stop && sfsim start`. Then `sfsim reset` (wipes the simulator, not project folders).

In Claude Code, trust the folder or the MCP tools stay off. Restart `claude` in the project and say yes. Some company laptops block project MCP; use `sfsim` on the command line.

Typical mistakes: ES6 in QML (Qt 5.6 is ES5), Qt Quick Controls, invented Silica properties. `sfsim run` runs `qmllint`. The rest is in the app log. `AGENTS.md` has the list.

## Limits

- No camera, cellular, Bluetooth or NFC. Sound and GPS work (Device > Location).
- Default screen is Jolla C2 (720x1600). Jolla Phone 2026: 1080x2400 layout at 960x2134. VNC max 2160 rows. That profile is slower under software rendering.
- Cmd+C to the Mac: an app from `sfsim new` has to be in front. Paste from the Mac works everywhere.
- `sfsim phone` has only been tried against the simulator so far, not on a real Jolla phone.
