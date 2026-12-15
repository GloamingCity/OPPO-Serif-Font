#!/system/bin/sh
# Shared library for OPPO Serif Font (id: oppo-serif-font)

DESC_OK="✅ 已适配当前版本系统。替换小米系统字体为 OPPO Serif。"
DESC_INCOMPAT="❌ 不兼容当前版本系统。"
DESC_FUSED="⚠️ 检测到上次启动异常，本次已防砖熔断并跳过挂载。可点击「打开」查看诊断，下次重启将自动重新尝试。"

OSF_STATE_DIR="$MODDIR/.state"
OSF_LOG="$OSF_STATE_DIR/module.log"
OSF_CONFIG_DIR="/data/adb/oppo_serif_font"
OSF_CONFIG_FILE="$OSF_CONFIG_DIR/config.prop"
OSF_GMS_FONT_DIR="/data/data/com.google.android.gms/files/fonts/opentype"
OSF_DISABLE_GUARD="/data/adb/service.d/oppo-serif-font-guard.sh"

# Default feature toggles (both enabled by default)
BLOCK_GMS_FONTS=1
REPLACE_MONOSPACE=1

osf_init_env() {
    mkdir -p "$OSF_STATE_DIR" "$OSF_CONFIG_DIR" 2>/dev/null
    chmod 0755 "$OSF_STATE_DIR" "$OSF_CONFIG_DIR" 2>/dev/null
}

osf_load_config() {
    BLOCK_GMS_FONTS=1
    REPLACE_MONOSPACE=1
    if [ -f "$OSF_CONFIG_FILE" ]; then
        local k v
        while IFS='=' read -r k v || [ -n "$k" ]; do
            case "$k" in
                BLOCK_GMS_FONTS)
                    v="$(printf '%s' "$v" | tr -d ' \r\n')"
                    [ "$v" = "0" ] && BLOCK_GMS_FONTS=0 || BLOCK_GMS_FONTS=1
                    ;;
                REPLACE_MONOSPACE)
                    v="$(printf '%s' "$v" | tr -d ' \r\n')"
                    [ "$v" = "0" ] && REPLACE_MONOSPACE=0 || REPLACE_MONOSPACE=1
                    ;;
            esac
        done < "$OSF_CONFIG_FILE"
    else
        osf_save_config
    fi
}

osf_save_config() {
    mkdir -p "$OSF_CONFIG_DIR" 2>/dev/null
    {
        printf 'BLOCK_GMS_FONTS=%s\n' "$BLOCK_GMS_FONTS"
        printf 'REPLACE_MONOSPACE=%s\n' "$REPLACE_MONOSPACE"
    } > "$OSF_CONFIG_FILE.tmp" 2>/dev/null && mv -f "$OSF_CONFIG_FILE.tmp" "$OSF_CONFIG_FILE" 2>/dev/null
    chmod 0644 "$OSF_CONFIG_FILE" 2>/dev/null
}

osf_log() {
    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo 'boot')"
    echo "[$ts] $*" >> "$OSF_LOG" 2>/dev/null
    echo "<6>oppo-serif-font: $*" > /dev/kmsg 2>/dev/null || true
}

osf_trim_log() {
    if [ -f "$OSF_LOG" ]; then
        local sz
        sz="$(wc -c < "$OSF_LOG" 2>/dev/null | tr -d ' \r\n')"
        if [ -n "$sz" ] && [ "$sz" -gt 65536 ] 2>/dev/null; then
            tail -n 100 "$OSF_LOG" > "$OSF_LOG.tmp" 2>/dev/null && mv -f "$OSF_LOG.tmp" "$OSF_LOG" 2>/dev/null
        fi
    fi
}

