#!/system/bin/sh
# Hamedis Performance Core (HPC) - unified kernel event timeline
#
# Part of the Kernel Management Platform (v1.10).
#
# A bounded ring of timestamped, typed events the service loop and the
# change engine append to. The UI shows the recent history so a user
# can inspect what happened around a problem.
#
# Types emitted today:
#   boot            new boot detected (boot_id changed)
#   boot_audit      effective configuration snapshot after boot
#   profile_change  active profile changed
#   thermal_high    hottest CPU sensor crossed a warning threshold
#   thermal_ok      temperature dropped back under the threshold
#   batt_low        battery below the configured warning level
#   game_start / game_end
#   cap_lost        a capability disappeared between scans
#   bench           a benchmark session finished
#   config_restore  a rollback/restore ran
#
# The file is plain TSV so it can be inspected with adb as well.
# shellcheck disable=SC3043

HPC_DATA="${HPC_DATA:-/data/adb/hamedis}"
HPC_STATE="${HPC_STATE:-$HPC_DATA/state}"
KM_EVENTS="$HPC_STATE/events"
KM_EVENTS_MAX="${KM_EVENTS_MAX:-500}"
KM_EV_KV="$HPC_STATE/event_kv"   # key<TAB>value (reuses safety.sh _kv_*)

km_event() {
    # km_event TYPE DETAIL
    [ -n "$1" ] || return 0
    printf '%s\t%s\t%s\n' "$(km_now_ms 2>/dev/null || date +%s000)" "$1" "$2" >>"$KM_EVENTS" 2>/dev/null
    _ev_n=$(wc -l <"$KM_EVENTS" 2>/dev/null | tr -d ' ')
    if [ "${_ev_n:-0}" -gt "$KM_EVENTS_MAX" ]; then
        _tmp="$KM_EVENTS.tmp"
        tail -n "$KM_EVENTS_MAX" "$KM_EVENTS" >"$_tmp" 2>/dev/null && mv -f "$_tmp" "$KM_EVENTS" 2>/dev/null
    fi
    return 0
}

# km_events [N] [TYPE] -> JSON array, newest first
km_events() {
    _en="${1:-60}"
    _etype="${2:-}"
    case "$_en" in ''|*[!0-9]*) _en=60 ;; esac
    [ -f "$KM_EVENTS" ] || { printf '{"ts":%s,"events":[]}\n' "$(km_now_ms)"; return 0; }
    _ej=""
    _efirst=1
    _ecount=0
    # line-by-line (a for-loop would word-split the multi-line log)
    while IFS= read -r _el; do
        [ -n "$_el" ] || continue
        _et=$(printf '%s' "$_el" | awk -F '\t' '{print $2}')
        [ -n "$_etype" ] && [ "$_et" != "$_etype" ] && continue
        _ets=$(printf '%s' "$_el" | awk -F '\t' '{print $1}')
        _ed=$(printf '%s' "$_el" | awk -F '\t' '{print $3}')
        [ "$_efirst" = "1" ] || _ej="$_ej,"
        _efirst=0
        _ej="${_ej}$(printf '{"ts":%s,"type":%s,"detail":%s}' "$_ets" "$(km_jesc "$_et")" "$(km_jesc "$_ed")")"
        _ecount=$((_ecount + 1))
        [ "$_ecount" -ge "$_en" ] && break
    done <<_HPEOF
$(tac "$KM_EVENTS" 2>/dev/null || cat "$KM_EVENTS")
_HPEOF
    printf '{"ts":%s,"events":[%s]}\n' "$(km_now_ms)" "$_ej"
}
