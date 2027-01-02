# @NAME@

A Sailfish OS app, made with `sfsim new`.

| | |
|---|---|
| Run it in the simulator | `sfsim run` (Cmd+Shift+B in VS Code / Cursor) |
| Reload on save | `sfsim watch` |
| Log | `sfsim logs -f` |
| Harbour store check | `sfsim check` |
| On your phone | `sfsim phone run` (pair once with `sfsim phone setup PHONE-IP`) |
| Launcher icon | `sfsim icon picture.png` |
| Take it off the simulator | `sfsim uninstall` |

## Where things are

- `qml/pages/MainPage.qml`: the first page. `qml/cover/CoverPage.qml`: the tile on the home screen while the app runs.
- `python/app.py`: the Python side. QML calls it with `app.py.call("app.greet", [...], function (result) { ... })`. In a C++ project, `src/main.cpp` starts the app.
- `@ID@.desktop`: the name under the icon, and the sandbox permissions (`Permissions=`, for example `Internet;Location;Audio`).
- `rpm/@ID@.spec`: the version (`Version:`). Raise it for every upload to the store.
- `icons/`: the launcher icon in the four sizes Harbour wants. `sfsim icon` makes them from one picture.

## Store

When `sfsim check` says **Ready for the Harbour store**, upload the `.rpm` from `RPMS/` at [harbour.jolla.com](https://harbour.jolla.com).

Agent notes: `AGENTS.md`. MCP config: `.mcp.json` (Claude Code) and `.cursor/mcp.json` (Cursor).
