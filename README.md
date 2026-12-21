# ColorOS 音乐增强

> ColorOS Audio Policy Patcher Enhancer · 原名“Salt Music音频增强” · 依赖 NoMount 元模块

一个面向 ColorOS 的系统无修改音乐增强模块，做两件互不影响的事：让你指定的音乐应用用上系统自带的音乐音效策略；让播放器从 88.2 kHz 起就能直通，不申请直通的（如 Tidal）也可以在页面里指定（目前只适配 PJZ110 的一个系统版本，见 [88.2 kHz 直通](#882-khz-直通)）。

策略部分是音频策略补丁。它以 OEM 已有音乐策略为模板，为 Salt Music 或你指定的其他应用补充 Multimedia 与 MetaAudio 策略条目。系统与在线 XML 分别生成补丁，保留各自版本及全部原有策略，由 ROM 按原有规则选择和仲裁；OTA、云控或包名变化在下次开机时检查并重建，没有后台热重载。

[English](#english)

## 功能

- 启动期最多等待 120 秒只读核验 Atlas 文件视图，不再进入或挂载进程命名空间
- 分别修补 Multimedia、MetaAudio 的系统策略和存在的在线云控策略，每个实际目标使用自己的源 XML
- 保留各份 XML 的原版本和全部原有策略，仅克隆模板补充配置包名，不以一个源覆盖其他策略文件
- 模板三选一：QQ音乐 `com.tencent.qqmusic`（默认）、ColorOS 自带的音乐 `com.heytap.music`、网易云音乐 `com.netease.cloudmusic`；某份策略里没有选中的应用时，依次改用自带音乐、QQ音乐、网易云音乐
- 在 KernelSU 里点开模块，从应用列表里选要加的应用（存在 `packages.txt`）；安装、升级和同版本重装均保留已有包名配置
- 统一读取包名、检查 XML 结构及版本、克隆模板，并结合源文件、配置、补丁引擎及输出哈希校验缓存
- 开机时先准备全部目标，再注册 NoMount 规则；准备失败时不交付旧产物
- 系统策略生成标准 `system/system_ext/etc/` 目录树，在线 `/data` 策略显式注册 NoMount 规则；不生成真实策略挂载
- 88.2 kHz 起直通，同一播放器切换采样率时直通不断；`config.conf` 里可关，系统版本不匹配时自动跳过，不影响策略部分
- 每个播放器可单独选“默认”或“直通”，不申请直通的播放器也能在扬声器上直通
- 扬声器直通的音量按档位自动补偿，可统一微调，也可按播放器单独调
- 在 KernelSU 里点开模块就能设置，另带 Tidal 24 位输出开关
- 带 `updateJson`，新版会在 KernelSU 管理器里提示更新

## 兼容性与验证范围

- 目标平台延续原有的 ColorOS 15 及以上支持范围，具体取决于设备上的 OEM 策略结构
- 特定 PJZ110（ColorOS 17 / Android 17）已完成 v3.2.1 冷启动检查；Salt 播放期日志确认 MetaAudio 空间音频（`IsSpat(Y)`）、Spatializer 和 Relative World 头部追踪均已触发。这不代表所有 ColorOS 15–17 设备均已实测兼容
- 必须启用 NoMount 元模块并重启，确保 `/data/adb/modules/nomount/bin/nm version` 可用；以 KernelSU + NoMount 为迁移目标，APatch + NoMount 尚未完整验证，传统 Magisk 挂载不再支持

- 88.2 kHz 直通只认 PJZ110 ColorOS 17.0.2.300 的两个音频策略库（按 SHA-256 核对），其他系统上只有策略部分生效

不同机型和 ColorOS 版本的策略结构可能不同。安装前请保留可用的恢复方式。缺少源文件、源 XML 损坏、结构或版本检查失败，以及缺少可用模板时，会明确报告失败。MetaAudio 不会在模板缺失时编造默认条目。

模块状态表示 NoMount 规则、策略文件视图与包名配置检查结果；PJZ110 的本次播放效果另有运行日志验证。具体音效仍取决于 ROM、应用和音频设备。

## 下载与安装

1. 从 [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases) 下载已发布的 ZIP，或使用本地构建产物。
2. 先启用 NoMount 元模块并重启，再在 KernelSU（或待验收的 APatch）管理器中刷入 ZIP。
3. 重启设备，查看本次启动日志和检查结果。

### 从 Salt Music音频增强（3.2.1 及更早）升级

4.0.0 起模块 ID 从 `SaltMusicEnhance` 改成 `coloros_music_enhance`，管理器会把它当成另一个模块。直接刷入新版即可，不用先卸载：安装时会搬走旧版的 `packages.txt` 和原始策略副本，成功后给旧版打上卸载标记，重启时由管理器删掉。安装失败时旧版原样保留。3.2.1 及更早没有在线更新，要手动刷一次。

完整中英文更新日志见 [CHANGELOG.md](CHANGELOG.md)。

全新安装的默认配置包含 Salt Music：

```text
com.salt.music
```

安装只处理本次安装目录，不修改现有已安装模块目录。若策略已被旧版挂载或 NoMount 重定向，不会把补丁误存为原始策略，生成延迟到下次开机。升级必须重启以清除旧挂载，不能靠热替换脚本完成后端迁移。

## 自定义应用包名

安装后编辑：

```text
/data/adb/modules/coloros_music_enhance/packages.txt
```

一般不用手动改：在 KernelSU 里点开本模块，到“音效”页选应用和模板，重启生效。手动编辑时，每行填写一个完整 Android 应用包名，不填写应用显示名称或用逗号拼接多个包名。空行和以 `#` 开头的整行注释会被忽略。例如：

```text
# 保存后重启生效
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

读取时兼容 UTF-8 BOM 和 CRLF 换行，去除行首尾空白并对重复包名去重。包名至少包含以 `.` 分隔的两段；每段以英文字母或下划线开头，后续仅接受英文字母、数字和下划线。仅支持整行注释，不要在包名后追加注释。非法行会明确报错，不能静默跳过；文件缺失或没有有效条目且无非法行时，回退到 `com.salt.music`，因此清空列表不会停用补丁。

模板存在 `config.conf` 的 `POLICY_TEMPLATE`（`qqmusic`、`heytap`、`netease`），对名单里所有应用生效，升级时保留。三者的条目不完全相同，例如音轨淡入淡出的参数，自带音乐是 5，另两个是 7；网易云音乐还在系统的强制混音名单里，可能影响直通。用 QQ音乐模板时如果遇到定时关闭失效、没放完就跳到下一首（[#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)），可以换成自带音乐试试。模板条目里写着模板应用自己进程名的，不会复制。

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

## 88.2 kHz 直通

播放器自己申请直通输出（如椒盐音乐的 Direct PCM）时，系统原本只给 96 kHz 起的歌直通，88.2 kHz 会被转成 48 kHz 走混音。这部分把门槛放到 88.2 kHz。

- 默认打开。`config.conf` 的 `DIRECT_88K` 改成 `0` 可关，重启生效；升级时保留设置。
- 44.1 / 48 kHz 照系统原样走混音；不申请直通或硬件解码（offload）的播放器不受影响，除非在下面的页面里选了“直通”。
- 直通的声音不经过杜比和手机自带音效，和系统原来的 96 kHz 直通一样。
- 这部分原来在[杜比模块](https://github.com/Andrea-lyz/dolby-pjz110-fix) 1.5.6 里。杜比模块还是 1.5.6 时由它提供，本模块认出来就不重复挂，状态显示“由旧版杜比模块提供”，开关也以它的 `config.conf` 为准，也没有下面的音量补偿。第一次安装本模块时会沿用杜比模块里的开关。

### 设置页面和每个播放器的走法

在 KernelSU 管理器里点开本模块，可以：

- 给播放器选走法。“直通”：88.2 kHz 及以上的双声道 PCM 歌曲在扬声器上走直通，手动切歌后生效（有的播放器要切两次；Tidal 连续播放同样格式的歌时一直用同一条通道，不切歌就不变）；“默认”：照系统原样，播放器自己申请直通的仍会直通。
- 直通口只有一路。占着它的播放器暂停后，会让给正在播放的那个；还在出声的不会被抢。
- 实验室功能（“关于”页，默认关）：打开后，播放器卡片里可以选“所有采样率”，44.1 / 48 kHz 的双声道歌曲也走直通。这些歌在扬声器上不再有杜比和系统音效，音量可能偏小；扬声器硬件固定 48 kHz，44.1 kHz 仍要转换一次，只是由音频芯片来做。只替选中的播放器放行，系统的门槛不变，通话、通知、其他应用、耳机和蓝牙照旧；响铃和通话时不会替播放器申请直通。
- 调直通音量。每个播放器可以跟随通用设置、单独加减 −12 ～ 12 dB，或不补偿；松手就能听到。
- 开关 Tidal 的 24 位输出，在它自己的卡片里，添加 Tidal 后才有。Tidal 默认把 24 位歌曲截成 16 位再播放；这个开关打开它自带但默认关着的浮点输出。切换时会关掉 Tidal。
- 看正在放的歌走直通还是混音，开关整个直通功能（重启生效）。

杜比、多声道、44.1 / 48 kHz、硬件解码、游戏和通知声始终照系统原样；耳机、蓝牙和 USB 也不会被改成直通。直通口被占用时，按原来的参数再向系统申请一次，结果和没有本模块时一样。

设置存在 `apps.conf`，一行一个 `包名 走法 音量`，例如 `com.aspiro.tidal direct 4`；升级时保留，直接改文件要重启生效。应用分身和本体共用一份设置。

### 扬声器直通的音量

混音那路经过杜比和手机自带音效，轻的声音会被抬高、响的会被压低；直通没有这一步，平时听着就偏小。同一段测试音用手机麦克风录下来比较（椒盐音乐，扬声器，K 加权）：

| 音量档位（满 160） | 混音比直通响多少（随内容变化） | 中位数 | 自动补偿 |
|---|---|---|---|
| 45 | 2.5 ～ 11.2 dB | 约 4 dB | 4 dB |
| 74 | −0.9 ～ 8.1 dB | 约 4 dB | 4 dB |
| 100 | −4.6 ～ 5.7 dB | 约 1 dB | 1.8 dB |
| 120 | −5.9 ～ 4.0 dB | 约 −2 dB | 不加 |

差值随歌曲内容变化，补偿只能让多数歌接近，做不到首首一样；混音多出来的低音也补不回来。很响的歌在 74 档会比混音响 5 dB 左右。

- `config.conf` 的 `DIRECT_VOLUME`：`0` 自动（默认）；`-12` 到 `12` 的整数，在自动的基础上再加减几 dB；`off` 不补偿。在页面里改当场生效，直接改文件要重启；升级时保留。播放器有单独设置时以它为准。
- 只对“设备只有扬声器的直通输出”有效，耳机、蓝牙、USB、硬件解码和混音都不变。补偿后不超过满音量（0 dB），不会因此削顶；档位越高一定越响。

### 改了什么

| 库 | 函数 | 位置 | 原来 | 改成 | 作用 |
|---|---|---|---|---|---|
| `/system_ext/lib64/libaudiopolicyextimpl.so` | `handlePcmDirectOutputEffects` | `0x4c9a4` | `cmp w8,#0x176` | `#0x157` | 低于门槛的直通 / offload 请求被改成 deep buffer（走混音，好让手机自带音乐音效作用上） |
| `/system/lib64/libaudiopolicymanagerdefault.so` | `openDirectOutput` | `0x4f310` | `cmp w8,#0x177` | `#0x158` | 有“不能 offload 的音效”（手机自带的 OplusAudioX）开着就不给直通，OPLUS 只豁免 96k 起；从 44.1k 切到 88.2k 时上一首还在混音上，它就开着 |
| 同上 | `openDirectOutput` | `0x4f2b0` | `b.ne` | `b` | 直通口满了时，OPLUS 对 `direct_pcm_out` 直接拒绝；改成和 AOSP 一样让旧的那一路让位 |
| 同上 | `openDirectOutput` | `0x4f538` | 只打 ALOGV 日志 | `bl 0xd7390` | 旧输出口的会话号（`+0x1ec`）和新请求相同，或者没在出声，才关掉它；否则照原样退回混音 |
| 同上 | `openDirectOutput` | `0x4f308` | `ldr w8,[x22]` | `bl 0xd738c` | 上面第二道门槛读采样率的地方；选了“所有采样率”的播放器报成 88.2k |
| 同上 | `getOutputForDevices` | `0x815c4` | `blr x8` | `bl 0xd7388` | 第一道门槛由这里调用；同样只对选了“所有采样率”的播放器报成 88.2k |
| 同上 | `checkAndSetVolume` | `0xb553c` | `fmov s0,s8` | `bl 0xd7380` | 把算好的 dB 交给输出之前，先过一遍补偿 |
| 同上 | `getOutputForAttrInt` | `0x4b048` | `blr x9` | `bl 0xd7384` | 设备已选好、正要找输出口时，看应用要不要直通 |
| 同上 | 代码段末尾的空位 | `0xd7380` | 全 0 | 1040 字节代码 | 选走法、让位和音量补偿，源码在 `tools/direct.S` |
| 同上 | 程序头 | `0xd0` | `0xa9380` | `0xaa000` | 把可执行段延到页尾，盖住新加的代码 |

两处门槛按 `采样率 >> 8` 比较，改完都是 88064：88.2k 和 96k 一样，44.1k / 48k 不变。实验室功能不动这两个数，只在替选中的播放器申请的那一刻把采样率报成 88.2k，真正播放的格式不变。系统给网络通话的标志（`0x8001`）本来就不受这两道门槛管，改前改后结果一样。

**怎样认出应用**：每个应用的设置写成属性 `debug.cme.app.<应用 id>`。选输出口时知道 uid，顺手记下“会话号 → uid”；算音量时从输出描述（`+0x1ec`）拿到会话号，再对回 uid。

**直通口怎样让位**：直通口只有 1 路，DSP 也只有一路 PCM offload 的处理图。椒盐每首歌用同一个会话号，切歌时旧的直通口还没关，新歌就开不出直通，只能整首走混音。让同会话的旧口让位，新歌从头就直通。别的应用来要时，占着的那个没在出声（例如暂停了）才让；正在出声的不让，后来的退回混音。被收走的播放器继续播放时会重新申请（椒盐、Tidal 都试过）。把 `direct_pcm_out` 的 `maxOpenCount` 改成 2 试过：DSP 建不出第二路，新歌开头约 0.3 秒没声音，已放弃。

**已知**：一首歌自然放完、下一首采样率不同时，上一首缓冲里没放完的部分（不到 0.3 秒）可能被截掉，没实测。

### 怎样生效和退回

`common/direct.sh` 在 post-mount 阶段（audioserver 启动前）核对两个库的 SHA-256，以手机上的原厂文件为底改字节，再核对结果，用 NoMount 规则交付。两个库要么都换，要么都不换。不改系统文件，规则只在内存里，关掉或停用模块后重启即恢复。

出问题时会自己退回：

- 连续两次开机没有完成，就停用这部分，重装模块或把开关关一次再开可恢复。
- 开机后 audioserver 反复重启，立即撤掉规则，让它下次用原厂文件启动。
- 已有别的模块替换了这两个库，不碰它的规则，状态显示冲突。

模块状态里“；”后面就是这部分的结果。播放 88.2k 的歌时，出声的线程应是 `type 1 (DIRECT)`、采样率 88200：

```sh
cat /data/adb/modules/coloros_music_enhance/.policy_state/direct
grep Direct /data/adb/modules/coloros_music_enhance/enhance.log
dumpsys media.audio_flinger | grep -E '^Output thread|Sample rate:'
```

### 适配新系统版本

系统更新后两个库变了，状态会显示“不支持此系统版本”，照原厂 96 kHz 起直通。要继续用：

- 扩展库里在 `handlePcmDirectOutputEffects` 找 `lsr w8, w8, #8; cmp w8, #0x176; b.hi`。
- 本体里在 `openDirectOutput` 找 `lsr w8, w8, #8; cmp w8, #0x177; b.hs`；打印 `can't open new direct pcm output for session` 之前的 `cmp w24, #0x1; b.ne`（目标是 AOSP 让位循环）；让位循环里打印 `closeOutput %d to prioritize` 的 ALOGV 那段（换成会话号比较，偏移看复用直通口时和 `[sp,#0x44]` 比较的那个字段）。
- 音量：在 `checkAndSetVolume` 里找最后把 dB 交给 `outputDesc->setVolume`（虚表 `+0x60`）的 `fmov s0, s8`，确认当时输出描述、设备集合各在哪个寄存器，输出标志看 `releaseOutput` 怎么判断 DIRECT；改 `tools/direct.S` 和 `tools/build_direct.py` 里的地址，再用 `python tools/build_direct.py --write <原厂库目录>` 写进脚本并得到新的校验值。
- 走法：在 `getOutputForAttrInt` 里找调用 `getOutputForDevices` 的 `blr x9`（参数里有设备集合、会话号、attributes、config、flags），确认 uid 存在栈上哪里；会话表放在 `.bss` 那一页的末尾，确认没人用。
- 更新 `common/direct.sh` 的校验值和十进制偏移（代码段文件偏移等于地址），用 `DIRECT_STOCK_DIR=<两个原厂库所在目录> python3 tests/test_direct.py` 核对，再上真机。

## 日志与检查

Android 17 报告列出了来自本模块 `policy/*.xml` 的三条真实挂载。3.2.1 移除早期根挂载和 Atlas 补挂，删除 `skip_mount`，交由 NoMount VFS 交付。NoMount 不可用时明确失败，不回退到真实挂载。

规则、配置与进程视图检查通过后显示 `策略已就绪`；`NoMount不可用` 表示依赖缺失、禁用或 API 不可用；等待 Atlas 启动、身份核验和文件视图异常继续分别显示。状态不直接证明内存策略已重载，Atlas 只读观察有启动时间上限。

在设备的 root shell 中查看以下信息：

```sh
MODDIR=/data/adb/modules/coloros_music_enhance
cat "$MODDIR/enhance.log"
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
python3 tests/test_direct.py
bash scripts/build.sh 4.0.0
```

`tests/test_policy.py` 支持合成策略用例及可选的本地设备 XML 回归；本地回归用于检查生成逻辑，不能替代启用模块后的设备验收。`tests/test_direct.py` 用仿造的库检查 88.2 kHz 直通、设置页面的后台和安装搬家；原厂库不能公开，`DIRECT_STOCK_DIR` 指向它们时才核对真实校验值。`tests/test_direct_code.py` 用 unicorn 模拟器逐条执行加进库里的机器码（没装 unicorn 就跳过）；设了 `NDK_BIN` 时还会核对脚本里的字节和源码编译结果一致。

构建产物为 `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v4.0.0.zip`，对应 `version=4.0.0`、`versionCode=40000`。仅打包运行文件，不包含 `skip_mount`、生成的策略目录树、文档、测试和本地排查数据。

## 手动发布工作流

仓库提供 **Build and Release** 手动工作流。在 GitHub **Actions** 页面选择该工作流，点击 **Run workflow**，显式填写待发布版本号，例如 `4.0.0`。

工作流校验版本、设置 ZIP 内的 `module.prop`、运行回归并检查 ZIP，然后从 `CHANGELOG.md` 提取相应版本的中英文说明，创建或更新对应 Release 及其资产。

`module.prop` 的 `updateJson` 指向最新 Release 里的 `update.json`，工作流用 `tools/update_json.py` 生成它，并把更新日志作为 `changelog.md` 一起上传。`versionCode` 比手机上的大，KernelSU 管理器才会提示更新。

## 目录结构

源码：

```text
.
├── META-INF/                  # Magisk ZIP 安装入口
├── common/
│   ├── policy.sh              # 共享配置、目标、缓存与补丁流程
│   ├── nomount.sh             # NoMount 接口、源保护和交付
│   ├── direct.sh              # 88.2 kHz 直通和直通音量
│   ├── apps.sh                # 每个播放器的走法和音量
│   ├── webui.sh               # 设置页面的后台
│   ├── policy_xml.awk         # XML 结构/版本检查与模板克隆
│   ├── patch_multimedia.sh    # Multimedia 入口
│   └── patch_meta_audio.sh    # MetaAudio 入口
├── scripts/build.sh           # 本地/CI 共用的运行时白名单打包
├── tests/test_policy.py       # 合成用例与可选本地设备 XML 回归
├── tests/test_direct.py       # 88.2 kHz 直通与安装搬家
├── tests/test_direct_code.py  # 模拟执行加进库里的机器码
├── tools/direct.S             # 选走法和音量补偿的源码
├── tools/build_direct.py      # 编译上面的源码并写进 direct.sh
├── tools/update_json.py       # 在线更新用的 update.json
├── webroot/                   # KernelSU 设置页面
├── apps.conf                  # 每个播放器的走法和音量
├── config.conf                # 88.2 kHz 直通开关和直通音量
├── customize.sh               # 安装/升级及包名保留
├── post-fs-data.sh            # 只清理旧交付文件并记录本次启动
├── post-mount.sh              # NoMount 初始化后准备并交付策略
├── service.sh                 # 本次启动规则、内容与进程视图检查
├── module.prop                # 模块元数据
└── packages.txt               # 默认包名配置
```

设备运行时目录：

```text
/data/adb/modules/coloros_music_enhance/
├── packages.txt
├── apps.conf
├── config.conf
├── enhance.log
├── .policy_state/
│   ├── manifest               # 本次启动目标清单
│   ├── errors                 # 不可用、失败或延迟的目标
│   ├── <id>.source.xml        # 对应目标的干净源副本
│   ├── <id>.fingerprint       # 源/配置/引擎及输出哈希
│   ├── direct                 # 本次开机的 88.2 kHz 直通结果
│   └── direct.try             # 还没确认完成的开机次数
├── direct/                    # 改好的两个音频策略库
└── policy/
    └── <id>.xml               # 对应目标的补丁 XML
```

运行时生成的源副本、指纹、清单、日志和策略 XML 不提交到仓库。

## 当前版本

### v4.0.0 · versionCode 40000（未发布）

- 改名为“ColorOS 音乐增强”，ID 改为 `coloros_music_enhance`，自动从旧 ID 搬走设置并卸载旧版
- 接管杜比模块 1.5.6 的 88.2 kHz 直通和切歌让位，加上开机失败自动停用
- 扬声器直通的音量自动补偿，可微调
- KernelSU 设置页面：每个播放器的走法和音量、Tidal 24 位输出
- 实验室功能：选中的播放器 44.1 / 48 kHz 也直通（默认关）；暂停的播放器让出直通口
- 支持 KernelSU 在线更新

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

ColorOS Audio Policy Patcher Enhancer (module name “ColorOS 音乐增强”, formerly “Salt Music音频增强”) is a systemless music module requiring the NoMount metamodule. It does two independent things: gives the music apps you choose the system's own music effect policies, and lets players that request direct output go direct from 88.2 kHz (currently one PJZ110 build only, see [88.2 kHz direct output](#882-khz-direct-output)).

The policy part clones existing OEM entries for configured apps, independently patches system and online Multimedia/MetaAudio XML, preserves versions and original policies, and leaves ROM arbitration unchanged. Inputs are checked at boot; there is no background hot reload.

## Features

- Verifies Atlas file views read-only during a bounded startup window; never enters or mounts its namespace
- Patches system Multimedia and MetaAudio policies and any existing online policies, using each actual target's own source XML
- Preserves every source's version and all original policies, adding cloned entries without replacing other files with one shared source
- Copies the entries of one of three apps: QQ Music `com.tencent.qqmusic` (default), the built-in Music app `com.heytap.music` or NetEase Cloud Music `com.netease.cloudmusic`; a policy without the chosen app falls back to the built-in Music app, QQ Music and NetEase, in that order
- Configures multiple applications through `packages.txt`, preserving the existing list during upgrades and same-version reinstalls
- Shares package parsing, XML structure/version checks and template cloning; validates the cache against source, configuration, engine and output hashes
- Prepares all targets before registering NoMount rules, without delivering stale output after failure
- Publishes system policy files in the standard module tree and registers online `/data` files explicitly through NoMount; creates no real policy mounts
- Direct output from 88.2 kHz, kept when one player changes sample rate between tracks; can be switched off in `config.conf` and is skipped on unsupported builds without affecting the policies
- Direct output on the speaker for chosen players, even if they never request it
- Automatic volume compensation for direct output on the speaker, adjustable in common or per player
- Settings page inside KernelSU, with a switch for 24-bit output in Tidal
- Carries `updateJson`, so KernelSU offers new versions

## Compatibility and validation scope

- Retains the original target of ColorOS 15 or newer, subject to the device's OEM policy structure
- Version 3.2.1 passed cold-start checks on a specific PJZ110 running ColorOS 17 / Android 17; Salt playback logs show MetaAudio spatial processing (`IsSpat(Y)`), active Spatializer and Relative World head tracking. This does not establish compatibility on every ColorOS 15–17 device.
- Requires an enabled NoMount metamodule and a successful `/data/adb/modules/nomount/bin/nm version` check. KernelSU + NoMount is the verified configuration; APatch + NoMount is not fully verified, and traditional Magisk mounting is no longer supported.
- The 88.2 kHz part only accepts the two audio policy libraries of PJZ110 ColorOS 17.0.2.300 (checked by SHA-256). Elsewhere only the policy part is active.

Policy layouts can vary between devices and ColorOS releases. Keep a working recovery path before installation. Missing sources, damaged XML, failed structure/version checks and missing usable templates are reported as failures. MetaAudio does not invent default entries when a template is unavailable.

Manager status confirms NoMount rule, file-view and package-configuration checks; PJZ110 playback behavior was also verified in runtime logs above. Actual effects depend on the ROM, application and audio device.

## Download and install

1. Download a published ZIP from [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases), or use a local build.
2. Enable NoMount and reboot first, then install through KernelSU (or APatch, pending acceptance).
3. Reboot and review the current boot log and check results.

### Upgrading from Salt Music音频增强 (3.2.1 and older)

Version 4.0.0 changes the module ID from `SaltMusicEnhance` to `coloros_music_enhance`, so managers treat it as another module. Just install it; do not uninstall the old one first. The installer takes over `packages.txt` and the original policy copies and, once it has succeeded, marks the old module for removal at the next reboot. A failed installation leaves the old module as it was. Versions up to 3.2.1 have no online update, so this one must be installed by hand.

Complete bilingual release notes are in [CHANGELOG.md](CHANGELOG.md).

A fresh installation defaults to Salt Music:

```text
com.salt.music
```

Installation leaves the currently installed module untouched. Existing mounts or NoMount rules defer generation until reboot, so redirected bytes cannot become clean originals. Reboot is required to remove legacy mounts; a script hotfix cannot complete this migration.

## Configure package names

After installation, edit:

```text
/data/adb/modules/coloros_music_enhance/packages.txt
```

Use one complete Android package name per line, rather than application display names or comma-separated lists. Blank lines and full-line comments beginning with `#` are ignored:

```text
# Reboot after saving
com.salt.music
com.netease.cloudmusic
com.kugou.android
```

The parser accepts a UTF-8 BOM and CRLF line endings, trims surrounding whitespace and deduplicates repeated packages. Names must contain at least two dot-separated segments; each segment starts with an English letter or underscore and otherwise contains only English letters, digits or underscores. Only full-line comments are supported; do not append comments to package names. Invalid lines fail explicitly instead of being silently skipped. A missing file, or a list with no entries and no invalid lines, falls back to `com.salt.music`, so clearing the list does not disable patching.

Normally there is no need to edit this file: open the module in KernelSU and choose the apps and the template on the 音效 page, then reboot. The template is `POLICY_TEMPLATE` in `config.conf` (`qqmusic`, `heytap` or `netease`), applies to every listed app and survives upgrades. If the sleep timer stops working or tracks end early with QQ Music ([#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)), try the built-in Music app. NetEase is also on the system's forced-mixing list, which may affect direct output.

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

## 88.2 kHz direct output

When a player requests direct output (for example Direct PCM in Salt Player), the stock system only grants it from 96 kHz; 88.2 kHz is resampled to 48 kHz by the mixer. This part lowers the threshold to 88.2 kHz.

- On by default. Set `DIRECT_88K=0` in `config.conf` and reboot to turn it off; upgrades keep the setting.
- 44.1 / 48 kHz still use the mixer, and players that request neither direct output nor offload are unaffected unless you choose direct output for them below.
- Direct output bypasses Dolby and the phone's own effects, exactly like the stock 96 kHz path.
- It used to live in the [Dolby module](https://github.com/Andrea-lyz/dolby-pjz110-fix) 1.5.6. While that version is installed it keeps providing the same files; this module recognises them, adds nothing, the switch in the Dolby module applies, and there is no volume compensation. The first installation takes over that switch.

**Settings page and players.** Open the module in the KernelSU manager. Each player can be set to 直通 (direct) or 默认 (stock behaviour); direct sends its stereo PCM from 88.2 kHz up straight to the speaker, once you skip to another track (some players need two skips, and Tidal keeps its output while songs of the same format follow each other), even if the player never asks for it. Its volume can follow the common setting, have its own offset of −12 to 12 dB, or not be compensated, and is audible at once. The page also shows how the current track is played, and Tidal's card has a switch for its own float output, which is off by default and makes Tidal cut 24-bit tracks to 16 bits; changing it stops Tidal. There is only one direct output: a paused player gives it up to the one that wants to play, one that is audible keeps it. An experimental switch on the 关于 page (off by default) lets chosen players send 44.1/48 kHz direct as well; those songs lose Dolby and the phone's effects, and the speaker hardware still runs at 48 kHz. The system's own thresholds stay as they are, so calls, other apps and other devices are unaffected, and nothing is rerouted while the phone rings or is in a call. Dolby, multichannel, otherwise 44.1/48 kHz, offload, games, headphones, Bluetooth and USB are never rerouted. If no direct output is free, the original request is repeated and the result is the stock one. The settings are stored in `apps.conf` as `package route volume`, for example `com.aspiro.tidal direct 4`; upgrades keep them, and manual edits apply after a reboot.

**Volume on the speaker.** The mixer path runs through Dolby and the phone's own effects, which raise quiet passages and hold back loud ones. Direct output does neither, so it usually sounds quieter. Measured with the phone's microphone, the median difference is about 4 dB at volume steps 45 and 74 (of 160), 1 dB at 100 and −2 dB at 120, but it varies from −6 to +11 dB with the content, so compensation can only bring most songs close. It adds 4 dB up to step 74, less above that and nothing from step 120. `DIRECT_VOLUME` in `config.conf`: `0` automatic (default), a whole number from `-12` to `12` for an extra offset in dB, `off` for none; changes on the settings page apply at once, manual edits after a reboot. It only affects direct output that plays solely through the speaker and never exceeds full volume.

`common/direct.sh` runs at post-mount, before audioserver starts. It checks the SHA-256 of both libraries, patches copies of the phone's own files, checks the result and delivers both or neither through NoMount rules. The patched instructions are listed in the Chinese section above. System files are never modified; disabling the switch or the module and rebooting restores the stock behaviour.

It backs out on its own: two consecutive unfinished boots disable it until the module is reinstalled or the switch is turned off for one boot; an audioserver that keeps restarting gets the stock files back immediately; rules from other modules on these files are left alone and reported as a conflict.

After a system update that changes either library the status reads `不支持此系统版本` (unsupported build) and the stock 96 kHz threshold applies.

## Logs and checks

The Android 17 report identifies three real mounts backed by this module's `policy/*.xml`. Version 3.2.1 removes both early mounts and Atlas namespace repair, deletes `skip_mount` and uses NoMount VFS delivery. Backend failure is explicit; there is no real-mount fallback.

Successful rule, configuration and process-view checks show `策略已就绪` (policy ready). NoMount unavailability, Atlas startup, identity and file-view failures remain distinct. Status does not establish in-memory policy activation. Atlas observation is read-only and bounded to startup.

In a root shell on the device, inspect:

```sh
MODDIR=/data/adb/modules/coloros_music_enhance
cat "$MODDIR/enhance.log"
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
python3 tests/test_direct.py
bash scripts/build.sh 4.0.0
```

`tests/test_policy.py` supports synthetic policy cases and optional locally saved device XML. Local regression checks validate generation logic and do not replace device acceptance with the module enabled. `tests/test_direct.py` checks the 88.2 kHz part, the commands behind the settings page and migration against synthetic libraries; the stock ones cannot be published, so their hashes are only checked when `DIRECT_STOCK_DIR` points at them. `tests/test_direct_code.py` runs the added machine code in the unicorn emulator (skipped without it) and, with `NDK_BIN` set, checks that the script holds the bytes assembled from `tools/direct.S`.

The output is `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v4.0.0.zip`, with `version=4.0.0` and `versionCode=40000`. Only runtime files are packaged; `skip_mount`, generated delivery trees, documentation, tests and local diagnostics are excluded.

## Manual release workflow

The repository provides a manual **Build and Release** workflow. In GitHub **Actions**, select it, choose **Run workflow**, and explicitly enter the intended version, for example `4.0.0`.

The workflow validates the version, sets `module.prop` in the ZIP, runs regressions and checks the archive, then extracts that version's bilingual notes from `CHANGELOG.md` and creates or updates the Release and its asset.

`updateJson` in `module.prop` points at `update.json` in the latest Release. The workflow generates it with `tools/update_json.py` and uploads the notes as `changelog.md`. KernelSU only offers an update when `versionCode` is higher than the installed one.

## Directory layout

Source tree:

```text
.
├── META-INF/                  # Magisk ZIP installation entry point
├── common/
│   ├── policy.sh              # Shared configuration, targets, cache and patch flow
│   ├── nomount.sh             # NoMount API, source protection and delivery
│   ├── direct.sh              # Direct output from 88.2 kHz and its volume
│   ├── apps.sh                # Route and volume per player
│   ├── webui.sh               # Commands behind the settings page
│   ├── policy_xml.awk         # XML structure/version checks and template cloning
│   ├── patch_multimedia.sh    # Multimedia entry point
│   └── patch_meta_audio.sh    # MetaAudio entry point
├── scripts/build.sh           # Shared local/CI runtime allowlist packaging
├── tests/test_policy.py       # Synthetic and optional local device XML regression
├── tests/test_direct.py       # Direct output and migration tests
├── tests/test_direct_code.py  # Emulates the code added to the library
├── tools/direct.S             # Source of routing and volume compensation
├── tools/build_direct.py      # Assembles it and updates direct.sh
├── tools/update_json.py       # update.json for online updates
├── webroot/                   # KernelSU settings page
├── apps.conf                  # Route and volume per player
├── config.conf                # 88.2 kHz direct switch and direct volume
├── customize.sh               # Installation/upgrade and package-list preservation
├── post-fs-data.sh            # Clear previous delivery files and mark this boot
├── post-mount.sh              # Prepare and deliver after NoMount initialization
├── service.sh                 # Current boot rules, content and process-view checks
├── module.prop                # Module metadata
└── packages.txt               # Default package configuration
```

Device runtime layout:

```text
/data/adb/modules/coloros_music_enhance/
├── packages.txt
├── apps.conf
├── config.conf
├── enhance.log
├── .policy_state/
│   ├── manifest               # Current boot target manifest
│   ├── errors                 # Unavailable, failed or deferred targets
│   ├── <id>.source.xml        # Clean source copy for this target
│   ├── <id>.fingerprint       # Source/configuration/engine and output hashes
│   ├── direct                 # 88.2 kHz direct result of this boot
│   └── direct.try             # Boots not confirmed as finished
├── direct/                    # Patched copies of the two audio policy libraries
└── policy/
    └── <id>.xml               # Patched XML for this target
```

Generated source copies, fingerprints, manifests, logs and policy XML files are not committed to the repository.

## Current version

### v4.0.0 · versionCode 40000 (unreleased)

- Renamed to “ColorOS 音乐增强” with the ID `coloros_music_enhance`; takes over the settings of the old ID and retires it
- Takes over 88.2 kHz direct output and same-session handover from Dolby module 1.5.6, with automatic back-out after failed boots
- Automatic, adjustable volume compensation for direct output on the speaker
- Experimental, off by default: 44.1/48 kHz direct output for chosen players; a paused player gives up the direct output
- Supports KernelSU online updates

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