osf_set_desc() {
    local new_desc="$1"
    local prop="$MODDIR/module.prop"
    [ -f "$prop" ] || return 0
    local tmp="$prop.tmp"
    {
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                description=*)
                    printf 'description=%s\n' "$new_desc"
                    ;;
                *)
                    printf '%s\n' "$line"
                    ;;
            esac
        done < "$prop"
    } > "$tmp" 2>/dev/null && mv -f "$tmp" "$prop" 2>/dev/null
    chmod 0644 "$prop" 2>/dev/null
}

osf_set_status() {
    # $1: ok | incompat | fused
    local mode="$1"
    printf '%s\n' "$mode" > "$OSF_STATE_DIR/status_mode" 2>/dev/null
    case "$mode" in
        ok)
            osf_set_desc "$DESC_OK"
            ;;
        incompat)
            osf_set_desc "$DESC_INCOMPAT"
            ;;
        fused)
            osf_set_desc "$DESC_FUSED"
            ;;
    esac
}

osf_sync_desc_from_status() {
    local mode=""
    [ -f "$OSF_STATE_DIR/status_mode" ] && mode="$(cat "$OSF_STATE_DIR/status_mode" 2>/dev/null)"
    case "$mode" in
        ok|incompat|fused)
            osf_set_status "$mode"
            ;;
        *)
            if [ -f "$MODDIR/skip_mount" ]; then
                osf_set_status "incompat"
            else
                osf_set_status "ok"
            fi
            ;;
    esac
}

osf_get_fingerprint() {
    local fp
    fp="$(getprop ro.build.fingerprint 2>/dev/null)"
    if [ -z "$fp" ]; then
        fp="$(getprop ro.mi.os.version.incremental 2>/dev/null)_$(getprop ro.build.version.incremental 2>/dev/null)"
    fi
    printf '%s' "$fp"
}

osf_get_os_display() {
    local ver
    ver="$(getprop ro.mi.os.version.incremental 2>/dev/null)"
    [ -z "$ver" ] && ver="$(getprop ro.build.display.id 2>/dev/null)"
    printf '%s' "$ver"
}

osf_get_boot_id() {
    local bid
    bid="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
    [ -z "$bid" ] && bid="fallback-$(date +%s 2>/dev/null)"
    printf '%s' "$bid"
}

osf_check_ttf_valid() {
    local file="$1"
    local min_bytes="$2"
    [ -f "$file" ] || return 1
    local sz
    sz="$(wc -c < "$file" 2>/dev/null | tr -d ' \r\n')"
    [ -n "$sz" ] && [ "$sz" -ge "$min_bytes" ] 2>/dev/null || return 1

    if command -v od >/dev/null 2>&1; then
        local magic
        magic="$(dd if="$file" bs=4 count=1 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \t\r\n')"
        case "$magic" in
            00010000|4f54544f|74727565)
                return 0
                ;;
            *)
                return 1
                ;;
        esac
    fi
    return 0
}

osf_resolve_real_font() {
    local name="$1"
    local cand real
    for cand in "/system/fonts/$name" "/product/fonts/$name" "/system_ext/fonts/$name"; do
        if [ -e "$cand" ] || [ -L "$cand" ]; then
            real="$(readlink -f "$cand" 2>/dev/null)"
            if [ -n "$real" ] && [ -f "$real" ] && [ -s "$real" ]; then
                printf '%s' "$real"
                return 0
            fi
        fi
    done
    return 1
}

osf_find_active_xml() {
    local cand real
    for cand in \
        "/system/etc/font_fallback.xml" \
        "/system_ext/etc/hyper_font_fallback.xml" \
        "/system_ext/etc/miui_font_fallback.xml" \
        "/system/etc/fonts.xml" \
        "/system_ext/etc/hyper_fonts.xml" \
        "/system_ext/etc/miui_fonts.xml"; do
        if [ -e "$cand" ] || [ -L "$cand" ]; then
            real="$(readlink -f "$cand" 2>/dev/null)"
            if [ -n "$real" ] && [ -f "$real" ] && [ -s "$real" ]; then
                printf '%s' "$real"
                return 0
            fi
        fi
    done
    return 1
}

