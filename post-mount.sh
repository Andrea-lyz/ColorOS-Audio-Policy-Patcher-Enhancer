#!/system/bin/sh
# shellcheck shell=sh
# Run after the metamodule has initialized and scanned the cleared system tree.
MODDIR=$(cd "$(dirname "$0")" && pwd) || exit 0
LOG="$MODDIR/enhance.log"
umask 022
. "$MODDIR/common/policy.sh" || exit 0
. "$MODDIR/common/direct.sh" || exit 0
state="$MODDIR/.policy_state"
boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
[ -n "$boot_id" ] || exit 0
[ ! -e "$MODDIR/disable" ] && [ ! -e "$MODDIR/remove" ] || exit 0
[ "$(cat "$state/boot_id" 2>/dev/null)" = "$boot_id" ] || {
    policy_log "ERROR: early cleanup not completed for this boot"; exit 0;
}
[ "$(cat "$state/complete" 2>/dev/null)" != "$boot_id" ] || exit 0
lock="$state/delivery.$boot_id.lock"
mkdir "$lock" 2>/dev/null || exit 0
trap 'rmdir "$lock" 2>/dev/null' 0
trap 'exit 1' 1 2 3 15
if ! policy_nomount_ready; then
    policy_log "NoMount not ready at post-mount; late service may retry without mount fallback"
    exit 0
fi
if policy_legacy_active; then
    policy_log "ERROR: old module $POLICY_LEGACY_ID is still active; uninstall it to avoid delivery conflicts"
fi
direct_apply "$boot_id"
policy_log "Post-mount preparation start (NoMount)"
if ! policy_prepare_all boot; then
    policy_log "ERROR: preparation did not complete; no new rules applied"
    exit 0
fi
policy_config_hash > "$state/applied"
policy_stereo > "$state/stereo"
policy_nomount_apply || { policy_log "ERROR: NoMount delivery did not complete"; exit 0; }
printf '%s\n' "$boot_id" > "$state/complete.tmp" &&
    mv -f "$state/complete.tmp" "$state/complete" || exit 0
policy_log "Post-mount preparation complete (NoMount)"
sh "$MODDIR/common/watch_atlas.sh" "$MODDIR" >/dev/null 2>&1 &
exit 0
