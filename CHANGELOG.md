# 更新日志 | Changelog

## v4.3.0

发布日期 | Release date: 2026-12-23

### 中文

- **系统自带的应用也能关掉双声道空间音频**：QQ音乐、网易云音乐、Apple Music 这类应用，系统本来就会把双声道歌曲加工成环绕声，以前页面上的开关是锁住的。现在加进“音效”名单并重启后就能关，之后开关都是手动切歌后生效。不动它就照系统原样。
- **标出系统已经支持的应用**：添加应用时和名单里会写明“系统已支持”或“部分支持”。这些应用原有的设置不会被改，只补上缺的条目。
- **网易云音乐模板没有副作用了**：以前它会把系统专门给网易云音乐开的一项混音设置也抄给名单里的其他应用，现在不抄了。旧说明里的“可能影响直通”是错的，那项设置和直通无关。
- **模块页面不再卡顿**：以前点开关、改设置时，整个页面要停住等命令跑完。现在点了立刻响应，命令在后台执行；失败时会提示，并恢复成实际的状态。
- 只在系统全息音频名单里的应用（例如喜马拉雅），关掉开关后仍会参与全息音频，页面现在会写明。
- **从 4.2.1 升级**：设置都保留，重启后生效。
- 实机（2026-12-23，PJZ110 · ColorOS 17.0.2.300 · 蓝牙耳机，头部追踪打开）：QQ音乐的双声道歌曲，关掉开关后转头没有反应，系统日志标为直接放过；重新打开后转头有反应，日志标为空间化。两次都是切歌后生效，没有重启。模块页面的开关不再卡顿。网易云音乐、Apple Music 等其他应用用同一套规则，没有逐个测试；其他机型和系统版本没有测试。

### English

- **Stereo spatial audio can be switched off for apps the system supports by itself.** ColorOS turns the stereo songs of QQ Music, NetEase, Apple Music and others into surround sound, and the switch on the page was locked for them. Add such an app on the 音效 page and reboot, and it can now be switched off and on, each time from the next track you skip to. Left as it is, nothing changes.
- **Apps the system already supports are marked**, in the list and when adding one: 系统已支持 (supported) or 部分支持 (partly). Their own settings are never changed, only missing entries are added.
- **The NetEase template no longer has a side effect.** It used to copy a mixing exception, which the system makes for NetEase only, to the other listed apps. The old note that it may affect direct output was wrong; the two are unrelated.
- **The module page no longer stutters.** Tapping a switch or changing a setting used to hold the whole page until the command had ended. The page now responds at once and the command runs in the background; if it fails, the page says so and shows the actual state again.
- Apps that are only on the system's holographic audio list, such as Ximalaya, still take part in it while the switch is off. The page now says so.
- **Updating from 4.2.1**: all settings are kept; reboot to apply.
- Verified on 2026-12-23 (PJZ110, ColorOS 17.0.2.300, Bluetooth headphones with head tracking) with stereo songs in QQ Music: they no longer follow head movement while the switch is off, and the system log shows them passing untouched; switched on again, they follow it and the log shows them spatialized. Both took effect after skipping to another track, without a reboot. The switches on the module page no longer stutter. NetEase, Apple Music and others follow the same rule but were not tested one by one; other phones and system versions have not been tested.

## v4.2.1

发布日期 | Release date: 2026-12-22

### 中文

- **修复 QQ音乐一首直通、一首混音**：直通口只有一路。QQ音乐切歌时，新歌来申请直通，上一首往往还没完全退出，模块又没认出这是同一个播放器在切歌，新歌只好走混音。现在同一个应用的新歌直接接替上一首，每首都能直通。
- 别的应用正在出声时，照样不会被抢走直通口；暂停的播放器照样让出来。
- **从 4.2.0 升级**：设置都保留，重启后生效。
- 已知限制：同一个应用一边放歌、一边再播放另一段声音（比如广告、试听）时，直通口可能被那段声音拿走，正在放的歌转到混音，一般切到下一首恢复。
- 实机（2026-12-22，PJZ110 · ColorOS 17.0.2.300 · 扬声器，实验室功能打开）：连续切歌，QQ音乐 8 首、椒盐音乐 7 首、Tidal 6 首、网易云音乐 6 首全部直通；QQ音乐和网易云音乐自然接歌时，上一首的结尾没有被截断。USB DAC 用同一套规则，这次没有重测；其他机型和系统版本没有测试。

