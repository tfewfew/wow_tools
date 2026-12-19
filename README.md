# wow_tools

泰坦时光服、无限服的 wow_tools 插件合集，以及 wowAuto 前台按键工具。

- [addon/titan/](addon/titan/README.md)：泰坦时光服插件，接口38002，独立源码在 `addon/titan/wow_tools/`。
- [addon/forerver/](addon/forerver/README.md)：无限服插件，接口16001，独立源码在 `addon/forerver/wow_tools/`。目录名按约定保留为 `forerver`。
- [tools/wowAuto.CSharp/](tools/wowAuto.CSharp/README.md) 是 wowAuto 后续迭代的默认版本，提供桌面 EXE 和 CLI。
- [tools/wowAuto/](tools/wowAuto/README.md) 提供原 PowerShell 脚本及使用说明。
- `skills/wow-tools/SKILL.md`：维护说明及发布顺序。
- 第三方插件的上游仓库、引入版本及完整 commit ID 分别见[时光服对照表](addon/titan/THIRD_PARTY.md)和[无限服对照表](addon/forerver/THIRD_PARTY.md)。

## 首次克隆后生成 wowAuto EXE

在 Windows x64 安装 Git 和 [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)。打开新的 PowerShell，克隆仓库并运行发布脚本。若 Git 提示登录，使用有仓库读取权限的账号。

~~~powershell
git clone https://github.com/tfewfew/wow_tools.git
Set-Location wow_tools
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\wowAuto.CSharp\publish.ps1
~~~

脚本会生成两个自带 .NET 运行时的 Windows x64 EXE。`publish/` 和 EXE 由 Git 忽略，远端提交包含源码、脚本和说明。

- 桌面程序在 `tools\wowAuto.CSharp\publish\Desktop\WowAuto.exe`。运行或分发时保留同目录的 `AudioFeatures` 和 `CharacterOcr`。
- CLI 在 `tools\wowAuto.CSharp\publish\Cli\wowauto-cli.exe`。

如果 SDK 安装在非默认位置，可给发布脚本追加 `-DotNet 'C:\路径\dotnet.exe'`。首次发布会恢复构建依赖。

发布成功后，脚本会在当前用户的桌面创建或更新「wowAuto C#」快捷方式，指向客户端 `WowAuto.exe`。打开客户端，等主窗口出现后，在同一个 Windows 用户会话的 PowerShell 中检查 CLI 连接。

~~~powershell
.\tools\wowAuto.CSharp\publish\Cli\wowauto-cli.exe status get
~~~

