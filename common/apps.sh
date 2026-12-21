#!/system/bin/sh
# shellcheck shell=sh
# Direct output and volume per app. The setting lives in apps.conf; the code added to the policy library
# reads it from the property debug.cme.app.<app id> (see tools/direct.S). Needs policy.sh and direct.sh.
APPS_PROP=debug.cme.app.
APPS_LIST=/data/system/packages.list

apps_valid_package() (
    case "$1" in ''|.*|*.|*..*|*[!A-Za-z0-9_.]*) exit 1 ;; *.*) ;; *) exit 1 ;; esac
)

apps_valid_volume() {
    case "$1" in global|off|[0-9]|-[1-9]|1[0-2]|-1[0-2]) ;; *) return 1 ;; esac
}

# Valid lines only, as "package route volume"; the last line for a package wins.
apps_rows() (
    tr -d '\r' < "$MODDIR/apps.conf" 2>/dev/null | awk '
        /^[ \t]*(#|$)/ { next }
        NF == 3 && $1 ~ /^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$/ && $2 ~ /^(direct|all|default)$/ &&
            $3 ~ /^(global|off|[0-9]|-[1-9]|-?1[0-2])$/ {
            if (!($1 in row)) order[++n] = $1
            row[$1] = 1; route[$1] = $2; volume[$1] = $3
        }
        END { for (i = 1; i <= n; i++) print order[i], route[order[i]], volume[order[i]] }'
)

# LAB_DIRECT_ALL in config.conf: 1 lets "all" mean every rate, otherwise it is the same as "direct"
apps_lab() (
    value=$(sed -n 's/^LAB_DIRECT_ALL=\([01]\).*/\1/p' "$MODDIR/config.conf" 2>/dev/null | tail -n 1)
    printf '%s\n' "${value:-0}"
)

# route volume -> property value: bit 0 direct, bit 2 from 44.1 kHz, bit 1 own volume in bits 8-15 (+64; 0 = off)
apps_value() (
    value=0
    case "$1" in
        direct) value=1 ;;
        all) if [ "$(apps_lab)" = 1 ]; then value=5; else value=1; fi ;;
    esac
    case "$2" in
        global) ;;
        off) value=$((value + 2)) ;;
        *) value=$((value + 2 + ($2 + 64) * 256)) ;;
    esac
    printf '%s\n' "$value"
)

# packages.list is readable before the system server runs
apps_id() (
    awk -v name="$1" '$1 == name && $2 ~ /^[0-9]+$/ { print $2 % 100000; exit }' "$APPS_LIST" 2>/dev/null
)

apps_set_property() (
    id=$(apps_id "$1")
    [ -n "$id" ] || return 1
    direct_resetprop "$APPS_PROP$id" "$(apps_value "$2" "$3")" < /dev/null
)

apps_apply() (
    apps_rows | while read -r name route volume; do
        if apps_set_property "$name" "$route" "$volume"; then policy_log "Direct app: $name $route $volume"
        else policy_log "Direct app: $name skipped (not installed, or the property could not be set)"
        fi
    done
)

# package [route volume]: replace, add or remove one line, keeping comments and order
apps_save() (
    tmp="$MODDIR/apps.conf.tmp.$$"
    trap 'rm -f "$tmp"' 0
    { [ ! -f "$MODDIR/apps.conf" ] || tr -d '\r' < "$MODDIR/apps.conf"; } |
        awk -v name="$1" -v line="${2:+$1 $2 $3}" '
            $1 == name { if (line != "") print line; line = ""; next }
            { print }
            END { if (line != "") print line }' > "$tmp" || return 1
    chmod 0644 "$tmp" && mv -f "$tmp" "$MODDIR/apps.conf"
)