osf_get_metamodule_name() {
    if [ -L "/data/adb/metamodule" ]; then
        basename "$(readlink -f /data/adb/metamodule 2>/dev/null)" 2>/dev/null
    else
        printf 'none'
    fi
}

osf_detect_layout_mode() {
    # NoMount expects partition dirs at module root (e.g. $MODDIR/product/fonts/...)
    # Magisk and overlay-based metamodules (meta-overlayfs, mountify, hybrid_mount) expect $MODDIR/system/product/...
    if [ "$(osf_get_metamodule_name)" = "nomount" ]; then
        printf 'root_partition'
    else
        printf 'system_mirror'
    fi
}

osf_target_rel_path() {
    local real_path="$1"
    local mode="$2"
    case "$real_path" in
        /system/*)
            printf '%s' "${real_path#/}"
            ;;
        /product/*|/system_ext/*|/vendor/*|/odm/*|/mi_ext/*)
            if [ "$mode" = "root_partition" ]; then
                printf '%s' "${real_path#/}"
            else
                printf 'system%s' "$real_path"
            fi
            ;;
        *)
            return 1
            ;;
    esac
}

osf_clear_mount_tree() {
    rm -rf \
        "$MODDIR/system" \
        "$MODDIR/product" \
        "$MODDIR/system_ext" \
        "$MODDIR/vendor" \
        "$MODDIR/odm" \
        "$MODDIR/mi_ext" 2>/dev/null
}

osf_enter_incompatible() {
    local reason="$1"
    osf_log "INCOMPATIBLE: $reason"
    printf '%s\n' "$reason" > "$OSF_STATE_DIR/incompat_reason" 2>/dev/null
    rm -f "$OSF_STATE_DIR/last_fuse.info" "$OSF_STATE_DIR/boot_pending" 2>/dev/null
    touch "$MODDIR/skip_mount" 2>/dev/null
    osf_clear_mount_tree
    osf_restore_gms_google_sans
    osf_set_status "incompat"
}

osf_enter_fused_skip() {
    local prev_bid="$1"
    local prev_fp="$2"
    local prev_ts="$3"
    local now_ts
    now_ts="$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo 'unknown')"
    osf_log "BOOTLOOP GUARD FUSED (one-shot skip): prev_boot=$prev_bid prev_time=$prev_ts fp=$prev_fp"
    {
        printf 'FUSE_TIME=%s\n' "$now_ts"
        printf 'PREV_BOOT_TIME=%s\n' "$prev_ts"
        printf 'PREV_BOOT_ID=%s\n' "$prev_bid"
        printf 'FINGERPRINT=%s\n' "$prev_fp"
    } > "$OSF_STATE_DIR/last_fuse.info" 2>/dev/null
    # Clear boot_pending immediately so the NEXT reboot will automatically retry mounting cleanly
    rm -f "$OSF_STATE_DIR/boot_pending" "$OSF_STATE_DIR/incompat_reason" 2>/dev/null
    touch "$MODDIR/skip_mount" 2>/dev/null
    osf_clear_mount_tree
    osf_restore_gms_google_sans
    osf_set_status "fused"
}

osf_check_system_compat() {
    OSF_FAIL_REASON=""
    OSF_REAL_SC=""
    OSF_REAL_LATIN=""
    OSF_REAL_TC=""
    OSF_REAL_MONO=""
    OSF_ACTIVE_XML=""

    # 1. Verify bundled font assets
    if ! osf_check_ttf_valid "$MODDIR/assets/MiSansVF.ttf" 1000000; then
        OSF_FAIL_REASON="模块内置主字体 assets/MiSansVF.ttf 缺失或已损坏"
        return 1
    fi
    if ! osf_check_ttf_valid "$MODDIR/assets/MiSansLatinVF.ttf" 100000; then
        OSF_FAIL_REASON="模块内置拉丁字体 assets/MiSansLatinVF.ttf 缺失或已损坏"
        return 1
    fi

    # 2. Verify Xiaomi HyperOS / MIUI environment
    local mi_os miui_ver mi_font_prop
    mi_os="$(getprop ro.mi.os.version.name 2>/dev/null)"
    miui_ver="$(getprop ro.miui.ui.version.name 2>/dev/null)"
    mi_font_prop="$(getprop ro.miui.ui.font.mi_font_path 2>/dev/null)"
    if [ -z "$mi_os" ] && [ -z "$miui_ver" ] && [ -z "$mi_font_prop" ]; then
        OSF_FAIL_REASON="未检测到小米 HyperOS / MIUI 系统环境"
        return 1
    fi

    # 3. Resolve real MiSansVF.ttf path (mandatory)
    OSF_REAL_SC="$(osf_resolve_real_font MiSansVF.ttf)"
    if [ -z "$OSF_REAL_SC" ]; then
        OSF_FAIL_REASON="系统分区中未找到 MiSansVF.ttf（系统可能已更换字体架构）"
        return 1
    fi

    # Resolve optional companion fonts
    OSF_REAL_LATIN="$(osf_resolve_real_font MiSansLatinVF.ttf)"
    OSF_REAL_TC="$(osf_resolve_real_font MiSansTCVF.ttf)"
    OSF_REAL_MONO="$(osf_resolve_real_font DroidSansMono.ttf)"
    # Keep DroidSans.ttf literal path (do NOT readlink to Roboto-Regular.ttf so Roboto italics/condensed stay intact)
    OSF_LITERAL_DROIDSANS=""
    if [ -e "/system/fonts/DroidSans.ttf" ] || [ -L "/system/fonts/DroidSans.ttf" ]; then
        OSF_LITERAL_DROIDSANS="/system/fonts/DroidSans.ttf"
    fi

    # Ensure target partition path is mountable
    local mode
    mode="$(osf_detect_layout_mode)"
    if ! osf_target_rel_path "$OSF_REAL_SC" "$mode" >/dev/null 2>&1; then
        OSF_FAIL_REASON="目标字体所在分区不受支持: $OSF_REAL_SC"
        return 1
    fi

    # 4. Verify active system font XML references MiSansVF.ttf
    OSF_ACTIVE_XML="$(osf_find_active_xml)"
    if [ -z "$OSF_ACTIVE_XML" ]; then
        OSF_FAIL_REASON="未找到可读的系统字体配置 XML（font_fallback.xml / fonts.xml）"
        return 1
    fi
    if ! grep -q "MiSansVF\.ttf" "$OSF_ACTIVE_XML" 2>/dev/null; then
        OSF_FAIL_REASON="当前生效字体配置 ($OSF_ACTIVE_XML) 未引用 MiSansVF.ttf"
        return 1
    fi

    return 0
}

osf_link_font() {
    local src="$1"
    local real_target="$2"
    local mode="$3"
    local rel dst dst_dir

    rel="$(osf_target_rel_path "$real_target" "$mode")" || return 1
    dst="$MODDIR/$rel"
    dst_dir="${dst%/*}"

    mkdir -p "$dst_dir" || return 1
    chmod 0755 "$dst_dir" 2>/dev/null
    chown 0:0 "$dst_dir" 2>/dev/null

    rm -f "$dst" 2>/dev/null
    if ! ln "$src" "$dst" 2>/dev/null; then
        cp -f "$src" "$dst" || return 1
    fi
    chmod 0644 "$dst" 2>/dev/null
    chown 0:0 "$dst" 2>/dev/null
    chcon u:object_r:system_file:s0 "$dst" 2>/dev/null || true
    return 0
}

osf_build_mount_tree() {
    local mode
    osf_load_config
    mode="$(osf_detect_layout_mode)"

    chmod 0644 "$MODDIR/assets/MiSansVF.ttf" "$MODDIR/assets/MiSansLatinVF.ttf" 2>/dev/null
    chown 0:0 "$MODDIR/assets/MiSansVF.ttf" "$MODDIR/assets/MiSansLatinVF.ttf" 2>/dev/null
    chcon u:object_r:system_file:s0 "$MODDIR/assets/MiSansVF.ttf" "$MODDIR/assets/MiSansLatinVF.ttf" 2>/dev/null || true

    osf_clear_mount_tree

    # 1. Primary CJK + Global VF (MiSansVF.ttf)
    osf_link_font "$MODDIR/assets/MiSansVF.ttf" "$OSF_REAL_SC" "$mode" || return 1

    # 2. Latin / Digits / Symbols VF (MiSansLatinVF.ttf)
    if [ -n "$OSF_REAL_LATIN" ]; then
        osf_link_font "$MODDIR/assets/MiSansLatinVF.ttf" "$OSF_REAL_LATIN" "$mode" || return 1
    fi

    # 3. Traditional Chinese VF (MiSansTCVF.ttf -> hardlink to full OPPO Serif VF, zero extra disk space)
    if [ -n "$OSF_REAL_TC" ]; then
        osf_link_font "$MODDIR/assets/MiSansVF.ttf" "$OSF_REAL_TC" "$mode" || return 1
    fi

    # 4. Legacy DroidSans.ttf alignment with ColorOS (hardlink directly at /system/fonts/DroidSans.ttf without touching Roboto-Regular.ttf)
    if [ -n "$OSF_LITERAL_DROIDSANS" ]; then
        osf_link_font "$MODDIR/assets/MiSansVF.ttf" "$OSF_LITERAL_DROIDSANS" "$mode" || return 1
    fi

    # 5. Optional Monospace override (DroidSansMono.ttf -> hardlink to full OPPO Serif VF covering both Latin & CJK)
    if [ "$REPLACE_MONOSPACE" = "1" ] && [ -n "$OSF_REAL_MONO" ]; then
        osf_link_font "$MODDIR/assets/MiSansVF.ttf" "$OSF_REAL_MONO" "$mode" || return 1
    fi

    local top
    for top in system product system_ext vendor odm mi_ext; do
        if [ -d "$MODDIR/$top" ]; then
            find "$MODDIR/$top" -type d -exec chmod 0755 {} + -exec chown 0:0 {} + -exec chcon u:object_r:system_file:s0 {} + 2>/dev/null || true
        fi
    done

    printf '%s|%s|%s|%s|%s|%s|%s\n' "$mode" "$OSF_REAL_SC" "$OSF_REAL_LATIN" "$OSF_REAL_TC" "$OSF_LITERAL_DROIDSANS" "$REPLACE_MONOSPACE" "$OSF_REAL_MONO" > "$OSF_STATE_DIR/layout_sig" 2>/dev/null
    return 0
}

osf_is_third_party_theme_font_active() {
    local is_def="" web_link="" cur_id=""
    local sp_file="/data/user_de/0/com.android.settings/shared_prefs/LOCAL_FONT_SP.xml"

    if [ -d "/data/system/theme/fonts" ] && [ -e "/data/system/theme/fonts/Roboto-Regular.ttf" ]; then
        return 0
    fi
    if [ -L "/data/system/fonts/theme_webview/Roboto-Regular.ttf" ]; then
        web_link="$(readlink /data/system/fonts/theme_webview/Roboto-Regular.ttf 2>/dev/null)"
        case "$web_link" in
            /data/system/theme/*) return 0 ;;
        esac
    fi
    if command -v settings >/dev/null 2>&1; then
        is_def="$(settings get global is_default_font 2>/dev/null | tr -d ' \r\n')"
        if [ -n "$is_def" ] && [ "$is_def" != "1" ] && [ "$is_def" != "null" ]; then
            return 0
        fi
    fi
    if [ -f "$sp_file" ]; then
        cur_id="$(sed -n 's/.*name="current_font_id">\([^<]*\)<.*/\1/p' "$sp_file" 2>/dev/null | head -n 1 | tr -d ' \r\n')"
        if [ -n "$cur_id" ] && [ "$cur_id" != "10" ]; then
            return 0
        fi
    fi
    return 1
}

