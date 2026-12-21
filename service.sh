#!/system/bin/sh
# shellcheck shell=sh
# Diagnose NoMount rules and file views; never mount or repair a namespace.
MODDIR=$(cd "$(dirname "$0")" && pwd) || exit 0
LOG="$MODDIR/enhance.log"
umask 022
. "$MODDIR/common/policy.sh" || exit 0
. "$MODDIR/common/atlas.sh" || exit 0
. "$MODDIR/common/direct.sh" || exit 0

state="$MODDIR/.policy_state"
mkdir -p "$state" || exit 0
boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
prepared_boot=''
completed_boot=''
[ ! -f "$state/boot_id" ] || prepared_boot=$(cat "$state/boot_id")
[ ! -f "$state/complete" ] || completed_boot=$(cat "$state/complete")
# Recovery for managers without post-mount support or an API initialized later.
# Keep --check-only diagnostic: it never registers rules or regenerates XML.
if [ "$1" != --check-only ] && [ -n "$boot_id" ] &&
    [ "$prepared_boot" = "$boot_id" ] && [ "$completed_boot" != "$boot_id" ]; then
    sh "$MODDIR/post-mount.sh"
    completed_boot=$(cat "$state/complete" 2>/dev/null)
fi
if [ "$1" != --check-only ] && [ -n "$boot_id" ]; then
    # Refresh the status if the direct part had to be withdrawn meanwhile.
    { direct_confirm "$boot_id" || sh "$MODDIR/service.sh" --check-only; } >/dev/null 2>&1 &
fi
status_lock="$state/status.$boot_id.lock"
locked=0
for lock_attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    if mkdir "$status_lock" 2>/dev/null; then locked=1; break; fi
    sleep 1
done
[ "$locked" -eq 1 ] || exit 0
trap 'rmdir "$status_lock" 2>/dev/null' 0
trap 'exit 1' 1 2 3 15
STATUS="未就绪，请检查模块日志"
ok=0
failed=0
core_failed=0

if ! policy_nomount_ready; then
    STATUS="NoMount不可用，请检查元模块"
    policy_log "Diagnostic: NoMount disabled or API unavailable"
elif [ -n "$boot_id" ] && [ "$prepared_boot" = "$boot_id" ] && [ "$completed_boot" = "$boot_id" ] && [ -s "$state/manifest" ]; then
    # Late service can start before system_server is available.
    for attempt in 1 2 3 4 5 6 7 8 9 10; do
        server_pid=$(pidof system_server 2>/dev/null | awk '{print $1}')
        [ -z "$server_pid" ] || break
        sleep 1
    done
    while IFS='|' read -r id kind target output source_hash expected_hash version; do
        [ -n "$id" ] || continue
        target_ok=1
        actual_hash=$(policy_hash "$target")
        output_hash=$(policy_hash "$output")
        real=$(policy_delivery_path "$target" "$output")
        policy_is_mounted "$target"
        mounted=$?
        policy_is_mounted "$target" /proc/1/mountinfo
        init_mounted=$?
        if [ "$mounted" -ne 1 ] || [ "$init_mounted" -ne 1 ] ||
            ! policy_nomount_matches "$target" "$real" ||
            [ "$actual_hash" != "$expected_hash" ] || [ "$output_hash" != "$expected_hash" ]; then
            policy_log "$id diagnostic: NoMount rule/content mismatch or residual file mount"
            target_ok=0
        fi
        core_ok=1
        for process in system_server audioserver; do
            pid=$(pidof "$process" 2>/dev/null | awk '{print $1}')
            if [ -z "$pid" ]; then
                policy_log "$id diagnostic: $process not available for visibility check"
                core_ok=0
                continue
            fi
            visible_hash=$(policy_hash "/proc/$pid/root$target")
            if [ "$visible_hash" != "$expected_hash" ]; then
                policy_log "$id diagnostic: $process policy view differs or cannot be read"
                core_ok=0
            fi
        done
        [ "$core_ok" -eq 1 ] || core_failed=$((core_failed + 1))
        if [ "$target_ok" -eq 1 ]; then
            ok=$((ok + 1))
            policy_log "$id diagnostic: NoMount rule/content verified without file mount, version=$version"
        else
            failed=$((failed + 1))
        fi
    done < "$state/manifest"
    atlas_pid=$(atlas_find_pid)
    atlas_state=waiting
    if [ -n "$atlas_pid" ]; then
        atlas_state=$(atlas_readiness "$atlas_pid" "$boot_id")
        if [ "$atlas_state" = mismatch ]; then
            policy_log "Atlas pid=$atlas_pid has a different policy file view"
        fi
    elif [ -n "$(atlas_candidates)" ]; then
        atlas_state=identity
        policy_log "Atlas process exists but strict identity verification is pending; see observer diagnostics"
    fi
    preparation_errors=0
    [ ! -s "$state/errors" ] || preparation_errors=1
    STATUS=$(policy_status_select "$ok" "$failed" "$core_failed" "$atlas_state" "$preparation_errors")
    if [ "$1" != --check-only ]; then
        sh "$MODDIR/common/watch_atlas.sh" "$MODDIR" >/dev/null 2>&1 &
    fi
else
    policy_log "Diagnostic: no completed policy preparation for this boot"
fi

if policy_legacy_active; then STATUS="请先卸载旧版Salt Music音频增强并重启"; fi
STATUS="$STATUS；$(direct_status "$boot_id")"
BASE_DESC="为ColorOS提供最佳音乐体验 | 修补 Multimedia + MetaAudio 策略 | 88.2kHz 起直通 | 编辑packages.txt自定义包名"
sed -i "s/^description=.*/description=$BASE_DESC | 状态: $STATUS/" "$MODDIR/module.prop" 2>/dev/null
policy_log "Status: $STATUS (configuration checks only)"
exit 0
