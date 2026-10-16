#!/system/bin/sh
# shellcheck shell=sh
MODDIR=$1
[ -n "$MODDIR" ] || exit 1
LOG="$MODDIR/saltmusic.log"
. "$MODDIR/common/policy.sh" || exit 1
. "$MODDIR/common/atlas.sh" || exit 1
boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
[ -n "$boot_id" ] || exit 1
[ "$(cat "$MODDIR/.policy_state/complete" 2>/dev/null)" = "$boot_id" ] || exit 1
lock="$MODDIR/.policy_state/atlas.$boot_id.lock"
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock" 2>/dev/null' 0
trap 'exit 1' 1 2 3 15
observer_caps=$(awk '/^CapEff:|^CapPrm:/ {printf "%s%s ",$1,$2}' "/proc/$$/status" 2>/dev/null)
policy_log "Atlas observer start: uid=$(id -u) shell=$(atlas_readlink /proc/$$/exe) namespace=$(atlas_readlink /proc/$$/ns/mnt) caps=$observer_caps"
attempt=0
verified_identity=''
last_reason=''
last_phase=starting
while [ "$attempt" -lt 120 ]; do
    [ ! -f "$MODDIR/disable" ] && [ ! -f "$MODDIR/remove" ] || exit 0
    [ "$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" = "$boot_id" ] || exit 1
    pid=''
    candidates=$(atlas_candidates)
    discovery_rc=$?
    last_phase=waiting_process
    if [ "$discovery_rc" -gt 1 ]; then
        last_phase="discovery:rc=$discovery_rc"
        if [ "$last_reason" != "$last_phase" ]; then
            policy_log "Atlas observer discovery failed: rc=$discovery_rc"
            last_reason=$last_phase
        fi
    fi
    for candidate in $candidates; do
        candidate_identity=$(atlas_identity "$candidate")
        identity_rc=$?
        if [ "$identity_rc" -eq 0 ]; then
            pid=$candidate
            last_reason=''
            break
        fi
        reason="$candidate:$(atlas_identity_reason "$identity_rc")"
        last_phase="identity:$reason"
        if [ "$reason" != "$last_reason" ]; then
            policy_log "Atlas observer identity rejected: pid=$candidate rc=$identity_rc reason=$(atlas_identity_reason "$identity_rc")"
            last_reason=$reason
        fi
    done
    if [ -n "$pid" ]; then
        policy_log "Atlas observer candidate verified: pid=$pid attempt=$attempt"
        last_phase=verify
        identity=$(atlas_identity "$pid")
        if atlas_verify "$pid"; then
            confirmed_identity=$(atlas_identity "$pid")
            if [ -n "$identity" ] && [ "$identity" = "$confirmed_identity" ] && [ "$verified_identity" = "$identity" ]; then
                printf '%s|%s|%s\n' "$boot_id" "$pid" "$identity" > "$MODDIR/.policy_state/atlas_verified.tmp"
                mv -f "$MODDIR/.policy_state/atlas_verified.tmp" "$MODDIR/.policy_state/atlas_verified" || exit 1
                policy_log "Atlas file view verified twice; in-memory loading not inferred"
                sh "$MODDIR/service.sh" --check-only
                exit 0
            fi
            if [ "$identity" = "$confirmed_identity" ]; then verified_identity=$identity; else verified_identity=''; fi
        else
            result=$?
            verified_identity=''
            if [ "$result" -ne 2 ]; then
                policy_log "Atlas view guard/verification failed; mismatch retained (no mount repair)"
                sh "$MODDIR/service.sh" --check-only
                exit 1
            fi
            last_phase=identity_changed_before_verification
            policy_log "Atlas observer identity changed before verification: pid=$pid attempt=$attempt"
        fi
    fi
    attempt=$((attempt + 1))
    sleep 1
done
policy_log "Atlas startup verification timed out: phase=$last_phase attempt=$attempt; pending/mismatch retained"
sh "$MODDIR/service.sh" --check-only
