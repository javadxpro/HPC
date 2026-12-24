#!/bin/sh
# MIUI / POCO X3 Pro (vayu) regression tests (v1.12.3)
#
# Reported on a real device: POCO X3 Pro on MIUI 14 - the graphics
# profiles made MIUI's own management fight HPC and the phone ran hot.
# Root causes pinned down here:
#   1. GFX_RENDERER=auto forced skiavk (Vulkan HWUI) on EVERY profile,
#      including battery_saver, on a ROM (MIUI) whose SystemUI/blur
#      stack is tuned for skiagl and whose Adreno 640 skiavk path can
#      fall back to GPU composition.
#   2. The thermal ladder only lowered frequency CEILINGS. A gaming
#      profile's CPU/GPU floor stayed pinned at CRITICAL, so the GPU
#      could never power-gate and MIUI's skin-driven throttle fought
#      HPC's floor writes.
#   3. Gaming thresholds (68/76/82C junction) sat far above where
#      MIUI starts throttling on skin temperature.
#   4. The vayu adapter claimed SD865/Adreno 650 (that is Poco F3
#      silicon) and missed the bhima codename (India X3 Pro).
. "$(dirname "$0")/lib.sh"

source_hpc
fake_tree
point_at_fake

# profile_manager / graphics_manager / thermal_manager are not part of
# source_hpc; load the real ones (same pattern as test_api.sh). Order:
# profile_manager before thermal_manager (snap_to_available).
# shellcheck source=/dev/null
. "$MOD/scripts/profile_manager.sh"
# shellcheck source=/dev/null
. "$MOD/scripts/graphics_manager.sh"
# shellcheck source=/dev/null
. "$MOD/scripts/thermal_manager.sh"

rm -f "$T/props.txt"

set_miui()    { resetprop ro.miui.ui.version.name "V14.0.5.0.TKGMIXM"; }
clear_miui()  { resetprop --delete ro.miui.ui.version.name; }

echo "== ROM detection =="
check "not MIUI by default (harness)" "$(detect_miui && echo 1 || echo 0)"
set_miui
check "MIUI detected via ro.miui.ui.version.name" "$(detect_miui && echo 0 || echo 1)"
check "miui version reported" "$(printf '%s' "$(detect_miui_version)" | grep -q 'V14' && echo 0 || echo 1)"
clear_miui
check "MIUI cleared" "$(detect_miui && echo 1 || echo 0)"

echo "== apply_graphics: auto must not force Vulkan on MIUI =="
gfx_vulkan_available() { return 0; }
gfx_reset() {
    rm -f "$T/props.txt" "$HPC_GFX_BACKUP"
    : >"$T/props.txt"
}
# HPC previously forced skiavk (backup exists, original was empty=ROM default)
gfx_reset
set_miui
resetprop debug.hwui.renderer skiavk
printf 'debug.hwui.renderer\t%s\n' "" >"$HPC_GFX_BACKUP"
GFX_RENDERER=auto; apply_graphics >/dev/null 2>&1
check "MIUI auto undoes HPC-forced skiavk" \
    "$(grep -q 'skiavk' "$T/props.txt" 2>/dev/null && echo 1 || echo 0)"
check "MIUI auto leaves ROM default (prop deleted)" \
    "$(grep -q '^debug.hwui.renderer' "$T/props.txt" 2>/dev/null && echo 1 || echo 0)"
# a skiavk the user/ROM set themselves (no HPC backup) is left alone
gfx_reset
resetprop debug.hwui.renderer skiavk
GFX_RENDERER=auto; apply_graphics >/dev/null 2>&1
check "MIUI auto leaves non-HPC skiavk alone" \
    "$(grep -q '^debug.hwui.renderer[[:space:]]skiavk$' "$T/props.txt" 2>/dev/null && echo 0 || echo 1)"
# explicit vulkan is still honored even on MIUI (conscious opt-in)
gfx_reset
GFX_RENDERER=vulkan; apply_graphics >/dev/null 2>&1
check "explicit vulkan honored on MIUI" \
    "$(grep -q '^debug.hwui.renderer[[:space:]]skiavk$' "$T/props.txt" 2>/dev/null && echo 0 || echo 1)"
clear_miui

