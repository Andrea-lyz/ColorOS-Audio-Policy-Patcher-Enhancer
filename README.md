# ColorOS Audio Policy Patcher Enhancer

> Salt Music 音频增强 · 依赖 NoMount 元模块

一个面向 ColorOS 的系统无修改音频策略补丁模块。它以 OEM 已有音乐策略为模板，为 Salt Music 或你指定的其他应用补充 Multimedia 与 MetaAudio 策略条目。系统与在线 XML 分别生成补丁，保留各自版本及全部原有策略，由 ROM 按原有规则选择和仲裁；OTA、云控或包名变化在下次开机时检查并重建，没有后台热重载。

[English](#english)

## 功能

- 启动期最多等待 120 秒只读核验 Atlas 文件视图，不再进入或挂载进程命名空间
- 分别修补 Multimedia、MetaAudio 的系统策略和存在的在线云控策略，每个实际目标使用自己的源 XML
- 保留各份 XML 的原版本和全部原有策略，仅克隆模板补充配置包名，不以一个源覆盖其他策略文件
- Multimedia 使用 QQ 音乐 `com.tencent.qqmusic` 模板；MetaAudio 优先使用该模板，必要时回退到源文件内的 HeyTap 音乐 `com.heytap.music` 模板
- 通过 `packages.txt` 配置多个应用；安装、升级和同版本重装均保留已有包名配置
- 统一读取包名、检查 XML 结构及版本、克隆模板，并结合源文件、配置、补丁引擎及输出哈希校验缓存
- 开机时先准备全部目标，再注册 NoMount 规则；准备失败时不交付旧产物
- 系统策略生成标准 `system/system_ext/etc/` 目录树，在线 `/data` 策略显式注册 NoMount 规则；不生成真实策略挂载

## 兼容性与验证范围

- 目标平台延续原有的 ColorOS 15 及以上支持范围，具体取决于设备上的 OEM 策略结构
- 特定 PJZ110（ColorOS 17 / Android 17）已完成 v3.2.1 冷启动检查；Salt 播放期日志确认 MetaAudio 空间音频（`IsSpat(Y)`）、Spatializer 和 Relative World 头部追踪均已触发。这不代表所有 ColorOS 15–17 设备均已实测兼容
- 必须启用 NoMount 元模块并重启，确保 `/data/adb/modules/nomount/bin/nm version` 可用；以 KernelSU + NoMount 为迁移目标，APatch + NoMount 尚未完整验证，传统 Magisk 挂载不再支持

不同机型和 ColorOS 版本的策略结构可能不同。安装前请保留可用的恢复方式。缺少源文件、源 XML 损坏、结构或版本检查失败，以及缺少可用模板时，会明确报告失败。MetaAudio 不会在模板缺失时编造默认条目。

模块状态表示 NoMount 规则、策略文件视图与包名配置检查结果；PJZ110 的本次播放效果另有运行日志验证。具体音效仍取决于 ROM、应用和音频设备。

## 下载与安装

1. 从 [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases) 下载已发布的 ZIP，或使用本地构建产物。
2. 先启用 NoMount 元模块并重启，再在 KernelSU（或待验收的 APatch）管理器中刷入 ZIP。
3. 重启设备，查看本次启动日志和检查结果。

本 README 描述 v3.2.1 的源码和验证范围；安装包及完整中英文更新日志见 [GitHub Release](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases/tag/v3.2.1)。

全新安装的默认配置包含 Salt Music：

```text
com.salt.music
```

安装只处理本次安装目录，不修改现有已安装模块目录。若策略已被旧版挂载或 NoMount 重定向，不会把补丁误存为原始策略，生成延迟到下次开机。升级必须重启以清除旧挂载，不能靠热替换脚本完成后端迁移。

## 自定义应用包名

安装后编辑：

```text
/data/adb/modules/SaltMusicEnhance/packages.txt
```

每行填写一个完整 Android 应用包名，不填写应用显示名称或用逗号拼接多个包名。空行和以 `#` 开头的整行注释会被忽略。例如：

```text
# 保存后重启生效
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

读取时兼容 UTF-8 BOM 和 CRLF 换行，去除行首尾空白并对重复包名去重。包名至少包含以 `.` 分隔的两段；每段以英文字母或下划线开头，后续仅接受英文字母、数字和下划线。仅支持整行注释，不要在包名后追加注释。非法行会明确报错，不能静默跳过；文件缺失或没有有效条目且无非法行时，回退到 `com.salt.music`，因此清空列表不会停用补丁。

两类策略通过同一个入口读取并检查包名配置。保存后重启设备，配置变化在下次开机参与缓存检查和补丁重建；没有后台热重载。升级和同版本重装都会保留已有的 `packages.txt`，不会自动用默认包名覆盖自定义列表。

## 工作原理

`common/policy.sh` 与 `common/policy_xml.awk` 统一负责包名读取、XML 结构和版本检查、模板克隆及缓存校验。系统与在线策略互不替代，每份存在的源文件分别生成对应补丁：

| 策略 | 系统目标 | 在线目标（存在时） |
| --- | --- | --- |
| Multimedia | `/system_ext/etc/Multimedia_Daemon_List.xml` | `/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml` |
| MetaAudio | `/system_ext/etc/Meta_Audio_Policy.xml` | `/data/oplus/multimedia/Meta_Audio_Policy_Online.xml` |

同时检查 `/system/system_ext/etc/` 下的对应路径；若它与 `/system_ext/etc/` 指向同一个实际文件，则按实际路径去重。

每个目标均从自己的干净源 XML 克隆模板，保留该文件的版本及全部原有策略。例如，版本 `20260225` 的旧在线策略只生成自己的在线补丁，不会再被拿去覆盖版本 `20260805` 的系统策略。系统与在线文件之间的选择仍由 ROM 按原规则仲裁，模块不自行改变优先级或提高版本号。

每个目标使用独立 `<id>`，保存 `.policy_state/<id>.source.xml`、`.policy_state/<id>.fingerprint` 和 `policy/<id>.xml`。缓存同时检查源、包名配置、引擎哈希和输出哈希；输出损坏或任何输入变化都需要重新生成，不能仅凭旧文件存在就跳过。

`post-fs-data.sh` 只清理上次启动生成的两份系统交付文件并记录本次启动。NoMount 可能在此后才初始化，因此不在该阶段检查 API 或生成策略。`post-mount.sh` 在元模块初始化及扫描后准备全部目标，再通过 `nm rule add` 注册系统和在线策略，同时生成标准系统目录树。`service.sh` 为未执行 post-mount 的情况提供一次恢复入口；`--check-only` 不触发交付。

OTA、云控文件更新和包名修改均在下次开机检查并重建。`service.sh` 核对 NoMount 精确规则、目标和产物哈希、残留文件挂载及进程视图。停用或卸载后重启，不要只在元模块 WebUI 中热切换本模块，在线规则不在其自动扫描范围内。

## 日志与检查

Android 17 报告列出了来自本模块 `policy/*.xml` 的三条真实挂载。3.2.1 移除早期根挂载和 Atlas 补挂，删除 `skip_mount`，交由 NoMount VFS 交付。NoMount 不可用时明确失败，不回退到真实挂载。

规则、配置与进程视图检查通过后显示 `策略已就绪`；`NoMount不可用` 表示依赖缺失、禁用或 API 不可用；等待 Atlas 启动、身份核验和文件视图异常继续分别显示。状态不直接证明内存策略已重载，Atlas 只读观察有启动时间上限。

在设备的 root shell 中查看以下信息：

```sh
MODDIR=/data/adb/modules/SaltMusicEnhance
cat "$MODDIR/saltmusic.log"
cat "$MODDIR/.policy_state/manifest"
cat "$MODDIR/.policy_state/errors"
cat "$MODDIR/packages.txt"
/data/adb/modules/nomount/bin/nm rule list
grep -E 'Multimedia_Daemon|Meta_Audio_Policy' /proc/self/mountinfo
```

按本次启动清单、`errors`、规则和日志逐个核对目标。清单以 `|` 分隔 ID、类型、目标、产物、源哈希、输出哈希和版本。正常情况下 `mountinfo` 查询不应出现本模块的策略文件挂载。旧日志和残留产物不能证明本次启动成功。

可辅助查找默认包名：

```sh
grep -F 'com.salt.music' /system_ext/etc/Multimedia_Daemon_List.xml
grep -F 'com.salt.music' /system_ext/etc/Meta_Audio_Policy.xml
```

自定义包名请替换搜索内容，其他目标使用清单实际路径。字符串存在不能单独证明 NoMount 交付、完整配置检查或音效验收通过。

## 从源码构建与本地回归

在 Linux、WSL 或 Git Bash 中准备 Python 3、Bash/awk、`zip` 与 `unzip`，从仓库根目录运行：

```sh
python3 tests/test_policy.py
python3 tests/test_nomount.py
python3 tests/test_atlas.py
python3 tests/test_atlas_watch.py
bash scripts/build.sh 3.2.1
```

`tests/test_policy.py` 支持合成策略用例及可选的本地设备 XML 回归；本地回归用于检查生成逻辑，不能替代启用模块后的设备验收。

构建产物为 `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v3.2.1.zip`，对应 `version=3.2.1`、`versionCode=30201`。仅打包运行文件，不包含 `skip_mount`、生成的策略目录树、文档、测试和本地排查数据。

## 手动发布工作流

仓库提供 **Build and Release** 手动工作流。在 GitHub **Actions** 页面选择该工作流，点击 **Run workflow**，显式填写待发布版本号，例如 `3.2.1`。

工作流校验版本、设置 ZIP 内的 `module.prop`、运行回归并检查 ZIP，然后从 `CHANGELOG.md` 提取相应版本的中英文说明，创建或更新对应 Release 及其资产。

## 目录结构

源码：

```text
.
├── META-INF/                  # Magisk ZIP 安装入口
├── common/
│   ├── policy.sh              # 共享配置、目标、缓存与补丁流程
│   ├── nomount.sh             # NoMount 接口、源保护和交付
│   ├── policy_xml.awk         # XML 结构/版本检查与模板克隆
│   ├── patch_multimedia.sh    # Multimedia 入口
│   └── patch_meta_audio.sh    # MetaAudio 入口
├── scripts/build.sh           # 本地/CI 共用的运行时白名单打包
├── tests/test_policy.py       # 合成用例与可选本地设备 XML 回归
├── customize.sh               # 安装/升级及包名保留
├── post-fs-data.sh            # 只清理旧交付文件并记录本次启动
├── post-mount.sh              # NoMount 初始化后准备并交付策略
├── service.sh                 # 本次启动规则、内容与进程视图检查
├── module.prop                # 模块元数据
└── packages.txt               # 默认包名配置
```

设备运行时目录：

```text
/data/adb/modules/SaltMusicEnhance/
├── packages.txt
├── saltmusic.log
├── .policy_state/
│   ├── manifest               # 本次启动目标清单
│   ├── errors                 # 不可用、失败或延迟的目标
│   ├── <id>.source.xml        # 对应目标的干净源副本
│   └── <id>.fingerprint       # 源/配置/引擎及输出哈希
└── policy/
    └── <id>.xml               # 对应目标的补丁 XML
```

运行时生成的源副本、指纹、清单、日志和策略 XML 不提交到仓库。

## 当前版本

### v3.2.1 · versionCode 30201

- 修复本模块早于 NoMount 初始化时永久跳过本次启动的问题，交付移到 post-mount 阶段
- 增加 late service 恢复入口和阶段锁，保留只读诊断模式、无真实挂载及原始副本保护

### v3.2.0 · versionCode 30200（尚未通过工作流发布）

- 删除 `skip_mount` 和全部策略 bind mount，改用 NoMount 元模块交付
- 系统策略发布标准目录树，在线策略显式注册规则，Atlas 仅只读核验
- 保护原始副本不受重定向污染，清理上次启动的交付文件，保留失败检查
- 升级需重启清除旧挂载；新后端仍需设备冷启动和播放验收

### v3.1.5 · versionCode 30105（尚未通过工作流发布）

- 成功状态统一为“策略已就绪”，保留实际检查和异常提示，技术核验边界记录于日志和本文档

### v3.1.4 · versionCode 30104（尚未通过工作流发布）

- 修复跨命名空间源路径导致的 bind mount `EINVAL`，使用同一命名空间内经过哈希校验的源文件
- 拆分候选进程发现与严格身份确认，记录阶段失败原因，并增加完整观察脚本的启动流程回归
- 修复 Atlas 晚启动被误判为全部未就绪；分别显示根挂载、系统进程视图与 Atlas 核验状态
- 新增启动期 Atlas 私有命名空间补挂，复核 UID、进程名、启动标识、命名空间、源哈希及传播属性；不推断内存重载，不杀进程
- 系统与在线 XML 独立修补，保留各自版本及全部原有策略，由 ROM 仲裁，修复旧在线策略覆盖较新系统策略的问题
- 统一包名解析、XML 检查与模板克隆，按源/配置/引擎及输出哈希校验缓存，并对路径别名去重
- 按目标保存源副本、指纹和产物；开机先准备全部目标，再按本次启动清单挂载，失败时不使用旧产物或旧成功状态
- 升级和同版本重装保留包名；不修改现有已安装模块目录，不把已挂载补丁保存为原件，相关生成延迟到下次开机
- 模板缺失或源损坏明确失败，MetaAudio 不再生成虚构默认条目；状态仅报告挂载与配置检查
- 新增合成策略及可选本地设备 XML 回归；云控、OTA、包名变化仍在下次开机处理

### v3.1.1（历史版本）

- 同步支持 Multimedia、MetaAudio 及对应在线云控策略
- 修正 ZIP 路径打包，确保 KernelSU 能找到 `common/` 脚本
- 发布包排除“问题排查”目录

## 许可证

[Apache License 2.0](LICENSE)

---

<a id="english"></a>

## English

ColorOS Audio Policy Patcher Enhancer is a systemless audio-policy module requiring the NoMount metamodule. It clones existing OEM entries for configured apps, independently patches system and online Multimedia/MetaAudio XML, preserves versions and original policies, and leaves ROM arbitration unchanged. Inputs are checked at boot; there is no background hot reload.

## Features

- Verifies Atlas file views read-only during a bounded startup window; never enters or mounts its namespace
- Patches system Multimedia and MetaAudio policies and any existing online policies, using each actual target's own source XML
- Preserves every source's version and all original policies, adding cloned entries without replacing other files with one shared source
- Uses QQ Music (`com.tencent.qqmusic`) for Multimedia; MetaAudio prefers QQ Music and falls back to an existing HeyTap Music (`com.heytap.music`) template in that source
- Configures multiple applications through `packages.txt`, preserving the existing list during upgrades and same-version reinstalls
- Shares package parsing, XML structure/version checks and template cloning; validates the cache against source, configuration, engine and output hashes
- Prepares all targets before registering NoMount rules, without delivering stale output after failure
- Publishes system policy files in the standard module tree and registers online `/data` files explicitly through NoMount; creates no real policy mounts

## Compatibility and validation scope

- Retains the original target of ColorOS 15 or newer, subject to the device's OEM policy structure
- Version 3.2.1 passed cold-start checks on a specific PJZ110 running ColorOS 17 / Android 17; Salt playback logs show MetaAudio spatial processing (`IsSpat(Y)`), active Spatializer and Relative World head tracking. This does not establish compatibility on every ColorOS 15–17 device.
- Requires an enabled NoMount metamodule and a successful `/data/adb/modules/nomount/bin/nm version` check. KernelSU + NoMount is the verified configuration; APatch + NoMount is not fully verified, and traditional Magisk mounting is no longer supported.

Policy layouts can vary between devices and ColorOS releases. Keep a working recovery path before installation. Missing sources, damaged XML, failed structure/version checks and missing usable templates are reported as failures. MetaAudio does not invent default entries when a template is unavailable.

Manager status confirms NoMount rule, file-view and package-configuration checks; PJZ110 playback behavior was also verified in runtime logs above. Actual effects depend on the ROM, application and audio device.

## Download and install

1. Download a published ZIP from [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases), or use a local build.
2. Enable NoMount and reboot first, then install through KernelSU (or APatch, pending acceptance).
3. Reboot and review the current boot log and check results.

This README describes the v3.2.1 source and validation scope. The installable ZIP and complete bilingual release notes are available in the [GitHub Release](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases/tag/v3.2.1).

A fresh installation defaults to Salt Music:

```text
com.salt.music
```

Installation leaves the currently installed module untouched. Existing mounts or NoMount rules defer generation until reboot, so redirected bytes cannot become clean originals. Reboot is required to remove legacy mounts; a script hotfix cannot complete this migration.

## Configure package names

After installation, edit:

```text
/data/adb/modules/SaltMusicEnhance/packages.txt
```

Use one complete Android package name per line, rather than application display names or comma-separated lists. Blank lines and full-line comments beginning with `#` are ignored:

```text
# Reboot after saving
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

The parser accepts a UTF-8 BOM and CRLF line endings, trims surrounding whitespace and deduplicates repeated packages. Names must contain at least two dot-separated segments; each segment starts with an English letter or underscore and otherwise contains only English letters, digits or underscores. Only full-line comments are supported; do not append comments to package names. Invalid lines fail explicitly instead of being silently skipped. A missing file, or a list with no entries and no invalid lines, falls back to `com.salt.music`, so clearing the list does not disable patching.

Both policy types read and check the list through the same parser. Save and reboot: configuration changes participate in cache validation and patch regeneration at the next boot, with no background hot reload. Upgrades and same-version reinstalls preserve the existing `packages.txt` instead of replacing custom entries with the default list.

## How it works

`common/policy.sh` and `common/policy_xml.awk` share package parsing, XML structure/version checks, template cloning and cache validation. System and online policies are not substitutes for one another; each existing source produces its own patch:

| Policy | System target | Online target, when present |
| --- | --- | --- |
| Multimedia | `/system_ext/etc/Multimedia_Daemon_List.xml` | `/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml` |
| MetaAudio | `/system_ext/etc/Meta_Audio_Policy.xml` | `/data/oplus/multimedia/Meta_Audio_Policy_Online.xml` |

The corresponding paths under `/system/system_ext/etc/` are also checked. Aliases resolving to the same actual file as `/system_ext/etc/` are deduplicated by their resolved paths.

Each target clones templates from its own clean XML and retains that file's version and all original policies. For example, an older online policy with version `20260225` produces only its own online patch; it no longer replaces the system policy with version `20260805`. The ROM retains its existing arbitration between system and online files; the module neither changes their priority nor raises version numbers.

Each target has an independent `<id>` with `.policy_state/<id>.source.xml`, `.policy_state/<id>.fingerprint` and `policy/<id>.xml`. Cache validation checks source, package configuration, engine and output hashes. A damaged output or changed input requires regeneration; the mere existence of an old file is insufficient.

`post-fs-data.sh` only clears its two previous-boot delivery files and records this boot. NoMount can initialize later, so this stage neither requires the API nor generates policies. After initialization and the metamodule scan, `post-mount.sh` prepares and registers all targets and publishes the system tree. Late service can recover if post-mount did not run; `--check-only` never starts delivery.

OTA, cloud and package changes are checked at the next boot. Diagnostics verify exact NoMount mappings, content hashes, absence of residual file mounts and consumer views. Reboot after disabling or uninstalling. Do not use only the metamodule WebUI hot toggle: its scanner does not manage this module's online rules.

## Logs and checks

The Android 17 report identifies three real mounts backed by this module's `policy/*.xml`. Version 3.2.1 removes both early mounts and Atlas namespace repair, deletes `skip_mount` and uses NoMount VFS delivery. Backend failure is explicit; there is no real-mount fallback.

Successful rule, configuration and process-view checks show `策略已就绪` (policy ready). NoMount unavailability, Atlas startup, identity and file-view failures remain distinct. Status does not establish in-memory policy activation. Atlas observation is read-only and bounded to startup.

In a root shell on the device, inspect:

```sh
MODDIR=/data/adb/modules/SaltMusicEnhance
cat "$MODDIR/saltmusic.log"
cat "$MODDIR/.policy_state/manifest"
cat "$MODDIR/.policy_state/errors"
cat "$MODDIR/packages.txt"
/data/adb/modules/nomount/bin/nm rule list
grep -E 'Multimedia_Daemon|Meta_Audio_Policy' /proc/self/mountinfo
```

Check the current manifest, errors, exact NoMount rules and content hashes. Manifest fields are ID, type, target, output, source hash, output hash and version. The mountinfo query should show no policy file mounts from this module. Old logs and leftover files never establish current-boot success.

For an auxiliary lookup of the default package:

```sh
grep -F 'com.salt.music' /system_ext/etc/Multimedia_Daemon_List.xml
grep -F 'com.salt.music' /system_ext/etc/Meta_Audio_Policy.xml
```

Use configured packages and actual manifest paths. A matching string alone does not establish NoMount delivery, complete validation or audio effects.

## Build and local regression checks

Prepare Python 3, Bash/awk, `zip` and `unzip` on Linux, WSL or Git Bash, then run from the repository root:

```sh
python3 tests/test_policy.py
python3 tests/test_nomount.py
python3 tests/test_atlas.py
python3 tests/test_atlas_watch.py
bash scripts/build.sh 3.2.1
```

`tests/test_policy.py` supports synthetic policy cases and optional locally saved device XML. Local regression checks validate generation logic and do not replace device acceptance with the module enabled.

The output is `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v3.2.1.zip`, with `version=3.2.1` and `versionCode=30201`. Only runtime files are packaged; `skip_mount`, generated delivery trees, documentation, tests and local diagnostics are excluded.

## Manual release workflow

The repository provides a manual **Build and Release** workflow. In GitHub **Actions**, select it, choose **Run workflow**, and explicitly enter the intended version, for example `3.2.1`.

The workflow validates the version, sets `module.prop` in the ZIP, runs regressions and checks the archive, then extracts that version's bilingual notes from `CHANGELOG.md` and creates or updates the Release and its asset.

## Directory layout

Source tree:

```text
.
├── META-INF/                  # Magisk ZIP installation entry point
├── common/
│   ├── policy.sh              # Shared configuration, targets, cache and patch flow
│   ├── nomount.sh             # NoMount API, source protection and delivery
│   ├── policy_xml.awk         # XML structure/version checks and template cloning
│   ├── patch_multimedia.sh    # Multimedia entry point
│   └── patch_meta_audio.sh    # MetaAudio entry point
├── scripts/build.sh           # Shared local/CI runtime allowlist packaging
├── tests/test_policy.py       # Synthetic and optional local device XML regression
├── customize.sh               # Installation/upgrade and package-list preservation
├── post-fs-data.sh            # Clear previous delivery files and mark this boot
├── post-mount.sh              # Prepare and deliver after NoMount initialization
├── service.sh                 # Current boot rules, content and process-view checks
├── module.prop                # Module metadata
└── packages.txt               # Default package configuration
```

Device runtime layout:

```text
/data/adb/modules/SaltMusicEnhance/
├── packages.txt
├── saltmusic.log
├── .policy_state/
│   ├── manifest               # Current boot target manifest
│   ├── errors                 # Unavailable, failed or deferred targets
│   ├── <id>.source.xml        # Clean source copy for this target
│   └── <id>.fingerprint       # Source/configuration/engine and output hashes
└── policy/
    └── <id>.xml               # Patched XML for this target
```

Generated source copies, fingerprints, manifests, logs and policy XML files are not committed to the repository.

## Current version

### v3.2.1 · versionCode 30201

- Defers delivery to post-mount when this module runs before NoMount initialization
- Adds late-service recovery and a delivery lock, preserving read-only diagnostics, no real mounts and clean source protection

### v3.2.0 · versionCode 30200 (not yet published through the workflow)

- Removes `skip_mount` and all policy bind mounts in favor of the NoMount metamodule
- Publishes system files in the standard tree, explicitly registers online rules and makes Atlas observation read-only
- Protects original snapshots from redirection, clears previous-boot delivery files and preserves failure checks
- Requires reboot to remove legacy mounts; cold-start and playback acceptance remain pending

### v3.1.5 · versionCode 30105 (not yet published through the workflow)

- Unifies successful status as policy ready, preserving actual checks and failure messages, with technical validation boundaries documented in logs and this README

### v3.1.4 · versionCode 30104 (not yet published through the workflow)

- Fixes bind-mount `EINVAL` from foreign namespace source paths by using hash-verified native paths within the destination namespace
- Separates candidate discovery from strict identity verification, records failure stages and adds end-to-end observer-script regressions
- Distinguishes late Atlas startup from failed mounts, and reports root, core-process and Atlas file readiness separately
- Adds bounded private-namespace delivery with UID, command-line, process-start, namespace, source-hash and propagation guards; does not kill processes or assume policy reload
- Patches system and online XML independently, preserving each version and all original policies under ROM arbitration; fixes older online policies overwriting newer system policies
- Shares package parsing, XML checks and template cloning, validates source/configuration/engine/output hashes, and deduplicates path aliases
- Saves sources, fingerprints and outputs per target; prepares all targets before mounting from the current boot manifest, without reusing stale output or previous success after failure
- Preserves package lists during upgrades and same-version reinstalls; leaves the installed module directory untouched and defers affected generation until the next boot instead of saving mounted patches as originals
- Reports missing templates or damaged sources explicitly, removes fabricated MetaAudio defaults and limits status to mount/configuration checks
- Adds synthetic and optional local device XML regression cases; cloud, OTA and package-list changes continue to take effect at the next boot

### v3.1.1 (historical)

- Added Multimedia, MetaAudio and corresponding online cloud-policy support
- Fixed ZIP paths so KernelSU can locate the `common/` scripts
- Excluded the local troubleshooting directory from release packages

## License

[Apache License 2.0](LICENSE)
