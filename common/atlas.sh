#!/system/bin/sh
# shellcheck shell=sh
atlas_readlink() {
    if [ -x /system/bin/readlink ]; then /system/bin/readlink "$@"; else readlink "$@"; fi
}

atlas_candidates() {
    if [ -x /system/bin/pidof ]; then
        /system/bin/pidof com.oplus.persist.multimedia 2>/dev/null
    else
        pidof com.oplus.persist.multimedia 2>/dev/null
    fi
}

atlas_identity() (
    pid=$1
    case "$pid" in ''|*[!0-9]*) return 10 ;; esac
    [ -r "/proc/$pid/cmdline" ] || return 11
    name=$(tr '\000' '\n' < "/proc/$pid/cmdline" 2>/dev/null | awk 'NR==1 {name=$1} END {print name}')
    [ "$name" = com.oplus.persist.multimedia ] || return 12
    uid=$(awk '/^Uid:/ {print $2; exit}' "/proc/$pid/status" 2>/dev/null)
    [ "$uid" = 1000 ] || return 13
    start=$(sed 's/^.*) //' "/proc/$pid/stat" 2>/dev/null | awk '{print $20}')
    [ -n "$start" ] || return 14
    ns=$(atlas_readlink "/proc/$pid/ns/mnt" 2>/dev/null)
    [ -n "$ns" ] || return 15
    printf '%s|%s\n' "$start" "$ns"
)
atlas_find_pid() {
    for atlas_candidate in $(atlas_candidates); do
        if atlas_identity "$atlas_candidate" >/dev/null; then printf '%s\n' "$atlas_candidate"; return 0; fi
    done
    return 1
}
atlas_view_ready() (
    pid=$1
    [ -s "$MODDIR/.policy_state/manifest" ] || return 1
    count=0
    while IFS='|' read -r id kind target output source_hash expected_hash version; do
        [ -n "$id" ] || continue
        actual=$(policy_hash "/proc/$pid/root$target") || return 1
        [ "$actual" = "$expected_hash" ] || return 1
        count=$((count + 1))
    done < "$MODDIR/.policy_state/manifest"
    [ "$count" -gt 0 ]
)
atlas_verify() (
    pid=$1
    identity=$(atlas_identity "$pid") || return 2
    atlas_view_ready "$pid" || return 1
    [ "$(atlas_identity "$pid")" = "$identity" ] && atlas_view_ready "$pid"
)

atlas_identity_reason() {
    case "$1" in
        10) printf invalid_pid ;;
        11) printf cmdline_unreadable ;;
        12) printf command_mismatch ;;
        13) printf uid_mismatch ;;
        14) printf start_time_unavailable ;;
        15) printf namespace_unavailable ;;
        *) printf transient_identity_failure ;;
    esac
}

atlas_readiness() (
    pid=$1; boot=$2
    identity=$(atlas_identity "$pid") || { printf '%s\n' waiting; return; }
    atlas_view_ready "$pid" || { printf '%s\n' mismatch; return; }
    [ "$(atlas_identity "$pid")" = "$identity" ] || { printf '%s\n' checking; return; }
    expected="$boot|$pid|$identity"
    verified=$(cat "$MODDIR/.policy_state/atlas_verified" 2>/dev/null)
    [ "$verified" = "$expected" ] || { printf '%s\n' checking; return; }
    printf '%s\n' visible
)

# File readiness is deliberately separate from in-memory policy activation.
policy_status_select() {
    if [ "$1" -eq 0 ]; then printf '%s\n' '未就绪，请检查模块日志'
    elif [ "$2" -gt 0 ] || [ "$5" -gt 0 ]; then printf '%s\n' '部分策略就绪，请检查模块日志'
    elif [ "$3" -gt 0 ]; then printf '%s\n' '策略已交付，系统进程视图异常'
    else
        case "$4" in
            waiting) printf '%s\n' '策略已交付，等待Atlas启动' ;;
            identity) printf '%s\n' '策略已交付，Atlas身份待核验' ;;
            mismatch) printf '%s\n' '策略已交付，Atlas策略不可见' ;;
            checking) printf '%s\n' '策略已交付，Atlas文件复核中' ;;
            visible) printf '%s\n' '策略已就绪' ;;
            *) printf '%s\n' '策略已交付，Atlas核验未完成' ;;
        esac
    fi
}
