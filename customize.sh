#!/system/bin/sh
# shellcheck shell=sh

SKIPMOUNT=false
PROPFILE=false
POSTFSDATA=true
LATESTARTSERVICE=true

on_install() {
  FINAL_MODPATH="/data/adb/modules/SaltMusicEnhance"
  OLD_VERSION=""

  if [ -f "$FINAL_MODPATH/module.prop" ]; then
    OLD_VERSION_CODE=$(grep '^versionCode=' "$FINAL_MODPATH/module.prop" 2>/dev/null | cut -d'=' -f2)
    NEW_VERSION_CODE=$(grep '^versionCode=' "$MODPATH/module.prop" 2>/dev/null | cut -d'=' -f2)

    if [ -n "$OLD_VERSION_CODE" ] && [ -n "$NEW_VERSION_CODE" ]; then
      if [ "$OLD_VERSION_CODE" != "$NEW_VERSION_CODE" ]; then
        OLD_VERSION="upgrade"
      fi
    fi
  fi

  # Clean up state files (but keep original if exists)
  for path in "$MODPATH" "$FINAL_MODPATH"; do
    if [ -d "$path" ]; then
      rm -f "$path/.reboot_count" "$path/.config_hash" "$path/.meta_audio_config_hash" "$path/.update_trigger" "$path/.needs_repatch" 2>/dev/null
      [ -d "$path/system_ext" ] && rm -rf "$path/system_ext" 2>/dev/null
    fi
  done

  # Handle upgrade: preserve packages.txt and original file
  if [ "$OLD_VERSION" = "upgrade" ]; then
    ui_print "* 检测到模块升级"

    # Preserve packages.txt
    if [ -f "$FINAL_MODPATH/packages.txt" ]; then
      cp "$FINAL_MODPATH/packages.txt" "$MODPATH/packages.txt"
      ui_print "* 已保留包名配置"
    fi

    # Preserve original system file (if exists)
    if [ -f "$FINAL_MODPATH/.original_multimedia.xml" ]; then
      cp "$FINAL_MODPATH/.original_multimedia.xml" "$MODPATH/.original_multimedia.xml"
      cp "$FINAL_MODPATH/.original_hash" "$MODPATH/.original_hash" 2>/dev/null
      ui_print "* 已保留原始系统文件副本"
    fi

    if [ -f "$FINAL_MODPATH/.original_meta_audio_policy.xml" ]; then
      cp "$FINAL_MODPATH/.original_meta_audio_policy.xml" "$MODPATH/.original_meta_audio_policy.xml"
      cp "$FINAL_MODPATH/.original_meta_audio_hash" "$MODPATH/.original_meta_audio_hash" 2>/dev/null
      ui_print "* 已保留原始 MetaAudio 策略副本"
    fi
  fi

  # Show current packages
  ui_print "* 当前包名配置:"
  grep -v '^#' "$MODPATH/packages.txt" | grep -v '^$' | while read -r pkg; do
    ui_print "  - $pkg"
  done

  # Apply patch
  ui_print "- 应用多媒体补丁"
  if ! sh "$MODPATH/common/patch_multimedia.sh" "$MODPATH" "install"; then
    ui_print "! 补丁应用失败"
    abort
  fi
  if ! sh "$MODPATH/common/patch_meta_audio.sh" "$MODPATH" "install"; then
    ui_print "! MetaAudio 补丁应用失败"
    abort
  fi
  ui_print "- 补丁应用成功"

  # Update description
  DESC="为ColorOS提供最佳音乐体验 | 修补 Multimedia + MetaAudio 策略 | 编辑packages.txt自定义包名 | 状态: 请重启激活"
  sed -i "s/^description=.*/description=$DESC/" "$MODPATH/module.prop" 2>/dev/null

  ui_print "* 配置文件: /data/adb/modules/SaltMusicEnhance/packages.txt"
  ui_print " "
  ui_print "====================================="
  ui_print "【KernelSU / APatch 用户须知】"
  ui_print "本模块修改的配置文件必须被系统核心框架读取才能生效！"
  ui_print "请务必在 App Profile（超级用户配置）中，"
  ui_print "找到「Android系统」并关闭它的“卸载模块”开关"
  ui_print "（即允许对系统框架挂载模块）！"
  ui_print "否则会导致模块所有空间音频、头部追踪可能失效，"
  ui_print "并反复生成360AI垃圾文件夹！"
  ui_print "====================================="
  ui_print " "
  ui_print "* 请重启激活模块"
}

set_permissions() {
  set_perm "$MODPATH/common/patch_multimedia.sh" 0 0 0755
  set_perm "$MODPATH/common/patch_meta_audio.sh" 0 0 0755
  set_perm "$MODPATH/service.sh" 0 0 0755
  set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
  set_perm "$MODPATH/packages.txt" 0 0 0644
  [ -f "$MODPATH/.original_multimedia.xml" ] && set_perm "$MODPATH/.original_multimedia.xml" 0 0 0644
  [ -f "$MODPATH/.original_meta_audio_policy.xml" ] && set_perm "$MODPATH/.original_meta_audio_policy.xml" 0 0 0644
  [ -d "$MODPATH/system" ] && set_perm_recursive "$MODPATH/system" 0 0 0755 0644
  set_perm "$MODPATH/module.prop" 0 0 0644
}

[ -n "$MODPATH" ] && on_install && set_permissions
