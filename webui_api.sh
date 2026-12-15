#!/system/bin/sh
# webui_api.sh - Backend JSON API for OPPO Serif Font KernelSU WebUI

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env
osf_load_config

json_esc() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g' | tr -d '\r' | awk '{printf "%s%s", (NR>1?"\\n":""), $0}'
}

emit_status_json() {
    local msg="${1:-}"
    local ok_flag="${2:-true}"

    local version os_ver fp meta_name layout_mode status_mode skip_mount
    version="$(sed -n 's/^version=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1 | tr -d '\r\n')"
    os_ver="$(osf_get_os_display)"
    fp="$(osf_get_fingerprint)"
    meta_name="$(osf_get_metamodule_name)"
    layout_mode="$(osf_detect_layout_mode)"
    status_mode="$(cat "$OSF_STATE_DIR/status_mode" 2>/dev/null | tr -d ' \r\n')"
    [ -z "$status_mode" ] && status_mode="ok"
    [ -f "$MODDIR/skip_mount" ] && skip_mount="true" || skip_mount="false"

    # Run live compatibility checks
    local sc_valid="false" lat_valid="false" compat_ok="false" fail_reason=""
    osf_check_ttf_valid "$MODDIR/assets/MiSansVF.ttf" 1000000 && sc_valid="true"
    osf_check_ttf_valid "$MODDIR/assets/MiSansLatinVF.ttf" 100000 && lat_valid="true"
    if osf_check_system_compat; then
        compat_ok="true"
    else
        fail_reason="$OSF_FAIL_REASON"
    fi

    # Check NoMount live rule count if applicable
    local nm_count="-1"
    if [ "$meta_name" = "nomount" ] && [ -x "/data/adb/modules/nomount/bin/nm" ]; then
        nm_count="$(/data/adb/modules/nomount/bin/nm rule list 2>/dev/null | grep -c "oppo-serif-font" || true)"
        [ -z "$nm_count" ] && nm_count="0"
    fi

    # Check GMS state
    local gms_exists="false"
    OSF_GMS_TOTAL_COUNT=0
    OSF_GMS_LOCKED_COUNT=0
    if [ -d "$OSF_GMS_FONT_DIR" ]; then
        gms_exists="true"
        osf_count_gms_google_sans
    fi

    # Check monospace reboot-pending state
    local boot_mono="" reboot_needed="false"
    if [ -f "$OSF_STATE_DIR/boot_mono" ]; then
        boot_mono="$(cat "$OSF_STATE_DIR/boot_mono" 2>/dev/null | tr -d ' \r\n')"
        if [ -n "$boot_mono" ] && [ "$boot_mono" != "$REPLACE_MONOSPACE" ]; then
            reboot_needed="true"
        fi
    fi

    # Check third-party theme font status
    local third_party_font="false"
    if osf_is_third_party_theme_font_active; then
        third_party_font="true"
    fi

    # Fuse info & recent log
    local fuse_info="" recent_log=""
    if [ -f "$OSF_STATE_DIR/last_fuse.info" ]; then
        fuse_info="$(cat "$OSF_STATE_DIR/last_fuse.info" 2>/dev/null)"
    fi
    if [ -f "$OSF_LOG" ]; then
        recent_log="$(tail -n 12 "$OSF_LOG" 2>/dev/null)"
    fi

    printf '{'
    printf '"ok":%s,' "$ok_flag"
    printf '"message":"%s",' "$(json_esc "$msg")"
    printf '"version":"%s",' "$(json_esc "$version")"
    printf '"os_version":"%s",' "$(json_esc "$os_ver")"
    printf '"fingerprint":"%s",' "$(json_esc "$fp")"
    printf '"metamodule":"%s",' "$(json_esc "$meta_name")"
    printf '"layout_mode":"%s",' "$(json_esc "$layout_mode")"
    printf '"status_mode":"%s",' "$(json_esc "$status_mode")"
    printf '"skip_mount":%s,' "$skip_mount"
    printf '"nomount_count":%s,' "$nm_count"
    printf '"config":{"block_gms_fonts":%s,"replace_monospace":%s},' \
        "$([ "$BLOCK_GMS_FONTS" = "1" ] && echo true || echo false)" \
        "$([ "$REPLACE_MONOSPACE" = "1" ] && echo true || echo false)"
    printf '"reboot_required":%s,' "$reboot_needed"
    printf '"gms":{"exists":%s,"total":%s,"locked":%s},' "$gms_exists" "$OSF_GMS_TOTAL_COUNT" "$OSF_GMS_LOCKED_COUNT"
    printf '"third_party_theme_font":%s,' "$third_party_font"
    printf '"compat":{'
    printf '"passed":%s,' "$compat_ok"
    printf '"sc_asset":%s,' "$sc_valid"
    printf '"latin_asset":%s,' "$lat_valid"
    printf '"real_sc":"%s",' "$(json_esc "$OSF_REAL_SC")"
    printf '"real_latin":"%s",' "$(json_esc "$OSF_REAL_LATIN")"
    printf '"real_tc":"%s",' "$(json_esc "$OSF_REAL_TC")"
    printf '"real_droidsans":"%s",' "$(json_esc "$OSF_LITERAL_DROIDSANS")"
    printf '"real_mono":"%s",' "$(json_esc "$OSF_REAL_MONO")"
    printf '"active_xml":"%s",' "$(json_esc "$OSF_ACTIVE_XML")"
    printf '"fail_reason":"%s"' "$(json_esc "$fail_reason")"
    printf '},'
    printf '"fuse_info":"%s",' "$(json_esc "$fuse_info")"
    printf '"recent_log":"%s"' "$(json_esc "$recent_log")"
    printf '}\n'
}

