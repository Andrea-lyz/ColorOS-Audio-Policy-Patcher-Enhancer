#!/system/bin/sh
# shellcheck shell=sh
# Generate only; the caller owns source snapshots and bind mounts.
# Arguments: MODDIR SOURCE OUTPUT NORMALIZED_PACKAGES.
[ "$#" -eq 4 ] || exit 1
MODDIR=$1
LOG="$MODDIR/saltmusic.log"
. "$MODDIR/common/policy.sh" || exit 1
policy_transform meta_audio "$2" "$3" "$4"