### English

- **Fixed: QQ Music got direct output only on every other song.** There is one direct output. When QQ Music changes songs, the new song asks for it while the last one is still stopping, and the module did not recognise that both belong to the same player, so the new song was mixed. The next song of an app now takes the output over from the last, and every song gets direct output.
- An app that is audible still keeps the output from other apps, and a paused player still gives it up.
- **Updating from 4.2.0**: all settings are kept; reboot to apply.
- Known limit: when an app plays a second sound over its own song, such as an ad or a preview, that sound may take the direct output. The song is then mixed, usually until the next one.
- Verified on 2026-12-22 (PJZ110, ColorOS 17.0.2.300, speaker, experimental switch on) by skipping through songs: 8 in QQ Music, 7 in Salt Player, 6 in Tidal and 6 in NetEase Cloud Music all got direct output, and the end of a song was not cut off when QQ Music or NetEase moved on by itself. USB DACs follow the same rule but were not tested again; other phones and system versions have not been tested.

## v4.2.0

发布日期 | Release date: 2026-12-22

### 中文

- **USB DAC 直通**：在“直通”页选了“直通”的播放器，接 USB DAC 或 USB 耳机时也走直通。双声道歌曲 44.1 kHz 起，按歌曲原来的采样率输出，不经过混音、杜比和系统音效，不需要打开实验室功能。以前像 Tidal 这样自己不申请直通的播放器，接 DAC 时会走混音。
- **高精度重采样**：没走直通的歌，采样率和输出不同时要由系统转换一次，例如扬声器上 44.1 kHz 转 48 kHz、蓝牙上 48 kHz 转 192 kHz。现在用更精细的滤波，转换带来的失真更小。能测出来，但多半听不出来；蓝牙上 44.1 kHz 转 192 kHz 改善很小。默认打开，可在“直通 → 通用设置”里关，手动切歌后生效，不用重启。
- 扬声器直通的规则和音量补偿不变；蓝牙和有线耳机仍然没有直通。
- 模块页面：状态不再写“88.2k”，底栏离手势条更近，移除应用改用垃圾桶图标，模板说明更短。
- **从 4.1.0 升级**：设置都保留。已经选了“直通”的播放器，接 USB DAC 时会自动开始走直通。
- 已知限制：手机音量没开满时，USB DAC 直通的声音会先由手机调小，不是逐比特输出。
- 实机（2026-12-22，PJZ110 · ColorOS 17.0.2.300）：Meizu HiFi DAC 上用 Tidal 播放 44.1 / 48 / 96 kHz、用椒盐音乐播放 44.1 kHz 都是直通，DAC 时钟与歌曲一致；扬声器上 Tidal 48 kHz（实验室功能）照常直通；高精度重采样在扬声器和蓝牙（LHDC V5，192 kHz）上都确认生效。其他 DAC、88.2 kHz 和 96 kHz 以上的 USB 直通、其他机型和系统版本没有测试。

### English

- **Direct output on USB DACs.** Players set to 直通 on the 直通 page now get direct output on a USB DAC or USB headset as well: stereo songs from 44.1 kHz play at their own sample rate, without the mixer, Dolby or system effects, and without the experimental switch. Until now, players that do not ask for direct output themselves, such as Tidal, went through the mixer on a DAC.
- **High-precision resampling.** Songs without direct output are converted by the system when their sample rate differs from the output, for example 44.1 to 48 kHz on the speaker or 48 to 192 kHz on Bluetooth. That conversion now uses a finer filter with less distortion. You can measure the difference, but you will most likely not hear it, and 44.1 to 192 kHz on Bluetooth hardly changes. It is on by default; the switch 高精度重采样 is under 通用设置 on the 直通 page and applies after skipping to another track, without a reboot.
- The rules and volume compensation for direct output on the speaker are unchanged. Bluetooth and wired headphones still have no direct output.
- Module page: the status no longer mentions 88.2k, the bottom bar sits closer to the gesture handle, removing an app is a bin icon and the template notes are shorter.
- **Updating from 4.1.0**: all settings are kept. Players already set to 直通 start using direct output on USB DACs.
- Known limit: below full phone volume, the phone turns the sound down before it reaches the USB DAC, so the output is not bit-perfect.
- Verified on 2026-12-22 (PJZ110, ColorOS 17.0.2.300): with a Meizu HiFi DAC, Tidal at 44.1, 48 and 96 kHz and Salt Player at 44.1 kHz get direct output and the DAC clock follows the song; Tidal at 48 kHz still gets direct output on the speaker (experimental switch); high-precision resampling is in effect on the speaker and on Bluetooth (LHDC V5, 192 kHz). Other DACs, USB direct output at 88.2 kHz and above 96 kHz, and other phones or system versions have not been tested.