osf_switch_to_default_misans() {
    # Replicates HyperOS 4's complete state transition when switching back to default MiSans
    if [ -d "/data/system/theme/fonts" ]; then
        rm -rf "/data/system/theme/fonts" 2>/dev/null
    fi

    if [ -d "/data/system/fonts/theme_webview" ]; then
        local owner_spec=""
        owner_spec="$(stat -c '%u:%g' /data/system/fonts 2>/dev/null)"
        rm -f "/data/system/fonts/theme_webview/Roboto-Regular.ttf" 2>/dev/null
        ln -sf "/system/fonts/MiSansVF.ttf" "/data/system/fonts/theme_webview/Roboto-Regular.ttf" 2>/dev/null
        if [ -n "$owner_spec" ]; then
            chown -h "$owner_spec" "/data/system/fonts/theme_webview/Roboto-Regular.ttf" 2>/dev/null || true
        else
            chown -h system_theme:system_theme "/data/system/fonts/theme_webview/Roboto-Regular.ttf" 2>/dev/null || true
        fi
        chcon -h u:object_r:theme_data_file:s0 "/data/system/fonts/theme_webview/Roboto-Regular.ttf" 2>/dev/null || true
    fi

    if command -v settings >/dev/null 2>&1; then
        settings put global is_default_font 1 2>/dev/null || true
    fi

    local sp_file="/data/user_de/0/com.android.settings/shared_prefs/LOCAL_FONT_SP.xml"
    if [ -f "$sp_file" ]; then
        command -v am >/dev/null 2>&1 && am force-stop com.android.settings 2>/dev/null || true
        local sp_owner sp_ctx
        sp_owner="$(stat -c '%u:%g' "$sp_file" 2>/dev/null)"
        sp_ctx="$(ls -Z "$sp_file" 2>/dev/null | awk '{print $1}')"
        sed 's|\(name="current_font_id">\)[^<]*\(</string>\)|\110\2|g' "$sp_file" > "$sp_file.tmp" 2>/dev/null \
            && mv -f "$sp_file.tmp" "$sp_file" 2>/dev/null
        chmod 0660 "$sp_file" 2>/dev/null
        [ -n "$sp_owner" ] && chown "$sp_owner" "$sp_file" 2>/dev/null || chown system:system "$sp_file" 2>/dev/null || true
        case "$sp_ctx" in
            u:object_r:*) chcon "$sp_ctx" "$sp_file" 2>/dev/null || true ;;
            *) chcon u:object_r:system_app_data_file:s0 "$sp_file" 2>/dev/null || true ;;
        esac
    fi

    local rt_file="/data/system/theme/.runtime/runtime_data.properties"
    if [ -f "$rt_file" ]; then
        local rt_owner rt_ctx now_ms
        rt_owner="$(stat -c '%u:%g' "$rt_file" 2>/dev/null)"
        rt_ctx="$(ls -Z "$rt_file" 2>/dev/null | awk '{print $1}')"
        now_ms="$(date +%s 2>/dev/null)000"
        {
            grep -vE '^theme_runtime_[a-z_]+-fonts=' "$rt_file" 2>/dev/null || true
            printf 'theme_runtime_local_id-fonts=10\n'
            printf 'theme_runtime_update_time-fonts=%s\n' "$now_ms"
            printf 'theme_runtime_name-fonts=\\u9ED8\\u8BA4\n'
            printf 'theme_runtime_meta_path-fonts=/system/media/theme/.data/meta/fonts/default.mrm\n'
            printf 'theme_runtime_hash-fonts=0\n'
            printf 'theme_runtime_online_id-fonts=0\n'
            printf 'theme_runtime_rights_path-fonts=/data/system/theme/rights/default.mra\n'
        } > "$rt_file.tmp" 2>/dev/null && mv -f "$rt_file.tmp" "$rt_file" 2>/dev/null
        chmod 0600 "$rt_file" 2>/dev/null
        [ -n "$rt_owner" ] && chown "$rt_owner" "$rt_file" 2>/dev/null || chown system_theme:system_theme "$rt_file" 2>/dev/null || true
        case "$rt_ctx" in
            u:object_r:*) chcon "$rt_ctx" "$rt_file" 2>/dev/null || true ;;
            *) chcon u:object_r:theme_data_file:s0 "$rt_file" 2>/dev/null || true ;;
        esac
    fi
}

