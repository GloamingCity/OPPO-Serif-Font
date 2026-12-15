#!/system/bin/sh
# customize.sh for OPPO Serif Font

SKIPUNZIP=0
MODDIR="$MODPATH"

ui_print "***************************************"
ui_print "  OPPO Serif Font v1.2.1 by GloamingCity"
ui_print "  HyperOS 4 Adaptive + WebUI + Guard   "
ui_print "***************************************"

chmod 0755 "$MODPATH/common.sh" "$MODPATH/post-fs-data.sh" "$MODPATH/service.sh" "$MODPATH/boot-completed.sh" "$MODPATH/webui_api.sh" "$MODPATH/uninstall.sh" 2>/dev/null

. "$MODPATH/common.sh"
osf_init_env
osf_load_config

# Reset runtime state on fresh install / update
rm -f "$OSF_STATE_DIR/boot_pending" "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/incompat_reason" "$MODPATH/skip_mount" 2>/dev/null

LAYOUT_MODE="$(osf_detect_layout_mode)"
META_NAME="$(osf_get_metamodule_name)"
ui_print "- 元模块环境: $META_NAME (布局模式: $LAYOUT_MODE)"
ui_print "- 功能开关: 屏蔽GMS字体=$BLOCK_GMS_FONTS | 覆盖等宽字体=$REPLACE_MONOSPACE (可在WebUI中随时调整)"

if osf_check_system_compat; then
    ui_print "- 系统版本: $(osf_get_os_display)"
    ui_print "- 目标主字体: $OSF_REAL_SC"
    [ -n "$OSF_REAL_LATIN" ] && ui_print "- 目标拉丁字体: $OSF_REAL_LATIN"
    [ -n "$OSF_REAL_TC" ] && ui_print "- 目标繁体字体: $OSF_REAL_TC"
    [ -n "$OSF_LITERAL_DROIDSANS" ] && ui_print "- 兼容映射入口: $OSF_LITERAL_DROIDSANS (不改动 Roboto-Regular)"
    [ "$REPLACE_MONOSPACE" = "1" ] && [ -n "$OSF_REAL_MONO" ] && ui_print "- 目标等宽字体: $OSF_REAL_MONO"
    ui_print "- 生效配置文件: $OSF_ACTIVE_XML"

    if osf_build_mount_tree; then
        rm -f "$MODPATH/skip_mount" 2>/dev/null
        osf_set_status "ok"

        if osf_is_third_party_theme_font_active; then
            osf_switch_to_default_misans
            osf_log "Install: auto-switched from third-party theme font to default MiSans"
            ui_print "- 检测到当前使用第三方主题字体，已自动切换至系统默认字体(MiSans)"
            ui_print "- 说明: 默认字体 MiSans 已被覆盖成 OPPO Serif，重启后生效"
        else
            ui_print "- 当前已为系统默认字体(MiSans)，默认字体 MiSans 已被覆盖成 OPPO Serif，重启后生效"
        fi

        if [ -d "$OSF_GMS_FONT_DIR" ]; then
            if [ "$BLOCK_GMS_FONTS" = "1" ]; then
                osf_block_gms_google_sans
                if [ "$OSF_GMS_BLOCKED_COUNT" -gt 0 ]; then
                    osf_log "Install: blocked $OSF_GMS_BLOCKED_COUNT GMS Google Sans font(s) (newly=$OSF_GMS_NEWLY_BLOCKED)"
                    ui_print "- 已屏蔽 GMS Google Sans 字体 (${OSF_GMS_BLOCKED_COUNT} 个，保留代码等宽与 Emoji)"
                fi
            else
                osf_restore_gms_google_sans
                ui_print "- 已按配置关闭 GMS Google Sans 屏蔽"
            fi
        fi

        osf_install_disable_guard

        osf_log "Install succeeded (meta=$META_NAME, mode=$LAYOUT_MODE, sc=$OSF_REAL_SC, latin=$OSF_REAL_LATIN, tc=$OSF_REAL_TC, droidsans=$OSF_LITERAL_DROIDSANS, mono=$REPLACE_MONOSPACE)"
        ui_print "- [OK] 模块配置完成！重启生效，可在 KSU 模块页点击「打开」进入 WebUI"
    else
        osf_enter_incompatible "安装阶段构建字体挂载树失败"
        ui_print "! [WARN] 挂载树构建失败，已自动跳过挂载"
    fi
else
    osf_enter_incompatible "$OSF_FAIL_REASON"
    ui_print "! [WARN] 当前系统不兼容: $OSF_FAIL_REASON"
    ui_print "! 模块已安装但自动跳过挂载，不会影响正常开机。"
fi
