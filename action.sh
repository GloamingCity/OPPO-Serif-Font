#!/system/bin/sh
# action.sh - Diagnostic inspector & optional recovery helper for OPPO Serif Font.

MODDIR="${0%/*}"
. "$MODDIR/common.sh"

osf_init_env

META_NAME="$(osf_get_metamodule_name)"
LAYOUT_MODE="$(osf_detect_layout_mode)"
STATUS_MODE="$(cat "$OSF_STATE_DIR/status_mode" 2>/dev/null || echo 'unknown')"

echo "=========================================="
echo "  OPPO Serif Font v1.1 - 诊断与状态查看器 "
echo "=========================================="
echo "[环境信息]"
echo "  系统版本 : $(osf_get_os_display)"
echo "  系统指纹 : $(osf_get_fingerprint)"
echo "  元模块   : $META_NAME (布局: $LAYOUT_MODE)"
echo "  当前状态 : $STATUS_MODE"
echo ""

echo "[逐项兼容性诊断]"
# 1. Bundled font files
if osf_check_ttf_valid "$MODDIR/assets/MiSansVF.ttf" 1000000; then
    echo "  [OK] 内置主字体 assets/MiSansVF.ttf 完整"
else
    echo "  [FAIL] 内置主字体 assets/MiSansVF.ttf 缺失或损坏"
fi

if osf_check_ttf_valid "$MODDIR/assets/MiSansLatinVF.ttf" 100000; then
    echo "  [OK] 内置拉丁字体 assets/MiSansLatinVF.ttf 完整"
else
    echo "  [FAIL] 内置拉丁字体 assets/MiSansLatinVF.ttf 缺失或损坏"
fi

# 2. Live system compatibility check
if osf_check_system_compat; then
    echo "  [OK] HyperOS / MIUI 系统环境正常"
    echo "  [OK] 主字体目标   : $OSF_REAL_SC"
    [ -n "$OSF_REAL_LATIN" ] && echo "  [OK] 拉丁字体目标 : $OSF_REAL_LATIN" || echo "  [INFO] 未检测到 MiSansLatinVF.ttf（将仅替换主字体）"
    [ -n "$OSF_REAL_TC" ] && echo "  [OK] 繁体字体目标 : $OSF_REAL_TC" || echo "  [INFO] 未检测到 MiSansTCVF.ttf（将仅替换主字体）"
    echo "  [OK] 生效字体XML  : $OSF_ACTIVE_XML"
    COMPAT_OK=1
else
    echo "  [FAIL] 兼容性预检未通过！"
    echo "         原因: $OSF_FAIL_REASON"
    COMPAT_OK=0
fi
echo ""

# 3. Diagnose current state and provide actionable feedback
if [ "$COMPAT_OK" -eq 0 ]; then
    osf_enter_incompatible "$OSF_FAIL_REASON"
    echo "[诊断结论: 不兼容当前系统]"
    echo "  当前系统字体架构不满足挂载条件，模块已安全跳过挂载。"
    echo "  点击本操作按钮不会强行挂载，请等待模块适配新版本系统。"
elif [ "$STATUS_MODE" = "fused" ] || [ -f "$OSF_STATE_DIR/last_fuse.info" ]; then
    echo "[诊断结论: 本次开机触发了防砖熔断]"
    if [ -f "$OSF_STATE_DIR/last_fuse.info" ]; then
        echo "  熔断记录:"
        sed 's/^/    /' "$OSF_STATE_DIR/last_fuse.info" 2>/dev/null
    fi
    echo "  可能原因:"
    echo "    1. 上次启动尚未进入桌面即被强制重启/断电"
    echo "    2. 与其他字体/美化/框架模块发生冲突导致开机卡死"
    echo "  恢复处理:"
    if osf_build_mount_tree; then
        rm -f "$MODDIR/skip_mount" "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/boot_pending" 2>/dev/null
        osf_set_status "ok"
        echo "    当前熔断标记已清除，挂载树已就绪，重启后将重新尝试挂载。"
        echo "    (提示: 若冲突未解决，下次异常重启仍会自动触发防砖保护；即使不点击本按钮，重启也会自动重试)"
    else
        osf_enter_incompatible "重建字体挂载树失败"
        echo "    [FAIL] 重建挂载树失败，已继续保持跳过挂载。"
    fi
else
    echo "[诊断结论: 运行正常]"
    if [ "$META_NAME" = "nomount" ] && [ -x "/data/adb/modules/nomount/bin/nm" ]; then
        NM_COUNT="$(/data/adb/modules/nomount/bin/nm rule list 2>/dev/null | grep -c "oppo-serif-font" || true)"
        echo "  NoMount 实时注入点数: $NM_COUNT"
    fi
    if osf_is_third_party_theme_font_active; then
        echo "  [提示] 检测到当前正在使用主题商店第三方字体，可能遮挡 OPPO Serif 效果。"
        echo "         如需恢复 OPPO Serif，请在「设置 -> 显示与亮度 -> 字体」切回默认 MiSans。"
    else
        echo "  当前已处于默认字体(MiSans)，已由 OPPO Serif 接管。"
    fi
    if [ -d "$OSF_GMS_FONT_DIR" ]; then
        osf_block_gms_google_sans
        echo "  GMS Google Sans 屏蔽数: $OSF_GMS_BLOCKED_COUNT (保留 Google_Sans_Code 与 Emoji)"
        [ "$OSF_GMS_NEWLY_BLOCKED" -gt 0 ] && echo "  本次已补齐新下载的 GMS 字体: $OSF_GMS_NEWLY_BLOCKED 个（重启对应应用后生效）"
    fi
fi

if [ -f "$OSF_LOG" ]; then
    echo ""
    echo "[最近日志]"
    tail -n 6 "$OSF_LOG" 2>/dev/null | sed 's/^/  /'
fi
echo "=========================================="
exit 0
