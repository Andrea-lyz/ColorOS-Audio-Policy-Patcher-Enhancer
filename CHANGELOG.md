# 更新日志 | Changelog

## v3.2.1

发布日期 | Release date: 2026-10-16

### 中文

- 移除 `skip_mount` 和策略文件的真实 bind mount，改用 NoMount 元模块的 VFS 规则，避免 Android 17 隔离进程视图暴露本模块创建的根挂载记录。
- 修复开机时序：早期阶段只清理本模块生成的旧系统 XML；NoMount 初始化并完成扫描后，再准备策略并交付 Multimedia 系统/在线策略和 MetaAudio 系统策略。在线 `/data` 目标通过 NoMount API 显式注册。
- Atlas 核验改为只读，不进入或修改其命名空间。状态检查精确核对 NoMount 规则、策略哈希、system_server、audioserver 和 Atlas 文件视图；NoMount 不可用时明确失败，不回退真实挂载。
- PJZ110（ColorOS 17 / Android 17）冷启动实机核验通过。Salt 播放期间的运行日志显示 MetaAudio `IsSpat(Y)`；AudioFlinger 有活动 Salt 音轨，系统 Spatializer 和 Relative World 头部追踪均已启用。
- 61 项本地回归通过，覆盖启动时序、NoMount 规则和失败保护、Atlas 核验及 OEM XML 生成。

**兼容与升级：**需要先启用 NoMount 元模块；以 KernelSU + NoMount 为验收配置，APatch 尚未完整验证，传统 Magisk 挂载不再支持。升级后重启以清除旧版挂载；停用或卸载模块后也需重启。不要只通过 NoMount WebUI 热切换本模块，在线策略规则需要模块启动脚本重新注册。

### English

- Removes `skip_mount` and real policy bind mounts. Policy files are delivered through NoMount VFS rules, preventing this module's root mount records from appearing in Android 17 isolated process views.
- Fixes boot ordering: the early stage only clears this module's previous system XML files. Policy generation and delivery run after NoMount initializes and scans modules. The system and online Multimedia policies and system MetaAudio policy are delivered; the online `/data` target is registered explicitly through the NoMount API.
- Atlas verification is read-only and never enters or changes its mount namespace. Status checks verify exact NoMount rules, policy hashes, and the file views of `system_server`, `audioserver` and Atlas. An unavailable NoMount API fails clearly, with no real-mount fallback.
- Cold-start device verification passed on a PJZ110 running ColorOS 17 / Android 17. Salt playback logs show MetaAudio `IsSpat(Y)`; AudioFlinger reports an active Salt track, and the system Spatializer and Relative World head-tracking mode are enabled.
- All 61 local regressions pass, covering boot ordering, NoMount rules and failure guards, Atlas verification and OEM XML generation.

**Compatibility and upgrade:** NoMount must be enabled. KernelSU + NoMount is the verified configuration; APatch has not been fully verified, and traditional Magisk mounting is no longer supported. Reboot after upgrading to clear legacy mounts, and after disabling or uninstalling this module. Do not hot-toggle this module only through the NoMount WebUI; its startup script must re-register the online policy rule.