## v4.1.0

发布日期 | Release date: 2026-12-21

### 中文

- **双声道歌曲默认保持原样**：以前加进音效名单的应用（包括默认的椒盐音乐），双声道歌曲也会被系统的空间音频加工成环绕声。现在默认不加工，也不参与全息音频；想要的在“音效”页给那个应用打开“双声道空间音频”，手动切歌后生效，不用重启。
- 5.1、全景声这类多声道歌曲不受影响，照样使用空间音频。QQ音乐等系统自带名单里的应用照旧。
- **从 4.0.0 升级**：喜欢原来双声道环绕效果的，更新重启后要自己打开这个开关；其他设置都保留。
- 开关关着时，这个应用不参与全息音频，比如和其他应用同时出声时的方位摆放。
- 实机（2026-12-21，PJZ110 · ColorOS 17.0.2.300 · 蓝牙耳机，头部追踪打开）：椒盐音乐双声道歌曲在开关关着时不做空间化，打开后转头有反应；5.1 FLAC 在开关关着时照样以 6 声道做空间音频。其他机型和系统版本没有测试。

### English

- **Stereo songs stay untouched by default.** Until now the system's spatial audio also turned the stereo songs of every listed app, Salt Player included, into surround sound. Now they are left alone, by holographic audio as well. Switch 双声道空间音频 on for an app on the 音效 page to get that back; it applies after skipping to another track, without a reboot.
- Multichannel songs (5.1, Atmos) use spatial audio as before. Apps on the system's own list, such as QQ Music, are unchanged.
- **Updating from 4.0.0**: if you liked the surround effect on stereo songs, switch it on yourself after updating and rebooting. All other settings are kept.
- While the switch is off, the app takes no part in holographic audio (全息音频), such as placing apps that play at the same time around you.
- Verified on 2026-12-21 (PJZ110, ColorOS 17.0.2.300, Bluetooth headphones with head tracking): in Salt Player, stereo songs pass untouched while the switch is off and follow head movement while it is on; a 5.1 FLAC is still played as six-channel spatial audio while it is off. Other phones and system versions have not been tested.

## v4.0.0

发布日期 | Release date: 2026-12-21

### 中文