echo "== apply_graphics: non-MIUI auto unchanged; off restores =="
gfx_reset
GFX_RENDERER=auto; apply_graphics >/dev/null 2>&1
check "non-MIUI auto still forces Vulkan" \
    "$(grep -q '^debug.hwui.renderer[[:space:]]skiavk$' "$T/props.txt" 2>/dev/null && echo 0 || echo 1)"
# off restores the backed-up original instead of doing nothing
gfx_reset
printf 'debug.hwui.renderer\t%s\n' "skiagl" >"$HPC_GFX_BACKUP"
resetprop debug.hwui.renderer skiavk
GFX_RENDERER=off; apply_graphics >/dev/null 2>&1
check "off restores original renderer" \
    "$(grep -q '^debug.hwui.renderer[[:space:]]skiagl$' "$T/props.txt" 2>/dev/null && echo 0 || echo 1)"
# vulkan failure proplure propagates (no fake success / no prop written)
gfx_vulkan_available() { return 1; }
gfx_reset
gfx_enable_vulkan >/dev/null 2>&1; _rc=$?
check "vulkan without driver fails" "$([ "$_rc" -ne 0 ] && echo 0 || echo 1)"
check "vulkan without driver writes no prop" \
    "$(grep -q 'debug.hwui.renderer' "$T/props.txt" 2>/dev/null && echo 1 || echo 0)"
gfx_vulkan_available() { return 0; }
# renderer JSON carries the MIUI flag for the WebUI
set_miui
check "renderer json miui=1" \
    "$(printf '%s' "$(gfx_renderer_json)" | grep -q '"miui":1' && echo 0 || echo 1)"
clear_miui
check "renderer json miui=0" \
    "$(printf '%s' "$(gfx_renderer_json)" | grep -q '"miui":0' && echo 0 || echo 1)"

echo "== thermal thresholds: MIUI caps the gaming ladder =="
TEMP_WARM=68; TEMP_HOT=76; TEMP_CRITICAL=82; THERMAL_HYST=4
rm -f "$HPC_THERMAL_STATE"
check_eq "non-MIUI 62C NORMAL" "NORMAL" "$(thermal_classify 62)"
set_miui
check_eq "MIUI 62C WARM (cap 58)" "WARM" "$(thermal_classify 62)"
check_eq "MIUI 66C HOT (cap 64)" "HOT" "$(thermal_classify 66)"
check_eq "MIUI 71C CRITICAL (cap 70)" "CRITICAL" "$(thermal_classify 71)"
HPC_MIUI_THERMAL_CAP=0
check_eq "MIUI cap opt-out restores profile ladder" "NORMAL" "$(thermal_classify 62)"
HPC_MIUI_THERMAL_CAP=1
clear_miui
# balanced-scale thresholds are untouched by the caps on either ROM
TEMP_WARM=46; TEMP_HOT=53; TEMP_CRITICAL=60
set_miui
check_eq "MIUI balanced 55C HOT (uncapped ladder)" "HOT" "$(thermal_classify 55)"
clear_miui

echo "== thermal steps lower FLOORS, not only ceilings =="
# fake frequency lists containing the exact targets the math produces:
# pol0 span 1504800*35% -> 826680 ; pol1 span 2541600*35% -> 1189560
printf '300000 826680 1804800\n'  >"$T/sys/cpu/cpufreq/pol0/scaling_available_frequencies"
printf '300000 1189560 2841600\n' >"$T/sys/cpu/cpufreq/pol1/scaling_available_frequencies"
printf '300000 390000 480000 750000\n' >"$T/sys/kgsl/kgsl-3d0/devfreq/available_frequencies"
CPU_MIN_PERCENT=35; GPU_MIN_PERCENT=40; CPU_MAX_PERCENT=100; GPU_IDLE_TIMER=200
# simulate the raised floors an applied gaming profile leaves behind
printf '826680\n'  >"$T/sys/cpu/cpufreq/pol0/scaling_min_freq"
printf '1189560\n' >"$T/sys/cpu/cpufreq/pol1/scaling_min_freq"
printf '480000\n'  >"$T/sys/kgsl/kgsl-3d0/devfreq/min_freq"
printf '200\n'     >"$T/sys/kgsl/kgsl-3d0/idle_timer"
thermal_apply_step 1 >/dev/null 2>&1
check_eq "step1 cpu floor pol0 -> hwmin" "300000" "$(read_node "$T/sys/cpu/cpufreq/pol0/scaling_min_freq")"
check_eq "step1 cpu floor pol1 -> hwmin" "300000" "$(read_node "$T/sys/cpu/cpufreq/pol1/scaling_min_freq")"
check_eq "step1 gpu floor halved (20%)" "390000" "$(read_node "$T/sys/kgsl/kgsl-3d0/devfreq/min_freq")"
check_eq "step1 gpu idle_timer capped 80" "80" "$(read_node "$T/sys/kgsl/kgsl-3d0/idle_timer")"
thermal_apply_step 2 >/dev/null 2>&1
check_eq "step2 gpu floor -> hwmin" "300000" "$(read_node "$T/sys/kgsl/kgsl-3d0/devfreq/min_freq")"
thermal_apply_step 0 >/dev/null 2>&1
check_eq "step0 cpu floor pol0 restored" "826680" "$(read_node "$T/sys/cpu/cpufreq/pol0/scaling_min_freq")"
check_eq "step0 cpu floor pol1 restored" "1189560" "$(read_node "$T/sys/cpu/cpufreq/pol1/scaling_min_freq")"
check_eq "step0 gpu floor restored" "480000" "$(read_node "$T/sys/kgsl/kgsl-3d0/devfreq/min_freq")"
check_eq "step0 gpu idle_timer restored" "200" "$(read_node "$T/sys/kgsl/kgsl-3d0/idle_timer")"

