#!/system/bin/sh
# shellcheck shell=sh
# Commands of the KernelSU web page (webroot). Prints "key=value" and "kind|field|..." lines.
MODDIR=$(cd "$(dirname "$0")/.." && pwd) || exit 1
LOG="$MODDIR/enhance.log"
umask 022
. "$MODDIR/common/policy.sh" || exit 1
. "$MODDIR/common/direct.sh" || exit 1
. "$MODDIR/common/resampler.sh" || exit 1

TIDAL=com.aspiro.tidal
# Tidal decodes to 16 bits unless its own switch "android-player-float-output" is on. A local override
# beats the value from its server; this is the DataStore file with just that entry set to true.
tidal_dir() { printf '%s\n' "${WEBUI_DATA:-/data/data}/$TIDAL/files/datastore"; }
tidal_bytes() { printf '\012\041\012\033android-player-float-output\022\002\010\001'; }
tidal_state() (
    [ -n "$(apps_id "$TIDAL")" ] || { printf 'none\n'; exit 0; }
    file="$(tidal_dir)/flagOverrides.preferences_pb"
    if [ ! -s "$file" ]; then printf 'off\n'
    elif [ "$(policy_hash "$file")" = "$(tidal_bytes | sha256sum | cut -d' ' -f1)" ]; then printf 'on\n'
    else printf 'other\n'
    fi
)
tidal_label() { chown "$(/system/bin/stat -c %u:%g "$1")" "$2" && /system/bin/chcon "$(/system/bin/stat -c %C "$1")" "$2"; }
tidal_set() (
    state=$(tidal_state)
    [ "$state" != none ] || { printf '没有安装 Tidal\n' >&2; exit 1; }
    [ "$state" != other ] || { printf 'Tidal 里已有别的开关覆盖，没有改动\n' >&2; exit 1; }
    [ "$state" != "$1" ] || exit 0
    dir=$(tidal_dir)
    [ -d "$dir" ] || { printf '请先打开一次 Tidal\n' >&2; exit 1; }
    # Stopped first, or Tidal could keep the old value in memory.
    am force-stop "$TIDAL" || exit 1
    if [ "$1" = off ]; then rm -f "$dir/flagOverrides.preferences_pb"; exit; fi
    tmp="$dir/flagOverrides.preferences_pb.cme"
    trap 'rm -f "$tmp"' 0
    tidal_bytes > "$tmp" && tidal_label "$dir" "$tmp" && chmod 0600 "$tmp" &&
        mv -f "$tmp" "$dir/flagOverrides.preferences_pb"
)

# play|uid|output profile|format|rate|volume in dB|devices, for music tracks playing right now
playing() {
    dumpsys media.audio_policy 2>/dev/null | tr -d '\r' | awk '
        function flush(  i) { for (i = 1; i <= n; i++) print "play|" client[i] "|" db "|" device; n = 0 }
        /^ Outputs \(/ { on = 1; next }
        on && /^ [A-Za-z]/ { flush(); exit }
        !on { next }
        /IOProfile name:/ { flush(); name = $0; sub(/.*IOProfile name:/, "", name); sub(/;.*/, "", name); db = ""; device = ""; next }
        /^ *Devices:/ { device = $0; sub(/^ *Devices: */, "", device); gsub(/AUDIO_DEVICE_OUT_|, @:[^}]*/, "", device); next }
        /ActivityCount: [1-9]/ && /Volume: / { db = $0; sub(/.*Volume: /, "", db); sub(/,.*/, "", db); next }
        /Session ID:.* uid / {
            active = /State: Active/; uid = $0; sub(/.* uid /, "", uid); sub(/;.*/, "", uid)
            getline; format = $1; rate = $2; gsub(/;|AUDIO_FORMAT_/, "", format); gsub(/;/, "", rate); next
        }
        active && /^ *Stream: / { if ($2 == "3;") client[++n] = uid "|" name "|" format "|" rate; active = 0 }
        END { flush() }'
}

