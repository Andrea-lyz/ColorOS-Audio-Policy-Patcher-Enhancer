#!/system/bin/sh
# shellcheck shell=sh
# post-fs-data.sh - Runs early in boot, before zygote starts
# 1. Check/update saved original file
# 2. Generate patch if needed (BEFORE bind mount!)
# 3. Perform bind mount

MODDIR=${0%/*}

LOG="$MODDIR/saltmusic.log"
PATCHED_FILE="$MODDIR/system/system_ext/etc/Multimedia_Daemon_List.xml"
ORIGINAL_FILE="$MODDIR/.original_multimedia.xml"
ORIGINAL_HASH_FILE="$MODDIR/.original_hash"
META_PATCHED_FILE="$MODDIR/system/system_ext/etc/Meta_Audio_Policy.xml"
META_ORIGINAL_FILE="$MODDIR/.original_meta_audio_policy.xml"
META_ORIGINAL_HASH_FILE="$MODDIR/.original_meta_audio_hash"

TARGET_SYSEXT="/system_ext/etc/Multimedia_Daemon_List.xml"
TARGET_SYSTEM="/system/system_ext/etc/Multimedia_Daemon_List.xml"
TARGET_ONLINE="/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml"
META_TARGET_SYSEXT="/system_ext/etc/Meta_Audio_Policy.xml"
META_TARGET_SYSTEM="/system/system_ext/etc/Meta_Audio_Policy.xml"
META_TARGET_ONLINE="/data/oplus/multimedia/Meta_Audio_Policy_Online.xml"

log_time() {
    ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)
    case "$ts" in
        1970-*)
            uptime=$(cut -d. -f1 /proc/uptime 2>/dev/null)
            [ -n "$uptime" ] && ts="boot+${uptime}s" || ts="boot"
            ;;
        '')
            ts="boot"
            ;;
    esac
    printf '%s' "$ts"
}

log_msg() {
    printf '[%s] post-fs-data: %s\n' "$(log_time)" "$*" >> "$LOG"
}

log_msg "Start"

# Determine system file location (before any mount)
# Priority: Online (Cloud) > System Ext > System
SYS_FILE=""
if [ -f "$TARGET_ONLINE" ]; then
    SYS_FILE="$TARGET_ONLINE"
elif [ -f "$TARGET_SYSTEM" ]; then
    SYS_FILE="$TARGET_SYSTEM"
elif [ -f "$TARGET_SYSEXT" ]; then
    SYS_FILE="$TARGET_SYSEXT"
fi

if [ -z "$SYS_FILE" ]; then
    log_msg "ERROR: System file not found"
    exit 0
fi

# Check if system file or original was updated
CURRENT_HASH=$(md5sum "$SYS_FILE" 2>/dev/null | awk '{print $1}')
SAVED_HASH=""
[ -f "$ORIGINAL_HASH_FILE" ] && SAVED_HASH=$(cat "$ORIGINAL_HASH_FILE")

NEED_UPDATE_ORIGINAL=0

if [ ! -f "$ORIGINAL_FILE" ]; then
    log_msg "Original missing, saving"
    NEED_UPDATE_ORIGINAL=1
elif [ -n "$CURRENT_HASH" ] && [ "$CURRENT_HASH" != "$SAVED_HASH" ]; then
    log_msg "System file updated"
    NEED_UPDATE_ORIGINAL=1
fi

if [ "$NEED_UPDATE_ORIGINAL" -eq 1 ]; then
    cp "$SYS_FILE" "$ORIGINAL_FILE" 2>/dev/null
    chmod 0644 "$ORIGINAL_FILE" 2>/dev/null
    echo "$CURRENT_HASH" > "$ORIGINAL_HASH_FILE"
    rm -f "$MODDIR/.config_hash"  # Force repatch
    log_msg "Original saved"
fi

# ===== Generate patch BEFORE bind mount =====
sh "$MODDIR/common/patch_multimedia.sh" "$MODDIR" "post-fs-data"

# Now perform bind mount with updated patch
if [ ! -f "$PATCHED_FILE" ]; then
    log_msg "ERROR: Patched file not found"
    exit 0
fi

TARGET=""
if [ -f "$TARGET_SYSEXT" ]; then
    TARGET="$TARGET_SYSEXT"
elif [ -f "$TARGET_SYSTEM" ]; then
    TARGET="$TARGET_SYSTEM"
fi

# Check if already mounted (for base system file)
if mount | grep -q "$TARGET"; then
    log_msg "Already mounted base system file"
else
    # Perform bind mount for base system file
    if mount --bind "$PATCHED_FILE" "$TARGET" 2>/dev/null; then
        log_msg "Bind mount applied to system file"
        grep -q '<name>com.salt.music</name>' "$TARGET" 2>/dev/null && log_msg "Verified system file"
    else
        log_msg "ERROR: Bind mount failed for system file"
    fi
fi

# Also mount over online cloud file if it exists!
if [ -f "$TARGET_ONLINE" ]; then
    if mount | grep -q "$TARGET_ONLINE"; then
        log_msg "Already mounted online file"
    else
        if mount --bind "$PATCHED_FILE" "$TARGET_ONLINE" 2>/dev/null; then
            log_msg "Bind mount applied to online cloud file"
            grep -q '<name>com.salt.music</name>' "$TARGET_ONLINE" 2>/dev/null && log_msg "Verified online file"
        else
            log_msg "ERROR: Bind mount failed for online cloud file"
        fi
    fi
fi

# ===== MetaAudio policy patch =====
META_SYS_FILE=""
if [ -f "$META_TARGET_ONLINE" ]; then
    META_SYS_FILE="$META_TARGET_ONLINE"
elif [ -f "$META_TARGET_SYSTEM" ]; then
    META_SYS_FILE="$META_TARGET_SYSTEM"
elif [ -f "$META_TARGET_SYSEXT" ]; then
    META_SYS_FILE="$META_TARGET_SYSEXT"
fi

if [ -z "$META_SYS_FILE" ]; then
    log_msg "MetaAudio policy not found"
    exit 0
fi

META_CURRENT_HASH=$(md5sum "$META_SYS_FILE" 2>/dev/null | awk '{print $1}')
META_SAVED_HASH=""
[ -f "$META_ORIGINAL_HASH_FILE" ] && META_SAVED_HASH=$(cat "$META_ORIGINAL_HASH_FILE")

META_NEED_UPDATE_ORIGINAL=0

if [ ! -f "$META_ORIGINAL_FILE" ]; then
    log_msg "MetaAudio original missing, saving"
    META_NEED_UPDATE_ORIGINAL=1
elif [ -n "$META_CURRENT_HASH" ] && [ "$META_CURRENT_HASH" != "$META_SAVED_HASH" ]; then
    log_msg "MetaAudio system file updated"
    META_NEED_UPDATE_ORIGINAL=1
fi

if [ "$META_NEED_UPDATE_ORIGINAL" -eq 1 ]; then
    cp "$META_SYS_FILE" "$META_ORIGINAL_FILE" 2>/dev/null
    chmod 0644 "$META_ORIGINAL_FILE" 2>/dev/null
    echo "$META_CURRENT_HASH" > "$META_ORIGINAL_HASH_FILE"
    rm -f "$MODDIR/.meta_audio_config_hash"
    log_msg "MetaAudio original saved"
fi

sh "$MODDIR/common/patch_meta_audio.sh" "$MODDIR" "post-fs-data"

if [ ! -f "$META_PATCHED_FILE" ]; then
    log_msg "ERROR: Patched MetaAudio policy not found"
    exit 0
fi

META_TARGET=""
if [ -f "$META_TARGET_SYSEXT" ]; then
    META_TARGET="$META_TARGET_SYSEXT"
elif [ -f "$META_TARGET_SYSTEM" ]; then
    META_TARGET="$META_TARGET_SYSTEM"
fi

if [ -n "$META_TARGET" ]; then
    if mount | grep -q "$META_TARGET"; then
        log_msg "Already mounted MetaAudio system file"
    else
        if mount --bind "$META_PATCHED_FILE" "$META_TARGET" 2>/dev/null; then
            log_msg "Bind mount applied to MetaAudio system file"
            grep -q '<name>com.salt.music</name>' "$META_TARGET" 2>/dev/null && log_msg "Verified MetaAudio system file"
        else
            log_msg "ERROR: Bind mount failed for MetaAudio system file"
        fi
    fi
fi

if [ -f "$META_TARGET_ONLINE" ]; then
    if mount | grep -q "$META_TARGET_ONLINE"; then
        log_msg "Already mounted MetaAudio online file"
    else
        if mount --bind "$META_PATCHED_FILE" "$META_TARGET_ONLINE" 2>/dev/null; then
            log_msg "Bind mount applied to MetaAudio online file"
            grep -q '<name>com.salt.music</name>' "$META_TARGET_ONLINE" 2>/dev/null && log_msg "Verified MetaAudio online file"
        else
            log_msg "ERROR: Bind mount failed for MetaAudio online file"
        fi
    fi
fi

exit 0
