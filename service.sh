#!/system/bin/sh
# Hamedis Performance Core (HPC) - late_start service (one-shot)
#
# MANUAL-ONLY since v1.12.4: this script runs ONCE at boot and exits.
# There is no background loop, no polling, and nothing is applied
# automatically - no baseline profile at boot, no game detection, no
# thermal ladder, no battery-based switching, no WebUI autostart.
# Profiles take effect only when the user explicitly applies one
# (WebUI, Magisk Action button, or an hpc.sh command), and «هیچ»
# (none) hands the device straight back to the OS.
#
# All this stage does is the read-only bookkeeping a manual action
# needs later: wait for boot to finish (so properties/sysfs are
# settled), refresh the capability snapshot, clear stale session
# files from a previous boot/crash.
# shellcheck disable=SC3043

MODDIR="${0%/*}"
# If invoked as a bare filename (no directory component), ${0%/*} yields
# the filename itself. Fall back to the current directory in that case.
[ "$MODDIR" = "$0" ] && MODDIR="."
case "$MODDIR" in
    /*) ;;                                   # already absolute
    *)  MODDIR="$(cd "$MODDIR" 2>/dev/null && pwd)" || MODDIR="${0%/*}" ;;
esac
export HPC_MODDIR="$MODDIR"

# shellcheck source=/dev/null
. "$MODDIR/scripts/common.sh"

hpc_bootstrap

log_info "=============================================="
log_info "$HPC_NAME v$HPC_VERSION starting (manual-only, one-shot)"

# Wait for boot to complete so the capability snapshot below reads
# settled properties and sysfs. Hard cap so we never hang forever.
_waited=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
    sleep 2
    _waited=$(( _waited + 2 ))
    [ "$_waited" -ge 120 ] && break
done
log_info "boot_completed after ${_waited}s"

# Fresh capability scan each boot: kernel/ROM may have changed.
run_detection
load_capabilities

# Clear any game session left behind by a crash or reboot.
game_recover_stale

log_info "manual-only: nothing applied at boot (on-disk profile: $(current_profile)); use the Action button / hpc.sh / WebUI"
exit 0
