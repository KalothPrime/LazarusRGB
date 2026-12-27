# MEMORY.md — LEDs and mouse project fact store

Long-form facts about this project, mirroring the pattern of the root
`C:\AI Projects\MEMORY.md` (Index + `##` sections; built-in memory keeps only short
pointers here). `HANDOFF.md` (sibling file) remains the single source of truth for
status, history and next steps — this file holds durable reference facts, not status.
When a fact changes, update its section here (and the built-in pointer if one exists).

## Index

- [hardware-inventory](#hardware-inventory) — RGB-capable devices on the owner machine (scan-verified 2026-12-25)
- [current-rgb-software](#current-rgb-software) — vendor/RGB apps installed on the machine and what they control
- [requirements](#requirements) — user-stated feature requirements for the all-in-one tool
- [open-questions](#open-questions) — remaining open items + pre-check findings
- [openrgb-sdk-protocol](#openrgb-sdk-protocol) — wire-protocol gotchas hit while porting the SDK to Rust
- [mouse-hidpp-protocol](#mouse-hidpp-protocol) — HID++ 2.0 wire facts for the G502 HERO (mouse module)
- [build-toolchain](#build-toolchain) — Rust toolchain location + shell quirks for rgbtool
- [lazarus-toolchain](#lazarus-toolchain) — Lazarus/FPC 3.2.2 build facts for the isolated `lazarus\` experiment
- [sage-witness-consolidation](#sage-witness-consolidation) — witness logging policy + state of the 2026-12-25 consolidation pass

Research notes (separate files, not sections here):
`language-footprint-research.md` — exe-size/RAM options analysis vs the
current Rust build (2026-12-25; decision pending).

## hardware-inventory

Scan-verified 2026-12-25 via WMI/PnP/registry (assumptions marked as assumed):

- **Motherboard:** ASUS TUF Gaming B650M-E WIFI (AMD B650). ASUS **Aura** lighting
  stack present: `AURA LED Controller` PnP device, Armoury Crate UWP installed
  (`B9ECED6F.ArmouryCrate`), ASUS DriverHub running. On-board ARGB headers exist
  (standard for this board) — RESOLVED 2026-12-25 via Armoury Crate test:
  only the AIO cooler is wired to a header; case fans are not lit/wired.
- **GPU:** Gigabyte RTX 5080 (driver 621.47). RGB controlled by Gigabyte
  (RGB Fusion / GCC). GCC autostart disabled 2026-12-21; RGB profile persists on
  the card without GCC running (root MEMORY.md#pc-hardware).
- **Mouse:** Logitech **G502 HERO** (USB, PnP-verified). RGB normally via Logitech
  G HUB (installed + running: lghub_agent, LGHUB Updater Service, Logitech
  LampArray Service).
- **RAM:** Purchase list says Corsair Vengeance 32GB (2x16GB) 6000MHz DDR5 White
  `CMK32GX5M2E6000Z36W` ("brand and model may vary - however always 6000MHz or
  higher"). Actual kit: `CMK32GX5M2B6400Z36` = a DDR5-**6400** kit.
  RESOLVED 2026-12-25: Task Manager shows **6400 MT/s — RAM runs at full rated
  speed**; the earlier "4800 / EXPO off" note was a misread of the SPD Speed
  field (WMI ConfiguredClockSpeed=6400 confirms). No BIOS action needed.
  RESOLVED 2026-12-25: user concedes they were "probably wrong" about RAM RGB;
  CMK = non-RGB family. **RAM is OUT of the tool's scope.**
  The old "EXPO likely off" speculation is moot: re-verified 2026-12-25 via WMI —
  `Speed` (SPD/JEDEC base) = 4800 but `ConfiguredClockSpeed` = 6400 MT/s, i.e.
  the kit runs at its rated speed. No BIOS action needed.
- **CPU cooler:** **Nebula HydraCore 360mm Liquid Cooler ARGB - White**
  (from purchase list, 2026-12-25). **VERIFIED 2026-12-25: on motherboard
  Addressable RGB Header 2** (header-isolation test via OpenRGB). No
  cooler-vendor software; driven via ASUS Aura / OpenRGB. Requires the
  resize-first + per-zone write path (zones report 0 LEDs until resized).
- **Case + fans:** **Nebula N6 mATX - White (RGB)** (from purchase list).
  RESOLVED 2026-12-25: case fans do NOT light up (Armoury Crate test) — not
  ARGB-wired. Out of scope.
- **GPU (confirmed):** Gigabyte RTX 5080 **WINDFORCE OC** 16GB (purchase list).
  Note: Windforce-tier Gigabyte cards sometimes have minimal/no RGB header
  lighting; GCC is still installed for GPU RGB per root MEMORY.md#pc-hardware.
- **Other RGB present but NOT in the user's list:** Patriot Viper M2 SSD RGB app
  installed (SSD lighting), Acer X34 P monitor (no RGB app found).
- **M.2/NVMe drives (verified non-RGB 2026-12-26):** Patriot P210 2048GB
  (bare PCIe 3.0 NVMe, no heatsink/LEDs) + Predator GM6 2TB (2.5" SATA).
  Neither is an RGB model (RGB variants would be Patriot Viper VP4100/4300/4500
  or Predator GM7000). OpenRGB reports exactly 3 controllers — no SSD.

## current-rgb-software

Installed apps/services relevant to RGB (registry + services scan, 2026-12-25):

| Software | Status | Controls (confirmed / assumed) |
|---|---|---|
| Gigabyte Control Center (+ GBT_RGB_Sync_Control, GBT_Dynamic_Lighting_Lib) | installed; **autostart DISABLED 2026-12-25** (scheduled task `\GCC` disabled + verified; RGB profile persists without GCC running) | GPU RGB (confirmed) |
| Logitech G HUB | installed; **KILLED 2026-12-25** (lghub_agent + lghub_system_tray taskkilled; LGHUBUpdaterService stopped + Disabled, Run-key autostart removed; helper `C:\Users\Public\kill-ghub.ps1`). Undo: `sc config LGHUBUpdaterService start=auto` + relaunch from `C:\Program Files\LGHUB\` | Mouse RGB (confirmed for G502 HERO) |
| ASUS Armoury Crate (UWP) + ASUS DriverHub | installed; **autostart DISABLED 2026-12-25** (ArmouryCrateService + LightingService + asus/AsusCertService/AsusUpdateCheck services Disabled; `\ASUS\` tasks incl. AsusDriverHub disabled; AC processes killed) | Motherboard/Aura RGB |
| Corsair Device Control Service (+ Bundle) | installed; **service Disabled 2026-12-25** (RAM is non-RGB; not needed) | presumably RAM; no iCUE app found — unclear (see open-questions) |
| ENE_DRAM_RGB_AIO | installed (driver/HAL component) | ASUS motherboard DRAM-RGB HAL; not a user-facing app |
| Patriot Viper M2 SSD RGB | installed; no autostart entries found 2026-12-25 (inert). Drives verified non-RGB 2026-12-26 (P210 + GM6) — app is a leftover | SSD RGB (not in user's device list) |
| MSI Afterburner / RTSS | **RTSS 7.3.7 installed but FULLY DISABLED 2026-12-25** (user request): Vulkan-layer registrations deleted from ImplicitLayers (HKLM 64-bit + WOW6432Node + HKCU — verified absent afterwards), no autostart, no processes; app itself still installed but inert. Afterburner NOT found | not RGB; was injected-hook/conflict noise (root MEMORY.md#mvolt + the LEDs RAM investigation) |

No OpenRGB, SignalRGB, NZXT CAM, Razer Synapse, Corsair iCUE, or cooler-vendor
software found in the uninstall registry as of 2026-12-25.

## requirements

Confirmed by user 2026-12-25 (second round of answers):

- One all-in-one tool that **REPLACES the existing vendor apps** — G HUB, GCC and
  Armoury Crate get disabled/uninstalled once the tool covers their devices.
- Devices to cover: mouse (G502 HERO), GPU (RTX 5080), CPU cooler
  (HydraCore 360 ARGB), motherboard (Aura headers -> cooler).
- **Case fans: OUT of scope** (user, 2026-12-25, after Armoury Crate test):
  only the AIO cooler and the GPU are physically wired for lighting inside the
  case (plus the mouse). Case fans do not light up at all — not ARGB-wired.
- **RAM: REMOVED from scope** — user concedes they were "probably wrong" about
  RAM RGB (CMK part numbers = non-RGB family, consistent with the scan).
- Fans: **RESOLVED 2026-12-25 — case fans are NOT wired for lighting**
  (Armoury Crate test: AIO lights up, case fans don't). Removed from scope.
- **Static colour + brightness only — NO animation modes.**
- UI: colour-picker wheel, hex-code input, brightness slider.
- **Save profiles** (named presets the user can recall/apply).
- **All-devices-sync**: one action/setting applies the same colour+brightness
  to every supported device at once.
- **Mouse DPI control** (added 2026-12-25): G HUB currently also controls the
  G502 HERO's DPI; the tool must cover that too so G HUB can be fully retired.
  Approach: direct **HID++ 2.0** over USB HID — no Logitech services needed;
  DPI levels are stored **onboard** in the mouse, so they persist without the
  app running. Implementation lives in the Rust product crate (`rgbtool`,
  `hidapi` crate) after the single-exe pivot; the python `hidapi` path was only
  the MVP harness. References vendored at `tools\refs\`: dashibo/G502Hub
  (Windows C# impl, `G502Hub-main\`), Ahmedxsaad/g502-hub (`g502-hub-main\`,
  whose `docs\protocol.md` is the authoritative wire-protocol doc — see
  mouse-hidpp-protocol below), libratbag `hero` driver (Linux, cited therein).
- **Mouse button remapping** (added 2026-12-25, user: "would be good, so plan
  for it"): plan for **onboard-memory remapping** via the same HID++ 2.0 path
  (G502 HERO profile format 3 supports per-button assignments incl. the G-Shift
  layer; references as above — G502Hub does 2-layer assignments + macros
  stored on the mouse).
- **Macros: YES** (user, 2026-12-25) — plan for macro support in the mouse
  module (onboard-memory macros preferred; software-side macros possible but
  need the app running).
- **Per-app profiles/rules: NO** (user, 2026-12-25: "i dont need per-app
  profiles") — the app does NOT need to run at all times; everything mouse-side
  can be written onboard and persist. This also simplifies startup behaviour
  (no background daemon requirement).
- Resolved scope details (shipped in the tool, 2026-12-25): startup behaviour
  = remember the active profile (`last_profile` in the INI) and auto-apply
  the colour+brightness to all detected devices ~2.5 s after launch;
  per-device overrides = checkboxes (checked devices, or ALL when none
  checked); DPI = 5 slots + default/shift index + report rate; remapping =
  all 11 slots (G-Shift layer kept via read-modify-write); macros = step
  list (delay / key / mouse / wheel / consumer / wait-release /
  repeat-while-pressed) with human-readable key names in UI+INI.
- Still open: tray icon; whether to auto-launch at logon.

## openrgb-sdk-protocol

Hard-won facts from the Rust SDK port (`rgbtool\src\sdk.rs`), 2026-12-25:

1. **Protocol version:** server negotiates v6; client must cap at v4
   (`min(server, client)`) or packet parsing overruns (v6 layouts differ).
2. **ModeData inner size prefix is u32 (4 bytes).** In Rust, never encode it
   from a `usize` — `usize::to_le_bytes()` yields 8 bytes on 64-bit and
   shifts the whole ModeData, so the server reads mode id 0 for every
   set_mode (mouse → Off/dark, GPU → Static). Symptom looked like a
   "server warmup race"; it was a packet bug. Fixed with `as u32`.
3. **Always verify mode changes against a known-DIFFERENT prior state**
   (e.g. force Off/Static first). Devices already sitting in mode 0 make a
   broken set_mode look like it worked (vacuous pass).
4. **Motherboard Aura quirk:** headers report `num_leds=0` (zones still show
   `leds_max=500`); writes need an explicit LED count (sum of zone leds_max,
   capped) or they are silent no-ops.
5. **Mouse mode after G HUB kill was Off** — always set mode explicitly
   before colour writes; never assume the incoming mode.
6. **HID++ contention: RESOLVED 2026-12-25 — concurrency works.** OpenRGB
   owns SWID 0x07; the rgbtool mouse module uses SWID 0x02 and gets full
   replies with the server running and holding the mouse for RGB (live-
   probed: feature indices, profile sectors, DPI, rate all readable).
   The earlier "no replies" observation applied to 0x8070/0x8071 LED
   experiments, not to distinct SWIDs.
7. **Device list is dynamic (confirmed 2026-12-26):** the lighting tab
   enumerates whatever the server reports at launch
   (`REQUEST_CONTROLLER_COUNT` → `FClient.Devices`); nothing is pre-set.
   A hardware swap (e.g. new GPU) appears/disappears automatically;
   per-device INI state keyed by name becomes orphaned (harmless) and the
   new device falls back to the boot profile / last colour.

## mouse-hidpp-protocol

HID++ 2.0 wire facts for the G502 HERO (046D:C08B) behind the rgbtool mouse
module (`rgbtool\src\mouse.rs` — COMPLETE + live-verified 2026-12-25). Authoritative
reference doc: `tools\refs\g502-hub-main\docs\protocol.md` (vendored
2026-12-25; distilled from Logitech cpg-docs, libratbag, Solaar and omalogi,
with probe-tested notes). C# reference implementation: `tools\refs\G502Hub-main\`
(dashibo/G502Hub).

- **Device handle:** open the vendor collection Col05 — the interface with
  usage_page 0xFF00, usage 0x02. That is the ONLY handle that answers HID++
  (probe-verified); the other 0xFF00 usage and the standard interfaces don't.
- **Wire format:** long report id 0x11 (short 0x10). Request:
  `[0x11, 0x10, feat_idx u8, (fn << 4) | sw_id u8, data...]`; replies echo
  feat_idx + the function byte (sw_id 0 = device). Error frame: feature byte
  becomes 0xFF with an error code after the header (protocol.md §1.3).
  **feat_idx is ONE byte (pkt[2])** — encoding it as u16 shifts every packet
  (bug found in the first mouse.rs draft).
- **Feature indices on c08b** (resolve at runtime via Root getFeature; index
  0 = absent): 1=0x0001 Root, 2=0x8070 LedControl v3, 3=0x0003, 4=0x0005,
  5=0x1300 LedControl (non-RGB), 10=0x2201 AdjustableDPI v1, 11=0x8060,
  12=0x8100 OnboardProfiles, 13=0x8110 RemappableButtons, 14=0x00C2.
  **0x1B04 (Reprogrammable Controls V4) is ABSENT** — remapping must go via
  0x8100 onboard bindings (+0x8110 for layout/spy).
- **Onboard layout (probe-verified):** memory model 1, profile format 2,
  macro format 1, 5 user profiles + 5 ROM profiles (sectors 0x0101-0x0105),
  **11 buttons**. getDescription reply observed:
  `01 02 01 05 05 0B 10 00 FF 0A 01` — decodes as sector size 255, but the
  live unit works at **256**: CRC-16 verified at bytes 254-255 and 16-byte
  chunk round-trip writes confirmed. Trust 256 for this unit (+1 decode or
  firmware difference; unresolved which).
- **Profile sector layout (live-probed):** 11 button-binding slots × 4 bytes
  starting at offset 32; G-Shift layer all 0xFF at factory; two 11-byte LED
  effect blocks at offsets 208 and 219 (alt copies at 230/241) — the
  "Fixed" effect (0x01) stores `01 R G B 0 0 0 0 0 0 0 0`. rgbtool's
  "Bake current Lighting colour" writes the app colour+brightness into both
  blocks so the firmware restores it on profile switch/replug (user-
  confirmed working).
- **Macro pages:** live in sectors after the profile sectors. User macro
  "one" sits at sector 0x0006: `43 00 04 44 00 04 FF` = keydown A, keyup A,
  END. rgbtool auto-allocates the first free sector and records it in the
  INI (`[macro <name>] sector=`).
- **DPI (0x2201, live-probed):** fn0 getSensorCount (=1 on c08b), fn1
  getSensorDpiList, fn2 getSensorDpi, fn3 setSensorDpi — **but setSensorDpi
  TIMES OUT on c08b in onboard mode**; persistent DPI changes go through the
  profile sectors (what rgbtool does). Spec range 100-25600 step 50
  (protocol.md). Report rate (0x8060): fn0 getReportRateList (bitmap bit n =
  n+1 ms supported), fn1 getReportRate, fn2 setReportRate; observed bitmap
  0x8B = 1/2/4/8 ms. getCurrentDpiIndex/setCurrentDpiIndex (0x8100 fns
  0x0B/0x0C) only work in onboard mode.
- **Profile sectors (0x8100):** directory at sector 0x0000; per-profile
  sectors carry a CRC-16 in the last 2 bytes; firmware rejects write offsets
  past size-16. Button bindings = 4 bytes/slot (encodings in protocol.md
  §3.7); the G-Shift layer sits at profile offset +96..159. **libratbag's
  write_profile wipes G-Shift + name/colour/power fields to 0xFF** — do a
  read-modify-write instead of copying it. Macros: format 1, pointer =
  memType/page/offset (§3.8 has the cvuchener vs Solaar nibble-split notes).
- **Modes:** 0x8100 fn 0x01 setMode / 0x02 getMode; 1 = onboard (firmware
  applies profiles), 2 = host (generic events for software to interpret).
  **CRITICAL (live trial 2026-12-25): in HOST mode the firmware ignores
  onboard profiles entirely** — remaps, macros and DPI-button actions do not
  fire (G HUB had left the mouse in host mode; a correctly-flashed macro
  stayed dead until the mode was switched). Onboard (1) is the factory
  power-on default, and OpenRGB's 0x8070 LED path does NOT need host mode
  (only 0x8071-style devices do). rgbtool switches to onboard for
  Save+activate and STAYS there; the Mouse tab has a manual mode toggle.
  After directory writes the device may shift its current profile —
  re-select explicitly (protocol.md gotchas).
- **Contention with the OpenRGB server: RESOLVED — concurrency works.**
  OpenRGB owns SWID 0x07; rgbtool's HID++ module uses SWID 0x02 and gets
  full replies with the server running and holding the mouse for RGB
  (live-probed 2026-12-25: feature indices, profile sectors, DPI, rate —
  all readable/writable). The earlier "no replies while OpenRGB owns the
  device" observation applied to 0x8070/0x8071 LED experiments, not to
  distinct SWIDs.
- **Implementation status: COMPLETE + LIVE-VERIFIED.** `rgbtool\src\mouse.rs`
  (~1140 lines) compiles clean; 12/12 unit tests pass (mouse protocol +
  mouseui keymap). Live-verified on the G502 HERO (descriptor, 5 profiles
  CRC-OK, firmware U1 27.03.B0010, DPI 3200, rate 1 ms, sector round-trip
  write). GUI (`src\mouseui.rs`, Mouse tab) integrated; **user trial PASSED
  2026-12-25**: profile save+activate, report-rate change, macro (auto
  sector 6) bound to wheel-tilt-right fired in firmware, LED bake confirmed.
  Macro editor speaks human key names (`a`, `A`, `ctrl+a`) with legacy
  4-digit-hex fallback (`parse_key_combo`/`parse_key_arg` in mouseui.rs).

## build-toolchain

Rust build environment for the product crate (`rgbtool\`), 2026-12-25:

- Rust 1.101.0 via rustup. Real toolchain binaries:
  `C:\Users\Nebula PC\.cargo\bin\cargo.exe` (+ `.rustup`). The project root
  ALSO carries gitignored `.cargo\` / `.rustup\` stores (registry +
  toolchains) created by shells running with USERPROFILE=working dir.
- **Quirk:** tool shells get USERPROFILE = the Studio working dir, so bare
  `cargo`/`rustc` are NOT on PATH. Invoke the full
  `C:\Users\Nebula PC\.cargo\bin\cargo.exe` or set RUSTUP_HOME/CARGO_HOME.
- `rgbtool\` = eframe/egui 0.38; renderer switched glow/OpenGL → wgpu/D3D 12
  for RAM (see HANDOFF history); release profile = opt-level 3 + fat LTO +
  codegen-units 1. Build artifacts under `rgbtool\target\` (gitignored).
- Embedded OpenRGB server: minimal verified 13-file set zipped at
  `rgbtool\assets\openrgb-server.zip` (~12 MB, include_bytes!); unpacked to
  `%TEMP%\rgbtool\openrgb` at runtime. Full portable OpenRGB 1.1 for probing
  lives at `tools\openrgb\` (gitignored).
- Shell-environment artifact dirs at the project root: `appdata\`,
  `Microsoft\`, `NVIDIA Corporation\`, `debug.log`, `OpenRGB\` — side effects
  of tools running with HOME=working dir, not product files (first three are
  gitignored; `NVIDIA Corporation\` + `debug.log` were added to .gitignore
  2026-12-25).

## lazarus-toolchain

Isolated experiment build environment (`lazarus\`), 2026-12-25:

- Lazarus 4.8 + FPC 3.2.2 (win64) at `C:\lazarus`; build via
  `C:\lazarus\lazbuild.exe <project.lpi>`. `.lpi` sets
  `GenerateDebugInfo=False` + `StripSymbols` — unstripped builds are ~24 MB
  (debug info); stripped ~2.6 MB.
- **This FPC build ships no WinSock, Zipper, or HID/SetupAPI RTL units**
  (verified: `units/x86_64-win64/rtl/winsock*` absent, no `sockets`/`zipper`
  package dirs). Consequences: `wsock.pas` declares `ws2_32.dll` bindings
  directly; `server.pas` extracts the server zip via PowerShell
  `Expand-Archive`; `hid.pas` binds `hid.dll`/`setupapi.dll` raw and uses
  registry-based HID enumeration (SetupAPI returned NO_MORE_ITEMS).
- Lazarus config: `LazarusRGB.ini` beside the exe; server extracted to
  `%TEMP%\lazarexp\openrgb` (separate from the Rust tool's dir).
- Phases 1–3 verified live; build/debug artifacts (`*.log`, `*.exe`, `*.a`,
  `*.o`, `*.ppu`, `bin/`, `lib/`) gitignored — see `lazarus/README.md`.
- **Exit cleanup (2026-12-27, verified live):** `WMDestroy`
  (mainform.pas:609-613) → `ShutdownServer` (server.pas:189-208) kills any
  OpenRGB server (`taskkill /IM OpenRGB.exe /F`) and deletes the
  `%TEMP%\lazarexp` extraction (retry loop, max ~5s). Unconditional —
  even a pre-existing server is killed. Graceful close only: force-kill
  (`Stop-Process`/TerminateProcess) bypasses WM_DESTROY. `RunHiddenCommand`
  takes an arg array (single-string form broke `taskkill`).
- **Extraction parent-dir bug (fixed 2026-12-27):** `ExtractEmbeddedZip`
  must `ForceDirectories(ExtractFileDir(ZipPath))` before `Rewrite` —
  on a fresh `%TEMP%` (after an exit cleanup) `Rewrite` throws, the
  disk-zip fallbacks don't exist, and no server ever starts. FPC string
  literals do not process `\\` escapes (paths use single backslash).
- **Single-file embedding (2026-12-26):** the OpenRGB server zip is embedded
  as a Windows resource — `openrgb-server.rc` (compiled with `windres`,
  no `cpp` on this box: a Python stdin shim stands in as the preprocessor)
  → `openrgb-server.res`, linked via `{$R openrgb-server.res}` in
  `LazarusRGB.lpr`. `server.pas` `ExtractEmbeddedZip` writes it to
  `%TEMP%\lazarexp\openrgb-server.zip` via `FindResource`/`LoadResource`,
  then the usual `Expand-Archive`; the disk-zip lookup is kept as fallback.
  Verified standalone (lone copy, `%TEMP%` extractions cleared). The exe
  is ~16 MB (linker padding around the resource; code ~1.8 MB unchanged).
  `release\RGBTool.exe` is the synced shipping copy.

## sage-witness-consolidation

Policy for recording durable findings in Sage Witness (user direction
2026-12-25): log a verdict only when a test, build, compiler error, or log
line confirms a root cause or disproves a hypothesis. No routine commands,
file reads, decisions, or unverified guesses. Attach the exact receipt
(file path + line number, command + output, or verbatim log snippet);
items without a receipt are UNVERIFIED and excluded. Check
`witness_recall` / `witness_consult` before logging to avoid duplicates;
use scope `project`, scope_key `LEDs and mouse`. When new output
contradicts a stored verdict, record the reversal and link it rather than
overwriting history.

State (2026-12-25): a consolidation pass drafted 9 approved candidate
verdicts (Lazarus footprint/debug-info, GCC task state, vendor-autostart
disable, missing WinSock unit, `asus` service identity, three FPC build
quirks). The witness tool calls were cancelled/unavailable in that
session; only `witness_recall("lazarexp footprint")` ran and returned `[]`.
**No `witness_log_verdict` completed — the 9 candidates are still
unlogged.** Next session: re-run recall/consult for each subject first,
then log only the still-unstored ones, reporting each tool result and id.

State (2026-12-27): `witness_log_verdict` returned `rejected_echo` for
**every** attempt (5 tries, incl. after a `witness_consult` and with
`literal: false`), so the three receipt-backed findings from this session
were logged via `witness_remember` instead: ForceDirectories fix
(`a79c211d712e478e`), ShutdownServer exit cleanup (`44b1d34c87c9460c`),
FPC double-backslash quirk (`6b24b7268ed94f90`). The 9 Dec-25 candidates
remain unlogged — no receipts available; do not log them from memory.

## open-questions

All user-facing questions ANSWERED 2026-12-25 (second round):

1. Cooler/fan wiring: RESOLVED 2026-12-25 (Armoury Crate test) — AIO cooler is
   wired (lights up under Aura); case fans are not wired for lighting at all.
2. ~~RAM RGB~~ RESOLVED: user concedes RAM probably has no LEDs; RAM dropped
   from scope.
3. ~~Replace vs coexist~~ RESOLVED: tool REPLACES vendor apps (disable G HUB,
   GCC, Armoury Crate once coverage is proven).
4. ~~Effects~~ RESOLVED: static colour + brightness only; no animations.
5. Profiles: yes, saveable. All-devices-sync: yes.

Remaining technical verification:

- ~~OpenRGB detection of Aura/GPU/mouse~~ VERIFIED 2026-12-25 with OpenRGB
  1.1 portable + `openrgb-python` 0.3.8 client (server mode `OpenRGB.exe
  --server`, SDK port 6742). Detected with G HUB running:
  1. `Gigabyte GeForce RTX 5080 Gaming OC` — "Gigabyte RGB Fusion 2 Blackwell
     GPU Device", NVAPI I2C addr 0x75. 4 zones: Right fan / Left fan /
     Center fan / Side. 10 modes; Static + brightness range 1-10.
     (OpenRGB calls it "Gaming OC"; purchase list says WINDFORCE OC —
     naming discrepancy only, card is detected and zone-mapped.)
  2. `ASUS TUF GAMING B650EM-E WIFI` — ASUS Aura USB mainboard (HID
     VID_0B05&PID_19AF). 3 ARGB zones: Addressable RGB Header 1/2/3,
     **AIO cooler confirmed on Header 2** (2026-12-25 header-isolation test).
     LINEAR, up to 500 LEDs each. Cooler + case-fan ARGB presumably land on
     these headers. 19 modes incl. Direct/Static.
  3. `G502 HERO Gaming Mouse` — Logitech Wireless Lightspeed (HID
     VID_046D&PID_C08B, via receiver). 2 zones: Primary LED / Logo LED.
     Static mode brightness range 1-100.
- ~~Live write-test~~ DONE 2026-12-25: colours eyeballed on GPU + AIO + mouse
  with G HUB stopped (user-confirmed); mouse module live trial passed the
  same day. Whether GCC must be uninstalled for NVAPI I2C access: still
  open (vendor retirement pending), but GPU RGB works fine with GCC
  autostart disabled — probably not needed.
- DPI/mouse-module pre-check 2026-12-25: python `hidapi` 0.16.0 verified on
  Python 3.14 (MVP harness path); the module was built in Rust instead and
  is COMPLETE + trial-passed (see mouse-hidpp-protocol + build-toolchain).
  G HUB is killed and OpenRGB-server concurrency is a non-issue (SWID 0x02).
- Open decisions (2026-12-26): language/footprint direction —
  see `language-footprint-research.md`; the Lazarus experiment has run
  through Phase 3 (Lighting + Mouse HID++ verified live) plus single-file
  packaging (server zip embedded as a resource, verified standalone
  2026-12-26) and Phase 4 (compare, decide, clean up) is pending. Tray
  icon; vendor-app retirement (GCC uninstall / Armoury Crate UWP
  leftovers). Single-exe packaging is DONE for both builds — Rust via
  `include_bytes!`, Lazarus via a Windows resource — unpacked to `%TEMP%`
  on first run. Sage Witness: 9 approved candidate verdicts from the
  2026-12-25 consolidation pass remain unlogged (see
  `sage-witness-consolidation`).
- Optional mouse trial phases left: plain key/special remap and DPI slot
  edit through the GUI — both use the write path the macro trial already
  proved, so low risk.
