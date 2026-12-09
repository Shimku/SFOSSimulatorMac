# Running the hack day with the Sailfish simulator

## The one-minute explanation

> "Everyone gets a Sailfish phone on their Mac. Install it once with one command. Then `sfsim new "My App"` gives you a working app, and `sfsim run` puts it on the simulated phone in a few seconds. If you code with AI, open the folder in Claude Code, Cursor or Codex: the project already teaches the AI how Sailfish apps work, and the AI can build, tap through and screenshot your app on its own. When you are ready to demo, we put it on a real Jolla phone with one command."

Three commands to remember: `sfsim new`, `sfsim run`, `sfsim phone run`.

## How it compares to what people know

| | Xcode / Android Studio | Here |
|---|---|---|
| Install | App Store / installer | `git clone` + `./setup.sh` (10 min, once) |
| New project | File > New | `sfsim new "Name"` |
| Run | Run button | `sfsim run`, Cmd+R in the simulator, or Cmd+Shift+B in VS Code/Cursor |
| Simulator | iOS Simulator / emulator | Sailfish Simulator.app (real Sailfish OS 5.1) |
| Live preview | SwiftUI / Compose previews | `sfsim watch` (reloads on save) |
| Logs | console | `sfsim logs -f` or File > App Log |
| AI | Copilot-style | AGENTS.md + `sailfish` MCP tools (build, run, tap, screenshot, docs) |
| Device | cable + Run | `sfsim phone run` |
| Simulated location | Debug > Location / extended controls | Device > Location, `sfsim location`, `sfsim location walk` |
| Device sizes | device picker | Device > Screen (Jolla C2, Jolla C, Jolla Phone 2026) |

## Two weeks before

1. Test on at least three different Macs (M1, M2/M3, M4; different macOS versions): `./setup.sh`, then `sfsim selftest` (should say 19 passed). Keep the reports (`logs/selftest-*/report.txt`).
2. Send attendees `docs/ATTENDEE-GUIDE.md` and ask them to install **at home** and run `sfsim selftest`. Twenty people downloading 2 GB each on venue Wi-Fi will not work.
3. Decide the phone plan (below) and pair the phones.
4. Ask Windows, Linux and Intel Mac users to install Jolla's official Sailfish SDK instead (it has an x86 emulator), or to pair with a Mac user.

## The phones

| Phone | Default apps (QML + Python) | `--cpp` apps |
|---|---|---|
| Jolla C2, Jolla Phone (2026) | yes | yes (aarch64) |
| Jolla C, original Jolla | yes, if their Sailfish version has the components the app uses | no (32-bit) |

Pair each phone once from a helper's Mac:

1. On the phone: Settings > Developer tools: enable Developer mode and Remote connection, set a password, note the IP address (Wi-Fi) or use `192.168.2.15` over USB.
2. On the Mac: `sfsim phone setup <ip>` (asks for that password, up to twice).
3. Test: `sfsim new "Phone Test" && cd phone-test && sfsim phone run`.

**Venue Wi-Fi often blocks laptops from talking to phones** (client isolation). Bring a USB cable (developer mode turns USB into a network link at 192.168.2.15), or a small travel router / phone hotspot that the phones and helper Macs join.

## During the day

- Start with a 5-minute live demo: `sfsim new "Demo"`, `sfsim run`, then ask the AI for a feature and let it test it while you talk.
- Help desk first steps: `sfsim selftest`, then `sfsim stop && sfsim start`, then `sfsim reset` (wipes the simulator, not their projects).
- "The AI says it can't run sfsim": in Claude Code, the project's permissions and simulator tools only switch on after the person accepts the "trust this folder" prompt. Restart `claude` in the project folder and say yes, or approve `sfsim` once when asked. On company-managed laptops, a policy can block the simulator's MCP tools; the AI then uses the `sfsim` commands instead, which works just as well.
- Typical AI mistakes and their fixes are in each project's `AGENTS.md`: modern JavaScript (Qt 5.6 only takes ES5), Qt Quick Controls instead of Silica, invented component properties. `sfsim run` catches the first with `qmllint` and the others in the app log.

## Demo time

For each team, in their project folder on a paired Mac: `sfsim phone run` (about 30 seconds). Or present straight from the Sailfish Simulator window (View > Zoom In makes it bigger on a projector; Cmd+S saves screenshots for slides).

## Known gaps

- No camera, cellular, Bluetooth or NFC in the simulator. Teams that need them test on a phone. Sound and GPS work (GPS is simulated: Device > Location).
- The default screen matches the Jolla C2 (720x1600). The Jolla Phone 2026 profile is approximate (its 1080x2400 layout drawn at 960x2134, because QEMU's VNC display stops at 2160 rows) and slower, since everything is software-rendered.
- Copy from the phone to the Mac (Cmd+C) only works while an app made with `sfsim new` is in front: Sailfish hands the clipboard to the app in front and the keyboard only. Paste from the Mac works everywhere.
- Software rendering: smooth for normal apps, slow for 3D and video.
- Tested so far on one Mac (M4 Pro, macOS 26.6.1).
- This is an unofficial tool. It downloads Sailfish OS from Jolla's servers onto each Mac and does not redistribute it. Jolla has not commented on the approach.