echo "== shipped profiles: battery profiles ship GFX_RENDERER=off =="
check "battery_saver GFX_RENDERER=off" \
    "$(grep -q '^GFX_RENDERER=off' "$MOD/config/profiles/battery_saver.conf" && echo 0 || echo 1)"
check "longevity GFX_RENDERER=off" \
    "$(grep -q '^GFX_RENDERER=off' "$MOD/config/profiles/longevity.conf" && echo 0 || echo 1)"
check "balanced GFX_RENDERER=auto" \
    "$(grep -q '^GFX_RENDERER=auto' "$MOD/config/profiles/balanced.conf" && echo 0 || echo 1)"
check "overclock GFX_RENDERER=vulkan" \
    "$(grep -q '^GFX_RENDERER=vulkan' "$MOD/config/profiles/overclock.conf" && echo 0 || echo 1)"

echo "== seeded-copy migration: pristine v1.12.2 battery_saver refreshed =="
# shellcheck source=/dev/null
. "$MOD/scripts/common.sh"
hpc_init_dirs
cp "$MOD/config/profiles/battery_saver.conf" "$T/mod/config/profiles/" 2>/dev/null
cat >"$T/old_battery_saver.conf" <<'HPCOLD'
# Hamedis Performance Core - BATTERY SAVER profile
# Priority: maximum battery life. Peak performance is deliberately
# sacrificed; use this when the phone needs to last, not to shine.

PROFILE_NAME="BATTERY SAVER"
PROFILE_DESC="Maximum battery life - low clocks, deep idle, slow wakeups"
PROFILE_VERSION=1

# --- CPU -------------------------------------------------------------
CPU_GOVERNOR_PREF="powersave conservative schedutil ondemand"
CPU_MAX_PERCENT=55
CPU_MIN_PERCENT=0
CPU_UP_RATE_LIMIT_US=30000
CPU_DOWN_RATE_LIMIT_US=20000
CPU_HISPEED_LOAD=97

# --- GPU -------------------------------------------------------------
GPU_GOVERNOR_PREF="powersave simple_ondemand msm-adreno-tz"
GPU_MAX_PERCENT=60
GPU_MIN_PERCENT=0
GPU_IDLE_TIMER=45
GPU_THROTTLING=1
GPU_FORCE_CLK=0

# --- Scheduler -------------------------------------------------------
SCHED_MIN_GRANULARITY_NS=2500000
SCHED_WAKEUP_GRANULARITY_NS=4000000
SCHED_MIGRATION_COST_NS=750000
SCHED_LATENCY_NS=24000000
SCHED_CHILD_RUNS_FIRST=0
SCHED_AUTOGROUP=1

# --- VM / memory -----------------------------------------------------
VM_SWAPPINESS=150
VM_VFS_CACHE_PRESSURE=100
VM_DIRTY_RATIO=15
VM_DIRTY_BACKGROUND_RATIO=8
VM_PAGE_CLUSTER=0
VM_STAT_INTERVAL=15

# --- Graphics ---------------------------------------------------------
GFX_RENDERER=auto

