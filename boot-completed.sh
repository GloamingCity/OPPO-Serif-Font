#!/system/bin/sh
# boot-completed.sh (KernelSU native hook) - Disarms bootloop guard after a brief stability window.

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env
(
    sleep 6
    if [ "$(getprop sys.boot_completed 2>/dev/null)" = "1" ]; then
        if [ -f "$OSF_STATE_DIR/boot_pending" ]; then
            rm -f "$OSF_STATE_DIR/boot_pending" 2>/dev/null
            osf_log "boot-completed confirmed stable: bootloop guard disarmed."
        fi
        osf_sync_desc_from_status
    fi
) &
exit 0
