#!/system/bin/sh
# uninstall.sh for OPPO Serif Font
MODDIR="${0%/*}"
if [ -f "$MODDIR/common.sh" ]; then
    . "$MODDIR/common.sh"
    osf_restore_gms_google_sans
fi
rm -rf "$MODDIR/.state" 2>/dev/null
exit 0
