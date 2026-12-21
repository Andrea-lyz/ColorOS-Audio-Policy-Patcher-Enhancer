#!/system/bin/sh
# shellcheck shell=sh
# Direct playback from 88.2 kHz up. Independent of the XML policies: neither side stops the other.
# Two system libraries gate direct output at 96 kHz; patched copies are delivered through NoMount.
# File offsets, original instructions and reasons are in README.md ("88.2 kHz 直通").
# audioserver maps both libraries at start, so they can only be delivered before it runs.
DIRECT_EXT=/system_ext/lib64/libaudiopolicyextimpl.so
DIRECT_APM=/system/lib64/libaudiopolicymanagerdefault.so
# PJZ110 ColorOS 17.0.2.300: stock file and patched result
DIRECT_EXT_STOCK=a7fb4dbdbb173668d2962ddc2b9223441e164aeafd0a89dc670c17d61f15c2d0
DIRECT_EXT_OUT=b1297128187a15cd361a3e5b859d4b0e6cede362b99f3d844facc2c8e38c1352
DIRECT_APM_STOCK=dd5f4c206c9a4f128485ea2178214791b9fe5ad73d4620e9bd725a80a54023f8
DIRECT_APM_OUT=1f7cbca8f48dc7ea6a6e505517938256af7edf1344c8cabbf76e3483a715f33f
DIRECT_LABEL=u:object_r:system_lib_file:s0

# Host tests override these three.
direct_audio_pid() { pidof audioserver 2>/dev/null | awk '{print $1}'; }
direct_set_label() { chown 0:0 "$1" && /system/bin/chcon "$DIRECT_LABEL" "$1"; }
direct_label_ok() { [ "$(/system/bin/stat -c %C "$1" 2>/dev/null)" = "$DIRECT_LABEL" ]; }

direct_setting() {
    direct_value=$(sed -n 's/^DIRECT_88K=\([01]\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    printf '%s\n' "${direct_value:-1}"
}

direct_copy_path() { printf '%s/direct/%s\n' "$MODDIR" "${1##*/}"; }

direct_visible() {
    [ "$(policy_hash "$1$DIRECT_EXT")" = "$DIRECT_EXT_OUT" ] &&
        [ "$(policy_hash "$1$DIRECT_APM")" = "$DIRECT_APM_OUT" ]
}

# Whether both libraries are the supported build, already patched or not.
direct_supported() (
    ext=$(policy_hash "$DIRECT_EXT")
    apm=$(policy_hash "$DIRECT_APM")
    [ "$ext" = "$DIRECT_EXT_STOCK" ] || [ "$ext" = "$DIRECT_EXT_OUT" ] || return 1
    [ "$apm" = "$DIRECT_APM_STOCK" ] || [ "$apm" = "$DIRECT_APM_OUT" ]
)

direct_ours() {
    policy_nomount_matches "$DIRECT_EXT" "$(direct_copy_path "$DIRECT_EXT")" &&
        policy_nomount_matches "$DIRECT_APM" "$(direct_copy_path "$DIRECT_APM")"
}

# Only rules that point at our own copies; never another module's.
direct_remove() (
    for target in "$DIRECT_EXT" "$DIRECT_APM"; do
        if policy_nomount_matches "$target" "$(direct_copy_path "$target")"; then
            "$POLICY_NOMOUNT_MODULE/bin/nm" rule del "$target" >> "$LOG" 2>&1
        fi
    done
)

# direct_put file offset count octal-bytes
direct_put() { printf "$4" | dd of="$1" bs=1 seek="$2" count="$3" conv=notrunc 2>/dev/null; }

direct_patch_ext() {
    # 0x4c9a4: cmp w8,#0x176 -> #0x157
    direct_put "$1" 313764 4 '\037\135\005\161'
}

direct_patch_apm() {
    # 0x4f310: cmp w8,#0x177 -> #0x158
    direct_put "$1" 324368 4 '\037\141\005\161' &&
    # 0x4f2b0: b.ne -> b 0x4f418
    direct_put "$1" 324272 4 '\132\000\000\024' &&
    # 0x4f538: ldr w8,[x23,#0x1ec]; ldr w9,[sp,#0x44]; cmp w9,w8; b.ne 0x4f444; b 0x4f590
    direct_put "$1" 324920 20 '\350\356\101\271\351\107\100\271\077\001\010\153\001\370\377\124\022\000\000\024'
}

# direct_build target expected-hash patch-function
direct_build() (
    copy=$(direct_copy_path "$1")
    if [ "$(policy_hash "$copy")" != "$2" ]; then
        tmp="$copy.tmp.$$"
        trap 'rm -f "$tmp"' 0
        mkdir -p "$MODDIR/direct" && cp "${DIRECT_ROOT:-}$1" "$tmp" && "$3" "$tmp" || return 1
        [ "$(policy_hash "$tmp")" = "$2" ] && mv -f "$tmp" "$copy" || return 1
    fi
    chmod 0644 "$copy" && direct_set_label "$copy"
)

# The record belongs to one boot, so a stale one is never reported as current.
direct_record() {
    printf '%s|%s\n' "$direct_boot" "$1" > "$MODDIR/.policy_state/direct"
    policy_log "Direct 88.2 kHz: $1${2:+ ($2)}"
}

direct_apply() (
    direct_boot=$1
    try="$MODDIR/.policy_state/direct.try"
    if [ "$(direct_setting)" = 0 ]; then
        rm -f "$try"
        direct_record off
        return 0
    fi
    # Dolby module 1.5.6 and older deliver the same two files earlier in the boot.
    if direct_visible ''; then
        if direct_ours; then direct_record active; else direct_record external; fi
        return 0
    fi
    if [ -n "$(direct_audio_pid)" ]; then direct_record late 'audioserver already running'; return 1; fi
    tries=$(cat "$try" 2>/dev/null)
    case "$tries" in ''|*[!0-9]*) tries=0 ;; esac
    if [ "$tries" -ge 2 ]; then direct_record blocked "$tries boots did not finish"; return 1; fi
    for target in "$DIRECT_EXT" "$DIRECT_APM"; do
        policy_is_mounted "$target"
        mounted=$?
        policy_nomount_active "$target"
        redirected=$?
        if [ "$mounted" -ne 1 ] || [ "$redirected" -ne 1 ]; then
            direct_record conflict "mounted=$mounted rule=$redirected $target"
            return 1
        fi
    done
    if [ "$(policy_hash "$DIRECT_EXT")" != "$DIRECT_EXT_STOCK" ] ||
        [ "$(policy_hash "$DIRECT_APM")" != "$DIRECT_APM_STOCK" ]; then
        direct_record unsupported 'system libraries differ from the supported build'
        return 1
    fi
    if ! direct_build "$DIRECT_EXT" "$DIRECT_EXT_OUT" direct_patch_ext ||
        ! direct_build "$DIRECT_APM" "$DIRECT_APM_OUT" direct_patch_apm; then
        direct_record failed 'could not prepare the patched copies'
        return 1
    fi
    # Without this counter on disk a boot failure could repeat forever.
    if ! printf '%s\n' "$((tries + 1))" > "$try" || ! sync; then
        direct_record failed 'could not write the boot counter'
        return 1
    fi
    for target in "$DIRECT_EXT" "$DIRECT_APM"; do
        "$POLICY_NOMOUNT_MODULE/bin/nm" rule add "$target" "$(direct_copy_path "$target")" >> "$LOG" 2>&1 || break
    done
    if direct_ours && direct_visible '' && direct_label_ok "$DIRECT_EXT" && direct_label_ok "$DIRECT_APM"; then
        direct_record active
    else
        direct_remove
        rm -f "$try"
        direct_record failed 'NoMount rule or content verification failed'
        return 1
    fi
)

