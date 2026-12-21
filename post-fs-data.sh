#!/system/bin/sh
# shellcheck shell=sh
# NoMount may initialize later in the same synchronous post-fs-data loop.
MODDIR=$(cd "$(dirname "$0")" && pwd) || exit 0
LOG="$MODDIR/enhance.log"
umask 022
. "$MODDIR/common/policy.sh" || exit 0

mkdir -p "$MODDIR/.policy_state" || exit 0
state="$MODDIR/.policy_state"
boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
if [ -z "$boot_id" ]; then policy_log "ERROR: boot identity unavailable"; exit 0; fi
last_boot=''
[ ! -f "$state/boot_id" ] || last_boot=$(cat "$state/boot_id")
if [ "$last_boot" = "$boot_id" ]; then
    policy_log "Early-boot preparation already attempted; reboot before retrying"
    exit 0
fi
policy_meta_clean
( . "$MODDIR/common/direct.sh" && . "$MODDIR/common/resampler.sh" && resampler_apply )
# Prevent a later metamount scan from publishing previous-boot files,
# including when NoMount is disabled or preparation fails.
policy_delivery_clear_tree || exit 0
printf '%s\n' "$boot_id" > "$state/boot_id" || exit 0
policy_log "Early stage complete; NoMount preparation deferred to post-mount"
exit 0
