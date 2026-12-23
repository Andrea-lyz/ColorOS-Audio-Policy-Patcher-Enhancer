#!/system/bin/sh
# shellcheck shell=sh
# Shared by installation, early-boot preparation and late diagnostics.
. "$MODDIR/common/nomount.sh" || return 1

policy_log() {
    policy_ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
    case "$policy_ts" in 1970-*|'') policy_ts="boot+$(cut -d. -f1 /proc/uptime 2>/dev/null)s" ;; esac
    printf '[%s] policy: %s\n' "$policy_ts" "$*" >> "${LOG:-$MODDIR/enhance.log}"
}

# This module's ID before 4.0.0. Its rules target the same files.
POLICY_LEGACY_ID=SaltMusicEnhance
policy_legacy_active() {
    policy_legacy_dir="${POLICY_MODULES:-/data/adb/modules}/$POLICY_LEGACY_ID"
    [ -d "$policy_legacy_dir" ] && [ ! -e "$policy_legacy_dir/disable" ] && [ ! -e "$policy_legacy_dir/remove" ]
}

policy_packages() {
    if [ ! -f "$1" ]; then printf '%s\n' com.salt.music; return 0; fi
    awk '
    {
        if (NR == 1) sub(/^\357\273\277/, "");
        sub(/\r$/, "");
        sub(/^[[:space:]]+/, ""); sub(/[[:space:]]+$/, "");
        if ($0 == "" || $0 ~ /^#/) next;
        if ($0 !~ /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$/) {
            print "Invalid package on line " NR ": " $0 > "/dev/stderr"; invalid = 1; next;
        }
        if (!seen[$0]++) { output = output $0 "\n"; count++; }
    }
    END {
        if (invalid) exit 1;
        if (!count) print "com.salt.music"; else printf "%s", output;
    }' "$1"
}

# The app whose entries are copied, POLICY_TEMPLATE in config.conf
policy_template() (
    value=$(sed -n 's/^POLICY_TEMPLATE=\([a-z]*\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    case "$value" in heytap|netease) printf '%s\n' "$value" ;; *) printf 'qqmusic\n' ;; esac
)

# Everything the user chose for the policies; a different value than at boot needs a reboot.
policy_config_hash() (
    { policy_template; policy_packages "$MODDIR/packages.txt" 2>/dev/null | sort; } | sha256sum | awk '{print $1}'
)

# The apps after this key in config.conf, as far as they are on the list
policy_chosen() (
    chosen=$(sed -n "s/^$1=\([A-Za-z0-9_. ]*\).*/\1/p" "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    [ -n "$chosen" ] || exit 0
    policy_packages "$MODDIR/packages.txt" 2>/dev/null | while IFS= read -r name; do
        case " $chosen " in *" $name "*) printf '%s\n' "$name" ;; esac
    done
)

# The apps of the list whose stereo songs become spatial audio: STEREO_SPATIAL, and those for which the system
# does it itself unless they are in STEREO_SPATIAL_OFF
policy_stereo() (
    on=" $({ policy_chosen STEREO_SPATIAL; policy_stereo_stock; } | tr '\n' ' ') "
    off=" $(policy_chosen STEREO_SPATIAL_OFF | tr '\n' ' ') "
    policy_packages "$MODDIR/packages.txt" 2>/dev/null | while IFS= read -r name; do
        case "$off" in *" $name "*) continue ;; esac
        case "$on" in *" $name "*) printf '%s\n' "$name" ;; esac
    done
)

# Apps for which the system's own policy has stereo spatial audio. A caller that needs them more than once keeps
# them in stereo_stock, as reading them takes a moment.
policy_stereo_stock() {
    if [ -n "${stereo_stock:-}" ]; then printf '%s\n' "$stereo_stock"; return; fi
    cat "$MODDIR/.policy_state/"multimedia_*.base.xml 2>/dev/null | tr -d '\r' |
        sed -n '/<spatializer-whitelist>/,/<\/spatializer-whitelist>/s/.*<name>[[:space:]]*\([^<[:space:]]*\).*/\1/p'
}

