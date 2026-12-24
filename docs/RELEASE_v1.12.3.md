# Hamedis Performance Core — v1.12.3 release notes

**versionCode 11203** · MIUI fix — on POCO X3 Pro / MIUI 14 the
graphics profiles no longer force Vulkan HWUI, fight MIUI's thermal
stack, or keep the GPU awake while hot.

## What was wrong

Reported from a real POCO X3 Pro (vayu) on MIUI 14: applying the
graphics/gaming profiles broke MIUI's own management (blur/jank,
thermal behaviour) and the phone ran hot. Three compounding causes,
all in HPC, none in MIUI:

1. **Every profile forced Vulkan.** All seven profiles shipped
   `GFX_RENDERER=auto`, and `auto` meant "set `debug.hwui.renderer=
   skiavk` whenever a Vulkan driver file exists" — which is always,
   on every device. Even `battery_saver` forced it. On MIUI the
   SystemUI/launcher/blur stack is tuned for the stock `skiagl`
   backend; `skiavk` on the Adreno 640 driver pushes surfaces into
   GPU-composition/software fallbacks — *more* GPU work and heat —
   while MIUI's own perf stack keeps rewriting the same knobs.
2. **The thermal ladder never touched floors.** It only lowered
   frequency *ceilings*. A gaming profile's 30–40% GPU/CPU floor and
   140–200 ms GPU idle timer stayed pinned at CRITICAL, so the GPU
   could not power-gate between frames and HPC's floor writes fought
   MIUI thermal-engine's limits indefinitely.
3. **Gaming thresholds sat above MIUI's throttle point.** The
   68/76/82 °C junction ladder let HPC sit in "NORMAL" while MIUI was
   already slamming clocks on skin temperature — two controllers,
   sawtooth FPS, hot phone.

(Also fixed en route: the vayu adapter claimed Snapdragon 865 /
Adreno 650 — that is Poco F3 silicon. The X3 Pro is SD860 / Adreno
640, codenames vayu *and* bhima; the adapter now says so, and accepts
both.)

## The fix

- **MIUI detection** (`detector.sh detect_miui`, property-based —
  a Xiaomi phone on AOSP is *not* misclassified): on MIUI/HyperOS,
  `GFX_RENDERER=auto` never forces Vulkan. If HPC itself forced
  `skiavk` earlier (backup record exists) it is rolled back to the
  ROM renderer; a renderer the user/ROM chose is left alone.
  Explicit choices still work everywhere: `hpc.sh renderer vulkan`,
  the WebUI, or a profile literally saying `GFX_RENDERER=vulkan`
  (overclock) are honored — with a logged warning on MIUI.
- **`GFX_RENDERER=off` now restores** the ROM default renderer
  instead of doing nothing (previously, gaming → battery_saver left
  `skiavk` in place forever). `battery_saver` and `longevity` ship
  `off`; pristine seeded v1.12.2 copies are refreshed on first boot
  (exact-hash migration, user-edited copies untouched — same pattern
  as the v1.11→v1.12 ghost-profile cleanup).
- **Thermal ladder lowers floors too:** from WARM the CPU floor
  drops to the hardware minimum, the GPU floor is halved at step 1
  and released at step 2+, and the GPU idle timer is capped back to
  80 ms — all restored from the profile at step 0.
- **MIUI thermal caps:** on MIUI the classify thresholds are capped
  at 58/64/70 °C (only affects the gaming profiles; balanced/
  performance ladders unchanged), so HPC eases off before MIUI has
  to. `HPC_MIUI_THERMAL_CAP=0` opts out.
- WebUI renderer section shows the MIUI state; the renderer API
  reports `"miui":0|1`.

Non-MIUI behaviour is unchanged: `auto` still selects Vulkan where
a driver exists.

## Tests

9 suites / 313 checks green, including a new `test_miui_graphics`
suite (44 checks): MIUI auto undo/leave-alone/opt-in semantics,
non-MIUI auto preserved, `off` restore, Vulkan failure propagation,
thermal caps + opt-out, floor/idle lowering and restoration across
steps 1→2→0, shipped profile renderer values, the seeded-copy
refresh (pristine refreshed, edited kept), and the corrected vayu
adapter (SD860/Adreno 640, bhima accepted, surya rejected).

## Install

Install over v1.12.2 (safe — no state format break; the seeded
profile refresh runs on first boot). On MIUI 14/X3 Pro, if a previous
version left `skiavk` active, reboot once after installing and let
the profile apply — or run `hpc.sh renderer default`.