# Late stage: clear the counter once the boot finished with a steady audioserver.
# If audioserver keeps dying, withdraw our rules so its next start uses the stock files.
direct_confirm() (
    direct_boot=$1
    try="$MODDIR/.policy_state/direct.try"
    [ -f "$try" ] && [ "$(cat "$MODDIR/.policy_state/direct" 2>/dev/null)" = "$direct_boot|active" ] || return 0
    waited=0
    while [ "$(getprop sys.boot_completed)" != 1 ]; do
        [ "$waited" -lt 150 ] || return 1
        waited=$((waited + 1))
        sleep 2
    done
    last=$(direct_audio_pid)
    changes=0
    checks=0
    while [ "$checks" -lt 20 ]; do
        sleep 2
        now=$(direct_audio_pid)
        [ "$now" = "$last" ] || changes=$((changes + 1))
        last=$now
        checks=$((checks + 1))
    done
    if [ "$changes" -ge 3 ] || [ -z "$last" ]; then
        direct_remove
        printf '2\n' > "$try"
        direct_record blocked "audioserver unstable, changes=$changes"
        return 1
    fi
    rm -f "$try"
    policy_log "Direct 88.2 kHz: boot confirmed, audioserver pid=$last"
)

# User-visible text for module.prop
direct_status() (
    case "$(cat "$MODDIR/.policy_state/direct" 2>/dev/null)" in
        "$1|off")
            if direct_visible ''; then printf '%s\n' '88.2k直通由旧版杜比模块提供'
            else printf '%s\n' '88.2k直通已关'
            fi ;;
        "$1|active"|"$1|external")
            pid=$(direct_audio_pid)
            if ! direct_visible '' || [ -z "$pid" ] || ! direct_visible "/proc/$pid/root"; then
                printf '%s\n' '88.2k直通异常，请检查模块日志'
            elif direct_ours; then printf '%s\n' '88.2k直通已生效'
            else printf '%s\n' '88.2k直通由旧版杜比模块提供'
            fi ;;
        "$1|unsupported") printf '%s\n' '88.2k直通不支持此系统版本' ;;
        "$1|conflict") printf '%s\n' '88.2k直通与其他模块冲突' ;;
        "$1|blocked") printf '%s\n' '88.2k直通因开机异常已停用，重装模块可恢复' ;;
        "$1|failed") printf '%s\n' '88.2k直通未生效，请检查模块日志' ;;
        *) printf '%s\n' '88.2k直通重启后生效' ;;
    esac
)
