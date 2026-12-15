#!/system/bin/sh
# service.sh - Fallback watchdog disarmament & periodic GMS Google Sans guard.

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env
osf_load_config

i=0
while [ "$i" -lt 90 ]; do
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
        break
    fi
    sleep 2
    i=$((i + 1))
done

if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
    sleep 8
    if [ -f "$OSF_STATE_DIR/boot_pending" ]; then
        rm -f "$OSF_STATE_DIR/boot_pending" 2>/dev/null
        osf_log "service.sh confirmed stable boot: bootloop guard disarmed."
    fi
    osf_sync_desc_from_status

    # Ensure disable-auto-restore guard is present in /data/adb/service.d
    osf_install_disable_guard

    # Apply GMS Google Sans policy when module is active
    if [ ! -f "$MODDIR/skip_mount" ] && [ -d "$OSF_GMS_FONT_DIR" ]; then
        if [ "$BLOCK_GMS_FONTS" = "1" ]; then
            osf_block_gms_google_sans
            if [ "$OSF_GMS_NEWLY_BLOCKED" -gt 0 ]; then
                osf_log "service.sh: newly blocked $OSF_GMS_NEWLY_BLOCKED GMS Google Sans font(s) (total=$OSF_GMS_BLOCKED_COUNT)"
            fi
        fi
    fi
fi
exit 0