osf_chattr() {
    if command -v chattr >/dev/null 2>&1; then
        chattr "$@" 2>/dev/null
    elif [ -x "/data/adb/ksu/bin/busybox" ]; then
        /data/adb/ksu/bin/busybox chattr "$@" 2>/dev/null
    elif [ -x "/data/adb/magisk/busybox" ]; then
        /data/adb/magisk/busybox chattr "$@" 2>/dev/null
    else
        return 1
    fi
}

osf_count_gms_google_sans() {
    OSF_GMS_TOTAL_COUNT=0
    OSF_GMS_LOCKED_COUNT=0
    [ -d "$OSF_GMS_FONT_DIR" ] || return 0
    local f base owner perm
    for f in "$OSF_GMS_FONT_DIR"/Google_Sans*.ttf; do
        [ -f "$f" ] || continue
        base="${f##*/}"
        case "$base" in
            Google_Sans_Code*) continue ;;
        esac
        OSF_GMS_TOTAL_COUNT=$((OSF_GMS_TOTAL_COUNT + 1))
        owner="$(stat -c '%u:%g' "$f" 2>/dev/null)"
        perm="$(stat -c '%a' "$f" 2>/dev/null)"
        if [ "$owner" = "0:0" ] && [ "$perm" = "0" ]; then
            OSF_GMS_LOCKED_COUNT=$((OSF_GMS_LOCKED_COUNT + 1))
        fi
    done
    return 0
}