# kind base source output: the finished policy, from the one without the user's choice about stereo songs
policy_stereo_build() (
    if [ "$1" = meta_audio ]; then
        # Holographic audio lets the stereo songs of the other apps pass untouched.
        keep=" $(policy_stereo | tr '\n' ' ') "
        off=" $(policy_chosen STEREO_SPATIAL_OFF | tr '\n' ' ') "
        drop=$(policy_packages "$MODDIR/packages.txt" 2>/dev/null | while IFS= read -r name; do
            case "$keep" in *" $name "*) continue ;; esac
            case "$off" in *" $name "*) printf '%s ' "$name"; continue ;; esac
            grep -q ">[[:space:]]*$name[[:space:]]*<" "$3" || printf '%s ' "$name"
        done)
        awk -v packages="$drop" -f "$MODDIR/common/meta_drop.awk" "$2" > "$4" && [ -s "$4" ] && chmod 0644 "$4"
        exit
    fi
    models=''
    for name in "$(policy_template)" heytap qqmusic netease; do models="$models $(policy_model "$name")"; done
    awk -v packages="$(policy_stereo | tr '\n' ' ')" -v drop="$(policy_chosen STEREO_SPATIAL_OFF | tr '\n' ' ')" -v models="$models" -f "$MODDIR/common/stereo_spatial.awk" "$2" > "$4" &&
        [ -s "$4" ] && chmod 0644 "$4"
)

policy_model() {
    case "$1" in
        heytap) printf 'com.heytap.music\n' ;;
        qqmusic) printf 'com.tencent.qqmusic\n' ;;
        netease) printf 'com.netease.cloudmusic\n' ;;
    esac
}

policy_hash() {
    sha256sum "$1" 2>/dev/null | awk 'length($1) == 64 && $1 !~ /[^0-9a-f]/ { print $1; ok=1; exit } END { if (!ok) exit 1 }'
}

policy_version() {
    awk -v mode=version -f "$MODDIR/common/policy_xml.awk" "$1"
}

policy_is_mounted() {
    [ -r "${2:-/proc/self/mountinfo}" ] || return 2
    POLICY_MOUNT_TARGET="$1" awk '
    function decode(value,    result, i, token, c) {
        for (i=1; i<=length(value); i++) {
            c=substr(value,i,1);
            if (c == "\\") {
                token=substr(value,i,4);
                if (token == "\\040") c=" ";
                else if (token == "\\011") c="\t";
                else if (token == "\\012") c="\n";
                else if (token == "\\134") c="\\";
                else { result=result c; continue; }
                i+=3;
            }
            result=result c;
        }
        return result;
    }
    BEGIN { target=ENVIRON["POLICY_MOUNT_TARGET"]; }
    {
        path=decode($5);
        if (path == target) found=1;
    }
    END { exit !found }' "${2:-/proc/self/mountinfo}"
}

# Optional second argument supplies a filesystem prefix for host-side tests.
policy_targets() (
    kind=$1
    prefix=${2:-}
    case "$kind" in
        multimedia) base=Multimedia_Daemon_List.xml; online=Multimedia_Daemon_Online_List.xml ;;
        meta_audio) base=Meta_Audio_Policy.xml; online=Meta_Audio_Policy_Online.xml ;;
        *) return 1 ;;
    esac
    seen='|'
    for role in system_ext system online; do
        case "$role" in
            system_ext) path="$prefix/system_ext/etc/$base" ;;
            system) path="$prefix/system/system_ext/etc/$base" ;;
            online) path="$prefix/data/oplus/multimedia/$online" ;;
        esac
        [ -f "$path" ] || continue
        canonical=$(readlink -f "$path" 2>/dev/null) || canonical=$path
        [ -n "$canonical" ] || canonical=$path
        case "$seen" in *"|$canonical|"*) continue ;; esac
        seen="$seen$canonical|"
        printf '%s_%s|%s\n' "$kind" "$role" "$canonical"
    done
)

