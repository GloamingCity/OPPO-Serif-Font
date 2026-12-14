#!/system/bin/sh
# post-fs-data.sh - Runs BEFORE metamodule metamount.sh (NoMount / Hybrid Mount / Mountify / meta-overlayfs)
# Provides:
#   1. Live pre-mount OTA compatibility check (hard incompatibility -> skip_mount + ❌)
#   2. One-shot bootloop circuit breaker (abnormal reboot -> skip THIS boot + ⚠️, auto-retry on NEXT reboot)
#   3. Dynamic mount tree sync across OTA updates and metamodule switches

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env
osf_trim_log

CUR_FP="$(osf_get_fingerprint)"
CUR_BOOT_ID="$(osf_get_boot_id)"
NOW_TS="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo 'boot')"
PENDING_FILE="$OSF_STATE_DIR/boot_pending"

# 1. Live pre-mount compatibility check FIRST (always check against real unmounted system partitions)
if ! osf_check_system_compat; then
    osf_enter_incompatible "$OSF_FAIL_REASON"
    exit 0
fi

# 2. One-shot bootloop watchdog check:
# If previous boot armed mount on the SAME build and never reached boot-completed,
# skip mounting for THIS boot so the user can boot safely into desktop.
# boot_pending is cleared immediately so the NEXT reboot will automatically retry mounting.
if [ -f "$PENDING_FILE" ]; then
    PREV_RECORD="$(cat "$PENDING_FILE" 2>/dev/null)"
    PREV_BOOT_ID="$(printf '%s' "$PREV_RECORD" | cut -d'|' -f1)"
    PREV_FP="$(printf '%s' "$PREV_RECORD" | cut -d'|' -f2)"
    PREV_TS="$(printf '%s' "$PREV_RECORD" | cut -d'|' -f3)"

    if [ -n "$PREV_BOOT_ID" ] && [ "$PREV_BOOT_ID" != "$CUR_BOOT_ID" ]; then
        if [ "$PREV_FP" = "$CUR_FP" ]; then
            osf_enter_fused_skip "$PREV_BOOT_ID" "$PREV_FP" "$PREV_TS"
            exit 0
        else
            # System OTA happened between boots -> discard stale pending marker and proceed normally
            osf_log "System OTA detected ($PREV_FP -> $CUR_FP), clearing stale boot_pending"
            rm -f "$PENDING_FILE" "$OSF_STATE_DIR/last_fuse.info" 2>/dev/null
        fi
    fi
fi

# 3. Clear any previous one-shot fuse / incompat markers since we are proceeding with a fresh mount
rm -f "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/incompat_reason" 2>/dev/null

# 4. Sync mount tree dynamically (handles OTA path changes & metamodule switches e.g. NoMount <-> Hybrid Mount)
CUR_MODE="$(osf_detect_layout_mode)"
WANT_SIG="$CUR_MODE|$OSF_REAL_SC|$OSF_REAL_LATIN|$OSF_REAL_TC"
OLD_SIG="$(cat "$OSF_STATE_DIR/layout_sig" 2>/dev/null)"

NEED_REBUILD=0
if [ "$WANT_SIG" != "$OLD_SIG" ]; then
    NEED_REBUILD=1
else
    SC_REL="$(osf_target_rel_path "$OSF_REAL_SC" "$CUR_MODE")"
    [ -f "$MODDIR/$SC_REL" ] || NEED_REBUILD=1
fi

if [ "$NEED_REBUILD" -eq 1 ]; then
    osf_log "Rebuilding mount tree (mode=$CUR_MODE, sc=$OSF_REAL_SC, latin=$OSF_REAL_LATIN, tc=$OSF_REAL_TC)"
    if ! osf_build_mount_tree; then
        osf_enter_incompatible "开机阶段重建字体挂载树失败"
        exit 0
    fi
fi

# 5. Compatibility verified -> arm bootloop guard, allow metamodule mount, update status description
rm -f "$MODDIR/skip_mount" 2>/dev/null
printf '%s|%s|%s\n' "$CUR_BOOT_ID" "$CUR_FP" "$NOW_TS" > "$PENDING_FILE" 2>/dev/null
osf_set_status "ok"
osf_log "Pre-mount check PASSED (mode=$CUR_MODE, fp=$CUR_FP). Allowing metamodule mount."
exit 0
