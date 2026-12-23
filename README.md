# ColorOS 音乐增强

> ColorOS Audio Policy Patcher Enhancer · 原名“Salt Music音频增强” · 依赖 NoMount 元模块

给 ColorOS 的音乐模块，不改系统文件，在 KernelSU 里点开就能设置。它做两件互不影响的事：

- **直通**：让播放器从 88.2 kHz 起绕过系统混音直接输出，Tidal 这类自己不申请直通的也可以指定。**目前只适配一加 13（PJZ110）的 ColorOS 17.0.2.300**，其他系统上自动跳过。
- **音效名单**：让你选的音乐应用用上系统自带的音乐音效，照着 QQ音乐、自带音乐或网易云音乐的策略来。

[English](#english)

## 功能

**直通**（设置页面的“直通”页）

- 88.2 kHz 及以上的歌在扬声器上不再转成 48 kHz 走混音；系统原本 96 kHz 起才行
- 每个播放器单独选“默认”或“直通”，不会影响其他应用
- 直通没有杜比和系统音效抬音量，所以按音量档位自动补偿，可以统一调，也可以每个播放器单独调
- 连续切歌、换采样率时直通不断；暂停的播放器会让出直通口
- Tidal 24 位输出开关
- 实验室功能：选中的播放器 44.1 / 48 kHz 也直通，默认关

**音效名单**（“音效”页）

- 从应用列表里选，不用手写包名；模板三选一；系统已经支持的应用会标出来
- 每个应用可选双声道歌曲要不要加工成空间音频，默认照系统原样；多声道歌曲始终可以用
- 系统策略和在线云控策略各自打补丁，保留原版本和全部原有条目
- 系统更新、云控更新或改了名单后，下次开机自动检查并重建

**其他**

- 只通过 NoMount 交付，不挂载、不改系统文件，停用后重启即恢复
- 直通部分连续两次开机没完成就自动停用
- 支持 KernelSU 在线更新

## 兼容性

| 部分 | 支持范围 |
|---|---|
| 音效名单 | ColorOS 15 及以上，取决于系统里的策略结构；实测过 PJZ110 · ColorOS 17 |
| 直通 | 只有 PJZ110 · ColorOS 17.0.2.300，开机时按 SHA-256 核对两个音频策略库，对不上就跳过。其他版本见[适配教程](#适配其他系统版本与机型) |

- 必须先启用 NoMount 元模块并重启。实测环境是 KernelSU + NoMount；APatch + NoMount 没有完整验证，不再支持传统 Magisk 挂载。
- 安装前请保留可用的恢复方式。缺少源文件、XML 损坏、检查不通过或找不到模板时，会明确报告失败，不会编造条目。
- “策略已就绪”表示规则、文件和名单检查通过，具体音效仍取决于系统、应用和音频设备。

## 下载与安装

1. 启用 NoMount 元模块并重启。
2. 从 [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases) 下载 ZIP，在 KernelSU 管理器里刷入。
3. 重启。模块描述里的“状态”会写明两部分的结果。
4. 在 KernelSU 里点开本模块，按需要设置。

**同时用[杜比模块](https://github.com/Andrea-lyz/dolby-pjz110-fix)的**：88.2 kHz 直通原来在它的 1.5.6 里，1.6.0 起移到本模块。先装本模块，再更新杜比模块，然后重启一次即可，原来的开关设置会沿用。不需要杜比也可以单独用本模块。

### 从 Salt Music音频增强（3.2.1 及更早）升级

4.0.0 起模块 ID 从 `SaltMusicEnhance` 改成 `coloros_music_enhance`，管理器会把它当成另一个模块。直接刷入新版即可，不用先卸载：安装时会搬走旧版的 `packages.txt` 和原始策略副本，成功后给旧版打上卸载标记，重启时由管理器删掉。安装失败时旧版原样保留。3.2.1 及更早没有在线更新，要手动刷一次。

安装不会改动正在使用的模块目录，都在重启后生效。升级和重装保留全部设置。更新日志见 [CHANGELOG.md](CHANGELOG.md)。

## 使用

### 直通

1. “直通”页点“添加”，选播放器。新加的播放器默认就是“直通”。
2. 手动切一首歌。有的播放器要切两次；Tidal 连续播放同样格式的歌时一直用同一条通道，不切歌就不变。
3. 页面顶部会显示正在放的歌走的是直通还是混音，以及采样率和音量。

| 选项 | 作用 |
|---|---|
| 走法：默认 | 照系统原样。播放器自己申请直通的（如椒盐音乐的 Direct PCM）仍会直通，88.2 kHz 起 |
| 走法：直通 | 双声道歌曲直通：扬声器上 88.2 kHz 起，USB DAC 上 44.1 kHz 起 |
| 直通时的音量补偿 | 跟随通用、单独加减 −12 ～ 12 dB，或不补偿；松手就能听到 |
| 24 位输出 | 只在 Tidal 的卡片里。Tidal 默认把 24 位歌曲截成 16 位再播放，打开后完整输出；切换时会关掉 Tidal |

- 直通的声音不经过杜比和系统音效，这是直通本来的样子。想要杜比的播放器选“默认”。
- 杜比、多声道、硬件解码、游戏和通知声始终照系统原样；有线耳机和蓝牙不会被改成直通。
- 接 USB DAC 时，直通按歌曲原来的采样率送出，不加音量补偿，也没有杜比和系统音效。
- 直通口只有一路。同一个播放器切歌时，新歌接替上一首；占着它的播放器暂停后，会让给正在播放的那个；还在出声的不会被别的应用抢走，后来的走混音。
- 应用分身和本体共用一份设置。

### 实验室功能：44.1 / 48 kHz 也直通

在“关于”页打开（默认关），播放器卡片里会多出“88.2 kHz 起 / 所有采样率”。只管扬声器，USB DAC 不需要它。

- 选“所有采样率”后，这个播放器的所有双声道歌曲在扬声器上都不再有杜比和系统音效，音量可能偏小。
- 扬声器硬件固定 48 kHz，44.1 kHz 仍要转换一次，只是改由音频芯片来做。
- 只替选中的播放器放行，系统的门槛不变，通话、通知、其他应用、有线耳机和蓝牙照旧。响铃和通话时不替播放器申请直通；通话中切过歌的，挂断后再手动切一次才回到直通。

### 高精度重采样

在“直通”页的“通用设置”里，默认打开，手动切歌后生效，不用重启。

- 没走直通的歌，采样率和输出不同时要由系统转换一次，例如蓝牙上 48 kHz 转 192 kHz、扬声器上 44.1 kHz 转 48 kHz。打开后用更精细的滤波，转换带来的失真更小。
- 直通的歌不经过这一步。蓝牙上 44.1 kHz 转 192 kHz 改善很小，见[实测](#高精度重采样的实测)。
- 改善能测出来，但多半听不出来。

### 音效名单和模板

在“音效”页选应用和模板，重启生效。

| 模板 | 说明 |
|---|---|
| QQ音乐（默认） | 音轨淡入淡出参数为 7：开始播放时淡入，停止时淡出 |
| 音乐（ColorOS 自带） | 淡入淡出参数为 5：开始播放时淡入，停止时不淡出。用 QQ音乐模板时如果定时关闭失效、没放完就跳下一首（[#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)），可以换成它试试 |
| 网易云音乐 | 和 QQ音乐基本相同，淡入淡出参数也是 7 |

模板对名单里所有应用生效。某份策略里没有选中的应用时，依次改用自带音乐、QQ音乐、网易云音乐。模板条目里写着模板应用自己进程名的，不会复制；系统专门给网易云音乐开的 `force-mix-whitelist`（歌曲数据没备齐时也照样混音，和直通无关）也不会复制。

**系统已经支持的应用**也可以加进来，不会重复，也不会改动系统给它定好的值，只补上缺的条目。所以换模板改不了这些值，例如网易云音乐的淡入淡出参数始终是 7。页面上会标明：

- “系统已支持”：三个模板应用共有的条目它都有，例如 QQ音乐。加进来主要是为了能关掉下面的双声道空间音频。
- “部分支持”：只有其中一部分，例如 Apple Music 没有全息音频，加进来会补上。
- 从名单里移除，重启后就恢复系统原样。

**双声道空间音频**：每个应用下面有一个开关，手动切歌后生效，不用重启。系统本来就这样处理的应用（QQ音乐、网易云音乐、Apple Music 等）默认打开，其他的默认关闭。

- 关闭时，双声道歌曲不经系统的空间音频和全息音频处理；打开后，会被加工成环绕声。
- 关闭时，这个应用也不参与全息音频，比如和其他应用同时出声时的方位摆放。只在系统全息音频名单里的应用（多是听书、视频类，例如喜马拉雅）除外，关闭时保持系统原样，页面上会写明。
- 5.1、全景声这类多声道歌曲不受它影响，手机或耳机打开空间音频就会用上。播放器要真的送出多声道才行：椒盐音乐开着 Direct PCM 时会先压成双声道。
- 有其他改动等着重启时，这个开关也一起等到重启后生效。

### 手动编辑

一般用不到。三个文件都在 `/data/adb/modules/coloros_music_enhance/`，升级时保留，直接改要重启生效。

| 文件 | 内容 |
|---|---|
| `packages.txt` | 音效名单，一行一个包名；`#` 开头的整行是注释。有写错的行会报错；清空等于默认的 `com.salt.music` |
| `apps.conf` | 直通设置，一行一个 `包名 走法 音量`，例如 `com.aspiro.tidal direct 4`。走法 `default` / `direct` / `all`（所有采样率，要打开实验室功能）；音量 `global` / `-12`～`12` / `off` |
| `config.conf` | `POLICY_TEMPLATE` 模板、`DIRECT_88K` 直通总开关、`DIRECT_VOLUME` 通用音量、`LAB_DIRECT_ALL` 实验室功能、`RESAMPLER_HQ` 高精度重采样、`STEREO_SPATIAL` 双声道也做成空间音频的应用、`STEREO_SPATIAL_OFF` 系统本来就做但不想要的应用（包名都用空格分开） |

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

系统原本只给 96 kHz 起的歌直通，88.2 kHz 会被转成 48 kHz 走混音。这部分把门槛放到 88.2 kHz，并能替指定的播放器申请直通。用法见[使用](#使用)，这里是原理和实测。

- 总开关是“直通”页的“直通功能”，也就是 `config.conf` 的 `DIRECT_88K`，重启生效。
- 申请不到直通时，按原来的参数再向系统申请一次，结果和没有本模块时一样。
- 杜比模块还是 1.5.6 时由它提供直通，本模块认出来就不重复挂：状态显示“由旧版杜比模块提供”，开关以它的 `config.conf` 为准，也没有音量补偿和按播放器设置。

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

### 高精度重采样的实测

系统混音用 `libaudioprocessing.so` 里的 `AudioResamplerDyn` 转换采样率。输出 48 kHz 及以上时，它每次新建转换都读这两个属性，没设就用内置值：

| 属性 | 内置 | 打开后 |
|---|---|---|
| `ro.audio.resampler.psd.halflength` | 32 | 96 |
| `ro.audio.resampler.psd.stopband` | 90 | 120 |

在 PJZ110 上直接调用系统库，用正弦信号测（杂散相对信号）：

| 转换 | 指标 | 内置 | 打开后 |
|---|---|---|---|
| 44.1 → 48 kHz | 20 kHz 信号的杂散 | −91 dB | −126 dB |
| 48 → 192 kHz | 1 ～ 21 kHz 里最差的杂散 | −94 dB | −132 dB |
| 96 → 48 kHz | 26 kHz 信号混叠进可听范围边缘 | −22 dB | −120 dB |
| 44.1 → 192 kHz | 10 ～ 20 kHz 里最差的杂散 | −88 dB | −90 dB |

- 代价：每一路转换最多占单个核心约 1%，延迟多约 1.5 毫秒。
- `af.resampler.quality` 在这条路上不起作用，低、中、高档的结果完全一样。
- 系统或别的模块已经设成其他值时，不覆盖。

### 改了什么

| 库 | 函数 | 位置 | 原来 | 改成 | 作用 |
|---|---|---|---|---|---|
| `/system_ext/lib64/libaudiopolicyextimpl.so` | `handlePcmDirectOutputEffects` | `0x4c9a4` | `cmp w8,#0x176` | `#0x157` | 低于门槛的直通 / offload 请求被改成 deep buffer（走混音，好让手机自带音乐音效作用上） |
| `/system/lib64/libaudiopolicymanagerdefault.so` | `openDirectOutput` | `0x4f310` | `cmp w8,#0x177` | `#0x158` | 有“不能 offload 的音效”（手机自带的 OplusAudioX）开着就不给直通，OPLUS 只豁免 96k 起；从 44.1k 切到 88.2k 时上一首还在混音上，它就开着 |
| 同上 | `openDirectOutput` | `0x4f2b0` | `b.ne` | `b` | 直通口满了时，OPLUS 对 `direct_pcm_out` 直接拒绝；改成和 AOSP 一样让旧的那一路让位 |
| 同上 | `openDirectOutput` | `0x4f538` | 只打 ALOGV 日志 | `bl 0xd7390` | 旧输出口的会话号（`+0x1ec`）和新请求相同、或是同一应用更早的会话，或者属于别的应用而且没在出声，才关掉它；否则照原样退回混音 |
| 同上 | `openDirectOutput` | `0x4f308` | `ldr w8,[x22]` | `bl 0xd738c` | 上面第二道门槛读采样率的地方；选了“所有采样率”的播放器报成 88.2k |
| 同上 | `getOutputForDevices` | `0x815c4` | `blr x8` | `bl 0xd7388` | 第一道门槛由这里调用；同样只对选了“所有采样率”的播放器报成 88.2k |
| 同上 | `checkAndSetVolume` | `0xb553c` | `fmov s0,s8` | `bl 0xd7380` | 把算好的 dB 交给输出之前，先过一遍补偿 |
| 同上 | `getOutputForAttrInt` | `0x4b048` | `blr x9` | `bl 0xd7384` | 设备已选好、正要找输出口时，看应用要不要直通 |
| 同上 | 代码段末尾的空位 | `0xd7380` | 全 0 | 1140 字节代码 | 选走法、让位和音量补偿，源码在 `tools/direct.S` |
| 同上 | 程序头 | `0xd0` | `0xa9380` | `0xaa000` | 把可执行段延到页尾，盖住新加的代码 |

两处门槛按 `采样率 >> 8` 比较，改完都是 88064：88.2k 和 96k 一样，44.1k / 48k 不变。实验室功能不动这两个数，只在替选中的播放器申请的那一刻把采样率报成 88.2k，真正播放的格式不变。系统给网络通话的标志（`0x8001`）本来就不受这两道门槛管，改前改后结果一样。

**怎样认出应用**：每个应用的设置写成属性 `debug.cme.app.<应用 id>`。选输出口时知道 uid，顺手记下“会话号 → uid”；算音量时从输出描述（`+0x1ec`）拿到会话号，再对回 uid。

**直通口怎样让位**：直通口只有 1 路，DSP 也只有一路 PCM offload 的处理图。椒盐每首歌用同一个会话号，切歌时旧的直通口还没关，新歌就开不出直通，只能整首走混音。让同会话的旧口让位，新歌从头就直通。QQ音乐每首歌换一个新会话号，只认同会话时会一首直通、一首混音，所以同一个应用里更早的会话也让位。会话号只增不减，被收走的旧歌会马上再来申请，这时新歌往往还没出声；同一个应用里旧的一律抢不回新的，否则新歌的音轨会建立失败（实测 QQ音乐要重试一次）。别的应用来要时，占着的那个没在出声（例如暂停了）才让；正在出声的不让，后来的退回混音。被收走的播放器继续播放时会重新申请（椒盐、Tidal 都试过）。把 `direct_pcm_out` 的 `maxOpenCount` 改成 2 试过：DSP 建不出第二路，新歌开头约 0.3 秒没声音，已放弃。

**已知**：一首歌自然放完、下一首采样率不同时，上一首缓冲里没放完的部分（不到 0.3 秒）可能被截掉，没实测。同一个应用用两个会话号固定的播放器轮流放歌时，会话号较小的那个可能拿不到直通，退回混音；没见到这样的播放器。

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

## 适配其他系统版本与机型

先看你要的是哪部分：

| 部分 | 换系统版本或机型时 |
|---|---|
| 音效名单 | 一般不用改代码。开机时读手机自己的策略文件来打补丁；路径或结构不同才要改 |
| 直通 | 只认登记过的两个系统库。对不上就跳过，状态显示“直通不支持此系统版本”，系统照原厂 96 kHz 起直通，不会出问题；要用就得重新定位 |

不会看汇编也没关系，用下面的提示词交给 AI。想自己做的，看后面两个场景。

### 快速方式：交给 AI 只读手机自动适配（推荐）

**准备条件**：

1. 电脑上克隆本仓库，装好 `adb`、Python 3（`pip install unicorn`）和 Android NDK 29；测试脚本要在 Linux 或 WSL 里跑。
2. 手机打开 USB 调试连上电脑，已有 Root，并启用了 NoMount 元模块。
3. 用能运行终端命令的 AI 编程助手打开仓库目录，**完整复制下面的提示词**发给它。它会先只读采集，未经你确认不会改手机。

```text
请帮我把当前仓库的「ColorOS 音乐增强」模块适配到我现在通过 ADB 连接的这台手机。

【硬性安全规则】
1. 采集和分析阶段对手机严格只读：只允许 `adb shell` 只读查询和把系统文件 `adb pull` 到电脑。不许写入手机、改系统属性、加删 NoMount 规则、写进程内存、刷模块、重启手机或重启 audioserver。
2. 绝不猜偏移。每个补丁点都要用反汇编的前后指令和所在函数证明；有一处证明不了，就保持直通功能“不支持”，只适配能确定的部分，并如实告诉我。
3. 必须保留 common/direct.sh 的保护：改之前和改之后都核对 SHA-256、两个库要么都换要么都不换、连续两次开机没完成就停用、audioserver 反复重启时撤掉规则。audioserver 崩溃会让整机没声音，不要为了通过检查而放宽这些条件。
4. 原厂库、反汇编文件不能提交到仓库，也不要上传到任何地方。放在仓库外面，或放在已被 .gitignore 忽略的「问题排查/」目录。
5. 改代码之前先给我诊断报告，等我确认。

【第 1 步：只读采集】
1. 系统：ro.product.model、ro.product.device、ro.build.version.sdk、ro.build.display.id、ro.build.fingerprint。
2. 环境：Root 方案（KernelSU / APatch / Magisk）；/data/adb/modules/nomount/bin/nm version；nm rule list 里和 audiopolicy、Multimedia_Daemon、Meta_Audio_Policy 有关的规则；本模块和 dolby_pjz110_fix 有没有装、什么版本。
3. 直通用的两个库，算 SHA-256，和 common/direct.sh 里的 DIRECT_EXT_STOCK / OUT、DIRECT_APM_STOCK / OUT / V156 比较：
   - /system_ext/lib64/libaudiopolicyextimpl.so
   - /system/lib64/libaudiopolicymanagerdefault.so
   注意：本模块或杜比模块 1.5.6 正在生效时，读到的是改过的库，不是原厂的。校验值等于 OUT 或 V156，或者 nm rule list 里有这两个路径，就停下来告诉我，让我先关掉直通功能并重启，再拉取原厂文件。
4. 手机有没有直通口：dumpsys media.audio_policy 里有没有 "direct_pcm_out"，它支持哪些采样率和格式。没有就说明直通部分不适用。
5. 音效名单用的策略文件是否存在、版本号、有没有 com.tencent.qqmusic / com.heytap.music / com.netease.cloudmusic 条目：
   - /system_ext/etc/Multimedia_Daemon_List.xml、/system_ext/etc/Meta_Audio_Policy.xml
   - /data/oplus/multimedia/Multimedia_Daemon_Online_List.xml、/data/oplus/multimedia/Meta_Audio_Policy_Online.xml
6. 已装本模块的话，再读 enhance.log、.policy_state/errors 和 .policy_state/direct。

【第 2 步：诊断报告，等我确认】
1. 属于 README「适配其他系统版本与机型」里的哪个场景。
2. 音效名单：能不能直接用；不能的话差在哪个路径、哪个模板或哪种 XML 结构。
3. 直通：用 NDK 的 llvm-objdump -d -C 反汇编两个原厂库，按 README 的「补丁点」表逐个定位，列成表：旧地址、新地址、所在函数、前后各 3 条指令、是否确定。同时核对 README 列出的寄存器、栈位置、结构体偏移和空白区。
4. 哪些改动有风险，哪些没法在电脑上验证。

【第 3 步：我确认后，新建分支修改并离线测试】
1. 新建分支 port/<机型>-<系统版本>，按 README「要改的文件」逐个改。除了明确要适配的内容，不改其他行为。
2. 先改 tools/direct.S 和 tools/build_direct.py 的地址，再运行：
   python3 tools/build_direct.py --write <原厂库目录> <输出文件>
   它会核对每个补丁点的原始字节，并打印新的校验值。原始字节对不上时，去查清楚原因，不要改掉检查。
3. 反汇编输出文件，确认每个跳转落在预期的入口、每个 bl 落在预期的函数、新增代码完全在可执行段里、没有盖到别的代码。
4. 在 Linux 或 WSL 里跑通并汇报：
   python3 tests/test_policy.py
   python3 tests/test_nomount.py
   python3 tests/test_atlas.py
   python3 tests/test_atlas_watch.py
   DIRECT_STOCK_DIR=<原厂库目录> python3 tests/test_direct.py
   DIRECT_STOCK_DIR=<原厂库目录> NDK_BIN=<NDK 的 bin 目录> python3 tests/test_direct_code.py
   最后一项必须真的跑了，不能是跳过；它可以在装有 NDK 的那个系统里跑（Windows 也行）。
5. bash scripts/build.sh <版本号> 打包。

【第 4 步：交付】
告诉我 ZIP 的路径和 SHA-256、改动清单、没能验证的地方，以及刷入后的真机验收步骤（按 README「真机验收」）和退回方法。没有我明确同意，不要刷入或重启。
```

### 场景一：同一机型系统更新

1. **先看是不是真的要改**。更新后重启，状态仍是“直通已生效”就说明两个库没变，什么都不用做。
2. **拿到原厂库**。系统更新后模块认不出新库，不会替换，直接拉就是原厂的：

   ```sh
   adb pull /system_ext/lib64/libaudiopolicyextimpl.so
   adb pull /system/lib64/libaudiopolicymanagerdefault.so
   ```

   模块还在生效时拉到的是改过的库。用 `sha256sum` 对一下 `common/direct.sh`：等于 `DIRECT_EXT_OUT`、`DIRECT_APM_OUT` 或 `DIRECT_APM_V156` 的都不是原厂文件，要先关掉直通功能并重启。
3. **反汇编**，按下表逐个找到新地址：

   ```sh
   llvm-objdump -d -C libaudiopolicymanagerdefault.so > apm.dis
   llvm-objdump -d -C libaudiopolicyextimpl.so > ext.dis
   llvm-readelf -lSW libaudiopolicymanagerdefault.so
   ```

4. **改文件**，见[要改的文件](#要改的文件)，然后跑测试、打包、[真机验收](#真机验收)。

#### 补丁点

地址是 PJZ110 17.0.2.300 的。除第一行在 `libaudiopolicyextimpl.so`，其余都在 `libaudiopolicymanagerdefault.so`。每一处改成什么、为什么改，见上面的[改了什么](#改了什么)。

| 地址 | 函数 | 怎么找 |
|---|---|---|
| `0x4c9a4` | `handlePcmDirectOutputEffects` | `ldr w8,[x6]; lsr w8,w8,#8; cmp w8,#0x176; b.hi` 里的 `cmp` |
| `0x4f308` `0x4f310` | `openDirectOutput` | `tbnz w4,#0xf` 之后的 `ldr w8,[x22]; lsr w8,w8,#8; cmp w8,#0x177; b.hs`，分别是 `ldr` 和 `cmp` |
| `0x4f2b0` | `openDirectOutput` | 打印 `can't open new direct pcm output for session` 之前的 `cmp w24,#0x1; b.ne`，跳转目标是 AOSP 的让位循环 |
| `0x4f538` | `openDirectOutput` | 让位循环里打印 `closeOutput %d to prioritize` 的那段日志的开头。同时记下日志后面关闭输出口的地址（`0x4f590`）和循环里跳过这一路的地址（`0x4f444`） |
| `0x815c4` | `getOutputForDevices` | 调用系统扩展 `forceOutputForMusicEffects` 的 `blr x8`，`x6` 是音频格式 |
| `0x4b048` | `getOutputForAttrInt` | 调用 `getOutputForDevices` 的 `blr x9`，参数依次是设备集合、会话号、attributes、config、flags |
| `0xb553c` | `checkAndSetVolume` | 把 dB 交给 `outputDesc->setVolume`（虚表 `+0x60`）之前的 `fmov s0,s8` |
| `0xd7380` | 代码段末尾 | `.plt` 之后到页尾的空白，要全是 0 并放得下新增代码（现在 1140 字节） |
| `0xd0` | 程序头 | 可执行段的 `FileSiz` / `MemSiz`，延到页尾 |

新增代码还依赖下面这些，地址变了要一起改，**没变也要逐个核对**：

| 内容 | 当前值 | 怎么核对 |
|---|---|---|
| `property_get_int32`、`AudioOutputDescriptor::isActive` 的 PLT | `0xd60d8`、`0xd5d78` | 反汇编里的 `@plt` 名字 |
| `AudioPolicyManager::getPhoneState` | `0x7d2f8` | `llvm-nm -D -C` |
| 会话表和标记 | `0xdb200` 起，`.bss` 那一页的末尾 | 在 `.bss` 实际大小之后、同一个可写页之内，没有代码引用 |
| `0x4b048` 处的 uid | `[sp,#0x5c]` | 函数开头保存参数的 `stp w3,w6,[sp,#0x58]`，`w6` 是 uid |
| `0x4f538` 处的输出描述、新请求的会话号 | `x23`、`[sp,#0x44]` | 原来的日志就把 `[sp,#0x44]` 当会话号打印 |
| 输出描述里的会话号、输出标志 | `+0x1ec`、`+0x178`（指针） | 复用直通口时和 `[sp,#0x44]` 比较的字段；`releaseOutput` 判断 DIRECT 的地方 |
| 设备集合的首个设备、数量，设备类型 | `+0x28`、`+0x38`，`+0x1c` | 读设备集合的其他函数 |
| `0xb553c` 处的 dB、输出描述、设备集合 | `s8`、`x21`、`x28` | 往前找赋值 |

#### 要改的文件

| 文件 | 改什么 |
|---|---|
| `tools/direct.S` | 开头的 `.equ` 地址，以及上表里的寄存器、栈位置和结构体偏移 |
| `tools/build_direct.py` | `CAVE`、`HOOK`、`ROUTE`、`EFFECTS`、`OPEN`、`TAKEOVER`；`patches()` 里的原始字节、`0x4f444` / `0x4f590` 两个跳转目标、可执行段大小；`COMMENTS` 里的地址 |
| `common/direct.sh` | 先手工改 `direct_patch_ext` 和 `direct_patch_apm` 前两处的十进制偏移（代码段的文件偏移等于地址），再用 `build_direct.py --write` 写入其余部分；最后更新 `DIRECT_EXT_STOCK` / `OUT`、`DIRECT_APM_STOCK` / `OUT`。脚本只打印 APM 的新校验值，EXT 的要把改一处后的文件自己算 SHA-256；两个都由 `test_direct.py` 对着原厂库复核 |
| `tests/test_direct.py`、`tests/test_direct_code.py` | 同样的地址和原始字节 |
| `webroot/index.html`、`README.md` | 写明适配的系统版本 |

- `DIRECT_APM_V156` 是杜比模块 1.5.6 在 17.0.2.300 上的产物，只对那个系统有意义，`test_direct.py` 里对应的那条核对也是。适配别的系统时不要套用。
- 目前只能登记一个系统版本，直接改就不再支持旧版本。要两个都支持，得把校验值、偏移和新增代码按版本成对登记，开机时按原厂校验值选。

### 场景二：其他一加 / ColorOS 机型

在场景一的基础上，还要看：

1. **元模块**。交付和退回都依赖 NoMount 的 `nm rule add / del / list`，没有别的后端。
2. **有没有直通口**。`dumpsys media.audio_policy` 里要有 `direct_pcm_out`。没有就只用音效名单。
3. **门槛是不是同一套**。两道 96 kHz 的检查是 OPLUS 加的，别的系统可能没有，或者写法不同。找不到时，不要照搬其中一部分。
4. **音量补偿曲线**。自动补偿是按 PJZ110 的扬声器实测定的（见[扬声器直通的音量](#扬声器直通的音量)），换机型不一定合适：`tools/direct.S` 里 −11 dB、斜率和 +4 dB 三个常数要重新测，或者把默认的 `DIRECT_VOLUME` 改成 `off`。
5. **扬声器硬件采样率**。PJZ110 固定 48 kHz，别的机型可能不同，页面和说明里的话要跟着改。
6. **音效名单**。`common/policy.sh` 里是四个策略文件的路径，`common/policy_xml.awk` 负责检查结构和复制条目。结构不认识时会明确报错，不会写出坏文件；先看 `.policy_state/errors`。

### 真机验收

刷入前先确认你能进恢复模式，或有别的办法停用模块。

1. 重启后看模块状态，应是“策略已就绪；直通已生效”。再看日志里有 `boot confirmed`，表示开机后 audioserver 一直稳定。
2. 核对 audioserver 加载的确实是改过的库：

   ```sh
   su -c 'sha256sum /proc/$(pidof audioserver)/root/system/lib64/libaudiopolicymanagerdefault.so'
   ```

3. 放 88.2k 和 96k 的歌来回切，页面显示直通，声音正常；音量键每一档都听得出变化；44.1k 照旧走混音。
4. 放歌时来通知、响闹钟、打电话，声音都正常，挂断后音乐能继续。
5. 插耳机、连蓝牙，走法和没装模块时一样。
6. 用一会儿后看 `pidof audioserver` 有没有变，变了说明它重启过，先停用再查。

**退回**：在 KernelSU 里停用本模块并重启，规则只在内存里，系统文件没有动过。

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
bash scripts/build.sh 4.3.0
```

`tests/test_policy.py` 支持合成策略用例及可选的本地设备 XML 回归；本地回归用于检查生成逻辑，不能替代启用模块后的设备验收。`tests/test_direct.py` 用仿造的库检查 88.2 kHz 直通、设置页面的后台和安装搬家；原厂库不能公开，`DIRECT_STOCK_DIR` 指向它们时才核对真实校验值。`tests/test_direct_code.py` 用 unicorn 模拟器逐条执行加进库里的机器码（没装 unicorn 就跳过）；设了 `NDK_BIN` 时还会核对脚本里的字节和源码编译结果一致。

构建产物为 `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v4.3.0.zip`，对应 `version=4.3.0`、`versionCode=40300`。仅打包运行文件，不包含 `skip_mount`、生成的策略目录树、文档、测试和本地排查数据。

## 手动发布工作流

仓库提供 **Build and Release** 手动工作流。在 GitHub **Actions** 页面选择该工作流，点击 **Run workflow**，显式填写待发布版本号，例如 `4.3.0`。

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
│   ├── atlas.sh               # Atlas 文件视图只读核验
│   ├── watch_atlas.sh         # 开机时等待并观察 Atlas
│   ├── webui.sh               # 设置页面的后台
│   ├── policy_xml.awk         # XML 结构/版本检查与模板克隆
│   ├── stereo_spatial.awk     # 双声道空间音频名单
│   ├── meta_drop.awk          # 从全息音频名单里去掉应用
│   ├── stock_apps.awk         # 列出系统已经支持的应用
│   ├── reload.dex             # 让音频服务重新读取策略
│   ├── patch_multimedia.sh    # Multimedia 入口
│   └── patch_meta_audio.sh    # MetaAudio 入口
├── scripts/build.sh           # 本地/CI 共用的运行时白名单打包
├── tests/test_policy.py       # 合成用例与可选本地设备 XML 回归
├── tests/test_direct.py       # 88.2 kHz 直通与安装搬家
├── tests/test_direct_code.py  # 模拟执行加进库里的机器码
├── tools/direct.S             # 选走法和音量补偿的源码
├── tools/build_direct.py      # 编译上面的源码并写进 direct.sh
├── tools/Reload.java          # reload.dex 的源码和编译方法
├── tools/update_json.py       # 在线更新用的 update.json
├── webroot/                   # KernelSU 设置页面
├── apps.conf                  # 每个播放器的走法和音量
├── config.conf                # 模板、直通开关、通用音量、实验室功能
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

### v4.3.0 · versionCode 40300

- 系统自带支持的应用（QQ音乐、网易云音乐、Apple Music 等）也能关掉双声道空间音频
- 标出系统已经支持的应用；网易云音乐模板不再把系统专门给它开的混音设置抄给其他应用
- 模块页面不再卡顿，命令在后台执行

### v4.2.1 · versionCode 40201

- 修复 QQ音乐一首直通、一首混音：同一个应用切歌时，新歌直接接替上一首的直通口

### v4.2.0 · versionCode 40200

- 选了“直通”的播放器，接 USB DAC 时也走直通，44.1 kHz 起，不需要打开实验室功能
- 高精度重采样：没走直通的歌转换采样率时失真更小，默认打开，可关

### v4.1.0 · versionCode 40100

- 双声道歌曲默认不加工成空间音频，每个应用可单独打开，手动切歌后生效；多声道歌曲不受影响

### v4.0.0 · versionCode 40000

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

A music module for ColorOS (named “ColorOS 音乐增强”, formerly “Salt Music音频增强”) that leaves system files untouched and is set up from its page in KernelSU. It does two independent things:

- **Direct output**: lets players bypass the system mixer from 88.2 kHz, including players such as Tidal that never ask for it. **Currently OnePlus 13 (PJZ110) on ColorOS 17.0.2.300 only**; skipped elsewhere.
- **App list for system effects**: gives the music apps you choose the system's own music effect policies, copied from QQ Music, the built-in Music app or NetEase Cloud Music.

## Features

**Direct output** (直通 page)

- Tracks from 88.2 kHz are no longer resampled to 48 kHz by the mixer on the speaker; the stock limit is 96 kHz
- Each player is set to 默认 (stock) or 直通 (direct) on its own; other apps are not affected
- Direct output is not raised by Dolby or the phone's effects, so its volume is compensated automatically, adjustable in common or per player
- Direct output continues when the sample rate changes between tracks; a paused player gives it up
- A switch for 24-bit output in Tidal
- Experimental, off by default: 44.1/48 kHz direct as well for chosen players

**App list** (音效 page)

- Pick apps from a list instead of typing package names; three templates to copy from; apps the system already supports are marked
- Choose per app whether stereo songs become spatial audio, by default as the system has it; multichannel songs can always use it
- System and online policies are patched separately, keeping their versions and every original entry
- System updates, online policy updates and list changes are picked up at the next boot

**General**

- Delivered through NoMount only: no mounts, no changed system files, stock behaviour after disabling and rebooting
- The direct part switches itself off after two unfinished boots
- Online updates in KernelSU

## Compatibility

| Part | Supported |
|---|---|
| App list | ColorOS 15 or newer, subject to the device's policy layout; tested on PJZ110 with ColorOS 17 |
| Direct output | PJZ110 with ColorOS 17.0.2.300 only; two audio policy libraries are checked by SHA-256 at boot and the part is skipped if they differ. For others see [Porting](#porting-to-other-builds-and-models) |

- Requires the NoMount metamodule, enabled and rebooted. Tested with KernelSU + NoMount; APatch + NoMount is not fully verified and traditional Magisk mounting is no longer supported.
- Keep a working recovery path. Missing sources, damaged XML, failed checks and missing templates are reported as failures; no entries are invented.
- `策略已就绪` (policy ready) means the rule, file and list checks passed. Actual effects depend on the ROM, app and audio device.

## Download and install

1. Enable the NoMount metamodule and reboot.
2. Download the ZIP from [Releases](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/releases) and install it in KernelSU.
3. Reboot. The status in the module description shows the result of both parts.
4. Open the module in KernelSU to set it up.

**With the [Dolby module](https://github.com/Andrea-lyz/dolby-pjz110-fix)**: 88.2 kHz direct output used to be part of its version 1.5.6 and moves here with 1.6.0. Install this module first, then update the Dolby module and reboot once; the switch is taken over. This module also works without the Dolby one.

### Upgrading from Salt Music音频增强 (3.2.1 and older)

Version 4.0.0 changes the module ID from `SaltMusicEnhance` to `coloros_music_enhance`, so managers treat it as another module. Just install it; do not uninstall the old one first. The installer takes over `packages.txt` and the original policy copies and, once it has succeeded, marks the old module for removal at the next reboot. A failed installation leaves the old module as it was. Versions up to 3.2.1 have no online update, so this one must be installed by hand.

Installation leaves the module in use untouched; everything applies after a reboot. Upgrades and reinstalls keep all settings. Release notes are in [CHANGELOG.md](CHANGELOG.md).

## Usage

### Direct output

1. On the 直通 page choose 添加 (add) and pick a player. New players start as 直通.
2. Skip to another track. Some players need two skips, and Tidal keeps its output while songs of the same format follow each other.
3. The top of the page shows whether the current track is direct or mixed, with its sample rate and volume.

| Option | Effect |
|---|---|
| 走法: 默认 | Stock behaviour. Players that request direct output themselves (Direct PCM in Salt Player) still get it, from 88.2 kHz |
| 走法: 直通 | Stereo tracks go direct: from 88.2 kHz on the speaker, from 44.1 kHz on a USB DAC |
| 直通时的音量补偿 | Follow the common setting, an own offset of −12 to 12 dB, or none; audible at once |
| 24 位输出 | On Tidal's card only. Tidal cuts 24-bit tracks to 16 bits by default; this switches on its own float output. Changing it stops Tidal |

- Direct output bypasses Dolby and the phone's effects by design. Leave players at 默认 if you want Dolby.
- Dolby, multichannel, offload, games and notifications always take the stock path; wired headphones and Bluetooth are never rerouted.
- On a USB DAC, direct output keeps the sample rate of the song, without volume compensation, Dolby or the phone's effects.
- There is only one direct output. Within one player the next song takes it over from the last. A paused player gives it up to the one that wants to play; one that is audible keeps it from other apps, which are mixed.
- App clones share the setting of the original.

### Experimental: 44.1/48 kHz direct

Switch it on on the 关于 page (off by default); player cards then offer 88.2 kHz 起 (from 88.2 kHz) or 所有采样率 (every rate). It only concerns the speaker; a USB DAC does not need it.

- With 所有采样率, all stereo tracks of that player lose Dolby and the phone's effects on the speaker and may sound quieter.
- The speaker hardware runs at 48 kHz, so 44.1 kHz is still converted once, by the audio chip instead of the mixer.
- Only the chosen players are let through. The system thresholds stay as they are, so calls, notifications, other apps, wired headphones and Bluetooth are unchanged. Nothing is rerouted while the phone rings or is in a call; if you skipped tracks during a call, skip once more afterwards to get direct output back.

### High-precision resampling

高精度重采样 is under 通用设置 on the 直通 page. It is on by default and applies after you skip to another track, without a reboot.

- Songs without direct output are converted by the system when their sample rate differs from the output, for example 48 to 192 kHz on Bluetooth or 44.1 to 48 kHz on the speaker. The switch gives that conversion a finer filter with less distortion.
- Direct output does not pass through it.
- Measured on the PJZ110 by calling the system library with sine waves, spurious signals drop from −91 to −126 dB (44.1 to 48 kHz, 20 kHz tone) and from −94 to −132 dB (48 to 192 kHz, worst case); a 26 kHz tone folding back at 96 to 48 kHz drops from −22 to −120 dB. 44.1 to 192 kHz hardly changes (−88 to −90 dB). You can measure the difference, but you will most likely not hear it.
- It sets `ro.audio.resampler.psd.halflength` to 96 and `ro.audio.resampler.psd.stopband` to 120 (built in: 32 and 90). Other values set by the system or another module are left alone. The cost is up to about 1% of one core per converted stream and 1.5 ms of latency.

### App list and templates

Choose the apps and the template on the 音效 page, then reboot.

| Template | Notes |
|---|---|
| QQ音乐, QQ Music (default) | Fade parameter 7: fades in when playback starts and out when it stops |
| 音乐, built-in Music app | Fade parameter 5: fades in, but not out. Try it if the sleep timer fails or tracks end early with QQ Music ([#1](https://github.com/Andrea-lyz/ColorOS-Audio-Policy-Patcher-Enhancer/issues/1)) |
| 网易云音乐, NetEase Cloud Music | Nearly the same as QQ Music, fade parameter 7 as well |

The template applies to every listed app. A policy without it falls back to the built-in Music app, QQ Music and NetEase, in that order. Entries naming a process of the template app are not copied, nor is `force-mix-whitelist`, an exception the system makes for NetEase (its songs are mixed even before enough data has arrived; it has nothing to do with direct output).

**Apps the system already supports** can be listed too. Nothing is added twice and the system's own values for them stay as they are; only missing entries are added. A different template therefore does not change those values: NetEase, for example, always keeps fade parameter 7. The page marks them:

- 系统已支持 (supported by the system): has everything the three template apps have in common, such as QQ Music. The main reason to list it is the switch below.
- 部分支持 (partly supported): has some of it. Apple Music, for example, lacks holographic audio, which is then added.
- Remove an app from the list and reboot, and it is as the system had it.

**双声道空间音频 (stereo spatial audio)**: a switch below every app. It applies after you skip to another track, without a reboot. It is on by default for apps the system treats this way by itself (QQ Music, NetEase, Apple Music and others) and off for all others.

- Off keeps the system's spatial audio and holographic audio (全息音频) from processing stereo songs; on turns them into surround sound.
- While it is off, the app also takes no part in holographic audio, such as placing apps that play at the same time around you. Apps that are only on the system's holographic list, mostly audiobook and video apps such as Ximalaya, are the exception: they stay as the system has them, and the page says so.
- Multichannel songs (5.1, Atmos) do not depend on it and use spatial audio whenever it is on for the phone or headphones, provided the player really sends more than two channels. Salt Player mixes them down to stereo while its Direct PCM is on.
- While another change is waiting for a reboot, this switch waits with it.

### Editing by hand

Normally not needed. The files are in `/data/adb/modules/coloros_music_enhance/`, survive upgrades and apply after a reboot.

| File | Content |
|---|---|
| `packages.txt` | App list, one package name per line; lines starting with `#` are comments. Invalid lines are reported; an empty list means the default `com.salt.music` |
| `apps.conf` | Direct output, one `package route volume` per line, for example `com.aspiro.tidal direct 4`. Route `default` / `direct` / `all` (every rate, needs the experimental switch); volume `global` / `-12` to `12` / `off` |
| `config.conf` | `POLICY_TEMPLATE`, `DIRECT_88K` (main switch), `DIRECT_VOLUME` (common volume), `LAB_DIRECT_ALL` (experimental switch), `RESAMPLER_HQ` (high-precision resampling), `STEREO_SPATIAL` (apps whose stereo songs become spatial audio) and `STEREO_SPATIAL_OFF` (apps the system treats this way by itself, but you do not want it), both separated by spaces |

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

The stock system only grants direct output from 96 kHz; 88.2 kHz is resampled to 48 kHz by the mixer. This part lowers the threshold to 88.2 kHz and can request direct output on behalf of chosen players. See [Usage](#usage) for the settings.

- The main switch is `DIRECT_88K` in `config.conf`, also on the settings page; it applies after a reboot.
- If direct output is not available, the original request is repeated and the result is the stock one.
- While Dolby module 1.5.6 is installed it keeps providing direct output; this module recognises it and adds nothing. The switch in the Dolby module applies, without volume compensation or settings per player.

**Volume on the speaker.** The mixer path runs through Dolby and the phone's own effects, which raise quiet passages and hold back loud ones. Direct output does neither, so it usually sounds quieter. Measured with the phone's microphone, the median difference is about 4 dB at volume steps 45 and 74 (of 160), 1 dB at 100 and −2 dB at 120, but it varies from −6 to +11 dB with the content, so compensation can only bring most songs close. It adds 4 dB up to step 74, less above that and nothing from step 120. `DIRECT_VOLUME` in `config.conf`: `0` automatic (default), a whole number from `-12` to `12` for an extra offset in dB, `off` for none; changes on the settings page apply at once, manual edits after a reboot. It only affects direct output that plays solely through the speaker and never exceeds full volume.

`common/direct.sh` runs at post-mount, before audioserver starts. It checks the SHA-256 of both libraries, patches copies of the phone's own files, checks the result and delivers both or neither through NoMount rules. The patched instructions are listed in the Chinese section above. System files are never modified; disabling the switch or the module and rebooting restores the stock behaviour.

It backs out on its own: two consecutive unfinished boots disable it until the module is reinstalled or the switch is turned off for one boot; an audioserver that keeps restarting gets the stock files back immediately; rules from other modules on these files are left alone and reported as a conflict.

After a system update that changes either library the status reads `不支持此系统版本` (unsupported build) and the stock 96 kHz threshold applies. See [Porting](#porting-to-other-builds-and-models).

## Porting to other builds and models

| Part | On another build or model |
|---|---|
| App list | Usually nothing to change: the phone's own policy files are patched at boot. Only other paths or layouts need work |
| Direct output | Accepts two known system libraries only. With others it is skipped, the status reads `直通不支持此系统版本` and the stock 96 kHz limit applies; nothing breaks. To use it, the patch sites have to be located again |

### Quick way: let an AI assistant do it, reading the phone only (recommended)

1. Clone this repository and install `adb`, Python 3 (`pip install unicorn`) and Android NDK 29. The tests need Linux or WSL.
2. Connect the phone with USB debugging, root and the NoMount metamodule enabled.
3. Open the repository in an AI coding assistant that can run commands and send it this whole prompt. It starts read-only and changes nothing on the phone without your approval.

```text
Port the module in this repository (ColorOS 音乐增强) to the phone I have connected through ADB.

[Safety rules]
1. While collecting and analysing, the phone is strictly read-only: only read-only `adb shell` queries and `adb pull` of system files. Do not write to the phone, change properties, add or delete NoMount rules, write process memory, install modules, or restart the phone or audioserver.
2. Never guess an offset. Prove every patch site with the surrounding instructions and the function it is in. If one site cannot be proven, leave direct output unsupported, port only what is certain, and tell me so.
3. Keep the protection in common/direct.sh: SHA-256 checks before and after patching, both libraries or neither, disabling after two unfinished boots, and withdrawing the rules when audioserver keeps restarting. A crashing audioserver leaves the phone without sound; do not relax these checks to make something pass.
4. Stock libraries and disassemblies must not be committed or uploaded anywhere. Keep them outside the repository or in the ignored directory 问题排查/.
5. Give me a diagnosis and wait for my approval before changing code.

[Step 1: collect, read-only]
1. Build: ro.product.model, ro.product.device, ro.build.version.sdk, ro.build.display.id, ro.build.fingerprint.
2. Environment: root solution (KernelSU / APatch / Magisk); /data/adb/modules/nomount/bin/nm version; rules in nm rule list that concern audiopolicy, Multimedia_Daemon or Meta_Audio_Policy; whether this module and dolby_pjz110_fix are installed, and their versions.
3. SHA-256 of the two libraries for direct output, compared with DIRECT_EXT_STOCK / OUT and DIRECT_APM_STOCK / OUT / V156 in common/direct.sh:
   - /system_ext/lib64/libaudiopolicyextimpl.so
   - /system/lib64/libaudiopolicymanagerdefault.so
   While this module or Dolby module 1.5.6 is active these paths return patched files, not the stock ones. If a hash equals OUT or V156, or nm rule list contains either path, stop and ask me to turn direct output off and reboot before you pull them.
4. Whether the phone has a direct output: look for "direct_pcm_out" in dumpsys media.audio_policy, with its rates and formats. Without it the direct part does not apply.
5. Policy files for the app list: whether they exist, their versions, and whether they have entries for com.tencent.qqmusic / com.heytap.music / com.netease.cloudmusic:
   - /system_ext/etc/Multimedia_Daemon_List.xml, /system_ext/etc/Meta_Audio_Policy.xml
   - /data/oplus/multimedia/Multimedia_Daemon_Online_List.xml, /data/oplus/multimedia/Meta_Audio_Policy_Online.xml
6. If this module is installed: enhance.log, .policy_state/errors and .policy_state/direct.

[Step 2: diagnosis, wait for my approval]
1. Which scenario of the README section "Porting to other builds and models" applies.
2. App list: whether it works as it is; if not, which path, template or XML layout differs.
3. Direct output: disassemble both stock libraries with llvm-objdump -d -C from the NDK and locate every row of the README table "Patch sites". List old address, new address, function, three instructions before and after, and whether it is certain. Check the registers, stack slots, structure offsets and free space listed there too.
4. Which changes are risky and which cannot be verified on the computer.

[Step 3: after my approval, change and test offline on a new branch]
1. Create the branch port/<model>-<build> and go through "Files to change" in the README. Do not change any other behaviour.
2. Update the addresses in tools/direct.S and tools/build_direct.py first, then run
   python3 tools/build_direct.py --write <directory with the stock libraries> <output file>
   It checks the original bytes of each site and prints the new hash. If the bytes differ, find out why; do not remove the check.
3. Disassemble the output file. Confirm that every branch lands on the intended entry, every bl on the intended function, and that the added code lies inside the executable segment and covers nothing else.
4. On Linux or WSL run these and report the results:
   python3 tests/test_policy.py
   python3 tests/test_nomount.py
   python3 tests/test_atlas.py
   python3 tests/test_atlas_watch.py
   DIRECT_STOCK_DIR=<directory> python3 tests/test_direct.py
   DIRECT_STOCK_DIR=<directory> NDK_BIN=<NDK bin directory> python3 tests/test_direct_code.py
   The last one must really run, not be skipped; it can run wherever the NDK is, Windows included.
5. Package with bash scripts/build.sh <version>.

[Step 4: hand over]
Give me the path and SHA-256 of the ZIP, the list of changes, what could not be verified, the checks to do on the phone ("Checks on the phone" in the README) and how to go back. Do not install or reboot without my explicit approval.
```

### After a system update on the same model

1. **Check whether anything is needed.** If the status still reads `直通已生效` after the update and a reboot, the libraries did not change.
2. **Get the stock libraries** with `adb pull` from the two paths above. An unsupported build is not patched, so the files are stock. If a hash equals `DIRECT_EXT_OUT`, `DIRECT_APM_OUT` or `DIRECT_APM_V156`, the file is a patched one: turn direct output off, reboot and pull again.
3. **Disassemble** with `llvm-objdump -d -C`, read the segments with `llvm-readelf -lSW`, and find the new addresses.
4. **Change the files**, run the tests, package, and do the checks on the phone.

#### Patch sites

Addresses are those of PJZ110 17.0.2.300. The first row is in `libaudiopolicyextimpl.so`, the others in `libaudiopolicymanagerdefault.so`. New values and reasons are in the Chinese table [改了什么](#改了什么).

| Address | Function | How to find it |
|---|---|---|
| `0x4c9a4` | `handlePcmDirectOutputEffects` | The `cmp` in `ldr w8,[x6]; lsr w8,w8,#8; cmp w8,#0x176; b.hi` |
| `0x4f308` `0x4f310` | `openDirectOutput` | The `ldr` and the `cmp` in `ldr w8,[x22]; lsr w8,w8,#8; cmp w8,#0x177; b.hs`, after `tbnz w4,#0xf` |
| `0x4f2b0` | `openDirectOutput` | `cmp w24,#0x1; b.ne` before the log `can't open new direct pcm output for session`; it branches to the AOSP loop that closes another output |
| `0x4f538` | `openDirectOutput` | Start of the log `closeOutput %d to prioritize` in that loop. Also note where the output is closed after the log (`0x4f590`) and where the loop skips it (`0x4f444`) |
| `0x815c4` | `getOutputForDevices` | `blr x8` that calls `forceOutputForMusicEffects` of the system extension; `x6` is the audio config |
| `0x4b048` | `getOutputForAttrInt` | `blr x9` that calls `getOutputForDevices` with devices, session, attributes, config, flags |
| `0xb553c` | `checkAndSetVolume` | `fmov s0,s8` before `outputDesc->setVolume` (vtable `+0x60`) |
| `0xd7380` | End of the code segment | Free space after `.plt` up to the end of the page; must be all zero and hold the added code (1140 bytes now) |
| `0xd0` | Program header | `FileSiz` / `MemSiz` of the executable segment, extended to the end of its page |

The added code also relies on these. Check each of them even if the addresses above did not move:

| What | Now | How to check |
|---|---|---|
| PLT of `property_get_int32`, `AudioOutputDescriptor::isActive` | `0xd60d8`, `0xd5d78` | `@plt` names in the disassembly |
| `AudioPolicyManager::getPhoneState` | `0x7d2f8` | `llvm-nm -D -C` |
| Session table and flag | From `0xdb200`, end of the `.bss` page | Beyond the real size of `.bss`, in the same writable page, not referenced by any code |
| uid at `0x4b048` | `[sp,#0x5c]` | `stp w3,w6,[sp,#0x58]` at the start of the function; `w6` is the uid |
| Descriptor and requesting session at `0x4f538` | `x23`, `[sp,#0x44]` | The original log prints `[sp,#0x44]` as the session |
| Session and flags in the output descriptor | `+0x1ec`, `+0x178` (pointer) | The field compared with `[sp,#0x44]` when a direct output is reused; how `releaseOutput` tests DIRECT |
| First device and count of a device set, device type | `+0x28`, `+0x38`, `+0x1c` | Other functions that read a device set |
| dB, descriptor and device set at `0xb553c` | `s8`, `x21`, `x28` | Their assignments further up |

#### Files to change

| File | What |
|---|---|
| `tools/direct.S` | The `.equ` addresses, and the registers, stack slots and structure offsets above |
| `tools/build_direct.py` | `CAVE`, `HOOK`, `ROUTE`, `EFFECTS`, `OPEN`, `TAKEOVER`; in `patches()` the original bytes, the branch targets `0x4f444` / `0x4f590` and the segment size; the addresses in `COMMENTS` |
| `common/direct.sh` | By hand, the decimal offsets in `direct_patch_ext` and of the first two writes in `direct_patch_apm` (file offsets equal addresses in the code segment); the rest with `build_direct.py --write`; finally `DIRECT_EXT_STOCK` / `OUT` and `DIRECT_APM_STOCK` / `OUT`. The tool prints the APM hash only; hash the EXT copy with its one change yourself. `test_direct.py` checks both against the stock libraries |
| `tests/test_direct.py`, `tests/test_direct_code.py` | The same addresses and original bytes |
| `webroot/index.html`, `README.md` | The supported build |

- `DIRECT_APM_V156` is what Dolby module 1.5.6 delivers on 17.0.2.300. It and its check in `test_direct.py` mean nothing on other builds.
- Only one build can be registered now, so replacing the values drops the old one. Supporting both needs hashes, offsets and added code registered per build and chosen by the stock hash at boot.

### Other OnePlus / ColorOS models

In addition to the above:

1. **Metamodule.** Delivery and withdrawal use `nm rule add / del / list` of NoMount; there is no other backend.
2. **Direct output.** `dumpsys media.audio_policy` must list `direct_pcm_out`; otherwise only the app list is useful.
3. **The same limits?** The two 96 kHz checks were added by OPLUS. Other systems may lack them or write them differently; do not port only some of the patches.
4. **Volume compensation** was measured on the PJZ110 speaker. On other models measure the three constants in `tools/direct.S` again (−11 dB, slope, +4 dB) or set the default `DIRECT_VOLUME` to `off`.
5. **Speaker sample rate.** PJZ110 runs at 48 kHz; adjust the texts if yours differs.
6. **App list.** The four policy paths are in `common/policy.sh`, structure checks and cloning in `common/policy_xml.awk`. Unknown layouts are reported, never written; look at `.policy_state/errors` first.

### Checks on the phone

Make sure you can reach recovery or disable modules in another way before installing.

1. After the reboot the status should read `策略已就绪；直通已生效`, and `enhance.log` should contain `boot confirmed`, which means audioserver stayed up.
2. `su -c 'sha256sum /proc/$(pidof audioserver)/root/system/lib64/libaudiopolicymanagerdefault.so'` must equal `DIRECT_APM_OUT`.
3. Switch between 88.2 kHz and 96 kHz tracks: shown as direct, sound is fine, every volume step is audible; 44.1 kHz is still mixed.
4. Notifications, alarms and calls sound normal while music plays, and music continues afterwards.
5. Headphones and Bluetooth behave as without the module.
6. If `pidof audioserver` changes after a while, it has restarted: disable the module first, then investigate.

**Going back**: disable the module in KernelSU and reboot. The rules only exist in memory and system files were never changed.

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
bash scripts/build.sh 4.3.0
```

`tests/test_policy.py` supports synthetic policy cases and optional locally saved device XML. Local regression checks validate generation logic and do not replace device acceptance with the module enabled. `tests/test_direct.py` checks the 88.2 kHz part, the commands behind the settings page and migration against synthetic libraries; the stock ones cannot be published, so their hashes are only checked when `DIRECT_STOCK_DIR` points at them. `tests/test_direct_code.py` runs the added machine code in the unicorn emulator (skipped without it) and, with `NDK_BIN` set, checks that the script holds the bytes assembled from `tools/direct.S`.

The output is `dist/ColorOS-Audio-Policy-Patcher-Enhancer-v4.3.0.zip`, with `version=4.3.0` and `versionCode=40300`. Only runtime files are packaged; `skip_mount`, generated delivery trees, documentation, tests and local diagnostics are excluded.

## Manual release workflow

The repository provides a manual **Build and Release** workflow. In GitHub **Actions**, select it, choose **Run workflow**, and explicitly enter the intended version, for example `4.3.0`.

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
│   ├── atlas.sh               # Read-only check of the Atlas file view
│   ├── watch_atlas.sh         # Waits for Atlas during startup
│   ├── webui.sh               # Commands behind the settings page
│   ├── policy_xml.awk         # XML structure/version checks and template cloning
│   ├── stereo_spatial.awk     # List of apps with stereo spatial audio
│   ├── meta_drop.awk          # Takes apps out of the holographic audio list
│   ├── stock_apps.awk         # Lists the apps the system already supports
│   ├── reload.dex             # Makes the audio service read the policies again
│   ├── patch_multimedia.sh    # Multimedia entry point
│   └── patch_meta_audio.sh    # MetaAudio entry point
├── scripts/build.sh           # Shared local/CI runtime allowlist packaging
├── tests/test_policy.py       # Synthetic and optional local device XML regression
├── tests/test_direct.py       # Direct output and migration tests
├── tests/test_direct_code.py  # Emulates the code added to the library
├── tools/direct.S             # Source of routing and volume compensation
├── tools/build_direct.py      # Assembles it and updates direct.sh
├── tools/Reload.java          # Source of reload.dex and how to build it
├── tools/update_json.py       # update.json for online updates
├── webroot/                   # KernelSU settings page
├── apps.conf                  # Route and volume per player
├── config.conf                # Template, direct switch, common volume, experimental switch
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

### v4.3.0 · versionCode 40300

- Stereo spatial audio can be switched off for apps the system supports by itself, such as QQ Music, NetEase and Apple Music
- Apps the system already supports are marked; the NetEase template no longer copies a mixing exception made for NetEase alone
- The module page no longer stutters, its commands run in the background

### v4.2.1 · versionCode 40201

- Fixes QQ Music getting direct output only on every other song: the next song of an app takes the direct output over from the last

### v4.2.0 · versionCode 40200

- Players set to 直通 get direct output on USB DACs too, from 44.1 kHz and without the experimental switch
- High-precision resampling: less distortion when a song without direct output has its sample rate converted; on by default, with a switch

### v4.1.0 · versionCode 40100

- Stereo songs are no longer turned into spatial audio by default; a switch per app turns it on from the next track. Multichannel songs are unaffected

### v4.0.0 · versionCode 40000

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