- **改名**：“Salt Music音频增强”改名为“ColorOS 音乐增强”，模块 ID 从 `SaltMusicEnhance` 改为 `coloros_music_enhance`，日志改名为 `enhance.log`。直接刷入即可，会自动搬走旧版的应用名单和原始策略副本，并在重启时卸载旧版。
- **88.2 kHz 直通**：从杜比模块 1.5.6 搬来。播放器自己申请直通（如椒盐音乐的 Direct PCM）时，88.2 kHz 起就能直通，同一播放器切换采样率时直通不断。`config.conf` 的 `DIRECT_88K` 可关；第一次安装会沿用杜比模块里的开关。目前只适配 PJZ110 ColorOS 17.0.2.300，其他系统上自动跳过，应用名单照常工作。
- **扬声器直通音量**：直通没有杜比和手机自带音效抬音量，平时听着比混音小。现在按音量档位自动补偿：74 档（满 160）及以下加 4 dB，往上逐渐减少，120 档起不加。`config.conf` 的 `DIRECT_VOLUME` 可以再加减几 dB 或关掉。耳机、蓝牙和混音不变。
- **设置页面**：在 KernelSU 里点开模块就能用。每个播放器可选“默认”或“直通”，像 Tidal 这样不申请直通的播放器，88.2 kHz 及以上的双声道歌曲也能在扬声器上直通；直通音量可以按播放器单独调，松手就能听到；还能打开 Tidal 的 24 位输出。杜比、多声道、44.1 / 48 kHz、耳机和蓝牙照旧。
- **音效名单和模板**：不用再手写 `packages.txt`，在同一页面的“音效”里从应用列表选。模板可以在 QQ音乐（默认）、ColorOS 自带的音乐、网易云音乐里三选一（[#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)），改完重启生效。
- **实验室功能**：“关于”页新增开关“44.1 / 48 kHz 也直通”，默认关。打开后可以让选中的播放器所有双声道歌曲都在扬声器上直通，代价是没有杜比和系统音效，音量可能偏小。通话、通知、其他应用、耳机和蓝牙不变。
- **直通口让位**：占着直通口的播放器暂停后，会让给正在播放的那个；还在出声的不会被抢。
- 直通部分出问题会自己退回：连续两次开机没完成就停用；audioserver 反复重启时立即换回原厂文件；别的模块占用了同一个库时不去碰。
- 模块状态同时显示策略和直通两部分的结果。
- 支持 KernelSU 在线更新，以后的新版会在管理器里提示。
- 实机（2026-12-21，PJZ110 · ColorOS 17.0.2.300 · KernelSU + NoMount）：从 3.2.1 直接刷入，重启后旧模块自动卸载、名单保留；杜比模块还是 1.5.6 时沿用它的直通，更新后由本模块接管；椒盐 Direct PCM 88.2k → 96k → 88.2k 切歌都走直通；扬声器直通音量 74 档从 −23.3 变为 −19.3 dB，微调和关闭换一次音量就生效，混音不变。

### English

- **Renamed** from “Salt Music音频增强” to “ColorOS 音乐增强”. The module ID changes from `SaltMusicEnhance` to `coloros_music_enhance` and the log to `enhance.log`. Just install it: the app list and original policy copies are taken over and the old module is removed at the next reboot.
- **Direct output from 88.2 kHz**, moved here from Dolby module 1.5.6. Players that request direct output (for example Direct PCM in Salt Player) now get it from 88.2 kHz and keep it when the sample rate changes between tracks. Switch it off with `DIRECT_88K=0` in `config.conf`; the first installation keeps the choice made in the Dolby module. Only PJZ110 ColorOS 17.0.2.300 is supported so far; elsewhere it is skipped and the app list works as before.
- **Direct volume on the speaker**: direct output is not raised by Dolby or the phone's own effects and usually sounds quieter than the mixer path. It is now compensated by volume step: +4 dB up to step 74 of 160, less above that, nothing from step 120. `DIRECT_VOLUME` in `config.conf` adds or removes a few dB or switches it off. Headphones, Bluetooth and the mixer path are unchanged.
- **Settings page** inside KernelSU. Each player can be set to stock behaviour or direct output, so players that never ask for it, such as Tidal, also play stereo tracks from 88.2 kHz straight to the speaker. The direct volume can be set per player and is audible at once, and 24-bit output in Tidal can be switched on. Dolby, multichannel, 44.1/48 kHz, headphones and Bluetooth are unchanged.
- **App list and template**: apps are now picked from a list on the same page instead of editing `packages.txt`. Their entries can be copied from QQ Music (default), the built-in Music app or NetEase Cloud Music ([#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)); reboot to apply.
- The direct part backs out on its own: it is disabled after two unfinished boots, the stock files return at once if audioserver keeps restarting, and files already replaced by another module are left alone.
- The module status shows the result of both parts.
- **Experimental**: a switch on the 关于 page, off by default, lets chosen players send 44.1/48 kHz stereo direct to the speaker as well. Those songs lose Dolby and the phone's effects and may sound quieter. Calls, notifications, other apps, headphones and Bluetooth are unchanged.
- **Sharing the direct output**: a paused player gives it up to the one that wants to play; one that is audible keeps it.
- Supports KernelSU online updates.
- Verified on 2026-12-21 (PJZ110, ColorOS 17.0.2.300, KernelSU + NoMount): installed over 3.2.1, the old module was removed at reboot and the list kept; direct output was reused from Dolby module 1.5.6 and taken over after that module was updated; Salt Player Direct PCM stayed direct across 88.2k → 96k → 88.2k; direct volume on the speaker went from −23.3 to −19.3 dB at step 74, the offset and off apply at the next volume change, and the mixer path is unchanged.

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
