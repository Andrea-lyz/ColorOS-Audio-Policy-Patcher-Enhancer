#!/system/bin/sh
# shellcheck shell=sh

MODDIR="$1"
CALLER="$2"

[ -z "$MODDIR" ] && exit 1

DST="$MODDIR/system/system_ext/etc/Meta_Audio_Policy.xml"
ORIGINAL="$MODDIR/.original_meta_audio_policy.xml"
TMP="$MODDIR/meta_audio_patch.tmp"
LOG="$MODDIR/saltmusic.log"
CONFIG_HASHFILE="$MODDIR/.meta_audio_config_hash"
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

log "MetaAudio patch start (caller: ${CALLER:-unknown})"

if [ "$CALLER" = "install" ]; then
    SRC="/system/system_ext/etc/Meta_Audio_Policy.xml"
    if [ -f "/data/oplus/multimedia/Meta_Audio_Policy_Online.xml" ]; then
        SRC="/data/oplus/multimedia/Meta_Audio_Policy_Online.xml"
    elif [ -f "/system_ext/etc/Meta_Audio_Policy.xml" ]; then
        SRC="/system_ext/etc/Meta_Audio_Policy.xml"
    fi
    if [ -f "$SRC" ]; then
        cp "$SRC" "$ORIGINAL"
        chmod 0644 "$ORIGINAL"
        md5sum "$SRC" 2>/dev/null | awk '{print $1}' > "$MODDIR/.original_meta_audio_hash"
        log "Saved original MetaAudio policy"
    fi
else
    if [ -f "$ORIGINAL" ]; then
        SRC="$ORIGINAL"
        log "Using saved MetaAudio original"
    elif [ -f "/data/oplus/multimedia/Meta_Audio_Policy_Online.xml" ]; then
        SRC="/data/oplus/multimedia/Meta_Audio_Policy_Online.xml"
        log "WARNING: MetaAudio original not found, using online file"
    elif [ -f "/system_ext/etc/Meta_Audio_Policy.xml" ]; then
        SRC="/system_ext/etc/Meta_Audio_Policy.xml"
        log "WARNING: MetaAudio original not found, using system_ext file"
    else
        SRC="/system/system_ext/etc/Meta_Audio_Policy.xml"
        log "WARNING: MetaAudio original not found, using system file"
    fi
fi

[ ! -f "$SRC" ] && { log "ERROR: MetaAudio source missing"; exit 0; }

PACKAGES=""
if [ -f "$CONFIG_FILE" ]; then
    PACKAGES=$(grep -v '^#' "$CONFIG_FILE" | grep -v '^$' | tr '\n' ' ' | tr '\r' ' ')
    log "MetaAudio packages: $PACKAGES"
fi
[ -z "$(echo "$PACKAGES" | tr -d ' ')" ] && PACKAGES="com.salt.music"

CONFIG_HASH=$(echo "$PACKAGES" | md5sum 2>/dev/null | awk '{print $1}')
LAST_CONFIG_HASH=""
[ -f "$CONFIG_HASHFILE" ] && LAST_CONFIG_HASH=$(cat "$CONFIG_HASHFILE")

NEED_PATCH=1
if [ "$CONFIG_HASH" = "$LAST_CONFIG_HASH" ] && [ -f "$DST" ]; then
    ALL_MATCH=1
    for pkg in $PACKAGES; do
        if ! grep -q "<name>$pkg</name>" "$DST" 2>/dev/null; then
            ALL_MATCH=0
            break
        fi
    done
    if [ "$ALL_MATCH" -eq 1 ]; then
        NEED_PATCH=0
        log "MetaAudio no changes, skipping"
    fi
fi

if [ "$NEED_PATCH" -eq 1 ]; then
    if ! grep -q '</filter-conf>' "$SRC" 2>/dev/null; then
        log "ERROR: MetaAudio policy format invalid"
        exit 0
    fi

    log "Applying MetaAudio patch..."
    mkdir -p "$(dirname "$DST")"

    awk -v pkg_string="$PACKAGES" '
    BEGIN {
      target = "com.tencent.qqmusic";
      fallback = "com.heytap.music";
      n = split(pkg_string, raw_pkgs, " ");
      pkg_count = 0;
      for (i = 1; i <= n; i++) {
        if (raw_pkgs[i] != "") {
          pkg_list[++pkg_count] = raw_pkgs[i];
        }
      }
      in_item = 0;
      item_count = 0;
      template_count = 0;
      fallback_count = 0;
    }
    {
      lines[NR] = $0;

      if (match($0, /<name>[^<]+<\/name>/)) {
        pkg = $0;
        sub(/^.*<name>/, "", pkg);
        sub(/<\/name>.*$/, "", pkg);
        existing[pkg] = 1;
      }

      if ($0 ~ /<MetaAudioItem>/) {
        in_item = 1;
        item_count = 0;
        has_target = 0;
        has_fallback = 0;
      }

      if (in_item == 1) {
        item_lines[++item_count] = $0;
        if (index($0, "<name>" target "</name>") > 0) has_target = 1;
        if (index($0, "<name>" fallback "</name>") > 0) has_fallback = 1;
      }

      if (in_item == 1 && $0 ~ /<\/MetaAudioItem>/) {
        if (has_target == 1 && template_count == 0) {
          for (i = 1; i <= item_count; i++) template[++template_count] = item_lines[i];
        } else if (has_fallback == 1 && fallback_count == 0) {
          for (i = 1; i <= item_count; i++) fallback_template[++fallback_count] = item_lines[i];
        }
        in_item = 0;
      }
    }
    END {
      if (template_count == 0 && fallback_count > 0) {
        for (i = 1; i <= fallback_count; i++) template[++template_count] = fallback_template[i];
      }

      inserted = 0;
      for (line_no = 1; line_no <= NR; line_no++) {
        if (inserted == 0 && lines[line_no] ~ /<\/filter-conf>/) {
          for (i = 1; i <= pkg_count; i++) {
            p = pkg_list[i];
            if (p == "" || existing[p] == 1) continue;

            if (template_count > 0) {
              for (j = 1; j <= template_count; j++) {
                out = template[j];
                if (out ~ /<name>[^<]+<\/name>/) {
                  sub(/<name>[^<]+<\/name>/, "<name>" p "</name>", out);
                }
                print out;
              }
            } else {
              print "    <MetaAudioItem>";
              print "        <name>" p "</name>";
              print "        <scene>2</scene>";
              print "        <denyFast>false</denyFast>";
              print "        <voipApp>false</voipApp>";
              print "        <pos>0.0, 0.0, 0.0</pos>";
              print "        <fadeInStyle>0</fadeInStyle>";
              print "        <fadeOutStyle>0</fadeOutStyle>";
              print "    </MetaAudioItem>";
            }
            existing[p] = 1;
          }
          inserted = 1;
        }
        print lines[line_no];
      }
    }' "$SRC" > "$TMP"

    VERIFY_OK=1
    for pkg in $PACKAGES; do
        if ! grep -q "<name>$pkg</name>" "$TMP" 2>/dev/null; then
            log "ERROR: MetaAudio $pkg missing"
            VERIFY_OK=0
        fi
    done

    if [ "$VERIFY_OK" -eq 1 ]; then
        mv "$TMP" "$DST"
        chmod 0644 "$DST"
        log "MetaAudio patch applied"
    else
        rm -f "$TMP"
        exit 1
    fi

    echo "$CONFIG_HASH" > "$CONFIG_HASHFILE"
fi

log "MetaAudio complete"
