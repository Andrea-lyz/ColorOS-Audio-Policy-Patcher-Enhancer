#!/system/bin/sh
# shellcheck shell=sh
# Preserve the installed configuration and leave live module files untouched.

SKIPMOUNT=false
PROPFILE=false
POSTFSDATA=true
LATESTARTSERVICE=true

on_install() {
  FINAL_MODPATH="/data/adb/modules/SaltMusicEnhance"
  MODDIR="$MODPATH"
  LOG="$MODDIR/saltmusic.log"

  # Preserve configuration even on a same-version reinstall. Never alter the live module.
  if [ "$FINAL_MODPATH" != "$MODPATH" ] && [ -d "$FINAL_MODPATH" ]; then
    if [ -f "$FINAL_MODPATH/packages.txt" ]; then
      cp "$FINAL_MODPATH/packages.txt" "$MODPATH/packages.txt" || abort "! 无法保留包名配置"
      ui_print "* 已保留包名配置"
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

  . "$MODDIR/common/policy.sh" || abort "! 策略辅助脚本缺失"
  policy_nomount_ready || abort "! 请先启用 NoMount 元模块并重启，再安装本模块"
  packages=$(policy_packages "$MODPATH/packages.txt") || abort "! 包名配置无效，请检查 packages.txt"
  ui_print "* 当前包名配置:"
  printf '%s\n' "$packages" | while IFS= read -r pkg; do ui_print "  - $pkg"; done

  ui_print "- 分别准备系统与在线策略补丁"
  policy_prepare_all install || abort "! 策略准备失败，请检查 saltmusic.log"
  if [ -s "$MODDIR/.policy_state/manifest" ]; then
    ui_print "- 策略补丁已生成，重启后交由 NoMount 生效"
    if [ -s "$MODDIR/.policy_state/errors" ]; then
      ui_print "* 部分策略暂不可用或等待重启，请查看 saltmusic.log"
    fi
  elif grep -q '|2$' "$MODDIR/.policy_state/errors"; then
    ui_print "* 检测到现有挂载或重定向，补丁将在下次开机生成"
  else
    abort "! 没有可用的策略补丁，请检查系统策略及 saltmusic.log"
  fi

  DESC="为ColorOS提供最佳音乐体验 | 修补 Multimedia + MetaAudio 策略 | 编辑packages.txt自定义包名 | 状态: 请重启检查"
  sed -i "s/^description=.*/description=$DESC/" "$MODPATH/module.prop" 2>/dev/null
  ui_print "* 配置文件: /data/adb/modules/SaltMusicEnhance/packages.txt"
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
  set_perm "$MODPATH/service.sh" 0 0 0755
  set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
  set_perm "$MODPATH/post-mount.sh" 0 0 0755
  set_perm "$MODPATH/packages.txt" 0 0 0644
  set_perm "$MODPATH/module.prop" 0 0 0644
  [ ! -d "$MODPATH/.policy_state" ] || set_perm_recursive "$MODPATH/.policy_state" 0 0 0755 0644
  [ ! -d "$MODPATH/policy" ] || set_perm_recursive "$MODPATH/policy" 0 0 0755 0644
}

[ -n "$MODPATH" ] && on_install && set_permissions
