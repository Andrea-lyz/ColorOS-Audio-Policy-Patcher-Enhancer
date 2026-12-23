#!/system/bin/sh
# shellcheck shell=sh
# Preserve the installed configuration and leave live module files untouched.

SKIPMOUNT=false
PROPFILE=false
POSTFSDATA=true
LATESTARTSERVICE=true

on_install() {
  MODULES="${POLICY_MODULES:-/data/adb/modules}"
  INSTALLED="$MODULES/coloros_music_enhance"
  LEGACY="$MODULES/SaltMusicEnhance"
  DOLBY="$MODULES/dolby_pjz110_fix"
  MODDIR="$MODPATH"
  LOG="$MODDIR/enhance.log"

  # Before the first reboot KernelSU keeps only module.prop in modules/, so look for the
  # configuration itself. Versions before 4.0.0 used another ID.
  FINAL_MODPATH="$INSTALLED"
  if [ ! -f "$INSTALLED/packages.txt" ] && [ -f "$LEGACY/packages.txt" ]; then
    FINAL_MODPATH="$LEGACY"
    ui_print "* 从旧版 Salt Music音频增强 搬来设置"
  fi

  # Preserve configuration even on a same-version reinstall. Never alter the live module.
  if [ "$FINAL_MODPATH" != "$MODPATH" ] && [ -d "$FINAL_MODPATH" ]; then
    if [ -f "$FINAL_MODPATH/packages.txt" ]; then
      cp "$FINAL_MODPATH/packages.txt" "$MODPATH/packages.txt" || abort "! 无法保留包名配置"
      ui_print "* 已保留包名配置"
    fi
    if [ -f "$FINAL_MODPATH/apps.conf" ]; then
      cp "$FINAL_MODPATH/apps.conf" "$MODPATH/apps.conf" || abort "! 无法保留播放器直通设置"
    fi
    mkdir -p "$MODPATH/.policy_state" || abort "! 无法创建策略状态目录"
    for file in .original_multimedia.xml .original_hash .original_meta_audio_policy.xml .original_meta_audio_hash; do
      if [ -f "$FINAL_MODPATH/$file" ]; then
        cp "$FINAL_MODPATH/$file" "$MODPATH/$file" || abort "! 无法保留原始策略副本"
      fi
    done
    for file in "$FINAL_MODPATH/.policy_state/"*.source.xml; do
      [ -f "$file" ] || continue
      cp "$file" "$MODPATH/.policy_state/$(basename "$file")" || abort "! 无法保留原始策略副本"
    done
  fi

  # 88.2 kHz direct output lived in the Dolby module up to 1.5.6; keep the choice made there.
  for file in "$INSTALLED/config.conf" "$DOLBY/config.conf"; do
    direct=$(sed -n 's/^DIRECT_88K=\([01]\).*/\1/p' "$file" 2>/dev/null | tail -n 1)
    [ -n "$direct" ] || continue
    sed -i "s/^DIRECT_88K=.*/DIRECT_88K=$direct/" "$MODPATH/config.conf" || abort "! 无法保留直通设置"
    break
  done

  . "$MODDIR/common/policy.sh" || abort "! 策略辅助脚本缺失"
  volume=$(sed -n 's/^DIRECT_VOLUME=\([^[:space:]#]*\).*/\1/p' "$INSTALLED/config.conf" 2>/dev/null | tail -n 1)
  case "$volume" in
    off|[-+0-9]|[-+0-9][0-9]|[-+][0-9][0-9])
      sed -i "s/^DIRECT_VOLUME=.*/DIRECT_VOLUME=$volume/" "$MODPATH/config.conf" || abort "! 无法保留直通音量设置" ;;
  esac

  if grep -q '^LAB_DIRECT_ALL=1' "$INSTALLED/config.conf" 2>/dev/null; then
    sed -i 's/^LAB_DIRECT_ALL=.*/LAB_DIRECT_ALL=1/' "$MODPATH/config.conf" || abort "! 无法保留实验室功能设置"
  fi
  if grep -q '^RESAMPLER_HQ=0' "$INSTALLED/config.conf" 2>/dev/null; then
    sed -i 's/^RESAMPLER_HQ=.*/RESAMPLER_HQ=0/' "$MODPATH/config.conf" || abort "! 无法保留重采样设置"
  fi
  for key in STEREO_SPATIAL STEREO_SPATIAL_OFF; do
    stereo=$(sed -n "s/^$key=\([A-Za-z0-9_. ]*\).*/\1/p" "$INSTALLED/config.conf" 2>/dev/null | tail -n 1)
    [ -n "$stereo" ] || continue
    sed -i "s/^$key=.*/$key=$stereo/" "$MODPATH/config.conf" || abort "! 无法保留双声道空间音频设置"
  done
  template=$(sed -n 's/^POLICY_TEMPLATE=\([a-z]*\).*/\1/p' "$INSTALLED/config.conf" 2>/dev/null | tail -n 1)
  case "$template" in
    qqmusic|heytap|netease)
      sed -i "s/^POLICY_TEMPLATE=.*/POLICY_TEMPLATE=$template/" "$MODPATH/config.conf" || abort "! 无法保留模板设置" ;;
  esac

  . "$MODDIR/common/direct.sh" || abort "! 直通辅助脚本缺失"
  policy_nomount_ready || abort "! 请先启用 NoMount 元模块并重启，再安装本模块"
  packages=$(policy_packages "$MODPATH/packages.txt") || abort "! 包名配置无效，请检查 packages.txt"
  ui_print "* 当前包名配置:"
  printf '%s\n' "$packages" | while IFS= read -r pkg; do ui_print "  - $pkg"; done

  ui_print "- 分别准备系统与在线策略补丁"
  policy_prepare_all install || abort "! 策略准备失败，请检查 enhance.log"
  if [ -s "$MODDIR/.policy_state/manifest" ]; then
    ui_print "- 策略补丁已生成，重启后交由 NoMount 生效"
    if [ -s "$MODDIR/.policy_state/errors" ]; then
      ui_print "* 部分策略暂不可用或等待重启，请查看 enhance.log"
    fi
  elif grep -q '|2$' "$MODDIR/.policy_state/errors"; then
    ui_print "* 检测到现有挂载或重定向，补丁将在下次开机生成"
  else
    abort "! 没有可用的策略补丁，请检查系统策略及 enhance.log"
  fi

  if [ "$(direct_setting)" = 0 ]; then
    ui_print "* 直通：设置为关闭，可在 config.conf 里打开"
  elif direct_supported "$INSTALLED"; then
    ui_print "- 播放器申请直通时，88.2kHz 起直通（系统原本 96kHz 起）"
    ui_print "- 不申请直通的播放器（如 Tidal）：在 KernelSU 里点开本模块，选“直通”"
    if [ "$(direct_volume_setting)" = off ]; then
      ui_print "* 扬声器直通音量补偿：设置为关闭，可在 config.conf 里打开"
    else
      ui_print "- 扬声器直通按音量档位自动补偿音量，可在同一页面微调或关"
    fi
  else
    ui_print "* 系统音频库和适配的版本不同，直通功能不改，其他功能照常"
  fi

  DESC="为ColorOS提供最佳音乐体验 | 修补 Multimedia + MetaAudio 策略 | 扬声器和 USB DAC 直通 | 点开模块选应用和播放器直通 | 状态: 请重启检查"
  sed -i "s/^description=.*/description=$DESC/" "$MODPATH/module.prop" 2>/dev/null
  ui_print "* 在 KernelSU 里点开本模块可以选应用；名单存在 $INSTALLED/packages.txt"
  ui_print "* 请重启完成 NoMount 策略交付与检查；旧版挂载将在重启后清除"
}

