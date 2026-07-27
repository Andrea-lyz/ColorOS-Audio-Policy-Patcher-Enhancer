#!/system/bin/sh
# shellcheck shell=sh

MODDIR=${0%/*}

umask 022

LOG="$MODDIR/saltmusic.log"
REBOOT_MARKER="$MODDIR/.reboot_count"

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
	printf '[%s] service: %s\n' "$(log_time)" "$*" >> "$LOG"
}

[ -f "$LOG" ] && {
	size=$(wc -c < "$LOG" 2>/dev/null)
	[ -n "$size" ] && [ "$size" -gt 131072 ] && rm -f "$LOG"
}

log_msg "Start"

REBOOT_NUM=1
if [ -f "$REBOOT_MARKER" ]; then
	REBOOT_NUM=$(cat "$REBOOT_MARKER" 2>/dev/null)
	case "$REBOOT_NUM" in ''|*[!0-9]*) REBOOT_NUM=0 ;; esac
	REBOOT_NUM=$((REBOOT_NUM + 1))
fi
echo "$REBOOT_NUM" > "$REBOOT_MARKER"

PROP_FILE="$MODDIR/module.prop"
BASE_DESC="为ColorOS提供最佳音乐体验 | 修补 Multimedia + MetaAudio 策略 | 编辑packages.txt自定义包名"
PACKAGES_FILE="$MODDIR/packages.txt"

check_policy() {
	CHECK_NAME="$1"
	CHECK_ONLINE="$2"
	CHECK_SYSEXT="$3"
	CHECK_SYSTEM="$4"
	CHECK_ROGUE="$5"

	CHECK_ACTUAL_TARGET=""
	if [ -f "$CHECK_ONLINE" ]; then
		CHECK_ACTUAL_TARGET="$CHECK_ONLINE"
	elif [ -f "$CHECK_SYSEXT" ]; then
		CHECK_ACTUAL_TARGET="$CHECK_SYSEXT"
	elif [ -f "$CHECK_SYSTEM" ]; then
		CHECK_ACTUAL_TARGET="$CHECK_SYSTEM"
	fi

	CHECK_MOUNT_OK=0
	if [ -n "$CHECK_ACTUAL_TARGET" ]; then
		if mount 2>/dev/null | grep -q "$(basename "$CHECK_ACTUAL_TARGET")"; then
			CHECK_MOUNT_OK=1
			log_msg "Diagnostic: $CHECK_NAME bind mount active on $(basename "$CHECK_ACTUAL_TARGET")"
		else
			log_msg "Diagnostic: $CHECK_NAME bind mount NOT detected on $(basename "$CHECK_ACTUAL_TARGET")"
		fi
	else
		log_msg "Diagnostic: $CHECK_NAME target file not found"
	fi

	CHECK_CONTENT_OK=0
	if [ "$CHECK_MOUNT_OK" -eq 1 ] && [ -f "$PACKAGES_FILE" ]; then
		CHECK_CONTENT_OK=1
		while IFS= read -r pkg || [ -n "$pkg" ]; do
			case "$pkg" in '#'*|'') continue ;; esac
			pkg=$(echo "$pkg" | tr -d '[:space:]')
			if ! grep -q "<name>$pkg</name>" "$CHECK_ACTUAL_TARGET" 2>/dev/null; then
				CHECK_CONTENT_OK=0
				log_msg "Diagnostic: $CHECK_NAME package missing in mounted file: $pkg"
			fi
		done < "$PACKAGES_FILE"
		[ "$CHECK_CONTENT_OK" -eq 1 ] && log_msg "Diagnostic: $CHECK_NAME all packages verified"
	fi

	if [ "$CHECK_ROGUE" = "1" ] && [ "$CHECK_MOUNT_OK" -eq 1 ]; then
		if grep -q '360AI' "$CHECK_ACTUAL_TARGET" 2>/dev/null; then
			log_msg "Diagnostic: $CHECK_NAME 360AI rogue entry still present!"
		else
			log_msg "Diagnostic: $CHECK_NAME rogue entries clean"
		fi
	fi
}

check_policy "Multimedia" \
	"/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml" \
	"/system_ext/etc/Multimedia_Daemon_List.xml" \
	"/system/system_ext/etc/Multimedia_Daemon_List.xml" \
	"1"
MULTIMEDIA_MOUNT_OK="$CHECK_MOUNT_OK"
MULTIMEDIA_CONTENT_OK="$CHECK_CONTENT_OK"

check_policy "MetaAudio" \
	"/data/oplus/multimedia/Meta_Audio_Policy_Online.xml" \
	"/system_ext/etc/Meta_Audio_Policy.xml" \
	"/system/system_ext/etc/Meta_Audio_Policy.xml" \
	"0"
META_AUDIO_MOUNT_OK="$CHECK_MOUNT_OK"
META_AUDIO_CONTENT_OK="$CHECK_CONTENT_OK"

if [ "$MULTIMEDIA_MOUNT_OK" -eq 1 ] && [ "$MULTIMEDIA_CONTENT_OK" -eq 1 ] && [ "$META_AUDIO_MOUNT_OK" -eq 1 ] && [ "$META_AUDIO_CONTENT_OK" -eq 1 ]; then
	STATUS="已激活 ✅"
elif [ "$MULTIMEDIA_MOUNT_OK" -eq 1 ] || [ "$META_AUDIO_MOUNT_OK" -eq 1 ]; then
	STATUS="部分激活或内容异常 ⚠️"
else
	STATUS="未激活 ❌ 请检查是否关闭了KSU卸载模块"
fi

sed -i "s/^description=.*/description=$BASE_DESC | 状态: $STATUS/" "$PROP_FILE" 2>/dev/null
log_msg "Status: $STATUS"
exit 0
