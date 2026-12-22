#!/system/bin/sh
# shellcheck shell=sh
# Direct playback from 88.2 kHz up (on a USB DAC from 44.1 kHz), for the apps that ask for it or are
# listed in apps.conf, and its volume on the speaker. Independent of the XML policies: neither side stops the other.
# Two system libraries gate direct output at 96 kHz; patched copies are delivered through NoMount.
# File offsets, original instructions and reasons are in README.md ("88.2 kHz 直通").
# audioserver maps both libraries at start, so they can only be delivered before it runs.
. "$MODDIR/common/apps.sh" || return 1
DIRECT_EXT=/system_ext/lib64/libaudiopolicyextimpl.so
DIRECT_APM=/system/lib64/libaudiopolicymanagerdefault.so
# PJZ110 ColorOS 17.0.2.300: stock file and patched result
DIRECT_EXT_STOCK=a7fb4dbdbb173668d2962ddc2b9223441e164aeafd0a89dc670c17d61f15c2d0
DIRECT_EXT_OUT=b1297128187a15cd361a3e5b859d4b0e6cede362b99f3d844facc2c8e38c1352
DIRECT_APM_STOCK=dd5f4c206c9a4f128485ea2178214791b9fe5ad73d4620e9bd725a80a54023f8
DIRECT_APM_OUT=214f5cc04117b553eaff7b8e429a11f255bd57a866133910e99e870c81c2c2ff
# What Dolby module 1.5.6 delivers: the same without the added code (volume, apps)
DIRECT_APM_V156=1f7cbca8f48dc7ea6a6e505517938256af7edf1344c8cabbf76e3483a715f33f
DIRECT_LABEL=u:object_r:system_lib_file:s0

# Read by the added code each time the volume is applied: -12..12 dB on top of the automatic gain,
# anything else switches the compensation off, missing means 0.
DIRECT_VOLUME_PROP=debug.cme.direct_volume

# Host tests override these four.
direct_audio_pid() { pidof audioserver 2>/dev/null | awk '{print $1}'; }
direct_set_label() { chown 0:0 "$1" && /system/bin/chcon "$DIRECT_LABEL" "$1"; }
direct_label_ok() { [ "$(/system/bin/stat -c %C "$1" 2>/dev/null)" = "$DIRECT_LABEL" ]; }
# setprop would deadlock the boot at this stage, so write the property directly.
direct_resetprop() (
    for tool in "$(command -v resetprop)" /data/adb/ksu/bin/resetprop /data/adb/ap/bin/resetprop; do
        if [ -x "$tool" ]; then "$tool" -n "$1" "$2"; return; fi
    done
    return 1
)

direct_setting() {
    direct_value=$(sed -n 's/^DIRECT_88K=\([01]\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    printf '%s\n' "${direct_value:-1}"
}

# off or a whole number from -12 to 12
direct_volume_setting() (
    value=$(sed -n 's/^DIRECT_VOLUME=\([^[:space:]#]*\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    value=${value#+}
    case "$value" in
        off|[0-9]|-[0-9]|1[0-2]|-1[0-2]) printf '%s\n' "$value" ;;
        '') printf '0\n' ;;
        *) printf '0\n'; return 1 ;;
    esac
)

direct_volume_apply() (
    value=$(direct_volume_setting) || policy_log 'WARNING: DIRECT_VOLUME is not off or -12..12; using 0'
    if [ "$value" = off ]; then value=-100; fi
    direct_resetprop "$DIRECT_VOLUME_PROP" "$value" ||
        policy_log "WARNING: could not set $DIRECT_VOLUME_PROP=$value; direct volume stays automatic"
)

direct_copy_path() { printf '%s/direct/%s\n' "$MODDIR" "${1##*/}"; }

direct_visible() (
    [ "$(policy_hash "$1$DIRECT_EXT")" = "$DIRECT_EXT_OUT" ] || return 1
    apm=$(policy_hash "$1$DIRECT_APM")
    [ "$apm" = "$DIRECT_APM_OUT" ] || [ "$apm" = "$DIRECT_APM_V156" ]
)

