# Pairing a real phone

Pair once with `sfsim phone setup <ip>`. From a project folder, `sfsim phone run` starts the simulator if needed, builds the app there, copies the RPM to the phone and launches it.

## Which phones

| Phone | QML + Python | `--cpp` |
|---|---|---|
| Jolla C2, Jolla Phone 2026 | yes | yes (aarch64) |
| Jolla C, original Jolla | yes, if that Sailfish version has the components | no (32-bit) |

1. On the phone: Settings > Developer tools. Turn on Developer mode and Remote connection, set a password. Note the Wi-Fi IP, or use `192.168.2.15` over USB.
2. On the Mac: `sfsim phone setup <ip>` (asks for that password, up to twice).
3. `sfsim new "Phone Test" && cd phone-test && sfsim phone run`.

Some Wi-Fi networks isolate clients, so the Mac cannot reach the phone. Use a USB cable (developer mode presents USB as a network at 192.168.2.15), or a travel router / hotspot.

## Limits

`sfsim phone` has only been tried against the simulator so far, not on a real Jolla phone. For everything else, see [GUIDE.md](GUIDE.md).
