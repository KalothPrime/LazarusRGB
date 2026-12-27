# LazarusRGB

> **This project was coded entirely using AI, with human testing and steering.**

**One small program to control the RGB lighting and mouse settings of a
whole PC** — mouse, graphics card, CPU cooler and motherboard headers —
replacing the vendor apps (Logitech G HUB, Gigabyte Control Center,
Armoury Crate) with a single portable `.exe`.

- **Static colour + brightness only.** No animation modes, no per-app rules.
- **Mouse settings are stored on the mouse itself** (onboard memory via
  HID++ 2.0), so DPI, button remapping and macros keep working with the
  app closed.
- **Tiny footprint:** ~16 MB exe, ~16–18 MB RAM while running.
- **Single file:** the lighting engine is embedded in the exe and unpacked
  to `%TEMP%` on first run. An INI file beside the exe saves your profiles.

## Requirements

- Windows 10/11 (64-bit)
- A Logitech G502 HERO (or a compatible HID++ 2.0 mouse) for the Mouse tab
- Lighting works with any device the backend engine detects (see below)

## Quick start

1. Download `LazarusRGB-1.0.zip` from [Releases](../../releases), unzip it.
2. Run `LazarusRGB.exe`. The first launch starts the lighting engine and
   lists your devices automatically.
3. Pick a colour, then **Apply** (checked devices) or **Apply to ALL**.

## How it works

Lighting is served by **[OpenRGB](https://gitlab.com/CalcProgrammer1/OpenRGB)**
(the project also mirrors to
[GitHub](https://github.com/CalcProgrammer1/OpenRGB)). LazarusRGB embeds a
trimmed OpenRGB server inside the exe, starts it on first run, and talks to
it over the OpenRGB SDK protocol. The server does the low-level hardware
talking (GPU I2C, motherboard SMBus, mouse HID); this app is the friendly
front end. Mouse DPI/remapping/macros bypass the server and write directly
to the mouse's onboard flash over HID++ 2.0.

## Lighting tab

- **Colour wheel** — drag to pick a colour; the hex field updates live.
- **Hex field** — type a hex colour (e.g. `0E00FF`); the wheel follows.
- **Brightness slider** (0–100, starts at 100) — scales the colour.
- **Device checkboxes** — one per detected device (GPU, motherboard
  headers, mouse). Tick the ones you want to change.
- **Apply** — sends the current colour + brightness to the checked devices.
- **Apply to ALL** — sends to every detected device at once.
- **Refresh** — re-enumerates devices (use after a hardware change).
- **Profiles** — save named colour + brightness presets:
  - **Save** stores the current colour/brightness under the name in the
    text field.
  - **Load** (dropdown or text field) applies the profile immediately —
    no separate Apply press needed.
  - **Delete** removes the selected profile.
  - The last-loaded profile is remembered and re-applied on the next
    launch (~2.5 s after start).

## Mouse tab

Connects to the mouse directly (no vendor software needed). Everything is
written to the mouse's onboard memory.

- **Connect / Refresh status** — open the mouse link and read its state.
- **Onboard profile** — pick one of the mouse's 5 onboard profiles to edit
  (Load reads it; **Save profile** writes it; **Save + activate** writes
  and switches to it, staying in onboard mode).
- **DPI slots** — five DPI values plus **Default** and **Shift DPI**
  selectors and the **report rate** (polling interval).
- **Button remapping** — all 11 slots (Left, Right, Wheel click, Back,
  Forward, Sniper, DPI −, DPI +, profile cycle, wheel tilt L/R). Each can
  be: **Keep** (leave as-is), **Unassigned**, **No action**, **Mouse
  button**, **Key** (with modifier checkboxes), **Consumer** (media keys),
  **Special** (DPI cycle, profile next, …) or **Macro**.
  - **Mouse button** — pick **L**, **R**, **M**, **Back**, or **Fwd**, or
    type a hex button mask instead (e.g. `0x0003` = L+R). Mask bits:
    L = 1, R = 2, M = 4, Back = 8, Fwd = 16; the `0x` (or `$`) prefix is
    optional.
- **Macros** — build a macro as comma-separated steps in plain words:
  `keydown a, delay 100, keyup a`. **Step help** lists every step type;
  **Scan mouse** shows what's already stored; **Write to mouse** / **Delete**
  manage them. A live byte counter shows the macro's flash footprint.
- **Bake Lighting colour** — writes the Lighting tab's current colour +
  brightness into the profile's LED blocks, so the mouse LEDs match when
  the app is closed.

## Settings tab

- **Start on Windows boot** — adds/removes a registry Run-key entry that
  launches the app hidden in the tray at logon.
- **Profile to load at boot** — which saved profile to apply at boot
  (blank = last colour).
- **Enable debug logging** (default **off**) — writes diagnostic log files
  next to the exe (`open_debug.log`, `hid_debug_*.log`,
  `mouse_connect.log`). Turn it on only when troubleshooting.

## Tray behaviour

The app minimises to the system tray. Right-click the tray icon for
**Show** (restore the window) and **Quit**.

## Config file

`LazarusRGB.ini` sits beside the exe and holds your profiles, last colour
and brightness, last-loaded/boot profiles, and the debug-logging flag.
Delete it to reset to defaults.

## Building from source

- Lazarus 4.8 + FPC 3.2.2 (win64), installed at `C:\lazarus`
- `C:\lazarus\lazbuild.exe -B LazarusRGB.lpi` → `bin\LazarusRGB.exe`
- `bin\` is the dev build; `release\` is the shipping copy (exe + INI).
- Headless self-tests: `LazarusRGB.exe --hexcheck` and `--settingstest`.
- To regenerate the embedded server resource from `openrgb-server.zip`,
  compile `openrgb-server.rc` with `windres` (using `cpp_shim.py` as the
  preprocessor).

## Source layout

- `mainform.pas` — Lighting, Mouse and Settings tabs, tray
- `sdk.pas` — OpenRGB SDK wire client (TCP 127.0.0.1:6742)
- `server.pas` — embedded-server lifecycle (resource → `%TEMP%` extraction)
- `wsock.pas` — direct `ws2_32.dll` bindings (this FPC build ships no WinSock unit)
- `color.pas` — HSV↔RGB + hex helpers
- `config.pas` — INI config
- `hid.pas` / `hidpp.pas` — raw HID bindings + HID++ 2.0
- `openrgb-server.zip` / `openrgb-server.rc` / `openrgb-server.res` — the
  trimmed 13-file OpenRGB server set, embedded as a resource
- `measure.ps1` — measure exe size / working-set RAM after a build

## License

GPL-3.0 (same as OpenRGB) — see [LICENSE](LICENSE).
