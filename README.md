# ColorOS Audio Policy Patcher Enhancer

> Salt Music 音频增强 · Magisk / KernelSU 模块

一个面向 ColorOS 的系统无修改音频策略补丁模块。它会为 Salt Music 或你指定的其他应用注入 OEM 多媒体与 MetaAudio 音乐场景策略，并在系统 OTA、云控文件或包名配置变化后自动重新生成补丁。

[English](#english)

## 功能

- 同步修补 `Multimedia_Daemon_List.xml` 与 `Meta_Audio_Policy.xml`
- 支持 `/data/oplus/multimedia/*_Online.xml` 云控策略文件
- 默认以 QQ 音乐策略为模板，为自定义包名复制对应音乐场景配置
- 通过 `packages.txt` 配置多个应用，一行一个包名
- 保留原始策略副本，并在 OTA 或云控策略变化后重新生成补丁
- 使用 bind mount 生效，不直接修改系统分区
- 提供启动日志、挂载状态与内容完整性检查

## 兼容性与风险提示

- ColorOS 15 及以上
- Magisk 20.4 及以上
- KernelSU
- APatch 尚未完整验证

不同机型和 ColorOS 版本的 OEM 策略结构可能不同。安装前请保留可用的恢复方式；如果源策略不存在或格式不兼容，相关补丁可能无法生成。

KernelSU / APatch 用户需要在 App Profile（超级用户配置）中找到“Android 系统”，关闭它的“卸载模块”开关，使系统框架能够读取模块挂载的文件。否则空间音频、头部追踪等功能可能不生效。

## 下载与安装

1. 从 [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases) 下载最新 ZIP。
2. 在 Magisk、KernelSU 或 APatch 管理器中刷入 ZIP。
3. 重启设备。

默认配置包含 Salt Music：

```text
com.salt.music
```

## 自定义应用包名

安装后编辑：

```text
/data/adb/modules/SaltMusicEnhance/packages.txt
```

每行填写一个包名；空行和以 `#` 开头的注释会被忽略。例如：

```text
# 保存后重启生效
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

保存后重启设备。升级模块时，已有的 `packages.txt` 会被保留。

## 工作原理

安装和开机早期阶段会按“云控文件 > `/system_ext` > `/system/system_ext`”的优先级寻找原始策略。模块保存原始副本，以 QQ 音乐 `com.tencent.qqmusic`（MetaAudio 必要时回退到 `com.heytap.music`）为模板，为 `packages.txt` 中的应用生成策略，再将结果 bind mount 到系统实际读取的位置。

模块动态处理以下文件：

- `/system_ext/etc/Multimedia_Daemon_List.xml`
- `/system_ext/etc/Meta_Audio_Policy.xml`
- `/data/oplus/multimedia/Multimedia_Daemon_Online_List.xml`
- `/data/oplus/multimedia/Meta_Audio_Policy_Online.xml`

## 日志与检查

日志路径：

```text
/data/adb/modules/SaltMusicEnhance/saltmusic.log
```

简单检查：

```sh
grep '<name>com.salt.music</name>' /system_ext/etc/Multimedia_Daemon_List.xml
grep '<name>com.salt.music</name>' /system_ext/etc/Meta_Audio_Policy.xml
cat /data/adb/modules/SaltMusicEnhance/saltmusic.log
```

部分设备实际使用 `/system/system_ext/etc/` 或 `/data/oplus/multimedia/` 下的对应文件，请按日志中的目标路径检查。

## 从源码构建

在 Linux、WSL 或 Git Bash 中安装 `zip` 与 `unzip`，然后运行：

```sh
bash scripts/build.sh 3.1.1
```

产物位于 `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v3.1.1.zip`。构建采用运行时文件白名单，不会把 README、GitHub 配置或“问题排查”目录打入模块。

## 手动发布工作流

仓库提供 `Build and Release` 手动工作流：

1. 打开 GitHub 仓库的 **Actions** 页面。
2. 选择 **Build and Release**。
3. 点击 **Run workflow**。
4. 输入版本号，例如 `3.1.1`，然后运行。

工作流会校验版本、更新发布包内的 `module.prop`、构建并测试 ZIP，最后创建 `v<版本号>` Release 并上传产物。仓库从当前稳定版 `v3.1.1` 开始发布，不补建 v1.x / v2.x Release。

## 源码结构

```text
.
├── META-INF/                  # Magisk ZIP 安装入口
├── common/                    # 两类策略的补丁脚本
├── scripts/build.sh           # 本地/CI 共用打包脚本
├── customize.sh               # 安装与升级逻辑
├── post-fs-data.sh            # 开机早期生成并挂载补丁
├── service.sh                 # 启动后状态检查
├── module.prop                # 模块元数据
├── packages.txt               # 默认包名配置
└── skip_mount                 # 禁止框架自动挂载 system 目录
```

运行时生成的原始副本、哈希、日志和策略 XML 不提交到仓库。

## 当前版本

### v3.1.1

- 支持同步修补 Multimedia 与 MetaAudio 策略
- 支持对应的在线云控策略
- 修正 ZIP 路径打包方式，确保 KernelSU 能找到 `common/` 脚本
- 发布包排除“问题排查”目录

## 许可证

[Apache License 2.0](LICENSE)

---

<a id="english"></a>

## English

ColorOS Audio Policy Patcher Enhancer is a systemless Magisk / KernelSU module for adding Salt Music—or any configured Android package—to ColorOS OEM multimedia and MetaAudio music-scene policies. It regenerates its patches after OTA updates, cloud-policy changes, or edits to the package list.

## Features

- Patches both `Multimedia_Daemon_List.xml` and `Meta_Audio_Policy.xml`
- Supports `/data/oplus/multimedia/*_Online.xml` cloud-policy files
- Uses the QQ Music policy as the template for configured applications
- Supports multiple package names through `packages.txt`
- Preserves clean source-policy copies and rebuilds patches when inputs change
- Applies changes through bind mounts without modifying the system partition
- Records boot logs and checks mount/content status

## Compatibility and warning

- ColorOS 15 or newer
- Magisk 20.4 or newer
- KernelSU
- APatch is not fully verified

OEM policy layouts can vary between devices and ColorOS releases. Keep a working recovery path before installation. A patch may be unavailable when its source policy is missing or has an unsupported structure.

KernelSU / APatch users must allow the Android system framework to see module mounts. In App Profile (superuser configuration), open “Android System” and turn off the “Unmount modules” option. Otherwise features such as spatial audio or head tracking may not take effect.

## Download and install

1. Download the latest ZIP from [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases).
2. Install it from Magisk, KernelSU, or APatch Manager.
3. Reboot the device.

Salt Music (`com.salt.music`) is enabled by default.

## Configure package names

After installation, edit:

```text
/data/adb/modules/SaltMusicEnhance/packages.txt
```

Add one Android package name per line. Blank lines and lines beginning with `#` are ignored:

```text
# Reboot after saving
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

Save the file and reboot. Existing `packages.txt` contents are preserved during module upgrades.

## How it works

During installation and early boot, the module locates the source policy in this order: cloud policy, `/system_ext`, then `/system/system_ext`. It keeps a clean copy, clones the QQ Music (`com.tencent.qqmusic`) entries for the configured packages, and bind-mounts the generated policies over the files used by the system. MetaAudio falls back to the HeyTap Music template when needed.

## Logs

```text
/data/adb/modules/SaltMusicEnhance/saltmusic.log
```

The log reports the selected policy paths, patch generation, bind mounts, and package verification results.

## Build from source

Install `zip` and `unzip` on Linux, WSL, or Git Bash, then run:

```sh
bash scripts/build.sh 3.1.1
```

The output is `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v3.1.1.zip`. The build uses an explicit runtime-file allowlist, so repository documentation, GitHub metadata, and the local troubleshooting directory are never included in the flashable ZIP.

## Manual release workflow

Open **Actions** → **Build and Release** → **Run workflow**, enter a version such as `3.1.1`, and start the run. The workflow validates the version, updates `module.prop` inside the package, builds and tests the ZIP, creates the `v<version>` Release, and uploads the asset.

The repository starts its published release history at the current stable version, `v3.1.1`; historical v1.x and v2.x releases are not recreated.

## License

[Apache License 2.0](LICENSE)
