#!/system/bin/sh
# shellcheck shell=sh

MODDIR="$1"
CALLER="$2"

[ -z "$MODDIR" ] && exit 1

# Paths
DST="$MODDIR/system/system_ext/etc/Multimedia_Daemon_List.xml"
ORIGINAL="$MODDIR/.original_multimedia.xml"
TMP="$MODDIR/patch.tmp"
LOG="$MODDIR/saltmusic.log"
CONFIG_HASHFILE="$MODDIR/.config_hash"
CONFIG_FILE="$MODDIR/packages.txt"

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

log() {
    echo "[$(log_time)] $1" >> "$LOG"
}

# Clean log on install
[ "$CALLER" = "install" ] && rm -f "$LOG"

log "Patch start (caller: ${CALLER:-unknown})"

# Determine source file
# During install: use system file directly and save a copy
# During service: use saved original copy
if [ "$CALLER" = "install" ]; then
    SRC="/system/system_ext/etc/Multimedia_Daemon_List.xml"
    if [ -f "/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml" ]; then
        SRC="/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml"
    elif [ -f "/system_ext/etc/Multimedia_Daemon_List.xml" ]; then
        SRC="/system_ext/etc/Multimedia_Daemon_List.xml"
    fi
    if [ -f "$SRC" ]; then
        # Save original for future use
        cp "$SRC" "$ORIGINAL"
        chmod 0644 "$ORIGINAL"
        md5sum "$SRC" 2>/dev/null | awk '{print $1}' > "$MODDIR/.original_hash"
        log "Saved original system file"
    fi
else
    # Use saved original, fallback to system file
    if [ -f "$ORIGINAL" ]; then
        SRC="$ORIGINAL"
        log "Using saved original"
    else
        SRC="/system/system_ext/etc/Multimedia_Daemon_List.xml"
        log "WARNING: Original not found, using system file"
    fi
fi

[ ! -f "$SRC" ] && { log "ERROR: Source missing"; exit 0; }

# Load packages (skip comments and empty lines)
PACKAGES=""
if [ -f "$CONFIG_FILE" ]; then
    PACKAGES=$(grep -v '^#' "$CONFIG_FILE" | grep -v '^$' | tr '\n' ' ' | tr '\r' ' ')
    log "Packages: $PACKAGES"
fi
[ -z "$(echo "$PACKAGES" | tr -d ' ')" ] && PACKAGES="com.salt.music"

# Calculate config hash
CONFIG_HASH=$(echo "$PACKAGES" | md5sum 2>/dev/null | awk '{print $1}')
LAST_CONFIG_HASH=""
[ -f "$CONFIG_HASHFILE" ] && LAST_CONFIG_HASH=$(cat "$CONFIG_HASHFILE")

# Check if patch needed
NEED_PATCH=1
if [ "$CONFIG_HASH" = "$LAST_CONFIG_HASH" ] && [ -f "$DST" ]; then
    # Verify ALL and ONLY configured packages exist
    ALL_MATCH=1
    for pkg in $PACKAGES; do
        if ! grep -q "<name>$pkg</name>" "$DST" 2>/dev/null; then
            ALL_MATCH=0
            break
        fi
    done
    if [ "$ALL_MATCH" -eq 1 ]; then
        # Force repatch to clean up rogue directories if upgrading from older version
        if grep -E -q '360AI.*4e91|MyAppImages' "$DST" 2>/dev/null; then
            log "Rogue directory config found, forcing patch to clean up..."
            NEED_PATCH=1
        else
            NEED_PATCH=0
            log "No changes, skipping"
        fi
    fi
fi

if [ "$NEED_PATCH" -eq 1 ]; then
    if ! grep -q '<name>com.tencent.qqmusic</name>' "$SRC" 2>/dev/null; then
        log "Template not found, copying original"
        mkdir -p "$(dirname "$DST")"
        cp "$SRC" "$DST"
        chmod 0644 "$DST"
    else
        log "Applying patch..."

        # Check if OEM file contains the rogue directories and log accordingly
        if grep -E -q '360AI.*4e91' "$SRC" 2>/dev/null; then
            log "Removing 360AI rogue configuration..."
        fi

        mkdir -p "$(dirname "$DST")"

        # AWK: Start from clean original, add only configured packages
        awk -v pkg_string="$PACKAGES" '
        BEGIN {
          target = "com.tencent.qqmusic";
          n = split(pkg_string, pkgs, " ");
          for (i = 1; i <= n; i++) pkg_list[i] = pkgs[i];
          pkg_count = n;
          current = "";
          capture_attr = 0;
          target_section = "";
          skip_rogue = 0;
        }
        {
          line = $0;

          # Skip 360AI completely
          if (line ~ /360AI.*4e91/) {
            skip_rogue = 1;
            next;
          }
          if (skip_rogue == 1) {
            # Delete its comments/empty lines until its attribute is cleared
            if (line ~ /<attribute>/) {
              skip_rogue = 0;
              next;
            }
            if (line ~ /<!--/ || line ~ /^[[:space:]]*$/) {
              next;
            }
          }

          if (match(line, /^[[:space:]]*<[A-Za-z0-9_-]+>$/)) {
            current = line;
            gsub(/^[[:space:]]*</, "", current);
            gsub(/>$/, "", current);
          }
          else if (match(line, /^[[:space:]]*<\/[A-Za-z0-9_-]+>$/)) {
            closing = line;
            gsub(/^[[:space:]]*<\//, "", closing);
            gsub(/>$/, "", closing);

            if (attr_to_copy[closing] != "") {
              for (i = 1; i <= pkg_count; i++) {
                p = pkg_list[i];
                printf "\n        <name>%s</name>\n%s\n\n", p, attr_to_copy[closing];
              }
              attr_to_copy[closing] = "";
            }

            print line;
            if (current == closing) current = "";
            next;
          }

          if (capture_attr && current == target_section) {
            if (match(line, /<attribute>.*<\/attribute>/)) {
              attr_to_copy[current] = line;
              capture_attr = 0;
            } else if (match(line, /<name>/)) {
              capture_attr = 0;
            }
          }

          print line;

          if (current != "" && index(line, "<name>" target "</name>") > 0) {
            target_section = current;
            capture_attr = 1;
          }
        }' "$SRC" > "$TMP"

        # Verify all packages exist
        VERIFY_OK=1
        for pkg in $PACKAGES; do
            if ! grep -q "<name>$pkg</name>" "$TMP" 2>/dev/null; then
                log "ERROR: $pkg missing"
                VERIFY_OK=0
            fi
        done

        if [ "$VERIFY_OK" -eq 1 ]; then
            mv "$TMP" "$DST"
            chmod 0644 "$DST"
            log "Patch applied"
        else
            rm -f "$TMP"
            exit 1
        fi
    fi

    # Save config hash
    echo "$CONFIG_HASH" > "$CONFIG_HASHFILE"
fi

log "Complete"