set_permissions() {
  set_perm_recursive "$MODPATH/common" 0 0 0755 0644
  set_perm "$MODPATH/common/patch_multimedia.sh" 0 0 0755
  set_perm "$MODPATH/common/patch_meta_audio.sh" 0 0 0755
  set_perm "$MODPATH/common/policy.sh" 0 0 0755
  set_perm "$MODPATH/common/nomount.sh" 0 0 0755
  set_perm "$MODPATH/common/atlas.sh" 0 0 0755
  set_perm "$MODPATH/common/watch_atlas.sh" 0 0 0755
  set_perm "$MODPATH/common/reload.dex" 0 0 0644
  set_perm "$MODPATH/service.sh" 0 0 0755
  set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
  set_perm "$MODPATH/post-mount.sh" 0 0 0755
  set_perm "$MODPATH/packages.txt" 0 0 0644
  set_perm "$MODPATH/config.conf" 0 0 0644
  set_perm "$MODPATH/apps.conf" 0 0 0644
  set_perm_recursive "$MODPATH/webroot" 0 0 0755 0644
  set_perm "$MODPATH/module.prop" 0 0 0644
  [ ! -d "$MODPATH/.policy_state" ] || set_perm_recursive "$MODPATH/.policy_state" 0 0 0755 0644
  [ ! -d "$MODPATH/policy" ] || set_perm_recursive "$MODPATH/policy" 0 0 0755 0644
}

# Last step only: a failed installation must leave the old module working.
retire_legacy() {
  [ -d "$LEGACY" ] || return 0
  if touch "$LEGACY/remove"; then
    ui_print "* 旧版 Salt Music音频增强 会在重启时自动卸载，设置已搬过来"
  else
    ui_print "! 请在重启前手动卸载旧版 Salt Music音频增强"
  fi
}

[ -n "$MODPATH" ] && on_install && set_permissions && retire_legacy