osf_block_gms_google_sans() {
    # Block GMS-downloaded Google Sans UI fonts so Google apps (e.g. Gemini) fall back to system OPPO Serif.
    # Preserves Google_Sans_Code (monospace code blocks) and Noto_COLR_Emoji_Compat (emoji).
    OSF_GMS_BLOCKED_COUNT=0
    OSF_GMS_NEWLY_BLOCKED=0
    [ -d "$OSF_GMS_FONT_DIR" ] || return 0

    local f base owner perm
    for f in "$OSF_GMS_FONT_DIR"/Google_Sans*.ttf; do
        [ -f "$f" ] || continue
        base="${f##*/}"
        case "$base" in
            Google_Sans_Code*) continue ;;
        esac

        owner="$(stat -c '%u:%g' "$f" 2>/dev/null)"
        perm="$(stat -c '%a' "$f" 2>/dev/null)"
        if [ "$owner" != "0:0" ] || [ "$perm" != "0" ]; then
            osf_chattr -i "$f" || true
            chown 0:0 "$f" 2>/dev/null || true
            chmod 000 "$f" 2>/dev/null || true
            osf_chattr +i "$f" || true
            OSF_GMS_NEWLY_BLOCKED=$((OSF_GMS_NEWLY_BLOCKED + 1))
        else
            osf_chattr +i "$f" || true
        fi
        OSF_GMS_BLOCKED_COUNT=$((OSF_GMS_BLOCKED_COUNT + 1))
    done
    return 0
}

