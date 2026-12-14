#!/system/bin/sh
# service.sh - Fallback watchdog disarmament for Magisk / APatch / KSU.
# Waits for sys.boot_completed=1 plus a brief stability window before clearing boot_pending.

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env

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
fi
exit 0
