# LazarusRGB (All-in-One RGB Control)

> A single desktop tool to control RGB lighting on every device in the PC (mouse, GPU, CPU cooler, motherboard headers/fans) with a colour-picker wheel, hex-code input, brightness, saved profiles and all-devices sync — replacing (disabling) the current vendor apps. No animation modes: static colour only.

- **Last updated:** 2026-12-28
- **Status:** published — v1.06 on GitHub (KalothPrime/LazarusRGB)
- **Owner machine path:** C:\AI Projects\LazarusRGB
- **Note:** split 2026-12-26 from the `LEDs and mouse` monorepo folder
  (Rust `rgbtool\` and Python `app\` versions survive only in the
  monorepo's git history). This repo is Lazarus-only.

## What this is

The user currently runs several separate vendor applications just to manage RGB
lighting (Logitech G HUB for the mouse, Gigabyte Control Center for the GPU,
Armoury Crate/Aura for the motherboard). The goal of this project is ONE
all-in-one tool that controls every RGB device on the machine and REPLACES
those apps (they get disabled/uninstalled once coverage is proven).

Required features (user-confirmed 2026-12-25):

- Colour-picker **wheel** (visual hue/saturation selection)
- **Hex-code input** for exact colours
- **Brightness** control
- **Static colour only — NO animation modes**
- **Saved profiles** (named presets the user can recall/apply)
- **All-devices-sync** (one colour+brightness applied to every device at once)
- Coverage: mouse (Logitech G502 HERO), GPU (Gigabyte RTX 5080), CPU cooler
  (Nebula HydraCore 360 ARGB), motherboard Aura headers → cooler + case fans
  (Nebula N6 RGB case, "likely ARGB"). **RAM dropped from scope** — user
  concedes the CMK Vengeance kit probably has no LEDs.
- **Mouse DPI control** (added 2026-12-25): G HUB currently also handles the
  mouse's DPI; the tool must cover DPI too (levels, sniper DPI, report rate)
  so G HUB can be fully retired. Approach: direct **HID++ 2.0** over USB HID
  (python `hidapi`), written to the mouse's **onboard memory** so settings
  persist with the app closed. References: dashibo/G502Hub (Windows, C#,
  actively maintained), libratbag `hero` driver, Ahmedxsaad/g502-hub.
- **Mouse button remapping** (added 2026-12-25, user-approved to plan for):
  onboard-memory remapping via the same HID++ 2.0 path (per-button
  assignments, G-Shift layer). **Macros: yes** (user 2026-12-25).
  **Per-app profiles/rules: no** (user 2026-12-25) — app need not run
  continuously; mouse settings live onboard.

## Current status

**STANDALONE LAZARUSRGB REPO — PUBLISHED 2026-12-26.** The project was
split out of the `LEDs and mouse` monorepo folder into its own repo
(`C:\AI Projects\LazarusRGB`, 15 source files only: Lazarus app + embedded
OpenRGB server zip/resource; no Rust, no Python). Published publicly at
**github.com/KalothPrime/LazarusRGB** under GPL-3.0 (same as OpenRGB) with
**Release 1.0** — `LazarusRGB-1.0.zip` containing only `LazarusRGB.exe`
(no INI). The exe/INI were renamed `LazarusRGB` (registry Run value
`LazarusRGB` with legacy `LazarusRGBTool` migration, verified live). A
**debug-logging toggle** (Settings tab, default off) gates all three
runtime log writers. Standalone build verified from the new location
(`lazbuild` clean, `--settingstest`/`--hexcheck` pass). The monorepo
`LEDs and mouse` folder was `git rm`'d (history preserved, recoverable).

**RUST GUI TOOL: FEATURE-COMPLETE, USER-VERIFIED 2026-12-25.** `rgbtool\`
b builds a single portable egui/eframe app over an embedded OpenRGB server
(minimal 13-file set, extracted to `%TEMP%\rgbtool\openrgb`). Colour wheel +
live hex sync, brightness (default 100), per-device + ALL sync, named profiles
(save/load/delete, INI beside the exe), auto-refresh, verify-after-write with
backoff retry. GUI subsystem build = no console popup.

**THE "MOUSE GOES DARK" BUG IS SOLVED — root cause was a packet bug, not the
server.** `sdk.rs::set_mode` prefixed the ModeData with
`(data.len() + 4).to_le_bytes()` — `usize` → **8 bytes** on 64-bit instead of
the protocol's 4. The server read mode id 0 for every set_mode: mouse →
**Off** (dark), GPU → Static, mobo → Direct (idx 0, looked fine). Fixed with
`as u32`; Rust packet now byte-identical to openrgb-python's. Cold-start
`--applytest` PASSES with real transitions: mouse Off→Direct, GPU
Static→Direct, mobo OK, first verify pass, no retries.

Lesson recorded: earlier "Rust selftest passed / mouse lit up" results were
VACUOUS — the devices were already in mode 0-equivalent state. Always verify a
mode change against a known-DIFFERENT prior state (set Off/Static first).

**MOUSE MODULE: CODE COMPLETE + GUI INTEGRATED 2026-12-25.** `src\mouse.rs`
(~1140 lines, 8/8 unit tests, live-verified on the G502 HERO: descriptor,
5 profiles CRC-OK, firmware U1 27.03.B0010, DPI 3200, rate 1ms, sector
round-trip write verified) plus `src\mouseui.rs` (~830 lines) wired into the
GUI as a second top-bar tab ("Lighting | Mouse"). Mouse tab: connect/status,
onboard-profile editor (sector picker, name, 5 DPI slots, report-rate
dropdown from the bitmap, default/shift DPI index, Save / Save+activate with
CRC + read-back verify), per-slot button remapping (11 slots; Keep /
Unassigned / No action / Mouse button presets / Key / Consumer / Special /
Macro dropdowns) and a macro editor (step list, INI-persisted definitions,
Write pushes a macro page to a free flash sector after the profiles, sector
allocation saved back to config). Release build clean, GUI smoke test
launches and stays alive.

**MOUSE TAB LIVE TRIAL: PASSED 2026-12-25** (user). Proven end-to-end through
the GUI: sector write + CRC read-back, report-rate change + activate,
macro creation → flash page (auto sector 6) → binding to wheel-tilt-right →
firmware executes it (typed "A" in Notepad). LED bake into profile blocks
confirmed working. Two fixes came out of the trial (commit f9ec234):

1. **MODE LESSON (important):** in HOST mode the firmware ignores onboard
   profiles entirely — remaps/macros/DPI buttons only execute in ONBOARD
   mode (§3.1; host mode sends generic events for software to interpret,
   and that software was G HUB). The mouse sat in host mode as a G HUB
   leftover. "Save + activate" now switches to onboard and STAYS there;
   the Mouse tab has a manual mode toggle. Onboard is the factory
   power-on default and OpenRGB's 0x8070 LED path does not need host mode
   (only 0x8071 devices do).
2. **LED bake button:** writes the Lighting-tab colour+brightness into both
   profile LED blocks (Fixed effect, offsets 208/219, alt blocks synced) so
   the firmware restores the colour on profile switch/replug.

Still pending: remaining trial phases (non-macro key/special remap, DPI slot
edit — optional, the write path is already proven via the macro test),
tray decision (open question in MEMORY.md), language/footprint decision
(research note shipped, see `language-footprint-research.md`; Lazarus
Phase 1 footprint gate passed — see History). **Vendor-app retirement is
DONE** (sweep 2026-12-25: GCC task, AsusDriverHub task, ASUS/Corsair
services all Disabled + verified; only uninstall leftovers remain, at the
user's discretion). GUI visual confirmation is DONE (jank fix + startup
restore user-confirmed). Single-exe packaging is DONE — the trimmed
OpenRGB zip is compiled into the exe (`include_bytes!`) and unpacked to
`%TEMP%` on first run; the ~26 MB exe is the whole product. **AIO cooler
post-reboot regression FIXED 2026-12-25** (see History): resize-first +
per-zone writes; AIO confirmed on Addressable RGB Header 2; `--applytest`
OK on all 3 devices.
Since the last status update: **startup QoL shipped** — the
active profile name persists (`last_profile` in the INI, written on
save/load, cleared on delete, re-written on exit) and the picker + colour
are restored next launch, with the colour auto-applied to all detected
devices ~2.5s after start (status: "Restored profile 'X'"); macro editor
now speaks human key names (`a`, `ctrl+a`) with legacy-hex fallback;
focused-window mouse jank fixed by pre-rendering the colour wheel to a
texture (was ~2000 triangles/repaint). The Python MVP in `app\` remains a
reference harness. RivaTuner fully disabled (see History) and RAM re-
verified at 6400 MT/s (WMI ConfiguredClockSpeed; the "4800" reading is the
SPD base field).

**LAZARUS EXPERIMENT: PHASES 2 + 3 DONE 2026-12-25.** The isolated `lazarus\`
port now has a verified Lighting tab (commit `aa51d4ad6`: device list,
colour wheel + live hex, brightness, INI profiles with two-row controls and
dropdown-first Load/Delete; Load auto-applies; ~15.7–18.1 MB working set /
~3.3 MB private) and a complete Mouse HID++ tab (commits `ce812a3e2`,
`e87aefd3b`: `hid.pas` + `hidpp.pas`, read-only probes verified live —
features set=1/led=2/dpi=10/rate=11/onboard=12/spy=13, 5 profiles, 16
sectors of 256 bytes, fw U1 27.3.B.10 / HID++ 4.2, onboard mode, DPI 2400,
rate 1 ms, sector CRC OK — then profile/DPI/rate editors, 11 binding rows,
LED bake and macro editor with human key names; `--probe` OK, `--keytest`
13/13, `--writetest` read-back identical). Build/debug artifacts are
gitignored (`d918e67f7`). Phase 4 (compare, decide, clean up) is pending.
The Rust tree stays frozen throughout.

**LAZARUS SINGLE-FILE EMBEDDING DONE 2026-12-26.** The OpenRGB server zip
is now embedded in the Lazarus exe as a Windows resource (`openrgb-server.res`,
compiled with `windres` from `openrgb-server.rc`, linked via
`{$R openrgb-server.res}`); `server.pas` extracts it with
`FindResource`/`LoadResource` into `%TEMP%\lazarexp` (disk-zip lookup kept
as fallback). Verified standalone: a lone copy in `C:\Users\Public` with
both `%TEMP%` extraction dirs cleared still extracted and launched the
server. `release\RGBTool.exe` synced (hash-identical to the dev build).
Exe is ~16 MB — linker padding around the embedded resource; code size
unchanged (~1.8 MB). **Device list is dynamic** (confirmed 2026-12-26): the
lighting tab enumerates whatever the server reports at launch
(`REQUEST_CONTROLLER_COUNT`); nothing is pre-set, so a hardware swap
(e.g. new GPU) appears/disappears automatically.

**EXIT CLEANUP DONE + VERIFIED LIVE 2026-12-27.** On graceful close the
app now kills any OpenRGB server and deletes the `%TEMP%\lazarexp`
extraction: `WMDestroy` (mainform.pas:609-613) → `ShutdownServer`
(server.pas:189-208) runs `taskkill /IM OpenRGB.exe /F` then retries
deleting the zip + `openrgb` tree (max ~5s). Unconditional — even a
pre-existing server is killed. `RunHiddenCommand` was refactored to take
an arg array (single-string form broke taskkill). Verified live:
`taskkill /PID` (WM_CLOSE) → server dead, port 6742 closed,
`%TEMP%\lazarexp` gone. Force-kill (`Stop-Process` / TerminateProcess)
bypasses WM_DESTROY and skips cleanup. Two latent bugs found + fixed in
the same pass: (1) `ExtractEmbeddedZip` wrote the zip with `Rewrite`
without creating the `%TEMP%\lazarexp` parent first — on a fresh %TEMP%
(after an exit cleanup) extraction silently fell back to nonexistent
disk-zip paths and no server ever started; fixed with
`ForceDirectories(ExtractFileDir(ZipPath))`. (2) FPC string literals do
not process `\\` escapes — the source literal with two backslashes
produced two literal backslashes at runtime; paths now use a single
backslash.

### 2026-12-25 — G HUB killed + mouse RGB confirmed (user request)

- User: "kill ghub. mouse is not lighting up." Killed all three G HUB
  processes: `lghub_agent.exe` + `lghub_system_tray.exe` (plain taskkill),
  `lghub_updater.exe` needed elevation (service `LGHUBUpdaterService` stopped +
  set to **Disabled**, Run-key autostart entry removed). Helper script:
  `C:\Users\Public\kill-ghub.ps1` (space-free path pattern).
- After G HUB release, OpenRGB detected the mouse (G502 HERO, 2 LEDs,
  Direct/Static modes) and `--selftest` applied `#FF2200` to all 3 devices OK.
  User confirmed mouse lighting up — **all three RGB targets now proven**.
- Note: mouse's mode after G HUB kill was **Off** (its last G HUB state);
  mode switch + Direct write fixed it. Lesson: always `set_mode(Direct/Static)`
  before colour writes — never assume the incoming mode.
- HID++ LED experiment (feature 0x8070/0x8071) got no replies from the device
  while OpenRGB server held the mouse open — expected contention; not needed
  for RGB (OpenRGB handles it). HID++ work remains for DPI/remap/macros only,
  and will need OpenRGB's LED grip or the mouse closed to OpenRGB first.
- Undo G HUB kill: `sc config LGHUBUpdaterService start=auto`, relaunch from
  `C:\Program Files\LGHUB\`.

## History

Chronological log of what has been done and decided. Keep entries short
(one to three lines each), newest at the bottom:

- 2026-12-25 — Project created. User described the goal (one tool for all RGB:
  colour wheel + hex input + brightness) and the current pain (many separate
  vendor apps). System scan performed; hardware inventory and installed RGB
  software recorded in Source Docs\MEMORY.md. Docs populated from _TEMPLATE.
- 2026-12-25 — User supplied full purchase part-list: Nebula N6 RGB case,
  Nebula HydraCore 360 ARGB cooler, Corsair Vengeance 6000 White RAM (may vary),
  Gigabyte RTX 5080 Windforce OC. Docs updated. Flagged: scanned RAM part number
  is CMK (non-RGB family) and runs at 4800 (EXPO likely off) — RAM-LED question
  and fan-wiring question still open with user.
- 2026-12-25 — Requirements FINALISED by user: RAM dropped ("probably wrong"
  about RAM RGB); fans likely ARGB; tool REPLACES vendor apps (disable G HUB,
  GCC, Armoury Crate); NO animation modes (static colour + brightness only);
  saved profiles YES; all-devices-sync YES. Status → in progress; next action is
  OpenRGB device-detection verification before committing to GCC/G HUB removal.
- 2026-12-25 — OpenRGB 1.1 portable installed under tools\; SDK-server probe
  (openrgb-python 0.3.8) detected ALL targets: Gigabyte RTX 5080 (RGB Fusion 2
  Blackwell, 4 zones), ASUS Aura motherboard (3 ARGB headers), G502 HERO
  (2 zones). Backend = OpenRGB engine + custom GUI.
- 2026-12-25 — Scope addition: user wants **mouse DPI control** in the app
  (G HUB currently does mouse RGB + DPI). Plan: HID++ 2.0 direct via python
  hidapi, written to mouse onboard memory. References + details in
  Source Docs\MEMORY.md#requirements. Next: build GUI/MVP + DPI module,
  then live write-test with vendor apps stopped.
- 2026-12-25 — Scope addition: user approved planning **mouse button
  remapping** too ("would be good"). Plan: onboard-memory assignments via the
  same HID++ 2.0 path (G502 HERO profile format 3, G-Shift layer); per-app
  software profiles deferred unless asked. Recorded in
  Source Docs\MEMORY.md#requirements.
- 2026-12-25 — Mouse-module scope settled by user: **macros YES**,
  **per-app profiles NO**. Consequence: no background-daemon requirement —
  all mouse settings (DPI, remap, macros) written to onboard memory and the
  app can be closed after applying. Next: build RGB GUI MVP + mouse module.
- 2026-12-25 — **RGB GUI MVP built** (`app\main.py`, `app\led_backend.py`,
  `Launch LED Tool.bat`): tkinter wheel/hex/brightness/devices/profiles/sync,
  OpenRGB server auto-start. Headless smoke test: GPU + motherboard detected,
  live write-test PASSED (`#FF2200` @80% applied, GPU readback exact).
  Mouse not detected that run (G HUB running) — retest needed with G HUB
  stopped. GUI window smoke test passed. Details in Current status.
- 2026-12-25 — User trial round 1: (a) GUI window resized on Apply/sync —
  FIXED (status bar now fixed-width, packed first, messages truncated;
  920x326 stable). (b) Per-zone diagnostic: GPU reported 4 zones but user saw
  one spot change; mobo headers reported 0 LEDs. User installed/ran Armoury
  Crate as ground truth: **GPU lights up fine via OpenRGB; AIO cooler is the
  only header-wired device; case fans are NOT wired for lighting** — fans
  removed from scope. OpenRGB server killed during AC test to avoid controller
  contention. Next: retest mobo header (AIO) with AC closed, then mouse
  module with G HUB stopped.
- 2026-12-25 — **Armoury Crate autostart disabled** at user request (pre-empting
  the retirement step): ArmouryCrateService + LightingService → Disabled/stopped;
  \ASUS\ ArmourySocketServer, Framework Service, AcPowerNotification,
  NoiseCancelingEngine, P508PowerAgent_sdk tasks → Disabled; AC processes killed.
  AsusDriverHub task and non-AC ASUS services left alone. Reversible via
  services.msc / Task Scheduler. Also: RAM re-check shows ConfiguredClockSpeed=
  6400 (kit is CMK32GX5M2B6400Z36 = a DDR5-**6400** kit, not the 6000 from the
  purchase list) — the earlier "running 4800" note likely read the SPD Speed
  field; actual configured speed may already be 6400. User to verify in BIOS/
  Task Manager after reboot; EXPO instructions given.
- 2026-12-25 — RAM RESOLVED: Task Manager confirms **6400 MT/s** (full rated
  speed of the CMK32GX5M2B6400Z36 kit); no EXPO/BIOS action needed. Earlier
  "4800" was the SPD base-speed field misread. Also ran AIO header retest with
  AC autostart off: HDR1=RED/HDR2=GREEN/HDR3=BLUE sent via OpenRGB — awaiting
  user's visual confirmation which header the AIO answers on. Note: a stray
  `ArmourySwAgent.exe` was still running during the test (not covered by the
  autostart disable; may need killing if headers stay dark).
- 2026-12-25 — AIO still showed RED (ambiguous: AC's red vs our HDR1=red test).
  Killed `ArmourySwAgent.exe` (child of `asus_framework.exe`, ASUS
  ArmouryDevice framework — 7 processes) elevated; no respawn. Then sent
  PURPLE #8000FF to all 3 headers via OpenRGB. Awaiting user confirmation.
  NOTE: headers report leds=0 — if purple doesn't appear, suspect OpenRGB's
  Aura USB writes are no-ops at 0 LEDs; next step would be Direct-mode raw
  writes or checking the controller's LED-count detection.
- 2026-12-25 — ROOT CAUSE FOUND: ASUS Aura USB headers report leds_max=500
  but num_leds=0, so every colour write sent a 0-LED packet = silent no-op.
  Fix: force `zone.resize(500)` (client-side) then per-zone `set_colors`
  writes; verified purple readback server-side on all 3 headers. Baked into
  `led_backend.py` as `_ensure_leds()` + apply() now prefers per-LED Direct
  mode writes (GPU + mobo both confirmed purple readback). Also: mouse
  (G502 HERO) now detected by OpenRGB — G HUB not holding it this session.
- 2026-12-25 — **PIVOT: Rust + single portable .exe** (user decision, option
  (b)): end product is one .exe (OpenRGB server embedded, unpacked to
  `%TEMP%\rgbtool\openrgb` on first run, killed on exit only if we started
  it) + INI config beside it. Portable OpenRGB trimmed to a VERIFIED minimal
  13-file set (OpenRGB.exe + Qt6Core/Gui/Widgets + hidapi-hotplug + libusb +
  PawnIOLib + 6 backend .bins; Qt6OpenGL/Qt6Core5Compat/dxcompiler/dxil and
  the plugin folders are NOT needed for static colours) — 31MB → 12MB zip,
  embedded via include_bytes. Rust 1.101.0 installed; toolchain lives in
  `C:\Users\Nebula PC\.cargo` + `.rustup` (NOTE: tool shells get
  USERPROFILE=working dir, so set RUSTUP_HOME/CARGO_HOME or use full paths).
  New crate `rgbtool\` (eframe/egui 0.38 + hidapi + ini + zip). `src\sdk.rs`
  = native Rust port of the OpenRGB SDK wire protocol; **gotcha:** server
  negotiates protocol v6 — client must cap at 4 (openrgb-python does
  min(server, client); parsing with 6 layouts overruns). `--selftest` PASSED:
  all 3 devices (GPU, mobo, G502 mouse) parsed + #FF2200 applied to every
  one — first Rust-driven RGB incl. mouse. Python MVP in `app\` kept as
  reference/test harness, not the product path.
- 2026-12-25 — **"Mouse goes dark on apply" root-caused & fixed.** Symptom:
  GUI apply left mouse Off/dark; Python MVP applied fine. Diagnosis path:
  ruled out G HUB contention, server warmup timing (retries to t=15s still
  failed), connection poisoning (fresh reconnect still failed), stabilisation
  refreshes (skip still failed). DECISIVE TEST: hex-diffed the Rust vs Python
  set_mode packets — Rust emitted an **8-byte** inner size prefix
  (`usize::to_le_bytes()` on 64-bit) instead of 4, shifting ModeData so the
  server always read mode id 0 → mouse Off, GPU Static. One-line fix
  (`as u32` in sdk.rs). Cold-start applytest now PASSES with real transitions
  (mouse Off→Direct, GPU Static→Direct). Earlier Rust "successes" were
  vacuous (devices already at mode 0). Hardening kept: fresh-data-before-write,
  Direct-first mode preference, verify-after-write + 1.5/3/5s backoff retry,
  8s auto-refresh window, Aura num_leds=0 guard (effective_led_count).
- 2026-12-25 — GUI polish per user QoL notes: hex field tracks wheel drag
  live; brightness defaults to 100 on fresh profile; Save button visible next
  to Load/Delete; config persists last colour/brightness; `#![windows_subsystem
  = "windows"]` (no console popup); `--applytest` headless mode added for
  cold-start regression testing.
- 2026-12-25 — **User confirmed the fixed GUI works** (mouse stays lit).
  QoL round 2: **Load profile now applies immediately** — writes the profile's
  colour+brightness to hardware on Load (checked devices, or ALL when none
  checked), no separate Apply press needed. applytest regression re-passed;
  GUI relaunched for user trial. Next: release build + single-exe packaging,
  then mouse HID++ module (DPI/remap/macros).
- 2026-12-25 — **RAM investigation + reduction.** User flagged high memory.
  Measured: OpenRGB server trivial (32MB WS); GUI process heavy (~260MB WS /
  ~460MB private). Isolation test with an EMPTY eframe window showed the same
  ~460MB — our code adds ~nothing; the floor is the eframe stack + injected
  NVIDIA hooks on this machine (nvoglv64 GL ICD, nvspcap64 ShadowPlay,
  CheatHappens Vulkan layer, nvrtum64). Actions: release profile
  (opt-level 3, fat LTO, codegen-units 1) + switched eframe backend
  glow/OpenGL → **wgpu/Direct3D** (`Renderer::Wgpu`): GUI down to ~206MB WS /
  ~423MB private (~50-80MB saved). Remaining floor is driver-injected; if the
  user wants less, disabling NVIDIA Instant Replay/ShadowPlay system-wide is
  the only lever (their call — outside app control).

- 2026-12-25 — **RivaTuner disabled entirely** (user request). Elevated script
  removed RTSS's Vulkan-layer registrations from the Khronos `ImplicitLayers`
  keys (HKLM 64-bit view + WOW6432Node view; HKCU checked — absent), verified
  no RTSS processes/autostart remain. RTSS app itself stays installed but inert
  (no more overlay-hook injection into games). Verified absent 2026-12-25 after
  the fact.
- 2026-12-25 — **Mouse HID++ module started** (`rgbtool\src\mouse.rs`): reference
  repos vendored to `tools\refs\` (dashibo/G502Hub C# + g502-hub-main
  `docs\protocol.md` — authoritative wire doc). Module drafted in 6 parts
  (request machinery, DPI 0x2201, modes/profiles 0x8100, sector R/W with CRC-16
  + retry, bindings/profile codec, macros + tests). First `cargo test` exposed
  real bugs: feature index is ONE byte at pkt[2] (draft used u16), plus a few
  borrow/typing errors — fixes in progress when the session paused. Protocol
  facts distilled into `Source Docs\MEMORY.md#mouse-hidpp-protocol`.
- 2026-12-25 — Docs refresh pass: root `MEMORY.md` pc-hardware RAM line corrected
  (runs at 6400 MT/s; "4800" = SPD base field) + RTSS-disable fact added;
  project MEMORY.md gained mouse-hidpp-protocol + build-toolchain sections and
  updated software map (G HUB kill/undo, RTSS disable); project README.md
  rewritten from the stale "documentation phase" version to the working state.
- 2026-12-25 — **Vendor-app retirement sweep** (user request after a reboot):
  elevated script `C:\Users\Public\disable-vendor-apps.ps1` disabled the
  `\GCC` task (was still Ready), `\ASUS\AsusDriverHub` task, and services
  asus/AsusCertService/AsusUpdateCheck/CorsairDeviceControlService (all
  Disabled + stopped, verified by re-survey). G HUB/Armoury/RTSS confirmed
  still down. **Left alone on purpose:** AsusFanControlService (fan control,
  not RGB), ENE_DRAM_RGB_AIO (driver component), Patriot SSD RGB (no
  autostart found, inert). All changes reversible (re-enable service/task).
- 2026-12-25 — **AIO cycling after reboot: root-caused + FIXED.** Mobo
  reported active_mode Direct yet the cooler cycled. Cause: Rust port used
  a single 1500-LED `set_all_leds` on zones reporting 0 LEDs — server
  accepted it but the Aura plugin dropped it (no zone LED buffer). Fix in
  `sdk.rs`: `resize_zone` (packet 1000) + `set_zone_color` (1051) +
  `prepare_zones` (resize BEFORE set_mode) + `set_device_color` per-zone
  writes — mirroring the Python MVP. Verified: cooler solid red via
  `--mobo-probe` (user-confirmed) and `--applytest` OK on all 3 devices.
  **AIO is on Addressable RGB Header 2** (header-isolation test: HDR1=red,
  HDR2=green, HDR3=blue → cooler went green). Added diagnostic probes:
  `--dump` (read-only), `--mobo-probe`, `--header-test`.
- 2026-12-25 — **Lazarus Phase 2 (Lighting tab) verified live.** Pascal ports of
  the SDK client (`sdk.pas`, protocol capped at 4, u32 ModeData prefix),
  colour/config/server layers, and the Lighting UI in `mainform.pas`; profile
  controls rearranged to two rows (dropdown + Load + Delete / text field +
  Save) and Load/Delete made dropdown-first. Commit `aa51d4ad6`.
- 2026-12-25 — **Lazarus Phase 3 read-only HID++ probes verified live.**
  `hid.pas` (registry-based enumeration — SetupAPI returned NO_MORE_ITEMS;
  overlapped I/O, 12-byte HID_DD_ATTRIBUTES) + `hidpp.pas` (feature
  resolution, DPI/rate/mode, sector CRC). Probe: features
  set=1 led=2 dpi=10 rate=11 onboard=12 spy=13, 5 profiles, 16 sectors,
  256-byte sectors, fw U1 27.3.B.10, HID++ 4.2, mode=1 onboard, DPI 2400,
  rate 1 ms, sector CRC True. Commit `ce812a3e2`.
- 2026-12-25 — **Lazarus Phase 3 Mouse tab complete.** `mainform.pas` gained
  a PageControl (Lighting | Mouse): connect/status, profile load/save/
  save+activate (onboard-mode discipline), DPI/rate editors, 11 binding
  rows, LED bake, macro editor with human-readable key names and INI macro
  persistence. Verified: `--probe` OK, `--keytest` 13/13, `--writetest`
  read-back identical. Commit `e87aefd3b`; debug/build artifacts then
  gitignored (`d918e67f7`).
- 2026-12-26 — **Lazarus single-file embedding.** OpenRGB server zip (13 files,
  197 KB compressed) embedded as a Windows resource in `LazarusRGB.exe`
  (`windres` + `.rc`, `{$R}` directive); `server.pas` `ExtractEmbeddedZip`
  writes it to `%TEMP%` via `FindResource`/`LoadResource`, then the existing
  `Expand-Archive` path. Standalone-verified from a lone copy with `%TEMP%`
  extractions cleared; `release\RGBTool.exe` synced. Disk-zip fallback kept.
- 2026-12-26 — **M.2 drives confirmed non-RGB.** Physical disks: Patriot P210
  2048GB (bare PCIe 3.0 NVMe) + Predator GM6 2TB (2.5" SATA) — neither is an
  RGB model; the installed "Patriot Viper M2 SSD RGB" app is an inert
  leftover. OpenRGB reports exactly 3 controllers (GPU, Aura headers, mouse).
  No app changes.
- 2026-12-25 — **Sage Witness consolidation drafted, logging not completed.**
  A 9-item candidate list (test/build/log-receipted only) was proposed and
  approved for logging with scope `project` / `LEDs and mouse`, but the
  witness tool calls were cancelled/unavailable; only
  `witness_recall("lazarexp footprint")` ran and returned `[]`. No
  `witness_log_verdict` completed — see MEMORY.md#sage-witness-consolidation.
  Re-check recall/consult before any future logging; do not re-propose
  duplicates.
- 2026-12-26 — **Renamed to LazarusRGB.** Project files
  `LazarusRGB.lpi`/`.lpr`, target `bin\LazarusRGB.exe`, INI
  `LazarusRGB.ini`, registry Run value `LazarusRGB` with legacy
  `LazarusRGBTool` migration in `AutoRunRegistered`/`SetAutoRun` (writes
  use `ParamStr(0)`, so the entry is folder-agnostic). Migration verified
  live: Run key points at `release\LazarusRGB.exe --tray`, legacy value
  gone. Commit `8d5afd7c6`.
- 2026-12-26 — **Debug-logging toggle.** Settings tab checkbox
  "Enable debug logging" (default off, persisted as `debug_logging` in
  the INI) gates all three runtime writers via `hid.DebugLoggingEnabled`:
  `DbgLog` → `open_debug.log`, `EnumerateHid` → `hid_debug_*.log`
  (null-device redirect when off), `LogConnect` → `mouse_connect.log`.
  Verified: no log files created on launch. Commit `8e3dd7faa`.
- 2026-12-26 — **Split into standalone repo.** `C:\AI Projects\LazarusRGB`
  created with only the Lazarus app (15 files: source, `openrgb-server.*`,
  README, .gitignore); Rust/Python/tools/docs excluded. Build verified
  from the new location (`lazbuild` clean, `--settingstest`/`--hexcheck`
  pass). Release exe+INI moved to `LazarusRGB\release\`, Run key updated.
  Monorepo `LEDs and mouse` removed via `git rm -r` (history preserved).
  Initial commit `8566e54`.
- 2026-12-26 — **Published to GitHub.** Public repo
  `github.com/KalothPrime/LazarusRGB` under GPL-3.0 (same as OpenRGB),
  comprehensive feature README, **Release 1.0** with `LazarusRGB-1.0.zip`
  (exe only, no INI). Auth via `gh auth login --web` (device code; the
  password was never used). `gh auth setup-git` wired the credential
  helper before the push.
- 2026-12-27 — **Exit cleanup + extraction fixes.** `ShutdownServer` on
  `WMDestroy` kills any OpenRGB server and deletes `%TEMP%\lazarexp`
  (verified live; unconditional, graceful close only). Fixed
  `ExtractEmbeddedZip` missing-parent `ForceDirectories` and FPC
  double-backslash path bug. Three receipt-backed findings logged to
  Sage Witness via `witness_remember` (`witness_log_verdict` returned
  `rejected_echo` for every attempt); the 9 Dec-25 candidates remain
  unlogged (no receipts available).
- 2026-12-27 — **Locked non-editable combo dropdowns.** `mainform.pas`:
  `Style := csDropDownList` on the Mouse-tab combos (onboard profile,
  default/shift DPI, report rate, all 11 kind combos) and on
  `FProfileCombo` (Lighting) / `FBootCombo` (Settings), which were
  editable `csDropDown` by default. The two profile selectors were
  migrated from `.Text` to `ItemIndex` via a new
  `SelectComboItemByText` helper (`RebuildProfileCombo` /
  `RefreshSettingsCombo` restore last/boot profile by name, `-1` when
  empty or stale). Intentionally-editable param combos (Mouse button /
  Key — free-text hex/key parsing) and all `TEdit`s left editable.
  Verified: `lazbuild` clean, `--hexcheck`/`--settingstest` pass, GUI
  launch starts OpenRGB on 6742 and exits cleanly on WM_CLOSE;
  `release\LazarusRGB.exe` synced. Pre-change backup: branch/tag
  `backup/pre-dropdown-lock-77434aa` + `backup/` file copies.
  Commit `25a4a96`. Local only — not pushed, no new GitHub release.
- 2026-12-28 — **Release 1.05** (full codebase review + fixes). Plain-language
  changes: the mouse no longer fails to connect (HID reads now poll in 20 ms
  slices — this driver often completes I/O without signalling the event, which
  caused `getFeature: timeout`); closing the app during startup or the settle
  refresh no longer hangs or crashes (those threads are now owned by the form
  and terminated on close); profile/device/macro names are sanitised before
  they reach the INI; INI saves are debounced (500 ms) instead of rewriting on
  every mouse-move; a second launch now shows "already running" instead of
  fighting over the server; the embedded OpenRGB server is verified after
  extraction and the dead rgbtool fallback removed; the Lighting wheel paints
  via a scanline buffer (fast) and the taskbar icon renders correctly. Test
  suite extracted to `tests.pas` (5 headless tests: hexcheck, settings, name,
  macro, doublesim) built with `lazbuild --build-mode=WithTests
  --opt=-dWITH_TESTS`. Both modes build 0 errors / 0 warnings; all five tests
  pass. Commits `a603110` + `cfb10ce` (rebased onto `f106a18`). Tag `1.05`.
- 2026-12-28 — **Release 1.06** (Settings/mouse UX + shutdown fix). Plain-
  language changes: the app version now shows greyed at the bottom of the
  Settings tab (`version.pas`, bumped by the release procedure); mouse-button
  bindings use L/R/M/Back/Fwd checkboxes (combinations allowed) with the hex
  mask kept as an override hidden behind a new "Mouse button advanced
  configuration" toggle on the Settings tab (persisted as `adv_mouse_buttons`);
  Settings tab order fixed (toggle under debug logging, status line and
  version always last); the Mouse tab shows only Connect/status/log until a
  mouse connects; closing the window no longer risks an intermittent LCL
  finalization access violation — `WMDestroy` flushes the config save and the
  lpr ends with `ExitProcess(0)`, skipping LCL teardown. Both modes build
  0 errors / 0 warnings; all five tests pass; four automated close cycles
  exit 0 with no dialog. Commits `8c763aa` + `8af4157`. Tag `1.06`.

## Next steps / plan

Rough priority order:

1. ~~Get facts from the user~~ DONE 2026-12-25 (requirements finalised above).
2. ~~Verify OpenRGB detection~~ DONE 2026-12-25: OpenRGB 1.1 (portable, in
   `tools\openrgb\`) detected ALL three controllers with G HUB running:
   - **Gigabyte GeForce RTX 5080** — "RGB Fusion 2 Blackwell GPU Device" via
     NVAPI I2C addr 0x75; 4 zones (Right/Left/Center fan, Side); Static mode
     with brightness 1-10. NOTE: OpenRGB names it "Gaming OC" while the
     purchase list says WINDFORCE OC — name discrepancy only, card is detected.
   - **ASUS TUF GAMING B650EM-E WIFI** — Aura USB mainboard; 3 ARGB headers
     (Header 1-3, up to 500 LEDs each). **AIO cooler confirmed on Header 2**
     (2026-12-25 header-isolation test).
   - **Logitech G502 HERO** — 2 zones (Primary, Logo); Static mode with
     brightness 1-100.
   Backend DECISION: **OpenRGB engine** (SDK server mode, `openrgb-python` 0.3.8
   client bindings) + custom GUI. GCC/G HUB can be retired once the GUI works.
3. ~~Choose the backend~~ DONE: OpenRGB (see step 2).
4. ~~Build the GUI~~ DONE 2026-12-25: tkinter app in `app\` (Python 3.14,
   no extra deps — wheel rendered as PPM bytes into tk.PhotoImage). Includes:
   HSV colour wheel, hex field, brightness slider (software-scaled),
   per-device checkboxes, Apply / Apply-to-ALL (sync), profile save/load/
   delete (JSON at `app\profiles.json`), auto-start of OpenRGB server.
5. **MVP:** DONE + user-verified 2026-12-25 — colours eyeballed on GPU/AIO/
   mouse with G HUB stopped; profiles + sync working; mouse RGB confirmed.
6. **Mouse module** (scope added 2026-12-25: DPI + button remapping): DONE —
   Rust `src\mouse.rs` (HID++ 2.0 over hidapi, onboard memory) +
   `src\mouseui.rs` (Mouse tab GUI). **Live user trial PASSED 2026-12-25**:
   profile save+activate, report-rate change, macro (auto sector 6) bound to
   wheel-tilt-right fired in firmware, LED bake confirmed. Left (optional):
   plain key/special remap + DPI slot edit through the GUI — same write path,
   already proven by the macro trial.
   a. DPI: onboard-profile slots editable per sector; setSensorDpi direct
      writes time out on c08b, persistent DPI goes through profile sectors
      (as implemented).
   b. Remapping: 11 button slots, binding encodings per protocol §3.7.
   c. Macros: onboard format 1, one flash page per macro, auto sector
      allocation (profiles+1 .. sectors-1); definitions persist in the INI.
   NOT planned: per-app profiles/rules (user: not needed) — app need not run
   at all times.
7. **Vendor-app retirement: DONE 2026-12-25** (sweep: `\GCC` task,
   `\ASUS\AsusDriverHub` task, services asus/AsusCertService/
   AsusUpdateCheck/CorsairDeviceControlService Disabled + verified; G HUB,
   Armoury Crate, RTSS re-confirmed down; AsusFanControlService deliberately
   left running — fan control, not RGB). Remaining only: uninstalling the
   vendor apps themselves, at the user's discretion. GCC autostart stays
   disabled (mVolt constraint).
8. **Footprint/language decision (PENDING):** research note at
   `Source Docs\language-footprint-research.md` (baseline 26 MB exe /
   ~131 MB RAM). **Lazarus experiment in `lazarus\` (isolated; Rust tree
   frozen):** Phase 1 gate PASSED (2.6 MB exe / ~16 MB RAM), Phase 2
   Lighting tab verified live (`aa51d4ad6`), Phase 3 Mouse HID++ tab
   complete and verified (`ce812a3e2`, `e87aefd3b`), and single-file
   packaging now matches the Rust build (server zip embedded as a Windows
   resource, verified standalone 2026-12-26). Remaining: Phase 4
   — compare the two builds, decide, clean up. Tray-icon decision also
   open. Sage Witness consolidation: 9 approved candidate verdicts are
   still unlogged (see MEMORY.md#sage-witness-consolidation); 3 new
   receipt-backed findings logged 2026-12-27 via `witness_remember`.

Open questions / risks:

- ~~Live write-test~~ DONE 2026-12-25: colours eyeballed on all three
  controllers with G HUB stopped (user-confirmed). OpenRGB sees GPU +
  motherboard + mouse simultaneously (also verified earlier WITH G HUB
  running).
- Cooler/fan ARGB wiring: headers 1-3 exist on the board; which header each
  device is on is unknown but irrelevant for all-sync (set all headers).
- Running two RGB controllers on the same device causes flicker/fighting — the
  tool must own each device exclusively; vendor apps must be disabled before
  first apply.

## How to run / build

**Product (Lazarus — current):**

- **Run:** `C:\AI Projects\LazarusRGB\release\LazarusRGB.exe` (shipping
  copy; `LazarusRGB.ini` beside it). Dev build: `bin\LazarusRGB.exe`.
  WMI launch (`Invoke-CimMethod Win32_Process Create`) survives tool
  shells; `--tray` starts hidden in the tray (used by the Run-key entry).
- **Build:** `C:\lazarus\lazbuild.exe -B LazarusRGB.lpi` →
  `bin\LazarusRGB.exe` (strip + no debug info; ~16 MB exe, ~16–18 MB RAM).
  Kill running LazarusRGB/OpenRGB before rebuilding (exe file lock).
- **Headless modes:** `LazarusRGB.exe --hexcheck` (INI round-trip),
  `--settingstest` (boot_profile round-trip).
- **Release:** zip only the exe (no INI) as `LazarusRGB-<ver>.zip` and
  publish via `gh release create` (auth: `gh auth login --web` on the
  host; password never used).

**Legacy (Rust/Python — in monorepo git history only):**

**Product (Rust):**

- **Run:** desktop shortcut **RGBTool.lnk**, or
  `C:\AI Projects\LEDs and mouse\rgbtool\target\release\rgbtool.exe`.
  The `rgbtool.ini` config sits beside the exe — portable by design.
  Tool-shell launches die with the session; WMI launch
  (`Invoke-CimMethod Win32_Process Create`) survives.
- **Build:** `"C:\Users\Nebula PC\.cargo\bin\cargo.exe" build --release`
  (full path required — bare cargo is not on PATH; see MEMORY.md#build-
  toolchain). Tests: `cargo test --release` (12 unit tests). Release
  profile: opt-level 3 + fat LTO + codegen-units 1; build takes ~1.5-2 min.
  Kill running rgbtool/OpenRGB before rebuilding (exe file lock).
- **Headless modes:** `rgbtool.exe --selftest` / `--applytest` (SDK
  regression), `--mousetest` / `--mousetest-write` (HID++ probe of the
  G502).

**Python MVP (reference harness only):**

- **Run:** double-click `Launch LED Tool.bat` (project root), or from a shell:
  `cd "C:\AI Projects\LEDs and mouse"` and
  `set PYTHONPATH=Python\Python314\site-packages` then
  `C:\Python314\pythonw.exe app\main.py`.
  The app auto-starts the OpenRGB SDK server (hidden) if not already running
  and kills it on exit **only if it started it**.
- Deps: `openrgb-python` 0.3.8 + `hidapi` 0.16.0 (module name `hid`) in
  `Python\Python314\site-packages` (gitignored). Python itself: system
  `C:\Python314`.

### Release procedure (every push of a new release)

1. Bump `AppVersion` in `version.pas` (shown on the Settings tab).
2. Rebuild both modes: `lazbuild -B --build-mode=Default LazarusRGB.lpi`
   and `lazbuild -B --build-mode=WithTests --opt=-dWITH_TESTS LazarusRGB.lpi`.
3. Run the five headless tests from `bin/` (each must exit 0).
4. Copy the Default exe to `release\`, zip it as `LazarusRGB-<ver>.zip`.
5. Commit, tag `<ver>`, `git push origin master --tags`.
6. `gh release create <ver> --title "LazarusRGB <ver>" --notes-file <notes>
   release\LazarusRGB-<ver>.zip` (needs `GH_CONFIG_DIR` pointing at the
   user's GitHub CLI config; notes follow the 1.04/1.05 format).

## Structure

Quick map of the important files and folders inside the project:

- `LazarusRGB.lpr` / `LazarusRGB.lpi` — project entry + build config
  (target `bin\LazarusRGB`)
- `mainform.pas` — Lighting, Mouse and Settings tabs, tray, startup
- `sdk.pas` — OpenRGB SDK wire client (TCP 127.0.0.1:6742, protocol capped at 4)
- `server.pas` — embedded-server lifecycle (resource → `%TEMP%` extraction)
- `wsock.pas` — direct `ws2_32.dll` bindings (no WinSock unit in this FPC build)
- `color.pas` — HSV↔RGB + hex helpers
- `config.pas` — INI config (`LazarusRGB.ini` beside the exe)
- `version.pas` — `AppVersion` constant, shown on the Settings tab and
  bumped by the release procedure
- `hid.pas` / `hidpp.pas` — raw HID bindings + HID++ 2.0 (DPI, remapping,
  onboard profiles/macros, LED bake)
- `openrgb-server.zip` / `openrgb-server.rc` / `openrgb-server.res` — the
  trimmed 13-file OpenRGB server set, embedded as a resource via `windres`
  (`cpp_shim.py` stands in as the preprocessor)
- `measure.ps1` — measure exe size / working-set RAM after a build
- `release\` — shipping copy (exe + INI; exe-only zip published as
  GitHub Release 1.0)
- `Source Docs\HANDOFF.md` — this file (single source of truth for status/history/plan)
- `Source Docs\MEMORY.md` — durable project facts: hardware inventory, current
  RGB software map, requirements, open questions