# Public generator wrapper: validate before publishing any output.
policy_transform() (
    kind=$1; source=$2; output=$3; packages=$4
    transformed="$output.transform.$$"
    trap 'rm -f "$transformed"' 0
    trap 'exit 1' 1 2 3 15
    # Not every system policy knows every model app: the chosen one first, then the others.
    status=3
    tried=' '
    for name in "$(policy_template)" heytap qqmusic netease; do
        case "$tried" in *" $name "*) continue ;; esac
        tried="$tried$name "
        model=$(policy_model "$name")
        grep -qF "$model" "$source" || continue      # reading the whole file takes seconds on a phone
        awk -v kind="$kind" -v packages="$packages" -v model="$model" -f "$MODDIR/common/policy_xml.awk" "$source" > "$transformed"
        status=$?
        if [ "$status" -ne 3 ]; then policy_log "$kind template: $model"; break; fi
    done
    [ "$status" -ne 3 ] || policy_log "$kind: none of the template apps is in $source"
    [ "$status" -eq 0 ] || return 1
    policy_version "$transformed" >/dev/null || return 1
    chmod 0644 "$transformed" && mv -f "$transformed" "$output"
)

# stdout is one manifest record; all diagnostics go to the module log.
# 0 = prepared, 1 = failed, 2 = mounted input deferred until reboot.
policy_prepare() (
    kind=$1; id=$2; target=$3; phase=${4:-boot}
    case "$kind" in multimedia|meta_audio) ;; *) return 1 ;; esac
    case "$id" in ''|*[!A-Za-z0-9_]*) return 1 ;; esac
    state="$MODDIR/.policy_state"
    output="$MODDIR/policy/$id.xml"
    original="$state/$id.source.xml"
    fingerprint="$state/$id.fingerprint"
    source_tmp="$original.tmp.$$"
    output_tmp="$output.tmp.$$"
    key_tmp="$fingerprint.tmp.$$"
    # What takes long is kept without the choice about stereo songs, which can change at any time.
    built="$state/$id.base.xml"
    trap 'rm -f "$source_tmp" "$output_tmp" "$key_tmp"' 0
    trap 'exit 1' 1 2 3 15

    if [ ! -f "$target" ]; then policy_log "$id ERROR: source missing: $target"; return 1; fi
    policy_is_mounted "$target"
    mount_status=$?
    case "$mount_status" in
        0) policy_log "$id DEFERRED: mounted source will not be saved; reboot required ($phase)"; return 2 ;;
        1) ;;
        *) policy_log "$id ERROR: mount state unavailable; source will not be saved"; return 1 ;;
    esac
    policy_nomount_active "$target"
    redirect_status=$?
    case "$redirect_status" in
        0) policy_log "$id DEFERRED: redirected source will not be saved; reboot required ($phase)"; return 2 ;;
        1) ;;
        *) policy_log "$id ERROR: NoMount rule state unavailable; source will not be saved"; return 1 ;;
    esac
    mkdir -p "$state" "$MODDIR/policy" || return 1
    packages=$(policy_packages "$MODDIR/packages.txt" 2>> "$LOG") || { policy_log "$id ERROR: invalid package configuration"; return 1; }
    source_hash=$(policy_hash "$target") || { policy_log "$id ERROR: source hash unavailable"; return 1; }
    cp "$target" "$source_tmp" && chmod 0644 "$source_tmp" || return 1
    snapshot_hash=$(policy_hash "$source_tmp") || return 1
    current_hash=$(policy_hash "$target") || return 1
    if [ "$snapshot_hash" != "$source_hash" ] || [ "$current_hash" != "$source_hash" ]; then
        policy_log "$id ERROR: source changed while reading; no patch published"
        return 1
    fi
    version=$(policy_version "$source_tmp" 2>> "$LOG") || { policy_log "$id ERROR: source XML/version unsupported"; return 1; }
    package_hash=$(printf '%s\n' "$packages" | sha256sum | awk '{print $1}') || return 1
    engine_hash=$({ cat "$MODDIR/common/policy.sh" "$MODDIR/common/policy_xml.awk" "$MODDIR/common/patch_$kind.sh"; } | sha256sum | awk '{print $1}') || return 1
    key="4|$(policy_template)|$kind|$target|$source_hash|$package_hash|$engine_hash"
    output_hash=''
    [ ! -f "$built" ] || output_hash=$(policy_hash "$built")
    saved=''
    [ ! -f "$fingerprint" ] || saved=$(cat "$fingerprint")
    if [ -n "$output_hash" ] && [ "$saved" = "$key|$output_hash" ]; then
        original_hash=''
        [ ! -f "$original" ] || original_hash=$(policy_hash "$original")
        if [ "$original_hash" != "$source_hash" ]; then
            mv -f "$source_tmp" "$original" || return 1
        fi
        policy_log "$id cached: version=$version source=$target"
    else
        if ! sh "$MODDIR/common/patch_$kind.sh" "$MODDIR" "$source_tmp" "$output_tmp" "$packages" 2>> "$LOG"; then
            policy_log "$id ERROR: patch generation failed; previous output will not be mounted"
            return 1
        fi
        output_hash=$(policy_hash "$output_tmp") || return 1
        chmod 0644 "$output_tmp" || return 1
        mv -f "$source_tmp" "$original" && mv -f "$output_tmp" "$built" || return 1
        printf '%s\n' "$key|$output_hash" > "$key_tmp" && chmod 0644 "$key_tmp" && mv -f "$key_tmp" "$fingerprint" || return 1
        policy_log "$id prepared: version=$version source=$target"
    fi
    policy_stereo_build "$kind" "$built" "$original" "$output_tmp" || { policy_log "$id ERROR: spatial audio list not written"; return 1; }
    output_hash=$(policy_hash "$output_tmp") || return 1
    if [ "$(policy_hash "$output")" != "$output_hash" ]; then mv -f "$output_tmp" "$output" || return 1; fi
    printf '%s|%s|%s|%s|%s|%s|%s\n' "$id" "$kind" "$target" "$output" "$source_hash" "$output_hash" "$version"
)