osf_restore_gms_google_sans() {
    # Losslessly restore GMS Google Sans files to original GMS ownership, 0600 perms, and SELinux context.
    OSF_GMS_RESTORED_COUNT=0
    [ -d "$OSF_GMS_FONT_DIR" ] || return 0

    local dir_owner dir_ctx f base
    dir_owner="$(stat -c '%u:%g' "$OSF_GMS_FONT_DIR" 2>/dev/null)"
    dir_ctx="$(ls -dZ "$OSF_GMS_FONT_DIR" 2>/dev/null | awk '{print $1}')"

    for f in "$OSF_GMS_FONT_DIR"/Google_Sans*.ttf; do
        [ -f "$f" ] || continue
        base="${f##*/}"
        case "$base" in
            Google_Sans_Code*) continue ;;
        esac

        osf_chattr -i "$f" || true
        chmod 0600 "$f" 2>/dev/null || true
        [ -n "$dir_owner" ] && chown "$dir_owner" "$f" 2>/dev/null || true
        case "$dir_ctx" in
            u:object_r:*) chcon "$dir_ctx" "$f" 2>/dev/null || true ;;
        esac
        OSF_GMS_RESTORED_COUNT=$((OSF_GMS_RESTORED_COUNT + 1))
    done
    return 0
}