CMD="${1:-status}"
ARG="${2:-}"

case "$CMD" in
    status)
        emit_status_json "" true
        ;;

    set_gms)
        if [ "$ARG" = "1" ] || [ "$ARG" = "true" ]; then
            BLOCK_GMS_FONTS=1
            osf_save_config
            if [ -d "$OSF_GMS_FONT_DIR" ]; then
                osf_block_gms_google_sans
                osf_log "WebUI: enabled GMS Google Sans block (locked=$OSF_GMS_BLOCKED_COUNT)"
                emit_status_json "已开启 GMS 字体屏蔽（锁定 ${OSF_GMS_BLOCKED_COUNT} 个文件），重启对应应用即可生效" true
            else
                osf_log "WebUI: enabled GMS Google Sans block (no GMS dir on device)"
                emit_status_json "已开启配置（当前设备未检测到 GMS 字体目录）" true
            fi
        else
            BLOCK_GMS_FONTS=0
            osf_save_config
            if [ -d "$OSF_GMS_FONT_DIR" ]; then
                osf_restore_gms_google_sans
                osf_log "WebUI: disabled GMS Google Sans block (restored=$OSF_GMS_RESTORED_COUNT)"
                emit_status_json "已关闭 GMS 字体屏蔽并无损还原 ${OSF_GMS_RESTORED_COUNT} 个文件，重启对应应用即可生效" true
            else
                osf_log "WebUI: disabled GMS Google Sans block"
                emit_status_json "已关闭 GMS 字体屏蔽" true
            fi
        fi
        ;;

    set_mono)
        if [ "$ARG" = "1" ] || [ "$ARG" = "true" ]; then
            REPLACE_MONOSPACE=1
        else
            REPLACE_MONOSPACE=0
        fi
        osf_save_config
        # Do NOT mutate active mounted directories during live runtime (prevents ENOENT under NoMount).
        # post-fs-data.sh will cleanly rebuild the mount tree before metamodule injection on next reboot.
        osf_log "WebUI: set REPLACE_MONOSPACE=$REPLACE_MONOSPACE (will apply on next reboot)"
        if [ "$REPLACE_MONOSPACE" = "1" ]; then
            emit_status_json "已开启等宽字体覆盖（DroidSansMono），重启手机后生效" true
        else
            emit_status_json "已关闭等宽字体覆盖，重启手机后恢复系统原生等宽字体" true
        fi
        ;;

    switch_default_font)
        osf_switch_to_default_misans
        osf_log "WebUI: cleared third-party theme font and reset to default slot"
        emit_status_json "已清除第三方主题字体并重置为默认槽位（由 OPPO Serif 接管），重启后生效" true
        ;;

    recheck)
        if osf_check_system_compat; then
            if [ -f "$MODDIR/skip_mount" ]; then
                # Module is currently unmounted (fused/incompat): safe to rebuild mount tree now
                if osf_build_mount_tree; then
                    rm -f "$MODDIR/skip_mount" "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/boot_pending" "$OSF_STATE_DIR/incompat_reason" 2>/dev/null
                    osf_set_status "ok"
                    if [ "$BLOCK_GMS_FONTS" = "1" ] && [ -d "$OSF_GMS_FONT_DIR" ]; then
                        osf_block_gms_google_sans
                    fi
                    osf_log "WebUI: manual recheck PASSED (was skipped), mount tree rebuilt"
                    emit_status_json "兼容性校验通过，熔断标记已清除，重启后将重新尝试挂载" true
                else
                    osf_enter_incompatible "重建字体挂载树失败"
                    emit_status_json "重建挂载树失败，已保持跳过挂载" false
                fi
            else
                # Module is already mounted and active: read-only verification only, never rm -rf live mount dirs
                rm -f "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/incompat_reason" 2>/dev/null
                osf_set_status "ok"
                if [ "$BLOCK_GMS_FONTS" = "1" ] && [ -d "$OSF_GMS_FONT_DIR" ]; then
                    osf_block_gms_google_sans
                fi
                osf_log "WebUI: live compatibility recheck PASSED"
                emit_status_json "兼容性校验通过，当前模块运行正常" true
            fi
        else
            osf_enter_incompatible "$OSF_FAIL_REASON"
            emit_status_json "不兼容当前系统（$OSF_FAIL_REASON），未启用挂载" false
        fi
        ;;

    reboot)
        osf_log "WebUI: user triggered reboot"
        (sleep 1; svc power reboot 2>/dev/null || reboot 2>/dev/null) &
        emit_status_json "正在重启设备..." true
        ;;

    *)
        emit_status_json "未知命令: $CMD" false
        exit 1
        ;;
esac
exit 0