policy_prepare_all() (
    phase=${1:-boot}
    prefix=${2:-}
    mkdir -p "$MODDIR/.policy_state" || return 1
    list="$MODDIR/.policy_state/candidates.tmp.$$"
    manifest_tmp="$MODDIR/.policy_state/manifest.tmp.$$"
    errors_tmp="$MODDIR/.policy_state/errors.tmp.$$"
    trap 'rm -f "$list" "$manifest_tmp" "$errors_tmp"' 0
    trap 'exit 1' 1 2 3 15
    : > "$manifest_tmp"; : > "$errors_tmp"
    for kind in multimedia meta_audio; do
        policy_targets "$kind" "$prefix" > "$list" || return 1
        if [ ! -s "$list" ]; then
            policy_log "$kind unavailable: no supported policy path"
            printf '%s|unavailable\n' "$kind" >> "$errors_tmp"
        fi
        while IFS='|' read -r id target; do
            [ -n "$id" ] || continue
            if policy_prepare "$kind" "$id" "$target" "$phase" >> "$manifest_tmp"; then
                :
            else
                code=$?
                printf '%s|%s\n' "$id" "$code" >> "$errors_tmp"
            fi
        done < "$list"
    done
    chmod 0644 "$manifest_tmp" "$errors_tmp" || return 1
    mv -f "$manifest_tmp" "$MODDIR/.policy_state/manifest" && mv -f "$errors_tmp" "$MODDIR/.policy_state/errors" || return 1
)

policy_cloud_meta() { printf '%s/Meta_Audio_Policy_Online.xml\n' "${POLICY_CLOUD:-/data/oplus/multimedia}"; }