osf_install_disable_guard() {
    # Install a tiny service.d hook so disabling (not uninstalling) this module also auto-restores GMS fonts on reboot.
    mkdir -p "/data/adb/service.d" 2>/dev/null || return 0
    cat > "$OSF_DISABLE_GUARD.tmp" <<'EOF'
#!/system/bin/sh
# Auto-restore guard for oppo-serif-font when module is disabled or removed.
MODDIR="/data/adb/modules/oppo-serif-font"
GMS_DIR="/data/data/com.google.android.gms/files/fonts/opentype"

if [ -d "$MODDIR" ] && [ ! -f "$MODDIR/disable" ] && [ ! -f "$MODDIR/remove" ]; then
    exit 0
fi

if [ -d "$GMS_DIR" ]; then
    CHATTR=""
    if command -v chattr >/dev/null 2>&1; then
        CHATTR="chattr"
    elif [ -x "/data/adb/ksu/bin/busybox" ]; then
        CHATTR="/data/adb/ksu/bin/busybox chattr"
    elif [ -x "/data/adb/magisk/busybox" ]; then
        CHATTR="/data/adb/magisk/busybox chattr"
    fi
    DIR_OWNER="$(stat -c '%u:%g' "$GMS_DIR" 2>/dev/null)"
    DIR_CTX="$(ls -dZ "$GMS_DIR" 2>/dev/null | awk '{print $1}')"
    for f in "$GMS_DIR"/Google_Sans*.ttf; do
        [ -f "$f" ] || continue
        case "${f##*/}" in
            Google_Sans_Code*) continue ;;
        esac
        OWNER="$(stat -c '%u:%g' "$f" 2>/dev/null)"
        PERM="$(stat -c '%a' "$f" 2>/dev/null)"
        if [ "$OWNER" = "0:0" ] || [ "$PERM" = "0" ]; then
            [ -n "$CHATTR" ] && $CHATTR -i "$f" 2>/dev/null || true
            chmod 0600 "$f" 2>/dev/null || true
            [ -n "$DIR_OWNER" ] && chown "$DIR_OWNER" "$f" 2>/dev/null || true
            case "$DIR_CTX" in
                u:object_r:*) chcon "$DIR_CTX" "$f" 2>/dev/null || true ;;
            esac
        fi
    done
fi

if [ ! -d "$MODDIR" ]; then
    rm -f "$0" 2>/dev/null
fi
exit 0
EOF
    mv -f "$OSF_DISABLE_GUARD.tmp" "$OSF_DISABLE_GUARD" 2>/dev/null
    chmod 0755 "$OSF_DISABLE_GUARD" 2>/dev/null
    chown 0:0 "$OSF_DISABLE_GUARD" 2>/dev/null
}

osf_remove_disable_guard() {
    rm -f "$OSF_DISABLE_GUARD" 2>/dev/null
}