看到状态快照后，可运行 `help` 查看命令。只验证桌面程序和 CLI 连通时可以先不开游戏。使用游戏检测任务或角色轮转前，按[插件安装和功能前置条件](tools/wowAuto.CSharp/README.md#首次连接游戏)准备客户端。Windows OCR、Python 和进程音频的要求按功能适用。

## QuestEcho 语音处理

批量归一化、增量替换和本地产物归档见 [QuestEcho 语音处理技能](tools/QuestEchoVoice/SKILL.md)。

## 本地检查

本地检查包含语法、语义和接口兼容性，统一入口在仓库根目录运行。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\wow-tools\scripts\test-local.ps1 -Python python
```

Lua 编译与接口检查使用 `lupa.lua51`。可通过 `-Python` 指定已有 Python，通过 `-LuaModuleRoot` 指定已有运行库目录。检查覆盖 PowerShell、生产 C# 及调用签名、Python AST、Lua 5.1、XML 和内联脚本，以及两服 TOC 初始化、原生 API、内嵌库和部署映射。

功能流程、状态机时序、界面交互、OCR 与音频效果、配置迁移流程交由用户验证。下方版本说明中的模拟用例和通过记录描述历史验证。

## 使用

两端包含钓鱼检测、战斗检测、自动抓宠、一键卖鱼、画面与字体设置、剩余双倍经验、按钮皮肤、音视频控制、大脚聊天、lsToast 和 Lua 回收参数。新增能力与通用修复默认同批适配、验证并部署两端，各客户端独立保存配置。

在「游戏设置 → UI插件 → 界面」勾选「显示实时回蓝、移速和命中贴片」。前两行显示回蓝速度（点/秒）和实际移速（码/秒），保留一位小数。正常跑步为 7.0 码/秒，静止为 0.0 码/秒。没有法力值的角色在回蓝栏显示「—」。开关默认关闭，按住鼠标左键可拖动贴片，开关和位置按账号保存。

贴片直接显示游戏提供的每秒速率。时光服根据施法成功和法力下降估算耗蓝后的 5 秒，期间显示施法回蓝。无限服按战斗状态切换战斗和脱战回蓝。

第三行显示主手命中率，第四行在副手装备武器时显示副手命中率，装备盾牌、持有副手物品或副手为空时显示法术命中率。贴片约每 0.1 秒按当前目标等级重算，无目标按同级怪物计算，骷髅级首领按高 3 级计算。

命中率按等级差、武器技能和角色面板提供的命中加成估算。主副手采用普通攻击的未命中规则，双持惩罚为 19 个百分点。闪避、招架、格挡和特定技能或目标的额外修正另算。战斗中若角色加成受限，贴片沿用最近可读的加成，换装后清除旧加成。沿用加成或按满级武器技能估算时显示「≈」，缺少必要数据时显示「—」。

在「游戏设置 → UI插件 → 界面」勾选「显示本次获得经验百分比」，聊天框会在击杀、任务和探索的经验提示中显示本次所得占本级升级所需总经验的比例。例如，本级升级需要 10,000 点经验，获得 125 点时显示「你获得了125点经验值（1.25%）」。该选项默认关闭，按账号保存，勾选后立即生效。

左键点击小地图猫咪图标或输入 `/wowsound` 可打开或关闭音视频控制面板。统一设置的「游戏设置 → 音视频控制」也可调节音量、声音输出设备、显示模式和显示器。「窗口化」和「全屏」按钮会高亮当前显示模式，「全屏」使用客户端的窗口化全屏模式。「输出设备」和「显示器」各有一个子框，点击子框内的按钮即可切换，当前选项会高亮，更多选项可在框内滚动。面板底部的「音频设置」「视频设置」按钮分别打开游戏原生的音频和图形设置页。右键点击猫咪会打开统一设置的「信息展示 → 角色数据」页，窗口打开时再右键可关闭。输入 `/wowtools` 可打开统一设置，进入「游戏辅助 → 钓鱼检测」或配置按钮皮肤和字体。字体页的经验值字号后可开启纯数字括号显示 `（12345）`。

按钮材质根据原生纹理的实际矩形、有效缩放、裁切坐标和模板留白计算范围，细边框厚度随可见纹理高度缩放并对齐物理像素。原版边框下，旧式按钮的 80×22 内容区按上 4、下 2 个源纹理像素计算填充内缘，修正钓鱼设置等三段按钮的底部红色残留。材质与边框共用圆角外轮廓，材质延伸到边框下方。更新后 `/reload` 复测实际边界和接缝。

无限服的「信息展示 → 命中装备」列出各职业装备的命中、属性、需求等级和获取方式。可按种类、型号、部位、等级和获取状态组合筛选，搜索支持物品名称、ID 和来源。「我能用的」按当前角色的职业、装备类型和已知阵营限制筛选。「当前等级」可进一步按物品面板的需求等级筛选。团本待开放、旧版和来源待核的记录在获取方式中标注。

无限服的「信息展示 → 触伤装备」沿用装备筛选，另可按触发方式查找命中附伤、受击反伤、战斗触发、额外攻击、召唤攻击及套装触发。悬停装备可查看完整触发条件、伤害和获取方式。

放弃任务等确认弹窗的 UI-DialogBox-Button 使用独立的 128×23 内容区，原版填充按左、上、右 4px 和下 3px 源边距换算。ESC 菜单重新设置复用按钮脚本后重新挂接悬停处理，隐藏时清除悬停记录。

世界地图全屏与还原按钮使用各客户端的原生模板文件 ID 或图集识别，按方形图标按钮计算材质和边框区域，上层显示白色 ↗ / ↙ 操作标识。

制造等三段式窄按钮在左右段拼合后允许中间段宽度为零，覆盖范围由可见分段计算，避免空中段使整个按钮跳过材质应用。

按钮皮肤按颜色、材质和布局变化分别更新，同帧合并完整更新请求，复用图集元数据及单次计算的纹理采样信息。原纹理透明度按需写入，隐藏按钮在显示时更新，脱战只重试失败项。匿名框体发现保留即时父级快照，重复快照成本达到一次全量发现时合并补查。

维护时先尝试取得正式工作区锁，取得后在正式目录建立临时分支，锁忙时使用独立 clone。检查、提交、推送及主干同步见[仓库维护约定](AGENTS.md)和 [Git 调用与发布](skills/wow-tools/SKILL.md#git-调用与发布)。

角色资料采集已修复（时光服2.1.41 / 无限服2.2.40）：启动过检测的角色在背包、技能或等级变化时缓存本次登录的有效数据，正常下线时保存，退出清空阶段不会覆盖缓存；不增加定时轮询。两服分别使用实际技能列表，避免可用但返回空结果的旧接口把已学技能记成“未学习”。更新后需在角色上 `/reload`，正常下线，再在脚本点击“刷新进程”；现有磁盘快照不会凭空补全。

两服均支持商店“一键卖鱼”（时光服2.1.42 / 无限服2.2.41）。打开商店后，商店右侧显示按钮：**左键**出售背包中卖鱼清单里的所有整组物品，**右键**打开设置。设置中用数字框输入物品 ID 并点击“添加”，列表显示该 ID 对应的物品名称及 ID；点击一项后再点击“删除选中项”移除。点击“冬拥湖三杰”可一次导入 `41813`、`41806`、`41809`，保留原有清单并跳过重复 ID，手动添加也会去重。名称未缓存时自动加载，未知 ID 会保留并提示。也可通过 `/sellfish` 打开或关闭设置。

先完整扫描0–4号随身背包，打印总格数、匹配组数、可出售组数和物品个数，建立固定清单后才发送出售。任何背包数据不可读时整次不卖，避免只卖部分背包。出售时按固定清单逐项等待商店回执，每50毫秒至多发起一次；暂时锁定会等待，服务器忙会重试当前项。取消出售后的背包复核、重新扫描和补卖，不再将未确认项直接跳过。全部回执收到后才显示全部出售；中断则明确显示已完成/总组数及尚未完成数量。没有总时长或总组数限制，实际速度取决于服务器响应。

清单默认空白，按本客户端、当前游戏账号保存，钓鱼 / 战斗检测关闭时也可手动卖鱼。只按清单中的精确 ID 出售，不额外出售其他物品；不可售物品在扫描时单独列明，发送前核对原槽位，商店关闭、切换回购页或进入战斗时停止。打开商店不会自动出售。卖鱼功能流程由用户在游戏中验证。

两服在「设置 → 游戏辅助 → 自动购物」中填写物品 ID 和数量，点击「添加」，也可以把背包或商店物品直接拖入清单。清单显示物品名称、ID 和数量，名称由客户端自动获取。数量是随身背包上限，可以直接在对应行修改。拖入物品默认数量为 1，重复添加时保留原数量。编辑完成后点击「保存购物清单」。开启购物模式后打开 NPC 商店，插件按随身背包现有数量补货，并自动确认本次购买的原生弹窗。已达上限、缺货或最小售卖单位会超过上限时跳过。购物清单按客户端和账号保存，购物模式可用 `/autoshop on` 或 `/autoshop off` 开关，也可由 wowAuto 启动。

两份插件都包含 wowDetector 和 inner_graphic_config，安装后的文件夹名均为 `wow_tools`。各自安装到对应客户端的 `Interface/AddOns/`，不要将两份同时放到一个客户端。wowDetector 默认关闭：红色=未钓鱼，绿色=钓鱼，黄色=普通背包空格为0，灰色=关闭或未知。两服 SavedVariables 分别存放在各自的 WTF 目录，不交叉复制。

时光服2.1.3及无限服2.2.2额外要求当前有可交互的 `softinteract` 目标，钓鱼引导与此条件同时满足才变绿；抛竿中或等待交互目标时为红色，交互数据无法读取时为灰色。测试前启用游戏“交互键”，可用 `/wowdetector status` 查看目标名称、GUID及交互设置。该目标不保证为自己的鱼漂，不代表咬钩；两服分别维护源码和接口兼容性检查。

无限服按本机1.60.1.70338移植：使用新版原生菜单、C_Item附魔列表和FramerateFrame；只将鱼竿的有效Temporary附魔作为鱼饵，排除永久附魔和Imbue。施法数据不可读时显示灰色，不猜测钓鱼状态。无限服版本说明和接口依据见其目录README。wowAuto支持两服进程，按客户端目录和构建版本识别，工具说明见tools/wowAuto/README.md。

小地图旁的猫咪举牌图标是 wow_tools 统一入口，右键打开七页统一设置；左键点击打开面板并自动启动监测，再次点击关闭监测并隐藏面板，拖动可调整并保存入口位置。wowDetector 每次登录或重载默认隐藏且检测关闭，不恢复上次显示状态。也可用 `/wowdetector show`、`hide` 控制面板。面板“关闭”按钮停止监测并隐藏面板；仅 show/hide 命令保持单独控制显隐；隐藏时色块一并隐藏，外部工具无法读取插件色块。`/wowdetector on` 会先显示面板再启动检测。

统一设置的独立窗口、标题区和共享内容背景使用不透明深灰色 `#202020`，系统插件设置中的嵌入页面使用同一纯色背景。

inner_graphic_config 从原本机 1.7.0 版本收编，保留原有全部画面参数设置和 `/igc`、`/inner_graphic_config` 命令。仅点击应用或勾选时修改游戏设置。`/wowtools` 打开统一设置，`/igc` 与 `/inner_graphic_config` 定位画面页。

画面设置的“重采样”页提供 ResampleQuality、ResampleAlwaysSharpen、ResampleSharpness 和 RenderScale，每项显示作用及取值。重采样算法接受 0～3，依次为点采样、双线性、双三次与 FSR 1.0。始终锐化勾选为 1，取消为 0。锐化强度接受 0～2 的小数，数值越小越强，-1 禁用。渲染比例 1 为 100%，有效上下限读取本客户端原生接口。数字项点击“应用”后写入游戏 CVar，由客户端保存。

画面设置增加“贴图质量”和“缓存与分配”两个 tab。贴图质量包含贴图总档位、过滤、世界与地形 Mip、角色组合贴图细节及高分辨率资源开关。缓存与分配包含角色贴图缓存容量和每帧加载上限、组合贴图压缩、着色器节省内存模式、每线程分配器、GPU 纹理堆策略及高分辨率贴图预加载。各项说明作用和取值，缓存与分配页注明资料默认值，未公开完整范围的项目交由客户端限制并在应用后读回。两服分别使用原生贴图档位，横向分类按文字宽度和可用空间自动换行。

插件安装后，点击“启动”或输入 `/wowdetector on`，自动将色块居中并锁定位置；点击“关闭”或输入 `/wowdetector off`，停止检测并解除锁定。面板按钮关闭后会隐藏；使用 `/wowdetector off` 仅停止检测，可保留面板拖动。`/wowdetector unlock`、`lock` 控制关闭状态下的拖动，`center` 居中，`status` 查询状态。旧命令 `/fishstate` 仍可使用。

两服开启检测时先保存当前支持的音频设置，再开启声音、效果音和后台声音，将总音量/效果音设为最大，关闭音乐、环境音、对话及错误/宠物/表情声音。关闭检测、关闭面板、死亡、登出或重载时恢复开启前的值；重复开启不覆盖快照，单独隐藏面板不恢复。每次重新开启会保存当时的新设置。客户端未提供的CVar跳过，恢复失败的原值保留供重试；不会改动输出设备或Windows音量。wowAuto使用按进程的音频采集，详见工具目录说明。

角色死亡时 wowDetector 自动停止监测、清空当前状态并解除位置锁定，显示关闭状态；面板保持原来的显示/隐藏状态；死亡或灵魂状态禁止启动检测，复活后需手动启动。通过死亡事件及时处理，并在检测刷新时检查存活状态。此行为控制插件本身，不向外部 wowAuto 发送停止命令。

监测面板增加鱼饵附魔检测小色块，固定在原中心检测点右侧32个物理屏幕像素，大小为12×12物理像素。按游戏画面实际高度和UI缩放换算，在窗口尺寸或UI缩放变化时重新定位，监测中的每0.1秒刷新也会补充校准。蓝色表示已装备鱼竿有尚未过期的临时附魔，紫色表示附魔缺失或已过期，灰色表示关闭、死亡、未装备鱼竿或数据未知。无法获取画面尺寸时隐藏鱼饵点，恢复后重新显示。时光服使用全局 `GetWeaponEnchantInfo`，无限服使用 `C_Item.GetWeaponEnchantInfo` 检测水下诱鱼器等鱼饵的临时附魔，鱼竿永久附魔不计入；已有其他有效临时鱼饵附魔也视为有效。`/wowdetector status` 可查看当前附魔判断、面板开关、画面像素尺寸和鱼饵点定位信息。两服打开插件监测后，在 wowAuto 对应进程行勾选“使用钓鱼道具”即可根据此点补用，具体流程见工具说明。

当前本地检查使用上方统一入口，分别验证两服的语法、语义与接口兼容性。

## 修改与安装

始终先修改仓库、检查、提交并推送，再运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\wow-tools\scripts\sync-local.ps1
```

同步脚本核对当前分支的远端提交和工作区状态，默认分别将titan版安装到 `_classic_titan_\Interface\AddOns\wow_tools`，forerver版安装到 `_forever_\Interface\AddOns\wow_tools`，并更新桌面源码快捷方式。写入前先核对两份源码TOC及游戏可执行文件版本，防止写入错误客户端。覆盖前的文件按客户端分别备份到 `.local-backups`，不进入Git。

仅同步一服时加 `-Flavor titan` 或 `-Flavor forerver`；更换安装目录时同时指定 `-Flavor` 和 `-GameRoot`。`-Flavor all` 可通过 `-TitanGameRoot`、`-ForerverGameRoot` 分别指定目录。两份源码独立维护，后续修改应明确对应版本并验证对应客户端接口兼容性。

首次改名后完全重启游戏，在插件列表启用 wow_tools；后续修改通常 `/reload` 即可。重载后需要再次手动启动检测。

升级为 wow_tools 时，同步程序备份并移走旧 wowDetector、Inner_graphic_config 目录，避免重复加载。检测配置仍使用 wowDetectorDB；首次部署复制各账号已落盘的旧配置到 wow_tools.lua，已有新配置不覆盖。图形设置保留在游戏 CVar 中。

### 第三方图标资源

Clean Icons – Mechagnome Edition 提供物品、技能和界面图标的高清替换。发布包的版本、下载地址、SHA-256 和图标数量见 [Clean Icons 版本记录](skills/wow-tools/scripts/clean-icons-release.json)。第三方插件维护时一并核对图标资源的上游版本，更新记录分别放在[时光服对照表](addon/titan/THIRD_PARTY.md#客户端资源包)和[无限服对照表](addon/forerver/THIRD_PARTY.md#客户端资源包)。

按 [IconMaker 技能](tools/IconMaker/SKILL.md#原版素材) 准备 `tools/IconMaker/origin.zip`。从仓库根目录执行以下命令安装原版。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\wow-tools\scripts\sync-clean-icons.ps1 -Flavor all
```

单服使用 `-Flavor titan` 或 `-Flavor forerver`。安装前校验 ZIP、客户端和解包数量，替换前将旧目录归档到 `.local-backups`。安装记录和图标数量一致时跳过替换。只核对安装记录和数量时加 `-VerifyOnly`。客户端在完整重启后读取图标资源。[完整安装与恢复流程](tools/IconMaker/SKILL.md#安装校验和恢复)

折中哑光版 `tool_soft` 使用 CPU 批量压缩高光、降低饱和度并加入细笔触，保留图标文件名、尺寸和透明度。使用安装了 Pillow 和 NumPy 的 Python 3.11+ 从 `tools/IconMaker/origin.zip` 生成时，ZIP 分别保存到 `tools/IconMaker/artifect/tool_soft/titan` 和 `tools/IconMaker/artifect/tool_soft/forerver`。原始素材下载和归档约定见 [IconMaker 技能](tools/IconMaker/SKILL.md)。

```powershell
python .\tools\IconMaker\src\tool_soft\matte-clean-icons.py --flavor all
```

需要安装哑光版时加 `-Matte`，并用 `-Python` 指定上述 Python 环境。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\wow-tools\scripts\sync-clean-icons.ps1 -ArchivePath .\tools\IconMaker\origin.zip -Flavor all -Matte -Python python
```

对哑光版执行 `-VerifyOnly` 时一并传入 `-Matte`。重新安装原版时沿用前面的原版命令。

安装像素版时加 `-Pixel`，用 `-ArchivePath` 指定归档的像素版 ZIP，并用 `-Flavor` 选择与同名 `.zip.json` 校验记录一致的客户端。只核对安装记录和数量时再加 `-VerifyOnly`。

`ai_prompt` 使用固定的 6×6 图板和 OpenAI 图片编辑 API 批量重绘。每次请求指定提示词文件，发布时按请求时间戳归档 ZIP 和实际使用的提示词。[ai_prompt 技能](tools/IconMaker/src/ai_prompt/SKILL.md)

## 自动战斗

两服均增加独立 `fight_detector` 模块（时光服2.1.8，永恒服 / 无限服2.2.7）。右键小地图图标选择它即可显示并启动，面板“关闭”停止检测并隐藏；`/fightdetector on|off|status` 可控制。插件用主色驱动开怪 / 正常战斗，用额外独立色块驱动非战斗恢复 / 战斗紧急恢复；生命值进入 / 退出阈值在插件按职业配置。检测 / 开怪距离按职业保存，默认30码；开始战斗距离按客户端账号全局保存，默认5码。发现怪物后开怪一次，等待接近期间不下发按键，进入攻击距离才攻击；怪物退远后重新等待。怪物死亡后按可拾取 → 拾取完成 → 可剥皮的检测状态驱动交互，四向移动暂仅响应面板单次请求，自动移动规则待定。独立自动拾取模块在打开战利品时拾取未锁定槽位，并自动确认拾取绑定提示。

wowAuto新增并列 `autoFight` 标签，按服务器和插件识别的职业分别配置开怪、正常战斗、非战斗恢复、紧急恢复、前后左右移动、拾取 / 剥皮交互键及各自计时，状态切换驱动执行并优先处理恢复需求。配置独立保存为 `autoFight.config.json`。战斗的源码、适配器、调度和配置均与autofish隔离；切换标签停止上一页任务。使用前需在游戏内绑定对应战斗按钮 / 宏和交互键，并在检测面板指定检测 / 开怪距离和开始战斗距离。完整流程和检测边界见 [autoFight说明](tools/wowAuto/README.md#autofight-自动战斗与剥皮)。自动战斗增加所有窗口和职业共用的最小按键间隔（默认500ms，步进100ms），只约束战斗指令。自动钓鱼另有每N次有效循环跳跃一次的独立设置（0关闭定期跳跃）。本次通过模拟验证，提交推送后按客户端同步安装。


## 角色轮换

每进程支持三个按完整角色名配置的任务槽位。切换分为退出并OCR选角、常驻白点确认登录、使能任务三个阶段；点击目标角色后停止OCR。两服插件进入世界后，在游戏客户区最左下角常驻16×16物理像素纯白点，独立于检测开关；PC开启钓鱼 / 战斗监控前检查白点。OCR与点击按客户区比例映射，白点按实际窗口底边及物理像素定位，兼容窗口与UI缩放。OCR周期默认1000ms、步进100ms，在全局设置保存。详见[角色轮换说明](tools/wowAuto/README.md#三槽位角色编排ocr选角与常驻登录点)。本次按用户要求未执行任何验证或Windows同步。