# Also run early at boot, in case the phone went off while the stand-in was there.
policy_meta_clean() {
    [ -e "$MODDIR/.policy_state/meta_cloud" ] || return 0
    rm -f "$(policy_cloud_meta)" && rm -f "$MODDIR/.policy_state/meta_cloud"
}

# The system's own way to announce a new policy from the cloud, see tools/Reload.java.
policy_reload() {
    CLASSPATH="$MODDIR/common/reload.dex" timeout 15 app_process / Reload "$@" < /dev/null >> "${LOG:-$MODDIR/enhance.log}" 2>&1
}

# The service behind holographic audio reads its policy again only from the place for policies from the cloud.
# Without one there, the given file stands in for a moment.
policy_meta_reload() (
    state="$MODDIR/.policy_state"
    cloud=$(policy_cloud_meta)
    if ! grep -q '^meta_audio_online|' "$state/manifest"; then
        [ ! -e "$cloud" ] || { policy_log "Holographic audio list: new policy from the cloud, reboot required"; return 1; }
        trap policy_meta_clean 0
        trap 'exit 1' 1 2 3 15
        : > "$state/meta_cloud" && cat "$1" > "$cloud" && chmod 0644 "$cloud" || return 1
    fi
    policy_reload meta_policy_update=true
)

# Put the current choice about stereo songs into the delivered policies and let the system read them again.
# 0 = in effect for the next song, anything else = it will be after a reboot.
policy_stereo_apply() (
    state="$MODDIR/.policy_state"
    boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    [ -n "$boot_id" ] && [ "$(cat "$state/complete" 2>/dev/null)" = "$boot_id" ] || return 1
    # Other changes are waiting for a reboot anyway.
    [ "$(cat "$state/applied" 2>/dev/null)" = "$(policy_config_hash)" ] || return 1
    policy_nomount_ready || return 1
    manifest_tmp="$state/manifest.new"
    : > "$manifest_tmp" || return 1
    while IFS='|' read -r id kind target output source_hash expected_hash version; do
        real=$(policy_delivery_path "$target" "$output") || return 1
        policy_nomount_matches "$target" "$real" || return 1
        [ "$(policy_hash "$real")" = "$expected_hash" ] || return 1
        policy_stereo_build "$kind" "$state/$id.base.xml" "$state/$id.source.xml" "$state/$id.new" || return 1
        expected_hash=$(policy_hash "$state/$id.new") || return 1
        printf '%s|%s|%s|%s|%s|%s|%s\n' "$id" "$kind" "$target" "$output" "$source_hash" "$expected_hash" "$version"
    done < "$state/manifest" >> "$manifest_tmp" || return 1
    grep -q '|multimedia|' "$manifest_tmp" || return 1
    chmod 0644 "$manifest_tmp" && mv -f "$manifest_tmp" "$state/manifest" || return 1
    while IFS='|' read -r id kind target output source_hash expected_hash version; do
        # Written in place: the NoMount rule may stand for this very file.
        real=$(policy_delivery_path "$target" "$output") || return 1
        cat "$state/$id.new" > "$output" || return 1
        [ "$real" = "$output" ] || cat "$state/$id.new" > "$real" || return 1
        [ "$(policy_hash "$target")" = "$expected_hash" ] || { policy_log "$id ERROR: spatial audio list not visible"; return 1; }
    done < "$state/manifest" || return 1
    policy_reload rom_update=true || { policy_log "Spatial audio list: reload failed"; return 1; }
    meta=$(sed -n 's/^\([^|]*\)|meta_audio|.*/\1/p' "$state/manifest" | head -n 1)
    [ -z "$meta" ] || policy_meta_reload "$state/$meta.new" || { policy_log "Holographic audio list: reload failed"; return 1; }
    policy_stereo > "$state/stereo" && policy_log "Spatial audio list: $(policy_stereo | tr '\n' ' ')reloaded"
)