# The volume code runs when the volume is applied, so move one step and back while direct output plays.
nudge() (
    playing | grep -q '|direct_pcm_out|' || exit 0
    index=$(cmd media_session volume --stream 3 --get 2>/dev/null | sed -n 's/.*volume is \([0-9]*\) in range.*/\1/p')
    [ -n "$index" ] && [ "$index" -gt 0 ] || exit 0
    if [ "$index" -gt 1 ]; then other=$((index - 1)); else other=2; fi
    cmd audio set-volume 3 "$other" > /dev/null 2>&1
    cmd audio set-volume 3 "$index" > /dev/null 2>&1
)

# policy|package|stereo songs as spatial audio (0, 1)|what the system does with them by itself (spatial, holo: only
# holographic audio, or nothing), plus what the policies were built from at boot
policy_state() {
    stereo_stock=$(policy_stereo_stock)
    printf 'template=%s\n' "$(policy_template)"
    printf 'policy=%s\n' "$(sed -n 's/^description=.*状态: \([^；]*\).*/\1/p' "$MODDIR/module.prop")"
    applied=$(cat "$MODDIR/.policy_state/applied" 2>/dev/null)
    if [ -z "$applied" ] || { [ "$applied" = "$(policy_config_hash)" ] && stereo_applied; }; then printf 'policypending=0\n'; else printf 'policypending=1\n'; fi
    stock=" $(policy_stereo_stock | tr '\n' ' ') "
    on=" $(policy_stereo | tr '\n' ' ') "
    policy_packages "$MODDIR/packages.txt" 2>/dev/null | while IFS= read -r name; do
        case "$on" in *" $name "*) now=1 ;; *) now=0 ;; esac
        own=
        case "$stock" in
            *" $name "*) own=spatial ;;
            *) if cat "$MODDIR/.policy_state/"meta_audio_*.source.xml 2>/dev/null | grep -q ">[[:space:]]*$name[[:space:]]*<"; then own=holo; fi ;;
        esac
        printf 'policy|%s|%s|%s\n' "$name" "$now" "$own"
    done
}

stereo_applied() {
    [ ! -f "$MODDIR/.policy_state/stereo" ] || [ "$(cat "$MODDIR/.policy_state/stereo")" = "$(policy_stereo)" ]
}

# key package 0|1: whether the package is one of the names after this key in config.conf
stereo_option() (
    list=$(policy_chosen "$1" | grep -vxF "$2")
    [ "$3" = 0 ] || list=$(printf '%s\n%s\n' "$list" "$2" | sed '/^$/d')
    set_option "$1" "$(printf '%s\n' "$list" | tr '\n' ' ' | sed 's/ $//')"
)

# package 0|1. Only what differs from the system is written down.
stereo_set() (
    policy_packages "$MODDIR/packages.txt" 2>/dev/null | grep -qxF "$1" || { printf '名单里没有这个应用\n' >&2; exit 1; }
    stereo_stock=$(policy_stereo_stock)
    on=$2; off=0
    if policy_stereo_stock | grep -qxF "$1"; then on=0; off=$((1 - $2)); fi
    stereo_option STEREO_SPATIAL "$1" "$on" && stereo_option STEREO_SPATIAL_OFF "$1" "$off" || exit 1
    policy_stereo_apply || policy_log "Spatial audio list: in effect after a reboot"
)

# add|remove package; the last one stays, because an empty list means the default app
policy_edit() (
    list=$(policy_packages "$MODDIR/packages.txt" 2>/dev/null) || { printf 'packages.txt 里有写错的行，请先改正\n' >&2; exit 1; }
    present=0
    if printf '%s\n' "$list" | grep -qxF "$2"; then present=1; fi
    if [ "$1" = add ]; then
        [ "$present" -eq 0 ] || exit 0
    else
        [ "$present" -eq 1 ] || exit 0
        [ "$(printf '%s\n' "$list" | wc -l)" -gt 1 ] || { printf '至少要留一个应用\n' >&2; exit 1; }
    fi
    tmp="$MODDIR/packages.txt.tmp.$$"
    trap 'rm -f "$tmp"' 0
    {
        if [ -f "$MODDIR/packages.txt" ]; then
            tr -d '\r' < "$MODDIR/packages.txt" | awk -v name="$2" '{ line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line); if (line != name) print }'
        else printf '%s\n' "$list" | grep -vxF "$2"
        fi
        [ "$1" = remove ] || printf '%s\n' "$2"
    } > "$tmp"
    policy_packages "$tmp" > /dev/null && chmod 0644 "$tmp" && mv -f "$tmp" "$MODDIR/packages.txt" &&
        for key in STEREO_SPATIAL STEREO_SPATIAL_OFF; do
            set_option "$key" "$(policy_chosen "$key" | tr '\n' ' ' | sed 's/ $//')" || exit 1
        done
)

