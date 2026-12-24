# HPC v1.12.4 — «هیچ» (none) profile + manual-only module

v1.12.4 removes every automatic behaviour from HPC and adds **`none`**
(هیچ), a profile that hands the device completely back to the OS/ROM.
HPC is now a manual-only tool: it acts only when the user taps a
profile in the WebUI or runs a command, and then only applies exactly
what was requested.

## New: `none` (هیچ) profile

- Applying `none` restores everything HPC previously changed — CPU/GPU
  governors and frequency windows, sysfs tuning values (via the backup
  restore), the graphics renderer properties, booster settings — and
  writes **no tuning values at all**.
- While `none` is active nothing in the module intervenes: the ROM's
  own thermal engine, governor and battery management run the device.
- The WebUI shows it as the «هیچ» card (tag: "OS-native"); the CLI accepts
  `hpc.sh none`.

## Removed: all automatic behaviours

- **Background service loop** (`service.sh`): rewritten as a one-shot
  boot script — detection + capability discovery only. Nothing is
  applied at boot, no WebUI autostart.
- **Automatic game switching**: the periodic game scan is gone.
  `game`/`stop-game` remain manual commands (`game_enter`/`game_exit`
  apply the configured profile verbatim). The WebUI games list no
  longer offers the `auto` entry.
- **Battery-driven profile downgrade** (`battery_adjust_profile` and
  the whole battery manager): removed from the CLI, booster, API and
  WebUI. Battery state is still *read* for display.
- **Thermal ladder** (thermal manager, its step state machine and the
  `TEMP_WARM/HOT/CRITICAL` thresholds): removed. Temperatures are
  still read for status/monitor display; throttling stays entirely
  with the kernel thermal governor and the ROM.
- **Poll loop plumbing**: `POLL_INTERVAL`, `AUTO_GAME_MODE`,
  `SERVICE_ENABLED`, `WEBUI_AUTOSTART` and `km_event_tick` are gone
  from config, API, WebUI and the profile engine. Monitor reports no
  longer fabricate scheduler "state"/"step" columns (legacy session
  files still parse).
- Deleted scripts: `scripts/thermal_manager.sh`,
  `scripts/battery_manager.sh`. (`thermal_read` moved to
  `detector.sh` as a read-only helper.)

Behaviour preserved: profile application itself, the renderer switch,
the booster, the monitor recorder, plugin loading and the full WebUI
API work exactly as before — minus the automation.

## Migration notes

- Seeded profile copies keep working; the removed automatic keys
  (`POLL_INTERVAL`, `TEMP_*`, `CHARGE_*`, …) are simply ignored, and
  are no longer offered by WebUI/API validation.
- `GAME_PROFILE` is now applied verbatim by `hpc.sh game`; `auto` is
  no longer a valid game-profile value.
- If a previous version had applied a profile at boot, it stays until
  a profile is chosen again — or use `none` to hand everything back in
  one step.

## Tests

Full suite green (9 files, 321 checks), including new regression
checks: applying `none` after a real profile restores the governor,
frequency floor, GPU governor and renderer prop with zero writes, and
static checks that the automatic behaviours stay deleted.