# Whether both libraries are the supported build, already patched or not.
# $1: installed module, whose own patched copy may come from another version of this code.
direct_supported() (
    if [ -n "$1" ] && policy_nomount_matches "$DIRECT_EXT" "$1/direct/${DIRECT_EXT##*/}" &&
        policy_nomount_matches "$DIRECT_APM" "$1/direct/${DIRECT_APM##*/}"; then return 0; fi
    ext=$(policy_hash "$DIRECT_EXT")
    apm=$(policy_hash "$DIRECT_APM")
    [ "$ext" = "$DIRECT_EXT_STOCK" ] || [ "$ext" = "$DIRECT_EXT_OUT" ] || return 1
    [ "$apm" = "$DIRECT_APM_STOCK" ] || [ "$apm" = "$DIRECT_APM_OUT" ] || [ "$apm" = "$DIRECT_APM_V156" ]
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

# direct_put file offset count octal-bytes...
direct_put() (
    file=$1
    seek=$2
    count=$3
    shift 3
    for part in "$@"; do printf "$part"; done | dd of="$file" bs=1 seek="$seek" count="$count" conv=notrunc 2>/dev/null
)

direct_patch_ext() {
    # 0x4c9a4: cmp w8,#0x176 -> #0x157
    direct_put "$1" 313764 4 '\037\135\005\161'
}

direct_patch_apm() {
    # 0x4f310: cmp w8,#0x177 -> #0x158
    direct_put "$1" 324368 4 '\037\141\005\161' &&
    # 0x4f2b0: b.ne -> b 0x4f418
    direct_put "$1" 324272 4 '\132\000\000\024' &&
    # added code: written by tools/build_direct.py --write
    # 0x4b048: blr x9 -> bl 0xd7384 (asking for an output once the device is known)
    direct_put "$1" 307272 4 '\317\060\002\224' &&
    # 0x815c4: blr x8 -> bl 0xd7388 (the effects code looks at the request)
    direct_put "$1" 529860 4 '\161\127\001\224' &&
    # 0x4f308: ldr w8,[x22] -> bl 0xd738c (the rate check while effects are on)
    direct_put "$1" 324360 4 '\041\040\002\224' &&
    # 0x4f538: close the open direct output if it holds the player's previous song or is silent (bl 0xd7390)
    direct_put "$1" 324920 20 '\340\107\100\271\225\037\002\224\040\370\007\066\023\000\000\024\037\040\003\325' &&
    # 0xb553c: fmov s0,s8 -> bl 0xd7380 (the volume in dB on its way to the output)
    direct_put "$1" 742716 4 '\221\207\000\224' &&
    # 0xd7380: the added code, see tools/direct.S
    direct_put "$1" 881536 1140 '\330\000\000\024\004\000\000\024\157\000\000\024\205\000\000\024\212\000\000\024\252\000\100\271'\
        '\137\171\034\162\300\001\000\124\113\171\034\022\177\005\000\161\041\001\000\124\353\137\100\271'\
        '\361\003\036\252\241\000\000\224\376\003\021\252\213\000\100\271\314\037\000\030\177\001\014\153'\
        '\143\000\000\124\360\003\011\252\000\002\037\326\053\070\100\271\177\005\000\161\201\377\377\124'\
        '\053\024\100\371\155\035\100\271\277\011\000\161\014\200\240\122\244\021\114\172\014\000\210\122'\
        '\244\021\114\172\201\376\377\124\153\004\100\271\177\005\000\161\050\376\377\124\213\060\100\051'\
        '\237\015\000\161\301\375\377\124\054\035\000\030\177\001\014\153\143\375\377\124\213\054\100\071'\
        '\053\375\377\065\252\000\100\271\353\137\100\271\354\003\100\071\077\043\003\325\375\173\271\251'\
        '\375\003\000\221\340\007\001\251\342\017\002\251\344\027\003\251\346\037\004\251\351\053\005\251'\
        '\353\063\006\251\355\147\000\271\340\003\013\052\205\000\000\224\200\004\000\066\344\033\100\371'\
        '\213\000\100\271\054\032\000\030\177\001\014\153\354\047\237\032\213\011\140\012\355\147\100\271'\
        '\277\011\000\161\153\001\237\032\113\003\000\067\354\157\000\271\340\013\100\371\227\227\376\227'\
        '\300\002\000\065\353\143\100\271\342\043\100\271\143\000\000\224\345\037\100\371\352\133\100\271'\
        '\137\001\000\162\141\000\000\124\052\000\200\122\252\000\000\271\354\157\100\271\313\353\001\020'\
        '\154\001\000\271\015\000\000\224\153\353\001\020\177\001\000\271\352\133\100\271\312\000\000\067'\
        '\345\037\100\371\253\000\100\271\153\000\000\067\252\000\000\271\004\000\000\224\375\173\307\250'\
        '\277\043\003\325\300\003\137\326\077\043\003\325\375\173\276\251\240\007\101\251\242\017\102\251'\
        '\244\027\103\251\246\037\104\251\251\053\105\251\254\153\100\271\377\103\000\321\354\003\000\071'\
        '\040\001\077\326\377\103\000\221\375\173\302\250\277\043\003\325\300\003\137\326\020\350\001\020'\
        '\020\002\100\271\160\000\000\065\360\003\010\252\000\002\037\326\077\043\003\325\375\173\271\251'\
        '\375\003\000\221\300\004\100\255\302\014\101\255\304\020\300\075\311\050\100\371\340\207\000\255'\
        '\342\217\001\255\344\027\200\075\351\063\000\371\346\103\000\221\211\021\000\030\311\000\000\271'\
        '\000\001\077\326\375\173\307\250\277\043\003\325\300\003\137\326\310\002\100\271\020\345\001\020'\
        '\020\002\100\271\120\000\000\064\110\020\000\030\300\003\137\326\350\356\101\271\037\001\000\153'\
        '\200\003\000\124\351\341\001\020\012\001\200\122\013\000\200\022\054\000\200\022\055\071\301\050'\
        '\277\001\010\153\313\001\213\032\277\001\000\153\314\001\214\032\112\005\000\161\101\377\377\124'\
        '\177\001\014\153\201\000\000\124\037\001\000\153\340\247\237\032\300\003\137\326\077\043\003\325'\
        '\375\173\277\251\375\003\000\221\340\003\027\252\341\003\037\052\330\371\377\227\375\173\301\250'\
        '\277\043\003\325\000\000\000\022\000\000\000\122\300\003\137\326\040\000\200\122\300\003\137\326'\
        '\112\336\001\020\354\003\012\252\015\001\200\122\216\001\100\271\337\001\002\153\040\001\000\124'\
        '\214\041\000\221\255\005\000\161\141\377\377\124\115\101\100\271\114\115\055\213\255\005\000\021'\
        '\255\011\000\022\115\101\000\271\202\055\000\051\300\003\137\326\077\043\003\325\375\173\275\251'\
        '\375\003\000\221\352\011\000\030\013\010\312\032\140\201\012\033\351\277\000\221\077\001\000\071'\
        '\112\001\200\122\013\010\312\032\154\201\012\033\214\301\000\021\054\375\037\070\340\003\013\052'\
        '\140\377\377\065\214\011\000\020\212\001\100\371\213\141\100\370\040\071\000\321\012\000\000\371'\
        '\013\140\000\370\341\003\037\052\202\372\377\227\375\173\303\250\277\043\003\325\300\003\137\326'\
        '\077\043\003\325\000\101\040\036\250\276\100\371\010\001\100\271\037\005\000\161\341\005\000\124'\
        '\210\013\100\371\037\005\000\361\201\005\000\124\210\003\100\371\010\035\100\271\037\011\000\161'\
        '\001\005\000\124\201\005\000\034\000\041\041\036\255\004\000\124\375\173\277\251\375\003\000\221'\
        '\251\356\101\271\252\326\001\020\013\001\200\122\114\001\301\050\237\001\011\153\200\000\000\124'\
        '\153\005\000\161\201\377\377\124\006\000\000\024\313\377\377\227\200\000\010\066\000\074\010\123'\
        '\000\000\001\121\004\000\000\024\140\003\000\020\341\003\037\052\134\372\377\227\375\173\301\250'\
        '\000\101\040\036\010\060\000\021\037\141\000\161\250\001\000\124\001\320\064\036\041\070\050\036'\
        '\002\002\000\034\041\010\042\036\003\344\000\057\041\150\043\036\002\020\042\036\041\170\042\036'\
        '\002\000\042\036\041\050\042\036\000\051\041\036\000\170\043\036\277\043\003\325\300\003\137\326'\
        '\210\130\001\000\104\254\000\000\240\206\001\000\000\000\310\302\014\201\246\076\144\145\142\165'\
        '\147\056\143\155\145\056\144\151\162\145\143\164\137\166\157\154\165\155\145\000\144\145\142\165'\
        '\147\056\143\155\145\056\141\160\160\056\000\000' &&
    # Executable segment up to the end of its page, to cover the added code
    direct_put "$1" 208 16 '\000\240\012\000\000\000\000\000\000\240\012\000\000\000\000\000'
    # added code end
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
    direct_volume_apply
    apps_apply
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
            if direct_visible ''; then printf '%s\n' '直通由旧版杜比模块提供'
            else printf '%s\n' '直通已关'
            fi ;;
        "$1|active"|"$1|external")
            pid=$(direct_audio_pid)
            if ! direct_visible '' || [ -z "$pid" ] || ! direct_visible "/proc/$pid/root"; then
                printf '%s\n' '直通异常，请检查模块日志'
            elif direct_ours; then
                volume=$(getprop "$DIRECT_VOLUME_PROP")
                case "$volume" in
                    0|'') volume='，音量自动补偿' ;;
                    [1-9]|1[0-2]) volume="，音量自动补偿+${volume}dB" ;;
                    -[1-9]|-1[0-2]) volume="，音量自动补偿${volume}dB" ;;
                    *) volume='' ;;
                esac
                printf '%s\n' "直通已生效$volume"
            else printf '%s\n' '直通由旧版杜比模块提供'
            fi ;;
        "$1|unsupported") printf '%s\n' '直通不支持此系统版本' ;;
        "$1|conflict") printf '%s\n' '直通与其他模块冲突' ;;
        "$1|blocked") printf '%s\n' '直通因开机异常已停用，重装模块可恢复' ;;
        "$1|failed") printf '%s\n' '直通未生效，请检查模块日志' ;;
        *) printf '%s\n' '直通重启后生效' ;;
    esac
)