# --- Module behaviour ------------------------------------------------
POLL_INTERVAL=90
TEMP_WARM=40
TEMP_HOT=46
TEMP_CRITICAL=52
HPCOLD
cp "$T/old_battery_saver.conf" "$HPC_DATA/profiles/battery_saver.conf"
rm -f "$HPC_STATE/profiles_seed.txt"
hpc_init_config
check "pristine seeded copy refreshed to GFX_RENDERER=off" \
    "$(grep -q '^GFX_RENDERER=off' "$HPC_DATA/profiles/battery_saver.conf" && echo 0 || echo 1)"
# a user-edited copy is never rewritten
cp "$T/old_battery_saver.conf" "$HPC_DATA/profiles/battery_saver.conf"
printf '# my tuning\n' >>"$HPC_DATA/profiles/battery_saver.conf"
hpc_init_config
check "user-edited seeded copy kept" \
    "$(grep -q '^# my tuning' "$HPC_DATA/profiles/battery_saver.conf" && grep -q '^GFX_RENDERER=auto' "$HPC_DATA/profiles/battery_saver.conf" && echo 0 || echo 1)"

echo "== vayu adapter: correct silicon, bhima codename, MIUI note =="
cp "$MOD/plugins/adapter_xiaomi_vayu.sh" "$T/mod/plugins/"
set_miui
rm -f "$KM_PLUGIN_CAPS" "$HPC_STATE/plugins_active"
hpc_load_plugins
check "adapter active on vayu+MIUI" \
    "$(grep -q '^adapter_xiaomi_vayu$' "$HPC_STATE/plugins_active" 2>/dev/null && echo 0 || echo 1)"
check "adapter registers corrected SoC" \
    "$(grep -q 'env.soc' "$KM_PLUGIN_CAPS" 2>/dev/null && grep -q 'Snapdragon 860' "$KM_PLUGIN_CAPS" && echo 0 || echo 1)"
check "adapter monitor extra reports Adreno 640" \
    "$(km_mon_adapter_xiaomi_vayu_extra 2>/dev/null | grep -q 'Adreno 640' && echo 0 || echo 1)"
check "adapter registers MIUI rom note" \
    "$(grep -q 'env.rom' "$KM_PLUGIN_CAPS" 2>/dev/null && echo 0 || echo 1)"
check "adapter sets HPC_VAYU_MIUI" "$([ "${HPC_VAYU_MIUI:-0}" = "1" ] && echo 0 || echo 1)"
# bhima (India POCO X3 Pro) + a non-vayu negative case: redefine the
# getprop stub for the rest of this file only (nothing after depends
# on the harness default anymore).
getprop() {
    case "$1" in
        ro.product.device) printf 'bhima' ;;
        ro.product.model)   printf 'M2102J20SI' ;;
        *)
            _gp_v=$(awk -F '\t' -v k="$1" '$1==k{print $2; exit}' "$T/props.txt" 2>/dev/null)
            [ -n "$_gp_v" ] && { printf '%s' "$_gp_v"; return 0; }
            printf '' ;;
    esac
}
check "device_is_vayu bhima/M2102J20SI" "$(device_is_vayu && echo 0 || echo 1)"
rm -f "$KM_PLUGIN_CAPS" "$HPC_STATE/plugins_active"
hpc_load_plugins
check "adapter active on bhima" \
    "$(grep -q '^adapter_xiaomi_vayu$' "$HPC_STATE/plugins_active" 2>/dev/null && echo 0 || echo 1)"
getprop() {
    case "$1" in
        ro.product.device) printf 'surya' ;;
        ro.product.model)   printf 'M2007J20CG' ;;
        *)
            _gp_v=$(awk -F '\t' -v k="$1" '$1==k{print $2; exit}' "$T/props.txt" 2>/dev/null)
            [ -n "$_gp_v" ] && { printf '%s' "$_gp_v"; return 0; }
            printf '' ;;
    esac
}
check "device_is_vayu false on surya" "$(device_is_vayu && echo 1 || echo 0)"
rm -f "$KM_PLUGIN_CAPS" "$HPC_STATE/plugins_active"
hpc_load_plugins
# The loader lists every successfully sourced plugin as loaded; the
# device gate lives inside the adapter, so "inactive" here means it
# registered nothing.
check "adapter registers nothing on surya" \
    "$(grep -q 'env.soc' "$KM_PLUGIN_CAPS" 2>/dev/null && echo 1 || echo 0)"

test_result "test_miui_graphics"