set_option() (
    tmp="$MODDIR/config.conf.tmp.$$"
    trap 'rm -f "$tmp"' 0
    tr -d '\r' < "$MODDIR/config.conf" | awk -v key="$1" -v value="$2" '
        index($0, key "=") == 1 { if (!done) print key "=" value; done = 1; next }
        { print }
        END { if (!done) print key "=" value }' > "$tmp" && [ -s "$tmp" ] &&
        chmod 0644 "$tmp" && mv -f "$tmp" "$MODDIR/config.conf"
)

boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
case "$1" in
    state)
        sed -n 's/^version=/version=/p' "$MODDIR/module.prop"
        printf 'record=%s\n' "$(sed -n "s/^$boot_id|//p" "$MODDIR/.policy_state/direct" 2>/dev/null)"
        printf 'status=%s\n' "$(direct_status "$boot_id")"
        printf 'direct=%s\n' "$(direct_setting)"
        printf 'volume=%s\n' "$(direct_volume_setting)"
        printf 'lab=%s\n' "$(apps_lab)"
        printf 'resampler=%s\n' "$(resampler_setting)"
        printf 'tidal=%s\n' "$(tidal_state)"
        dolby=${POLICY_MODULES:-/data/adb/modules}/dolby_pjz110_fix/module.prop
        printf 'dolby=%s\n' "$(sed -n 's/^version=//p' "$dolby" 2>/dev/null)"
        printf 'system=%s\n' "$(getprop ro.build.display.id)"
        policy_state
        apps_rows | while read -r name route volume; do
            printf 'app|%s|%s|%s|%s\n' "$name" "$route" "$volume" "$(apps_id "$name")"
        done
        playing ;;
    playing) playing ;;
    # stock|full or part|package package ...: the apps the system itself supports
    stock) cat "$MODDIR/.policy_state/"*.source.xml 2>/dev/null | awk -f "$MODDIR/common/stock_apps.awk" ;;
    app)
        apps_valid_package "$2" || exit 2
        case "$3" in direct|all|default) ;; *) exit 2 ;; esac
        apps_valid_volume "$4" || exit 2
        apps_save "$2" "$3" "$4" && apps_set_property "$2" "$3" "$4" && nudge ;;
    remove)
        apps_valid_package "$2" || exit 2
        apps_save "$2" || exit 1
        [ -z "$(apps_id "$2")" ] || apps_set_property "$2" default global || exit 1
        nudge ;;
    volume)
        case "$2" in global) exit 2 ;; esac
        apps_valid_volume "$2" || exit 2
        set_option DIRECT_VOLUME "$2" && direct_volume_apply && nudge ;;
    direct)
        case "$2" in 0|1) ;; *) exit 2 ;; esac
        set_option DIRECT_88K "$2" ;;
    lab)
        case "$2" in 0|1) ;; *) exit 2 ;; esac
        set_option LAB_DIRECT_ALL "$2" && apps_apply ;;
    resampler)
        case "$2" in 0|1) ;; *) exit 2 ;; esac
        set_option RESAMPLER_HQ "$2" && resampler_apply ;;
    policy)
        case "$2" in add|remove) ;; *) exit 2 ;; esac
        apps_valid_package "$3" || exit 2
        policy_edit "$2" "$3" ;;
    stereo)
        apps_valid_package "$2" || exit 2
        case "$3" in 0|1) ;; *) exit 2 ;; esac
        stereo_set "$2" "$3" ;;
    template)
        case "$2" in qqmusic|heytap|netease) ;; *) exit 2 ;; esac
        set_option POLICY_TEMPLATE "$2" ;;
    tidal)
        case "$2" in on|off) ;; *) exit 2 ;; esac
        tidal_set "$2" ;;
    *) exit 2 ;;
esac
