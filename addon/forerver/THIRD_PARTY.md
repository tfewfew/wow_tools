# 无限服第三方插件维护表

本表为无限服插件来源、版本、适配及更新日期的维护入口。更新日期使用 Asia/Hong_Kong 的本仓库最后一次插件源码或适配修改日期。列表与维护表的排版、元数据整理沿用原日期。大脚组件未提供独立版本号，列表标注采用的官方整合包版本。所有路径相对 `wow_tools/`。

修改表内版本或日期后运行 `skills/wow-tools/scripts/third_party_catalog.py --write`，生成游戏内目录。统一本地检查验证两者一致。

| 模块 | 插件 | 来源 | 当前版本 | 上游基线 | 上次更新 | 本地适配 | 上次核对依据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| bigfoot_channel | 大脚聊天 | [大脚官方 forever](https://gitee.com/bigfoot-wow/forever) | 1.60.1.12（整合包） | 9021ee10a839f26fb4a384af69c5646b5f7b0d23，整包和原文件指纹见 bigfoot_channel/SOURCE.json | 2026-12-30 | BF-01、BF-02、BF-03、BF-04 | 世界频道静音与公共频道过滤共用分线识别，兼容带空格的编号，保留聊天保护、入频重试和天赋职责通报 |
| ls_toasts | ls_Toasts | [ls-/ls_Toasts](https://github.com/ls-/ls_Toasts) | 120107.01 | 8ea01517cdb14d62d00ebdde07f2f0bbcc01d19a | 2026-12-14 | LS-01、LS-02、LS-04、LS-05、LS-06、LS-07 | 核对本服编辑模式磁吸和预览线接口，接入 LibEditMode 20 及锚点精度，保留宿主设置和本服拾取适配 |
| forever_faces | Forever 3D Portraits | [sorrow8/forever-3d-portraits](https://github.com/sorrow8/forever-3d-portraits) | 1.0.13 | 50e69889cb16a016e80d9866cf54566f8d467962 | 2026-12-12 | FF-01、FF-02、FF-03、FF-04、FF-05、FF-06、FF-07 | 本服 16001 头像复查记录显示 GetSize 返回受限数值，尺寸检查及布局复用已核验尺寸 |
| better_vendor_ui | Better Vendor UI | [Vaniron 官方发布包](https://www.curseforge.com/wow/addons/better-vendor-ui/files/10602593) | 1.3.5 | 上游未公布 Git commit，发布包 SHA256 和文件指纹见 better_vendor_ui/SOURCE.json | 2026-12-26 | BV-01、BV-02、BV-03 | 1.3.5 修正售卖确认、搜索与筛选，保留宿主入口、已学配方和中文设置 |
| pet_xp_bar | PetXPBarPlus | [DustinChecketts 官方发布包](https://github.com/DustinChecketts/PetXPBarPlus/releases/tag/v1.4.0) | 1.4.0 | 76f8e03d3e595039870fd5a28e5bd9233f9f0f32 | 2026-12-04 | PX-01、PX-02、PX-03 | 2026-12-04 核对 1.4.0 正式包和 tag，接入独立拖动定位、悬停经验文字、条形尺寸与等级徽章设置，保留收编配置和原生接口，并添加经验文字字号 |
| raynna_bestiary | Raynna's Bestiary | [Raynna 官方发布包](https://www.curseforge.com/wow/addons/beastiary/files/10136758) | 2.4.17 | 上游未公布 Git commit，发布包及独立数据输入指纹见 raynna_bestiary/SOURCE.json | 2026-12-30 | RB-01、RB-02、RB-03、RB-05、RB-06、RB-07、RB-08、RB-09、RB-10、RB-11 | QuestieDB 1.1.19 快照与 71619 配方商人 |
| prr | PRR | [izicawow 官方发布包](https://www.curseforge.com/wow/addons/prr/files/10160687) | 1.10.1 | 上游未公布 Git commit，发布包 SHA256 与文件指纹见 prr/SOURCE.json | 2026-12-30 | PR-01、PR-02、PR-03、PR-05、PR-06、PR-07、PR-09、PR-10、PR-11、PR-12、PR-13、PR-14、PR-15、PR-16、PR-17、PR-18、PR-19、PR-20 | LibProfessionDB 1.10.4、训练师实测与 71619 离线材料库 |
| lueur | Lueur | [Armytille 官方发布包](https://www.curseforge.com/wow/addons/lueur/files/10632347) | 2.3.0 | 发布包 10632347，SHA256 及文件指纹见 lueur/SOURCE.json | 2026-12-27 | LU-01、LU-02 | 新增鱼塘光效和浮标标记，保留宿主配置与原生交互键控制 |

## 客户端资源包

- **Clean Icons – Mechagnome Edition**。当前版本 `12.1.5.70688-V5-1`，2026-11-29 安装到 `_forever_\Interface\ICONS`。上游发布说明明确加入 Forever `1.60.1` 图标，已核对本机客户端 `1.60.1.71139` 和安装的 33,412 张 TGA 图标，游戏内显示待重启核对。[上游发布包](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/tag/12.1.5.70688-V5-1) · [锁定版本与 SHA-256](../../skills/wow-tools/scripts/clean-icons-release.json) · [安装与更新](../../README.md#第三方图标资源)
- 2026-12-01 增加哑光版转换。沿用该上游包的文件名、尺寸与透明度，对 33,412 张 TGA 压缩高光、降低饱和度并加入细笔触。部署入口沿用无限服客户端身份校验、备份和文件校验。[哑光版安装](../../README.md#第三方图标资源)

## 当前本地适配

- LU-01 从 Lueur 2.0.0 收编光效、预览、命令及设置。宿主加载开关控制运行时初始化，内嵌媒体和宿主 LDB/DBIcon 可用时复用。账号 LueurDB 和角色 LueurCharDB 分别迁移到 wowDetectorDB.lueur.db 与 wowToolsCharacterSettings.lueur.db。验证部署和迁移后归档独立插件。
- LU-02 游戏原生设置管理交互键开关。Lueur 只读取 SoftTargetInteract 供状态输出，迁移后清除旧备份中的此字段。登录和进世界应用、关闭和下线恢复均只写光效使用的其他受管变量。原生规则依据为 Gethe/wow-ui-source forever 的 d9c22e32cb240afb82bb2ecefbb78ef935333f59。

- 角色数据现为 wow_tools「信息展示」内置页。内置边框素材经用户确认授权采用 !Pig 11.30 / 11.401，SHA-256 为 `92bfa33d4a513c418aabce644ffa846f085d804a00834430aecce9f1efaf93c4`。

- LS-06 减少拾取通知的同步开销。两服 TOC 加载的 `systems/forever/loot_item.lua` 先查合并目标，再检查物品过滤和可用数据，通过后才取弹窗。`core/toast.lua` 登录后分次预建最多四个可复用弹窗。`core/components/tooltip.lua` 核对完整链接后复用背包格位，格位失效时重新定位，未命中缓存在 `BAG_UPDATE_DELAYED` 清除。继续使用本服的背包范围、原生锚点与装备比较。 120105.08 接入掷骰事件后继续在分配弹窗前完成过滤，普通拾取沿用完整链接合并。
- LS-07 在本服首个角色银行栏位得到原生接口确认前，暂缓拾取与收藏物品弹窗的打开背包操作。原生背包生成会写入银行首次开通时读取的共享状态，依据 Forever 1.60.1.71139 的 d9c22e32cb240afb82bb2ecefbb78ef935333f59。

- BF-01 保留收编宿主接入。`bigfoot_channel/Bootstrap.lua`、`core.lua`、`frame.xml` 将命名空间、媒体、加载事件及 Ace 设置接入 wow_tools，账号配置为 `wowDetectorDB.bigfootChannel`。插件开关在加载时控制初始化，旧命令进入统一设置。当前安装基线仍需这些接入。
- BF-02 保留频道及原配置接入。`ChannelFilter.lua`、`WorldChannel.lua`、`Copy.lua` 使用宿主设置，部署脚本直接迁移 BigFootChat 与 ChannelFilter 配置，验证后归档原独立目录和无限服 !!!Libs，复用宿主内嵌 Ace3。依据为 4502573、34e091f、a98c774。
- LS-01 保留宿主隔离。`ls_toasts/Bootstrap.lua`、`Integration.lua` 及 XML 使用独立命名空间、内嵌媒体、宿主 Ace3、SharedMedia、LibEditMode 及统一设置，保存到 `wowDetectorDB.lsToasts.db`，停用时跳过业务初始化。直接迁移旧配置，兼容 `loot_items` 与旧锚点，保留本服身份。当前上游基线使用独立插件加载和存储。
- LS-02 保留空闲和布局开销调整。`ls_toasts/core` 数字动画按需创建及取消 ticker，仅整数变化时写文本，回收时清理引用。队列追加破坏顺序时才排序，布局与可见性仅在变化时写入。依据为上游引入后的 3905341，更新时逐项核对数字任务、排序和锚点处理链。
- LS-04 修正金币战斗勿扰配置。`ls_toasts/Bootstrap.lua` 在首次读取既有账号配置时将各配置档的 `types.loot_gold.dnd` 设为 false，以 `goldCombatQueueMigrated` 记录已处理，后续设置仍可由用户修改。新配置沿用上游默认关闭勿扰，金币仍按原生 `PLAYER_MONEY` 和 `GetMoney` 的实际余额差记录。用户保存的勿扰开关曾使战斗拾取进入队列并累计至脱战后显示。
- LS-05 物品悬停复用本服背包提示。`core/components/tooltip.lua` 以完整物品链接在全部已装备背包及材料袋定位当前格位，保留随机后缀、附魔和修正字段，通过 `GameTooltip:SetBagItem` 接入 !Pig 等背包提示挂接。物品不在背包时采用原始链接，锚点与装备比较分别复用本服 ContainerFrameItemButton_CalculateItemTooltipAnchors 和 TooltipUtil.ShouldDoItemComparison。`systems/forever/loot_item.lua` 提供原生 UpdateTooltip 回调，回收弹窗时清除回调。 core/toast.lua 的悬停入口直接调用该回调，并在鼠标移开或弹窗回收时关闭所属提示。容器锚点不可用时沿用弹窗锚点，背包接口未生成内容时使用完整物品链接。按 forever `d9c22e32cb240afb82bb2ecefbb78ef935333f59` 的容器与 GameTooltip 源码核对。
- FF-01 保留宿主接入。`forever_faces/Bootstrap.lua`、Core 与媒体路径使用 `WoWTools.foreverFaces`、宿主加载事件及 `wowDetectorDB.foreverFaces.db`。开关控制初始化，部署直接迁移 ForeverFacesDB 并归档独立目录。依据为 a98c774。
- FF-02 保留单位头像重绘挂接。`forever_faces/Portraits.lua` 在 SetPortraitTexture 及原生 UnitFramePortrait_Update 安全后钩子中按 frame.portrait / frame.unit 重新绑定，覆盖职业头像及 EasyFrames 重绘。登录、进世界、目标/焦点和配置变化后合并补查，保留受限值、战斗创建与原头像回退。依据为 f38b061。
- FF-03 保留统一设置卡片。`forever_faces/UI.lua` 将原控件嵌入共享 canvas，按宽度适配和滚动，语言切换重建，`/ff` 与三方插件页打开此页。依据为 cf97c5c。
- FF-04 在“3D头像 → 模型调试”配置模型来源、DisplayID/FileID、动画和 MipMap，保存到 wowDetectorDB.foreverFaces.db.style。手动修改即时应用，战斗中的结构调整在脱战后应用。页面显示模型状态与 ID，低模可填写客户端已有模型 ID。
  2026-11-16 修复提示直接挂接到各输入控件与按钮，布局后刷新原生滚动子区域。数值草稿在刷新时保留，回车、应用和焦点离开保存，Esc 恢复已保存值，重置清理草稿。
- FF-05 目标的目标及焦点的目标通过公开 UnitGUID 确认为本地玩家时，优先绑定 player 标识，其余继续使用原目标链。重新绑定期间保留原生头像，OnModelLoaded 可独立确认就绪，缓存通过 FileID 或清除旧模型后新出现的 DisplayID 确认。模型未显示、或已确认的模型 ID 消失时恢复原生头像并重试；单位就绪预报用于诊断。/ff debug 记录绑定标识、加载信号、模型可见性、透明度和 DisplayID。依据为 1.0.11 的异步加载分支及本服原生基线 3d8abb1da73acd38e412e24fb3f99454a6392346 的 TargetOfTargetMixin:Update、Unit.UnitGUID、Unit.IsUnitModelReadyForUI、FrameAPICharacterModelBase.SetUnit、GetDisplayInfo 和 SimpleModelAPI.ClearModel、GetModelFileID。
  无限服本机快照记录 248 次同单位的纹理替换和重绑，抓取时尚未创建模型。 登录时在脱战阶段预建隐藏模型和布局，原生目标链保留职业图标重绘期间的 3D 绑定，真实单位和模型变化继续刷新。移除临时抓取命令和抓取记录。
- FF-06 收编版从统一设置及 `/ff` 打开。停用的小地图图标脚本及该模块原有的 LibDataBroker / LibDBIcon 副本已清理。部署在校验备份后归档旧文件。
- FF-07 `Portraits.lua` 在尺寸、可见性或 GUID 暂不可读时保留同一单位已显示的模型，仍处理明确隐藏及实际单位切换。原生目标与焦点、目标链、小队成员、首领分别按模板共用初始尺寸，尺寸变化后独立读取。依据为本服 16001 的头像错误栈，以及 3d8abb1da73acd38e412e24fb3f99454a6392346 的 Mainline/TargetFrame.xml 和 Shared/PartyFrame.lua。
  原生单位框体在战斗前预建模型和锚点，切换时沿用纹理上次可读的显隐状态，清除旧单位的加载检查和重试。核对本服 Mainline/UnitFrame.lua、PartyMemberFrame.lua 及 FrameAPICharacterModelBase.SetUnit 的身份限制。单位身份受限时等待客户端允许绑定，正常返回 false 时最多短时重试三次。
  目标、焦点及其目标链预建透明图层，切换时用 SetAlpha 控制显示。按 UnitDocumentation 的 PLAYER_TARGET_CHANGED 和 PLAYER_FOCUS_CHANGED 直接核对当前单位，补查限于对应框体及目标链。保留 RequiresDeclassifiedUnitIdentity 限制，脱战后 `/ff debug` 显示最近一次有目标切换的战斗计数，仅保留在当前会话内。
- BV-01 保留宿主接入。`better_vendor_ui/Bootstrap.lua` 与四个业务文件隔离命名空间、媒体、初始化及统一设置，配置为 `wowDetectorDB.betterVendorUI.db`。停用时跳过事件与运行控件，部署直接迁移 BetterVendorUIDB 并归档原目录。当前 1.3.5 发布包使用独立插件入口。
- BV-02 保留已学配方标记。`better_vendor_ui/BetterVendorUI.lua` 在完整与品质重绘中刷新图标去色及 136814 绿色勾，跟随学习和物品数据事件合并更新。已学配方标记由收编实现维护，旧独立插件补丁已从 addon_fix 移除。依据为 fd95272。
- BV-03 保留简体中文设置。`BetterVendorUI_Config.lua`、`BetterVendorUI_Options.lua` 及相关反馈统一中文标题、控件、确认、名单和提示，保留格式参数。依据为 12fc998。
- PX-01 保留宿主接入。`pet_xp_bar/Bootstrap.lua`、`PetXPBarPlus.lua`、`Options.lua` 使用 `WoWTools.petXPBar`、统一中文设置、账号 `wowDetectorDB.petXPBar.db` 和加载开关，保留 `/pxp`。停用时跳过运行框体、事件与计时器，部署直接迁移旧配置并归档独立插件。
- PX-02 保留无限服接口适配。`pet_xp_bar/Compat.lua` 使用本服 GetEffectivePlayerMaxLevel / GetMaxPlayerLevel，保留原生 GetPetExperience、经验与等级事件以及条目可见性处理。依据为 c70da89。
- PX-03 在宠物经验设置的「经验条文字」下增加字号，范围 8–24，默认 9。百分比及当前经验／所需经验共用字号。设置即时应用，保存到 `wowDetectorDB.petXPBar.db.xpTextFontSize`。1.4.0 原版在 `PetXPBarPlus.lua` 固定写入 9，`Options.lua` 提供等级字号及百分比精度控件。
- RB-01 保留宿主接入。`raynna_bestiary/Bootstrap.lua`、`Integration.lua`、`files.xml` 与业务文件采用延迟 RegisterSource 初始化、独立命名空间和角色 `wowToolsCharacterSettings.raynnaBestiary.db`，停用时跳过业务源初始化，保留 `/rb` 与浏览器、提示及数据许可。当前安装基线仍使用独立插件存储及初始化。
- RB-02 保留设置与迁移接入。原设置控件嵌入统一页面，部署按角色直接迁移 RaynnaBestiaryDB 并归档原目录，收编源码移除旧配置导入入口。原安装版 1.1.0 与官方旧包逐文件指纹一致，历次升级按 SOURCE.json 中的发布包和原文件指纹核对。依据为 7c38572、e3a1ac8。
- RB-03 保留中英语言和中文名称接入。`raynna_bestiary/Localization.lua`、`Settings.lua`、`Bestiary.lua`、`Browser.lua`、`LootSources.lua` 增加默认中文及角色语言选择，界面文字使用语言资源，NPC 和任务名称按 ID 优先取 QuestieDB 中文或客户端名称，并按实体类型及 ID 缓存。依据为收编后的 f09b9c4。
- RB-05 物品来源列表加入独立剥皮记录。`SkinningReference.lua` 从既有 cMaNGOS Classic SQL blob 提取 924 个怪物的 SkinningLootId、774 个剥皮表及物品名称，生成器校验原始 Git blob，复用现有引用池与概率解析。`LootSources.lua` 以 `skinning:<npcID>` 保留独立来源和物品查询缓存，`Bestiary.lua` 显示剥皮标识、头像、等级、区域及参考掉率，`Localization.lua` 提供中英文文案。已知剥皮关联覆盖未区分拾取类型的元数据，实际尸体掉落记录继续单列。沿用独立剥皮数据基线，经典旧世覆盖和掉率尚待无限服验证，离线数据无持续轮询。
- RB-06 怪物掉落窗口按尸体掉落与剥皮并排显示。`LootSources.lua` 为怪物查询添加独立剥皮表，复用既有引用池概率解析与缓存，未分类元数据中的已知剥皮关系归入剥皮列。`Bestiary.lua` 按两列最大行数设置整体高度，各列分别排序与滚动，剥皮行保留物品提示、掉率及来源点击入口。未固定窗口按物理像素、UIParent 和窗口有效缩放计算整窗位置，优先指针右侧，右侧空间不足时置于左侧，必要时临时缩小以容纳整窗，保存缩放值继续保留。物品来源保持单列，经典旧世参考范围沿用 RB-05。
- RB-07 物品来源窗优先显示配方商人。按无限服 71139 的 Item 分类核对 DungeonsForeverProf 2.0.4、Efficient Games 商人观察及 QuestieDB，按配方物品和 NPC ID 合并去重。来源行显示商人、区域和出处，有坐标可沿用右键地图入口。生成器及数据依据见 REFERENCE-SOURCES.txt。
- RB-08 物品来源按无限服原生悬停提示的主数据与请求参数识别。依照 bebcb6bf309cf41b41bd74f8ca651e6a105b2676 的 TooltipDataHandler，接受物品 ID、物品链接与背包格入口，并跳过追加的预览数据。迅猛龙肉卷食谱以 250184 查血沼鞭尾龙，成品 250076 沿用独立物品来源。
- RB-09 物品来源窗按成品 ID 调用 PRR 1.8.0 的 `RecipeIndex.CraftedBy`，逐条显示可用制造配方与所属专业。左键点击制造业来源时，将成品 ID 和配方法术 ID 传给 PRR，打开配方页并定位到该配方。配方索引沿用 PRR 的扫描和修正，无额外持久化。PRR 停用时继续显示现有来源。接口检查使用迅猛龙肉卷及其食谱核对成品与图纸的 ID 和来源。
- RB-10 `raynna_bestiary/Bestiary.lua` 在物品来源窗的「固定」左侧加入「PRR」。点击后关闭来源窗，并用当前物品 ID 打开 PRR 配方页。按钮随物品来源和 PRR 加载状态显示，复用制造业来源跳转的提示框清理及查看键处理。
- RB-11 按 QuestieDB 1.1.19 Forever 的 TOC 重建实体、关系和坐标。按 DungeonsForeverProf 2.0.4 和 Efficient Games 的 22 份商人记录核对 948 件物品的 1,875 条关联。71619 的专业库覆盖 1,318 条，另有 134 条采用当前版本商人观测。保留旧审查、剥皮、双列与原生提示，NorgannonDB 1.7.1 和 ClassicDB 整库未变。
- PR-01 保留宿主接入。`prr/Bootstrap.lua`、`Integration.lua`、`files.xml` 与业务文件采用延迟 RegisterSource 初始化、独立命名空间、宿主 Ace3 和专用 JSON 库，配置为 `wowDetectorDB.prr.db`。停用时跳过业务事件、提示钩子与计时器，保留 `/prr` 及配方查询、规划。
- PR-02 保留设置与迁移接入。Ace 设置以 WoWToolsPRR 嵌入统一页面，部署按账号直接迁移 PRRDB 并归档原目录，收编源码移除旧配置导入入口。依据为 7c38572、e3a1ac8。1.6.0 的新增选项由原版声明提供，由宿主 AceConfig 渲染。
- PR-03 保留中文默认与补译。`prr/config/defaults.lua`、`core.lua`、`components/options_panel.lua`、`lang/en.lua`、`lang/zh.lua` 默认使用中文，首次将旧自动语言配置转为中文，保留用户明确指定的其他语言，中文优先列出并补齐标题。依据为收编后的 f09b9c4。
- PR-05 增加已学配方标记。`prr/components/recipe_row.lua` 在配方主图标和图纸图标上使用与 Better Vendor UI 一致的去色覆盖及 136814 绿色勾，勾图四边内缩 4px，每次填充行时按当前角色的已学状态更新。`utilities/game_data.lua` 按本服 NEW_RECIPE_LEARNED 的 recipeID 记录本角色已学配方，`events/items.lua` 在学习、技能及法术变化和专业窗口读取后沿用可见窗口合并刷新。1.8.0 吸收新学配方的事件记录，收编版复用同一记录入口并保留 ID 校验、原生事件及物品窗刷新。上游配方行仍未显示已学勾标。
- PR-06 补齐缺失的专业学习等级。`database/recipe_details.lua` 由 `skills/wow-tools/scripts/build_prr_recipe_details.py` 从 MIT 的 LibProfessionDB 1.10.1 Forever 数据及 CC BY 4.0 的 Efficient Games 实测记录生成，固定发布包 SHA256、数据完整 commit 和输入文件指纹。2026-11-18 经 PR-09、PR-10、PR-11、PR-12 核对后，原 PRR 的 318 个缺项中 156 个采用无限服资料、162 个保留未知。`dataflows/recipe_index.lua` 在既有修正后补缺，显式用户修正及明确未知保持优先。原始上游包未含此数据接入。1.6.0 已吸收的具体数值及剩余覆盖见更新核对。
- PR-07 显示配方学习地点。`utilities/recipe_sources.lua`、`components/recipe_row.lua`、`recipe_picker.lua` 与 `item_tooltip.lua` 复用 387 个配方与 142 位训练师的关联，行内摘要和悬停列表仅显示地点，已收录地图记录附百分比坐标。同一地点去重，摘要中的其他地点按处计数。位置按 NPC ID 缓存，缺少已收录位置时按 QuestieDB 的 zoneID 获取区域，仍缺失时显示“位置未收录”。PR-11 起运行时采用已核对的无限服观察与明确配方资料，缺失来源显示尚未收录。数据许可随模块附带，运行时采用离线表。2026-11-17 按用户要求调整为地点显示，并核对本服 C_Map.GetMapInfo / GetAreaInfo 与 QuestieDB 字段契约。 1.8.0 新增按专业、阶级和距离推断的训练师导航，原发布包没有逐配方教学关系。

- PR-09 校正学习起始等级与变黄等级的冲突。生成器核对 2,523 个配方，使用 Efficient Games 的 06b4cc7b814c1cb16ff56b746181c2c62944fbc9 实测记录，以及 Forever 1.60.1.70938 的 SkillLineAbility 与 ItemSparse 指纹，逐条记录原有 78 项冲突的来源和处理结果。25 项采用实测学习要求，其中粗制磨刀石与重磨刀石分别由 75/125 修正为 40/100。37 项缺乏本服依据的经典旧世补值恢复未知。16 项经图纸要求、训练师或本服资料确认，允许学习时已进入黄色、绿色或灰色。原生黄色与灰色阈值按 CSV 逐项校验，显式用户/内置修正维持优先，生成的基础修正通过既有索引应用到物品提示、规划和原生制作页。输入 URL、SHA256、旧数据基线及逐条审查记录保存到 RECIPE-SOURCES.json，接口检查覆盖完整有效库与修正优先级。

- PR-10 逐项审查未知学习要求和参考地点。以 c0d8162 的 208 个未知要求及 503 个配方的 5,126 条参考 NPC 关联为固定清单，对照本服五张客户端表、正式服与测试服训练师观察，以及 ForeverDB 的九个专业目录和 28 个 NPC 页面。ForeverDB 采用明确列出配方、训练师和费用且本服 ID、专业及黄灰阈值一致的记录，作为社区资料依据，输入快照摘录与页面指纹保存在 `skills/wow-tools/data/prr-learning-evidence.json`。品红染料补为 120，翠绿染料补为 215，速效毒药按本服自动获得记录补为 1。138 个配方的 389 条参考关联改用无限服资料，并为缺少坐标的对应 NPC 补充地点，已存在的实测坐标优先。余下 205 个等级和 4,737 条关联保存逐项缺证结果并沿用未知或参考显示。旧营火的测试服等级仅列为历史证据，图纸在当前 ItemSparse 缺失以及 MinSkillLineRank 为 1 均不足以确认当前学习要求。接口检查逐个核对审查清单、索引生效和参考标记。

- PR-11 修正硬甲皮及跨版本训练师来源。确认 ProfessionDB Forever/Sources.lua 的表头明确使用 TrinityCore Cata 与 AzerothCore Wrath 世界库，先前“经典旧世参考”的标记不准确。4,737 条未获本服佐证的关联从运行时撤下，逐项拒绝记录继续保留。只读本机 DungeonsForeverProfDB.prof.economy 中当前 1.60.1:70938 的 learningRequirements，按 CaptureTrainer 的 GetTrainerServiceSkillReq、GetTrainerServiceCost 及法术 ID 采集链核对，补齐夜色短裤／龟壳头盔 205、龟壳护腿／夜色长靴 210、熟化毛皮／毛皮护甲片／硬甲皮 225。硬甲皮 22331 学习地点改为辛特兰德拉克·石手 11097 和菲拉斯哈拉纳·铁皮 11098，对应明确教学列表及地图证据随学习摘录留存，等级来自本机实测，地点关联采用本服社区资料。其余六个同次扫描配方沿两位训练师的明确条目补录。完整 SavedVariables 保留在本机，仓库仅记录相关数值、构建及指纹。旧等级冲突审查同步更新为 32 项修正、30 项缺证、16 项确认。接口检查覆盖硬甲皮的物品入口、等级、材料、地点、原生制作页和跨版本关联撤回。

- PR-12 逐项复核 c16642d 的全部 198 个未知学习等级，含两个缺少颜色阈值的记录。本机当前训练师快照、70938 客户端教学链、物品和技能表逐项核对后，结合 Wowhead Forever 与 Azeroth DB 的明确配方要求及教学列表补齐 36 项，覆盖暗纹、黑色魔纹、专业制皮、秘银、致密石、变色治疗药水、砂纸和电池组。社区网页来源、返回文本或原始 NPC 页面指纹、同名配方及旧 Quick Facts 冲突、162 个保留未知的具体原因均存入 `questionMarkReview`。学习等级与本服黄灰阈值独立核对，7 个制皮配方的要求高于黄色值，保留其明确教学要求。补录教学关联与独立地图证据，当前实测坐标优先。电池组图纸 274049 的明确教学关系补入既有配方物品索引，沿用基础数据优先及绑定标记语义。砂纸的海加尔山 NPC 缺少已确认位置与当前可用性，保留待核对记录。原 78 项等级冲突现为 55 项修正与 23 项确认，4,695 条跨版本缺证关联继续从运行时撤下。接口检查覆盖全部审查条目、缺证语义、正常索引、地点与显式用户修正优先级。

- PR-13 学习地点按当前角色阵营过滤。`utilities/recipe_sources.lua` 在位置去重与计数前读取 UnitFactionGroup，部落显示部落与中立训练师，联盟显示联盟与中立训练师，行内摘要和所有配方悬停入口共用结果，全部被过滤时隐藏地点行。生成器为 142 位训练师补录阵营，固定 QuestieDB Forever 1.1.2、完整构建 commit、TOC 与字段及动态修正源码指纹，按 friendlyToFaction 收录联盟 45、部落 81 位，双阵营可访问训练师 16 位标记中立，其中梅罗什采用明确的木喉声望商人双阵营访问资料。来源与逐项阵营保存到 prr-learning-evidence.json 和 RECIPE-SOURCES.json。接口检查核对两阵营、保留中立、位置去重与过滤后数量、空结果、未知训练师、受限阵营及参考标记。

- PR-14 原生制作页配方行悬停显示熟练度。`components/crafting_skill_range.lua` 监听无限服原生 `Professions.RecipeListOnEnter`，校验配方行属于 `CraftingPage.RecipeList`，按悬停配方的 `recipeInfo.recipeID` 复用 `RecipeIndex.Get` 和 `SkillRange.Text`。原生截断名称提示已显示时在其下追加熟练度，完整名称有等级数据时显示名称与熟练度，原生 `OnLeave` 负责关闭。沿用 PRR 模块开关与 Profession UI 加载入口。事件参数、提示归属和关闭顺序依据 `bebcb6bf309cf41b41bd74f8ca651e6a105b2676` 的 `Blizzard_ProfessionsRecipeList.lua`。

- PR-15 原生训练师配方提示显示熟练度。`events/tooltip.lua` 在主 `GameTooltip` 处理 `GetTrainerService` 的法术数据时按 `data.id` 查询 `RecipeIndex.Get`，通过 `SkillRange.Text` 和 `tooltip.skill_range` 显示与制作页配方悬停一致的颜色及括号格式。按 Gethe/wow-ui-source forever 的 `3d8abb1da73acd38e412e24fb3f99454a6392346` 核对 `Blizzard_TrainerUI.xml` 的 `SetTrainerService` 入口及 `TooltipDataHandler.lua` 的回调和重建顺序。接口检查覆盖冰霜皮质披风法术 9198、无配方数据、普通法术提示和 PRR 停用。

- PR-16 重新校准 2,523 条配方。用无限服 71037 的 SkillLineAbility 核对黄灰阈值，学习等级采用当前物品教学链、自动获得记录和近三个正式构建的 Efficient Games 实测，修正 95 条学习门槛和 27 条变色数据。原有橙黄同值 315 条中，56 条修正、217 条得到现有证据支持，42 条因证据不足沿用原值，逐项记录在 `RECIPE-SOURCES.json`。皮革鞣制架同时应用暴雪 11 月 6 日的熟练度热修。`RecipeIndex` 提供统一等级，显式用户修正保持优先。训练师提示按本服 `GetTrainerServiceSkillReq` 读取当前服务要求，数值不可用时沿用索引，颜色与括号共用 `SkillRange.Text`。

- PR-17 收编版通过 `/prr`、制作规划和统一设置打开。已停用的小地图按钮脚本、设置、命令及其八套翻译均已清理。部署在校验备份后归档旧脚本。

- PR-18 `prr/components/item_window.lua` 的 `ShowItemRecipes` 清空旧搜索并通过现有 `SetItem` 打开配方页。Raynna 物品按钮、制造业来源跳转和 PRR 物品历史共用此入口，沿用现有配方索引及物品历史。

- PR-19 PRR 配方用途、附魔目标及链接窗口在 `ui/panel.lua` 创建时使用 `DIALOG` 层，复用原有的 `Show` 和 `SetShown` 后置提层。Raynna 跳转到已打开的配方用途窗口时也会将其提到 wow_tools 设置前方。
- PR-20 [LibProfessionDB 1.10.4](https://www.curseforge.com/wow/addons/libprofessiondb/files/10463530) 按 71619 教学物品、法术、材料、成品和专业表验证 7 条新增配方。保留 10621、10647 已审查的专精门槛和手工修正优先级。保留旧 MIT 声明，增加 GPLv3 许可。[Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf/tree/317277ba6363a43dc1262854d7a3598a868e70a8/data/wowf) 按专业与法术核对 22 份无限服训练师记录，新增 1,411 对，其中 537 对取得本服证据。12 月 30 日复核 4 个构建的补录，增加 49 条关联，训练师仍有 194 位。PRR 1.10.1 与 Raynna 2.4.17 主包未变，各自保留宿主接入。[数据输入和指纹](../../skills/wow-tools/data/forever-databases.json)

## 已回退适配

- 2026-11-28 回退 PR-08，移除 `0ec3c9a` 在追踪配方勾选框左侧添加的熟练度文字及刷新钩子。配方行悬停仍由 PR-14 提供，熟练度区间条沿用 PRR 1.6.0 的 `components/skill_zones.lua`。
- 2026-11-17 按用户要求回退 RB-04 与 PR-04，删除 Raynna 配方页及其专用 PRR 关系查询接口，物品点击统一进入来源页。部署校验备份后归档旧 RecipeView.lua 与 ItemRecipes.lua。PRR 的原生物品配方窗口继续由其原索引提供数据。

## 更新时的适配核对

先取得目标上游完整 commit 或发布包及其哈希，逐项比较以上适配对应的函数、调用入口、存储、事件和依赖。目标上游已完整实现的项目从当前适配清单移除，同批在本节记录吸收版本、commit 或包指纹、相关文件与核对日期。部分吸收时拆分项目，仅保留剩余差异。其余项目在更新源码后重新适配，核对本服 API、TOC、加载顺序及旧数据兼容性，再更新本表和游戏内目录。宿主接入也逐项复核。当前基线的核对记录继续作为本次采用版本的依据。

## 2026-11-16 正式版更新核对

- 大脚按官方发布 manifest 的 commit、完整包 MD5、原始文件指纹核对。时光服聊天业务源与原采用安装副本在去除 BOM 和换行差异后相同。无限服新版 core.lua 的频道加入和消息值处理，以及 statReport.lua / frame.xml 的逐帧编辑框查找，由现有 BF-02 / BF-03 适配覆盖。
- BF-03 保留频道名称与索引类型检查、宿主世界频道入口和本服天赋接口。聊天和战报遵循当前客户端的受限状态，发送战报前检查插入结果，失败时仅本地预览。
- BF-04 复用宿主 Ace3 与 LibStub，保留统一配置容器和客户端接口适配。官方包已同时提供 AceConfigDialog 95 与 AceConfigRegistry 24，采用原版排序支持，移除旧版库替换。
- ls_Toasts 采用 120105.06，新增默认皮肤 SLUG 字体标记。3D头像采用 1.0.11，吸收上游队伍动画、显示恢复、失败模型重试与原头像透明度处理，重新应用宿主挂接和像素风设置。现有独立适配的调用链继续适用，当前清单逐项保留。
- PetXPBarPlus 官方最新正式版为 1.3.1，采用的 tag commit 已匹配。Better Vendor UI 最新正式包仍为 1.3.1 / 9436965，下载 SHA256 与已采用发布包一致。其余模块按本服表内官方文件和指纹核对。

## 2026-11-21 正式版更新核对

- Better Vendor UI 1.3.2（9676130）在 `BetterVendorUI.lua`、`BetterVendorUI_Config.lua` 和 `BetterVendorUI_Filters.lua` 修复失效物品 ID 重试、商人换货后过滤缓存、名单和 Leatrix 同步。官方 TOC 与初始化仍使用独立入口及保存表，保留 BV-01。官方商人重绘未挂接已学配方事件和标记，保留 BV-02。新增反馈翻译为中文，保留 BV-03。本地过滤缓存为缺少 `GetMerchantItemID` 的接口环境保留物品链接检查，类别缺失时重新读取。包指纹及原文件清单见 `better_vendor_ui/SOURCE.json`。
- Raynna’s Bestiary 2.4.4（9725389）用 `Metadata.lua` 更新 QuestieDB 快照至 1.1.3，引入 `DungeonReference.lua`、`ForeverSources.lua`、`ForeverPortraits.lua` 和位置、关系数据。复用 `ItemsMap.lua` / `SpawnOverlay.lua`，怪物窗口和物品来源行可查看已记录刷新区域，隐藏窗口后释放固定与悬停状态。上游 `Core.lua`、`ItemsCore.lua`、`Settings.lua` 和两个 TOC 使用独立保存表、配置迁移、命令与设置，RB-01 至 RB-03 继续使用宿主绑定和语言设置。上游 `LootSources.lua` 没有剥皮独立数据，`Bestiary.lua` 和 `ItemsUI.lua` 的来源列表没有尸体与剥皮双列，保留 RB-05、RB-06。沿用 2026-11-17 的配方入口范围，物品点击继续进入来源窗，PRR 提供配方查询。本次采用新版数据、地图和来源功能，并沿用宿主界面。上游 Codex 独立配置加载器、配方页和版本广播未接入。原包及文件指纹见 `raynna_bestiary/SOURCE.json`。

## 2026-11-27 正式版更新核对

- Better Vendor UI 1.3.4（9833185）的商人事件增加搜索焦点、覆盖绑定及筛选显示，一并接入 1.3.3 的窗口缩放。上游 TOC 使用独立保存表，商人重绘仍无本地已学配方标记和简体中文设置，保留 BV-01 至 BV-03。两服沿用各自的商人和绑定接口，在关窗时清理焦点、筛选和覆盖绑定。
- Raynna’s Bestiary 2.4.8（9784268）的 LootSources.lua 和 ForeverSources.lua 增量构建索引及悬停掉落。加载调用接入宿主登录和来源窗刷新。官方 ItemsUI.lua、设置注册表和 Codex 迁移入口属于独立版界面，收编版沿用已有配置迁移。新版误弹通知修复位于独立版 VersionCheck.lua。比较两版 ReferenceMonster 和物品入口后，保留中文、剥皮独立数据与栏位、配方商人及主提示数据解析（RB-01 至 RB-03、RB-05 至 RB-08）。
- PRR 1.6.0（9779397）的 PRR.toc、components/options_panel.lua 和 events/profession_window.lua 增加了采集、分解、材料查找与专业页区间，改用独立的原生设置注册。新控件转接宿主 AceConfig，保留账号保存、语言和加载开关。RecipeRow.Fill、ItemTooltip.Fill 及 Trainer Tooltip 后置入口保留已学标记、阵营地点、训练师实时门槛和现有制作页文本。分解、采集和制作页区间按本服加载顺序接入。
- PRR 1.6.0 的 database/recipes.lua 吸收 95 条学习等级补值、89 条学习等级校准及 25 条黄灰阈值校准。同值覆盖从运行时生成表移除，原审查清单及逐项吸收记录在 RECIPE-SOURCES.json。按无限服 71139 的 SkillLineAbility 核对新增 6 条配方的黄灰阈值。皮革鞣制架按既有服务器热修，经证实高于黄色阈值的学习门槛按本服资料，显式用户修正保持优先。

## 2026-11-30 正式版更新核对

- ls_Toasts 120105.08 使用上游提交 `c1a0ec40e75790815a318e0ab2a1ff3be1b9cd4d`，发布包 SHA-256 为 `a82c792cd7b5cd393ce088230e4328747fd96745995c14bc5e056c5d8a249ea9`。两服原生 LootDocumentation 均声明 LOOT_ITEM_ROLL_WON 的物品链接、数量、掷骰类型和点数，按各服现有拾取入口接入。保留宿主设置、金币勿扰迁移、背包悬停及拾取性能适配。发布包的 LibSharedMedia 差异为注释，沿用宿主库。
- PRR 1.8.0 发布包 9874805 的 SHA-256 和逐文件指纹见 SOURCE.json。核对原版 TOC、设置和语言声明，拍卖行扫描面板、采集提示开关、Auctionator 价格导入和价格清理接入宿主设置与账号数据。逐配方来源继续使用已核实的 387 个配方和 142 位训练师。上游独立的训练师名录记录专业可教阶级，用于地图和最近候选；两表使用各自的数据结构。
- 1.8.0 的 events/items.lua 与 utilities/game_data.lua 吸收 PR-05 的新学配方即时记录，沿用一处实现并保留无限服的事件签名及已学标记。重新运行配方生成器，学习门槛与颜色数据的吸收清单仍为 95 条学习补值、89 条学习校准和 25 条阈值校准；保留其余学习路线、阵营地点、训练师提示、语言及修正优先级。新版 346 条不可学习标记未覆盖已有核实训练师的配方。

## 2026-12-01 当前版本补丁清理

- 两服以前的 PIG 全角色物品和制皮冷却补丁已在 `2bbb34b` 退出映射，角色数据已迁到 wow_tools「信息展示」。本次从各服删除 9 个遗留补丁变体，采用 11.409 的各服其他 PIG 修复继续适用。
- ls_Toasts 120105.08 的英文和简繁中文逐文件与官方 ZIP 核对，除 BOM 外一致。`Bootstrap.lua` 的来源 commit 与正式 tag 对齐。背包悬停及拾取性能改动仍由本仓库维护。
- Forever 3D Portraits v1.0.11 继续使用上游模型加载和显示处理。两个客户端已停用的离屏快照入口由 `Style.lua` 清除旧字段，其余模型调试参数继续使用。官方发布包不包含本地模型调试页。
- OpenMap v0.8.15 的一次性升级已完成，退役旧版升级补丁和同批的 v0.8.14 缩放变体。逐帧瓦片淡入、缩放记忆及未合入 v0.8.15 的 PR #529 保留。另有 Questie 12.16.0 的职业面板、任务日志和侧栏、QuestieTrace 1.15.0 的只读扫描，其官方原版仍有分别对应的旧调用链。[OpenMap 核对记录](../../addon_fix/forerver/OpenMap/notes.md)
- DungeonsForever 2.2.8、Explore 2.0.3、Prof 2.0.4、Spell 2.3.12 的原始文件仍保留需要限频的周期或事件扫描。Accountant Classic v2.30.08、PIG 11.409 和 Plater-v664-Forever 的原始基线仍需光标修理、银行标签或姓名板绑定适配。
- PRR 1.8.0 发布包 9874805 的 `dataflows/recipe_index.lua` 已提供 `RecipeIndex.Get`。删除被上游同名定义覆盖的本地旧实现，保留原版查询入口。`events/items.lua` 和 `utilities/game_data.lua` 共用学习记录入口，生成表已剔除上游吸收的 95 条学习补值、89 条等级校准及 25 条变色阈值。逐配方教学资料、已学图标和原生训练师熟练度提示仍有独立用途。
- Raynna 2.4.8 的 `LootSources.lua` 仍缺少本地独立剥皮和商人资料。Lueur 2.0.0 原版 `CVars.lua` 仍写入 SoftTargetInteract，保留由游戏原生设置管理此项的改动。
- 大脚聊天、Better Vendor UI 1.3.4 和 PetXPBarPlus 1.3.1 的原版仍使用各自独立入口、账号配置和客户端处理，继续保留上述适配。Clean Icons 官方版本与 SHA-256 均和锁定值一致。

## 2026-12-02 Questie 小地图标记

- 已安装的独立版 Questie 12.17.1 在「启用小地图标记」下新增「只显示任务标记」，由现有 QuestieConfig 配置保存。勾选时小地图保留任务接取、目标及交付标记，并隐藏城镇功能及手动标记。沿用各自的 TOC 和上游版本，文件基线见[补丁清单](../../addon_fix/forerver/Questie/minimap-quest-icons-only/12.17.1/manifest.json)。

## 2026-12-04 正式版更新核对

- PetXPBarPlus 1.4.0 的发布包 SHA-256 为 `0bb348cf83a513da588e788710cad6cff1aa2b24e1f0184d84ca62db5b140182`。核对原版 TOC、Compat.lua、宠物 XP 事件和选项注册。官方 TOC 仍使用独立入口和 PetXPBarPlusDB，保留 PX-01 的宿主加载、统一中文设置、账号配置与旧配置迁移。沿用 PX-02 的本服等级上限、受限值检查及宠物经验接口。原版的 UIParent 定位已接入，既有 PetFrame 相对位置在原生框体显示后转换，并保留既有颜色、锁定和经验文字模式。
- Clean Icons 官方最新包仍为 `12.1.5.70688-V5-1`，GitHub 发布文件 SHA-256 与锁定值一致。沿用本服已核对的安装范围。
- Questie 12.18.0、DungeonsForever 2.2.16 和 DungeonsForeverProf 2.0.4 的适配已按本机安装文件复核。Explore、Spell、PIG 银行标签及 QuestieTrace 沿用适用清单。[补丁映射](../../addon_fix/forerver/mapping.json)
- 上游发布了 Raynna’s Bestiary 2.4.16（9947955，SHA-256 `3a4680bfa0e5847bbb7b501f9dbba2d8e575d276ee36fcbf3f94ae30290b0c14`）。新增可配置的检查按键与手柄导航，依赖独立版 ItemsUI 和绑定入口。当前收编版采用 2.4.8 的来源窗口，含剥皮和配方商人适配。[上游发布包](https://www.curseforge.com/wow/addons/beastiary/files/9947955)
- 独立版 OpenMap 有 0.8.16 无限服正式包（9984039，SHA-256 `b8baa34dd6147f3a747e3aa3349729c51cc06036f01e86fbba93c61d0892c706`）。新版修改了瓦片淡入、Questie 集成及地图视图文件。本次 fix 核对当前已安装的 0.8.15，三项补丁均通过哈希检查。[无限服发布包](https://www.curseforge.com/wow/addons/openmap/files/9984039)

## 2026-12-06 正式版与数据库核对

- PRR 1.9.0 官方包仍声明 PRRDB，新增设置转接宿主 AceConfig，旧成本开关迁移到现有账号数据。item_tooltip.lua 和 events/tooltip.lua 保留逐配方学习地点及原生训练师实时门槛，制作页和 Raynna 继续共用配方索引。配方、修正、采集和训练师数据文件与 1.8.0 发布包逐文件一致。1.60.1.71139 客户端表及 Efficient Games 的新训练师记录重新校准了 2,523 项配方，现有运行时覆盖结果一致，来源指纹与审查结果见 RECIPE-SOURCES.json。
- Raynna 2.4.16 的 TOC 及 Controller.lua 沿用独立保存表和 ItemsUI。收编版在宿主按键设置定义查看当前目标及自定义悬停键，方向键在当前来源窗滚动并切换尸体与剥皮列。保留双语搜索、商人、配方入口及原生提示框数据处理。内嵌快照按 QuestieDB 1.1.10 Forever 重新生成。NorgannonDB 1.7.1 的 34 个已授权副本及 1,475 条首领掉落关系与上一基线一致。
- Lueur 2.2.0 的 TOC 仍声明独立配置，按键移入宿主 Bindings.xml，运行库及账号和角色配置继续由宿主管理。独立版在登录、与友方 NPC 交互和下线时会写入 SoftTargetInteract。收编版沿用原生控制页，其他受管变量接入新冲突处理与退役恢复。按无限服原生按键及临时 CVar 接口核对。
- 两服独立 QuestieDB 1.1.10 与各自的官方包逐文件核对，时光服 Wrath 包 74 个文件，无限服 Forever 包 66 个文件，指纹均一致。大脚、ls_Toasts、3D 头像、Better Vendor UI、PetXPBarPlus、LibProfessionDB 和 Clean Icons 已核对正式发布版本。Clean Icons 的 ZIP 指纹与锁定值一致。

## 2026-12-08 正式版与补丁核对

- Forever 3D Portraits 1.0.13 官方 ZIP 的 SHA-256 为 8932a54117c69e28e3c54501a13a6ab672e088d4c1c73d3b4642f0bd51c357b5。Portraits.lua 吸收窗口头像补载、空模型有限重试、手柄按钮过滤、幻化和试衣间遮挡处理。目标链继续使用本服模型就绪检查、公开 GUID、职业图标挂接和原生头像回退。上游 TOC 仍采用独立入口和配置，保留当前 FF 适配。
- 大脚 1.60.1.3 的聊天和频道过滤文件与 1.60.1.2 的官方清单逐项一致。新版库差异来自 !!!Libs/Ace3，沿用宿主配置入口、客户端接口及旧配置迁移。Clean Icons 12.1.5.70688-V5-1 的官方资产 SHA-256 与锁定值一致。

- PRR 1.10.0 新增 Waylaid 补给箱、配方和委托页，按发布包依赖顺序注册到宿主并沿用现有账号配置。配方、修正、训练师和采集数据与 1.9.0 指纹一致，离线专业材料库以新收编版本重新生成。保留本地学习来源、显示层级及 Raynna 跳转。
- Lueur 2.2.1 的 CVars 引入按差异重设和按最后写入值恢复。SoftTargetInteract 继续由原生控制页管理，NPC 图标、姓名板和硬距离沿用宿主的退役恢复。允许钓鱼插件保留较长的临时交互距离。
- QuestieDB 1.1.11 已与本机两服安装逐文件核对。Wrath 包仅改变 TOC 和日志，Forever 包另改 foreverQuestFixes.lua，Raynna 历史快照的条目输入沿用 1.1.10。
- DungeonsForever 2.2.36 和 RareScanner 1.60.1.19 的安装文件均匹配官方包，新增当前版本补丁。OpenMap 0.8.17 吸收 Questie 地图刷新限时队列，瓦片淡入及缩放恢复继续由本仓库适配。

## 2026-12-09 正式版核对

- PRR 1.10.1 接入委托数据、声望列、排序及计划窗口改动，原配方、校正、采集与训练师文件指纹一致。保留宿主设置、配方门槛与来源查询、Raynna 跳转和窗口层级。离线专业材料库随收编版本重新生成。
- Raynna 2.4.17 的独立版 ItemsUI 与 Bestiary.lua 改用原生掉落提示、滚动时更新正在悬停的行，并防止提示触发图鉴自身悬停。将这些改动接入收编版双列界面，保留物品 ID 解析、剥皮、商人、语言及配方入口。
- 无限服 QuestieDB 1.1.12 的 发布文件按官方包核对。Raynna 的名称和关系查询及 PRR 的训练师位置查询优先使用 GetLibQuestieDB(6, "wow_tools")，旧版 QuestieDB 仍可提供旧全局入口。
- DungeonsForever 2.2.41 的四个补丁目标与该版官方包一致，区域提示源文件有新增代码，依然在背包及任务事件后清空书籍缓存。继续复用限频和缓存补丁，并登记新哈希。
- Clean Icons 12.1.5.70688-V5-1 的 GitHub 正式包版本及发布资产 SHA-256 与锁定值一致。沿用无限服适用范围。

## 2026-12-10 正式版与补丁复核

- 官方大脚 1.60.1.3 的版本及聊天源码基线一致。从时光服新版整合包同步两服共用的 AceDB 区域判断与 Heading 受限值检查，按本服设置入口核对。PRR、Raynna、Lueur、Better Vendor UI、PetXPBarPlus、3D 头像及 ls_Toasts 已对齐正式版，Clean Icons 官方资产指纹与锁定值一致。
- Questie 12.19.0 的技能面板退出、地图任务详情和小地图过滤补丁可复用；任务日志补丁保留新版 JourneyWindow.Refresh，在同一批扫描后刷新任务对话并保留待补查标记。两服 Questie 均使用对应的 QuestieDB 1.1.12 包。
- DungeonsForever 2.2.47 继续保留本地书籍缓存及巡检限频，Prof 2.0.4 同版源码保留 5 秒 HUD 与 0.25 秒悬停刷新。Explore、Spell、PIG 银行标签与 QuestieTrace 继续适用现有补丁。

## 2026-12-11 版本和安装核对

- 大脚 1.60.1.4 两段发布包及合并包均对照官方 MD5 校验。合并 ZIP 的 SHA-256 为 d97c3b21238f39dbb1880b14631c3ac57dc9282736c4eee85df4be9b2bd7352a。采用的聊天、过滤、素材与库输入共 113 条路径，发布清单和对应原始文件与 1.60.1.3 指纹一致。更新收编的整合包版本记录，保留宿主库及其适配。
- Questie 12.19.1 的四项补丁以及 GatherLite 8.5.3 的两项补丁复用按哈希匹配的现有变体。QuestieDB 1.1.13 Forever 包的 68 个文件与本机一致。PRR、Raynna、Lueur、Better Vendor UI、PetXPBarPlus、3D 头像和 ls_Toasts 正式版已核对。Clean Icons 官方版本及资产哈希与锁定值一致。
- DungeonsForever 升到 2.2.50，同步主插件、Class、Gear、Prof 和 Search 的发布差异，沿用本机支持界面和语言定制。新版仍保留高频手柄巡检及区域提示书籍扫描，更新主插件与 Prof 的归档。稀有扫描 1.60.1.20 使用现有藏书显示选项，追加新版原始和修复后指纹。


## 2026-12-11 独立插件与资源核对

- 两服安装的 DBM 经典旧世团本模块由 r837 升至 r840。逐个核对两个正式包的差异，两服受影响的 10 个文件均与 r837 对应文件字节一致。r840 包声明支持 38002 与 16001，TOC 保留两服的 DBM-Core 依赖。更新只针对已安装的 DBM-Raids-Vanilla 目录。[官方发布包](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10205406) · [部署指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)

- 大脚官方整合包仍为 1.60.1.4。DungeonsForever 主插件、Explore、Prof 和 Spell 核对版本和原始指纹后重新应用已有扫描补丁。

## 2026-12-12 Questie 追踪器任务详情

- Questie 12.19.1 的 `TrackerQuestLogButton` 优先转发到地图任务标题或暴雪追踪器。任务组折叠或原生追踪器没有该条目时，复用 `TrackerUtils:ShowQuestLog`，在世界地图侧栏显示详情。侧栏收起时，原生任务日志入口会展开侧栏并打开所选任务。再次点击已显示的任务会保留当前页。修复保留战斗和手柄限制，兼容原包和已应用上一版补丁的安装。时光服走本服原生 `QuestLogFrame`。[补丁](../../addon_fix/forerver/Questie/tracker-details-without-native-button/12.19.1/fix.patch) · [无限服原生地图详情接口](https://github.com/Gethe/wow-ui-source/blob/e52e9b10ac9a55e7e3a7956f407da0872bf8a922/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua#L1179)

## 2026-12-13 独立插件更新与收编版本核对

- [DBM-Core 12.1.28](https://github.com/DeadlyBossMods/DeadlyBossMods/releases/tag/12.1.28) 和 [DBM-Dungeons r274](https://github.com/DeadlyBossMods/DBM-Dungeons/releases/tag/r274) 的发布包分别与 GitHub 的 SHA-256 及 CurseForge 文件 10239585、10155878 的指纹一致。同步已安装模块的差异，随核心更新 DBM-VPVEM 到 d27dbf5。经典旧世团本模块采用 [r841](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10239613)，对照 r840 更新奥妮克希亚、TOC 和日志。[部署指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)
- [Questie 12.20.0](https://www.curseforge.com/wow/addons/questie/files/10255185) 的 QuestieDB 契约仍为 6。新版改动了任务分类查询及默认设置，手动标记的创建、显隐和设置入口仍需「只显示任务标记」补丁。保留技能面板关闭刷新。
- [QuestEcho 5.3.0](https://www.curseforge.com/wow/addons/questecho/files/10247936) 仍在打开任务时朗读正文。重新接入接取时机选项、队列去重和关窗保留，沿用现有 QuestEchoDB。
- [QuestieDB 1.1.14 Forever](https://github.com/Questie/QuestieDB/releases/tag/v1.1.14) 的 16001 文件与安装副本一致。Questie 的 TrackerUtils 仍只选中任务并开地图，保留已开地图时展开详情和追踪器缺少原生按钮时的回退。任务日志合并及 QuestieTrace 只读采集沿用已核对的变体。
- [OpenMap v0.8.18](https://github.com/openmap-world/openmap/releases/tag/v0.8.18) 采用 Forever 包，SHA-256 `bae08d22093c0520b62635580614db363ed22ba8801942453e8b2c1af763d367`。保留 NameCN 的加载、搜索及副本显示。原版和中文副本分别登记重开缩放补丁，逐帧淡入继续适用。Extras.lua 仍自带分帧刷新，保持 v0.8.17 停用边界。
- [DungeonsForever 2.2.58](https://www.curseforge.com/wow/addons/dungeonsforever/files/10255522) 与 2.2.55 的 9 个文件差异按原包核对，保留本机支持页面和语言配置。[扫描和掉落核对](../../addon_fix/forerver/DungeonsForever/notes.md)。[RareScanner 1.60.1.21](https://www.curseforge.com/wow/addons/rarescanner/files/10243238) 修改了英文文本，沿用图书过滤和刷新入口。!Pig 11.423 银行标签、JTCM 1.0.25 两项修复均匹配现有归档。
- 大脚 1.60.1.4 官方清单与收编 commit 和整包 MD5 一致。ls_Toasts、Forever 3D Portraits、PetXPBarPlus 的发布标签所指提交和 Better Vendor UI、Raynna、PRR、Lueur 的正式包 SHA-256 均匹配。Clean Icons 仍为包含 Forever 1.60.1 图标的锁定版本，资产指纹一致，保留本机图标效果。

## 2026-12-14 弹窗布局与独立插件更新

- [ls_Toasts 120107.01](https://github.com/ls-/ls_Toasts/releases/tag/120107.01) 的 ZIP SHA-256 为 `04cac1db17514d4d04af3782916d75769779978e2496ac15d11baadffdc32ca2`。布局复制、删除、改名回调移至 defaults.lua，两个默认锚点入口都使用一位小数。内嵌的 LibEditMode 20 仍使用独立命名空间。核对 [本服 1.60.1.71346 的编辑模式](https://github.com/Gethe/wow-ui-source/tree/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_EditMode) 中的 EditModeSystemMixin、GetMagneticFrameInfos 和 GetPreviewLineAnchors。
- 本版没有吸收表中的 LS 适配。保留内嵌媒体路径、宿主配置和迁移、动画与队列优化、拾取合并、金币设置及背包提示。本服继续复用宿主 Ace3 和 SharedMedia。上游包的 Ace 配置控件扩展及 WAV 注册变更不影响现用字体接口。
- [DBM 经典旧世团本 r844](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10291826) 的 DBM-Raids-Vanilla 与 r842 相比仅更新 TOC 和变更记录。已核对 DBM-Core 依赖及客户端接口，按[发布指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)仅更新已安装模块。Clean Icons 的版本和发布包 SHA-256 与锁定记录一致。
- 大脚 1.60.1.4、3D 头像、Better Vendor UI、PetXPBarPlus、Raynna、PRR 和 Lueur 的正式版本与表中基线一致。保留角色银行首次开通前的背包保护。
- [JTCM 1.0.26](https://www.curseforge.com/wow/addons/jtcm/files/10271109) 的 ZIP SHA-256 为 `133f8e571e74fad6f3179e0999503b60b0cbf10e73c0a453cec79faf1ac70766`。RuntimeWidgets 新建的 dualAuraMiniBar 与进度条共用显隐父框，保留角色独立开关和布局编辑可见性。RuntimeCore 仍会开启原生冷却管理器，保留首次默认关闭与停用恢复。GatherLite 8.5.4 复用追踪菜单和专业等级修复。
- [OpenMap v0.8.19](../../addon_fix/forerver/OpenMap/notes.md) 保留中文搜索及缩放，分帧刷新已由上游连续三版提供。[DungeonsForever 2.2.63](../../addon_fix/forerver/DungeonsForever/notes.md) 已核对三种语言的掉落来源和共享缓存。DialogueUI 1.0.7 d 的发布文件与本机一致，官方 TOC 内仍写 1.0.7 c。

## 2026-12-14 大脚无限服 1.60.1.5

- [官方发布包](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.5) 声明接口 16001，两个分段、合并包和 files.json 均通过 manifest 大小与 MD5 核对。合并包 SHA-256 为 `cc877aa23cd455db1885a5b2a882cd39900f9d88576f630f26c26aa250b4891d`。
- 逐个核对 113 个收编输入。聊天、频道和战报入口未变，保留 BF-01 至 BF-03。两个 Ace3 文件仅移除了调用前的接口存在性检查，BF-04 继续在 AceDB 和 AceGUI 的 Heading 中分别检查 GetCurrentRegionName 和 issecretvalue。原始文件指纹已更新，宿主配置与加载入口沿用现有适配。

## 2026-12-15 插件更新与补丁复查

- [DBM-Core 12.1.30](https://github.com/DeadlyBossMods/DeadlyBossMods/releases/tag/12.1.30) 更新复合单位标识过滤和设置界面。按[发布包与文件指纹](../../skills/wow-tools/scripts/dbm-core-release.json)核对 12.1.29 到 12.1.30 的 23 个差异文件，保留本机其他文件。DBM-Dungeons r275、经典团本 r844、Questie 12.20.0、QuestEcho 5.3.1、ls_Toasts、3D 头像、Better Vendor UI、PetXPBarPlus 和 Clean Icons 已核对正式版本及适用客户端。
- [JTCM 1.0.27](https://www.curseforge.com/wow/addons/jtcm/files/10313074) 的 ZIP SHA-256 为 `ef30b07676197aa9d78413f3200f55e79b3c983664c08340733ac0332549e5ee`。RuntimeLayout、RuntimeWidgets 仍直接以 UIParent 创建显示框，RuntimeCore 仍可能打开原生冷却管理器。保留角色级仅战斗显示、编辑可见、首次默认关闭和停用时恢复原状态。
- [Accountant Classic v2.32.00](https://www.curseforge.com/wow/addons/accountant-classic/files/10321461) 的 ZIP SHA-256 为 `bfdfef7136b3a84f95e49004bda1e9865cfa6add0f742a25218da6fc9ff5a488`。OnEnable 仍挂接 CursorHasItem，继续移除该钩子和回调，保留 RepairAllItems、修理模式判断及新增 Analysis 文件的加载顺序。
- QuestieDB 1.1.15 Forever 与官方包逐个文件一致。大脚 1.60.1.5 官方清单、PRR、Raynna、Lueur、GatherLite 8.5.4、RareScanner 1.60.1.22、OpenMap v0.8.19 和作者发布的 DungeonsForever 2.2.65 均已复核。

## 2026-12-16 聊天和插件更新

- [大脚 1.60.1.6](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.6) 两个分卷和整包通过官方 MD5 及大小校验，整包 SHA-256 为 `ba0f124862f1afd84f5a270f5fc5a96c5731f826581eb2db92d6b8ee86cf18db`。核对聊天、频道过滤、素材和库的 113 个输入。BF-01、BF-02、BF-04 仍需宿主接入。
- BF-03 部分由本版吸收。上游 `frame.xml` 已移除战报 OnUpdate，`statReport.lua` 的 displayReport 在点击时经 GetActiveChatBox 取编辑框。采用新版限制检查、频道切换和回复频道恢复逻辑，保留聊天过滤及本服战报适配。表情使用原生光标插入，移除旧的草稿重写钩子。
- 无限服继续使用 C_SpecializationInfo。独立插件 [DungeonsForever 2.2.68](https://www.curseforge.com/wow/addons/dungeonsforever/files/10350692) 保留新版按需计算评分、换装失效和配方收藏兼容，按本服加载顺序适配后台扫描、掉落核查和单件装备比较。
- [QuestEcho 普通话 2026.12.12](https://github.com/LeySure/QuestEcho-Forever/releases/tag/zhcn-20261212) 官方两分卷的 25,212 条路径、大小和 CRC 与本服安装清单一致，保留已有归一化音频。

## 2026-12-18 大脚聊天

- [官方整合包 1.60.1.7](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.7) 已核对版本、提交、大小和 MD5，整包 SHA-256 为 `0e7eb71e89d5bc51eda54375c098a972bbd23220e5a05856c43535dd327d2846`。设置、图标、攻略和战报文件的 Lua 5.1 编译结果除调试信息外均未变。上游 embeds.xml 增加的 TaintLess 属于整包全局修正，收编的聊天与 Ace3 不依赖它，沿用宿主加载清单。
- 上游 `core.lua` 的 `ApplyWorldChannelMute` 限定主聊天窗口，战斗或聊天受限时延后同步。按钮根据原生订阅状态切换，设置页和自动加入共用同一入口。限制解除后重试加入，保留宿主频道设置及原有重试次数。
- BF-01 至 BF-04 仍需宿主适配。上游未接入 wowDetectorDB、统一设置、宿主频道过滤、战报检查或本服 Ace3 加载清单。
- [!Pig 11.426](https://www.curseforge.com/wow/addons/pig/files/10378967) 保留银行装等适配。独立 [DungeonsForever 2.2.69](https://www.curseforge.com/wow/addons/dungeonsforever/files/10388836) 和 GatherLite 8.5.5 按本机客户端核对并恢复修复。DBM 团本 r845 和 TinyTooltip 1.1.3 已安装。

## 2026-12-20 独立插件

- [!Pig 11.432](https://www.curseforge.com/wow/addons/pig/files/10468670)（SHA-256 `feb0825544f6a79e1690b322e4176864d5c8e41eb9e120dd279320f0bcbf010c`）支持 16001。11.428 至 11.432 的 General/Interaction.lua 均通过 PIGA.Interaction 访问绑定、删除确认设置，自 11.428 停止补齐角色 Farm 表。保留银行装等和装备绑定标记。
- [DungeonsForever 2.2.74](https://www.curseforge.com/wow/addons/dungeonsforever/files/10468836)（SHA-256 `a4c337e4750d065fc2b389d3372f25a5121fb3e956507a5027d7e73f368bb745`）保留传承冷却提醒、专业列表和地图驱动的上游变化。继续适配巡检间隔、比较评分、掉落核查与本机渠道版支持页。2.2.73 和 2.2.74 三种语言的索尼娅与翁布里诺斯新增物品未改变首领顺序，未核实的来源仍进入待核实列表。
- [Accountant Classic v2.33.01](https://www.curseforge.com/wow/addons/accountant-classic/files/10442770)（SHA-256 `1d8953ce4e61a5ca4cbd71e73690f8e5d06d2cae4f70e6b2c41946068a91b6ac`）的 Core.lua 继续注册 CursorHasItem 钩子，沿用移除该钩子的适配，保留 RepairAllItems。
- 逐文件核对 [JTCM_A261219v3.zip](https://www.curseforge.com/wow/addons/jtcm/files/10438647)（TOC 1.0.30）、[DialogueUI 1.0.7 d](https://www.curseforge.com/wow/addons/dialogueui/files/9666149)（TOC 1.0.7 c）和 [Plater v664](https://www.curseforge.com/wow/addons/plater-nameplates/files/9628184)（Forever 后缀）。[发布包与文件指纹](../../addon_fix/forerver/mapping.json)保留 JTCM 战斗显示、冷却管理器恢复和 Plater 首次刷新分帧的原包适配。

## 2026-12-21 独立插件

- [JTCM_A261221.zip](https://www.curseforge.com/wow/addons/jtcm/files/10481352)（SHA-256 `6e4e91f699dd2a4a8bcb8b019d346590b19d4bd58af765e05636801859f4d317`）的 TOC 为 1.1.0。CreateFormLayoutPool 为不同形态建立容器，图标、进度条和侧栏沿用各自的父框架。为形态容器接入战斗显示开关，保留布局编辑、连击点和资源条显示。RuntimeCore 仍会开启原生冷却管理器，保留角色级开关恢复适配。
- [DungeonsForever 2.2.75](https://www.curseforge.com/wow/addons/dungeonsforever/files/10483456) 的 MapWindow 更新当前地图和跟随逻辑，ZoneHint 补充传承技能就绪角色名。沿用地图主窗 1 秒、迷你窗 2 秒的定期同步，保留逐帧跟随、背包和任务事件的合并刷新以及掉落核查。
- 本机 !Pig 11.434 的交互设置仍由 PIGA.Interaction 读取，继续停用 Farm 默认值补丁。银行物品标签修复仍适用。[RareScanner 1.60.1.25](https://www.curseforge.com/wow/addons/rarescanner/files/10476871)（SHA-256 `5005eb210f3734ba8f1ca286388a2578e4ebb9ab90edf1f6ff9de8fdecbc8b9e`）与更新后的本机源码一致，恢复图书过滤和战斗地图标记。[EasyFrames v1.5.0](https://www.curseforge.com/wow/addons/easy-frames/files/10479654)（SHA-256 `507d2a71cb9c2a6675a4e3ca93829005c88cc0e0d32917d6f3497994b7566850`）与本机一致。

### 2026-12-22 大脚聊天 1.60.1.8

- BF-02 部分由上游吸收。BigFootChat/ChannelFilter.lua 和 frame.xml 已内置公共频道按钮，宿主继续使用原配置和过滤器，避免重复注册。core.lua 采用按频道名同步世界频道各分线的逻辑，沿用宿主配置和战斗限制。
- BF-04 采用新版 AceConfig 的 sorting 支持。BF-01、BF-03 的命名空间、加载开关、聊天保护和战报处理仍由宿主提供。

### 2026-12-23 QuestEcho 5.3.4

- [作者正式包](https://github.com/LeySure/QuestEcho-Forever/releases/tag/5.3.4) 支持 38002 和 16001，SHA-256 为 `88c07b20c208d31fba6be92f65456737a7897acd8ed01e87e6f1dce49f235f6c`。Core.lua 的 OnQuestDetail 仍会在打开任务时朗读，OptionsUI.lua 缺少接取时机选项。恢复接取后朗读、队列去重和关窗续播，沿用账号设置。QEFont.lua 与 5.3.1 的修复证据相符，继续停用旧文字补丁。
- 安装器已更新普通话包至 12 月 18 日。29,638 条音频逐项匹配既有处理报告，保留时长表和字幕修正。
- [RareScanner 1.60.1.26](https://www.curseforge.com/wow/addons/rarescanner/files/10534460) 文件与发布包一致，SHA-256 为 `a1448b3edbf88d53e4a1aa7564f51dd1f2c7854b7e4cbe781c2da97085f9d5ec`。恢复图书过滤和战斗地图标记。
- [DungeonsForever 2.2.78](https://github.com/ayuanbro/DungeonsForever/commit/9e199debb4ccf3dfc917a16d43f35be90231ce4e) 从 9137ae2d23f61b4fa21c1698839a3063c1314480 增量同步。保留本机支持页与语言差异、巡检限频、评分提示和掉落核查。
- PR-20 和 RB-11 按 1.60.1.71619 重建。ItemSparse、ItemEffect、SpellEffect 有变，配方和 596 种材料的关系未变。DungeonsForeverProf 2.0.4 与 Efficient Games 的最新实测仍为 71542，按早期版本标记，948 件物品和 1,875 条商人关联保留。

### 2026-12-23 大脚聊天 [1.60.1.10](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.10)

- 核对官方整包 MD5、SHA-256 及 115 个收编输入，原始指纹见 [SOURCE.json](wow_tools/bigfoot_channel/SOURCE.json)。BF-01 保留宿主命名空间、设置与加载开关。BF-04 的 Ace3 文件未变。
- BF-02 上游将按钮移至 ChannelFilter.xml，core.lua 将无限服排除在订阅切换之外。宿主保留按钮、过滤设置和入频重试，仅对主窗口可读的世界频道消息及分线执行过滤，避免调用 SetChannelEnabled。客户端限制读取消息时无法保证过滤生效。
- BF-03 部分由 1.60.1.10 吸收。statReport.lua 按 C_Traits 天赋组投入与队伍职责读取属性，单项接口缺失时跳过。chatframe.lua 在 Shift 加左键时从草稿末尾追加，保留宿主受限检查、插入失败预览和独立配置。

### 2026-12-23 无限服实测补录

- PR-20 和 RB-11 按 Efficient Games 71091、71139、71427、71542、71619 的补录重建，44 个文件逐个核对 Git blob。1,875 条配方商人关联无新增、删除或区域变更，3 条取得当前版本证据，72 条补充早期实测。DungeonsForeverProf 仍为 71542。
- 434 条配方、194 位训练师的关联、阵营、已审查门槛和 596 种材料未变。QuestieDB、LibProfessionDB、NorgannonDB、ClassicDB 整库及 71619 客户端表未变，保留历史核查和玩家修正。

### 2026-12-24 无限服独立插件和配方数据

- [!Pig 11.435](https://www.curseforge.com/wow/addons/pig/files/10572713) 核对渠道标记之外的所有文件。银行物品标签沿用原补丁，配置默认值变化与 Interaction 初始化无关，继续停用旧 Farm 补丁。
- [DungeonsForever 2.2.79](https://www.curseforge.com/wow/addons/dungeonsforever/files/10574199) 的 SHA-256 为 `0436db8d9c64c4c61cd17d3fde7162629b64e4216709bcf48043e913b4e883bb`。本机保留渠道标记、支持页和语言差异。适配新的单件比较基准和评分提示，沿用扫描限频和三语掉落核查。
- [BGNext v0.8.43](https://github.com/pitcn/bgnext/releases/tag/v0.8.43) 的 X-BGNext-Version 与正式包一致，Version 2.4.2 对应 BGLite 基线。四个荔枝组队模块与[作者源码 1.2.4](https://github.com/Follen/LycheeGroupForever/tree/e92d9cbc51e4dc5eb488e79fbb06e0022dc47f24/addon) 一致，仅两份库文件有文本编码或换行差异。两项目均保留独立安装。
- [DBM 团本 r847](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10562040) 的运行文件和 [Whisper Messenger v2.2.5](https://www.curseforge.com/wow/addons/whisper-messenger/files/10563120) 均匹配发布包。
- PR-20 和 RB-11 核对 [Efficient Games 44 份输入](https://github.com/JIVESCORP/eg-link-output-wowf/tree/ced12408f51b219f3a26536b97b88e49bf97fe59/data/wowf)，22 条配方商人关联补充 71619 实测，其中 21 条原有早期实测，1 条原有 DungeonsForeverProf 参考。948 件物品、1,875 条关联、194 位训练师和 596 种材料未变，原有职业、阵营和手工修正保留。

### 2026-12-25 无限服世界频道分线和独立插件

- BF-02 在 `core.lua` 和 `ChannelFilter.lua` 共用简繁体分线识别。按 `CHAT_MSG_CHANNEL` 第九个参数和第四个参数识别「大脚世界频道 10」及「5. 大脚世界频道 10」，兼容无空格编号。静音仍限主聊天窗可读消息，保留 1.60.1.10 的订阅保护。
- [BGNext 0.8.44](https://github.com/pitcn/bgnext/releases/tag/v0.8.44) 发布包 SHA-256 为 `3c27f9c61b9d399fb8574f8e8e85202f76a50897961e019a37eb1e7204351cbc`，核对 X-BGNext-Version、16001 和原有 BiaoGe 存档声明。
- [DungeonsForever 2.2.82](https://www.curseforge.com/wow/addons/dungeonsforever/files/10587975) 发布包 SHA-256 为 `bec407ffaef5f116ff8d4c2e93898248ef332c079dc5d35748d3361f64408912`。Core.lua 和 BisUI.lua 沿用扫描间隔和单件参照适配。保留本地支持页、语言差异与三语掉落核查，专业库两份数据指纹未变。
- [RareScanner 1.60.1.27](https://www.curseforge.com/wow/addons/rarescanner/files/10586951) 发布包 SHA-256 为 `dfbda53853378fd2d27ec14dda81e3a92352af53865dfa1b513a5db6da8c4591`。新版已移除 RSGeneralOptions.lua，将隐藏图书选项接入 RSScannerOptions.lua，沿用地图过滤配置、三语文本和双地图刷新，保留战斗地图适配。

## 2026-12-25 无限服采集助手

- [GatherLite 8.5.6](https://www.curseforge.com/wow/addons/gatherlite/files/10596018) 支持 1.60.1，SHA-256 为 `0f18c887e6c6695ae9a991f1067653c9e5ea6afd4f9ef7b6fb38a90ff62d3123`。已装的 217 个文件匹配正式包，地图追踪菜单和专业等级提示仍匹配原始基线，沿用两项修复。

## 2026-12-26 商人增强与任务插件

- [Better Vendor UI 1.3.5](https://www.curseforge.com/wow/addons/better-vendor-ui/files/10602593) 发布包 SHA-256 为 `07f37ced48eb13caf97940d9f130eae4fd56409d44fdf8b06a0c67de7f79f155`。保留 BV-01 的命名空间、开关和账号存档，BV-02 的已学配方与品质标记，BV-03 的中文界面。上游仍使用独立 TOC 和保存变量，未实现宿主配方标记或中文设置。采用上游的商人交互检查、售卖确认与重试、数量框互斥、购买时保持筛选位置和战斗时释放 Ctrl+F。Leatrix Plus 不再允许插件写入排除名单，保留旧存档并显示风险提示。
- [Questie 12.22.1](https://www.curseforge.com/wow/addons/questie/files/10610807) 发布包 SHA-256 为 `39cc27a25234050e6cf196ab305e78b7b79e7b2940e740aeee55ec74d032d970`。Questie 和 QuestieTrace 共 576 个文件与作者 GitHub 组合包一致。节日任务与聊天链接有改动，现有补丁的目标文件未变。
- [QuestEcho 5.3.6](https://www.curseforge.com/wow/addons/questecho/files/10597653) 发布包 SHA-256 为 `1fcdbf1df054d8aadbec96a7cb7753bd61da12970c518ff5cea434f532f67eba`。保留新版本的语音变体选择和本地清单，重新适配接取任务时朗读。QEFont.lua 仍与停用选项文字修复的证据一致，未切换独立语音包。
- [DungeonsForever 2.2.83](https://www.curseforge.com/wow/addons/dungeonsforever/files/10598253) 发布包 SHA-256 为 `64e777e78f2de06267260b00715f9050ede815e42215d59300656364adcdc2db`。保留上游 bisScoreCurSpec 筛选和专精名称，同时沿用单件装备对比和异步提示刷新，保留支持页、三语掉落核查及扫描间隔修复。
- RB-11 使用 [QuestieDB 1.1.19 Forever](https://github.com/Questie/QuestieDB/releases/tag/v1.1.19) 更新实体、关系和坐标。安装文件与 68 个包内文件逐项一致。PR-20 与 RB-11 复核 [Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf/tree/d342e7acbd9e20495b244eaaf2feb331f4a72f53/data/wowf) 全部 44 份输入，71091、71427、71619 六份文件更新，训练师关系未变。71619 新增两位商人的观测，配方仍为 948 件物品的 1,875 条商人关联，保留 194 位训练师、596 种材料及已有人工修正。

## 2026-12-27 地图、专业窗口与副本手册

- [Lueur 2.3.0](https://www.curseforge.com/wow/addons/lueur/files/10632347) 的 TOC 包含 16001。加入鱼塘光效、浮标标记、相关媒体及设置迁移。原包仍声明独立账号与角色存档，Menu.lua 注册独立设置页，CVars.lua 仍设置 SoftTargetInteract。保留 LU-01 的宿主入口、加载开关、媒体路径和配置，保留 LU-02 的原生交互键控制和钓鱼距离兼容。
- [DungeonsForever 2.2.86](https://www.curseforge.com/wow/addons/dungeonsforever/files/10634451) 发布包 SHA-256 为 `0acd6c3351be4eb7d8918c130e788e2951169d4acf9e89d9a3662247676d4d11`。保留上游颜色处理和任务筛选，适配装备评分、三语掉落分组和扫描间隔。RareScanner 1.60.1.28 沿用藏书过滤和战斗地图分层。OpenMap v0.8.19.2 同步修正两条淡入路径。!Pig 11.435 在脱战后初始化专业窗口拖动。
- PR-20、RB-11 核对 [Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf/tree/7ae4f66e7c4d73f371a40a4108e64f7e21739cb1/data/wowf) 全部 44 个文件。71091、71139、71427、71619 的训练师与商人记录共 8 份变化，新增的 11406 是职业训练师，专业关系与 596 种材料不变。DungeonsForeverProf 2.0.4 的 Meta.lua 已标注 71619，Sources.lua 未变。1,422 条商人关联补齐本版本专业库依据，948 件物品的 1,875 条关联及地区未变。

## 2026-12-28 大脚聊天与独立插件

- [大脚 1.60.1.11](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.11) 的 core.lua、frame.xml 和 ChannelFilter 更新了静音模板与限制事件。BF-01、BF-02 保留宿主命名空间、配置、快捷条和公共频道过滤。新版缺少的两张按钮材质沿用上版，来源与指纹见 SOURCE.json。BF-04 的共享 Ace3 接入保留。
- BF-03 保留本服职责通报和受限聊天保护。主窗口仅过滤可读的世界频道消息，保留自动加入重试，不写入原生订阅。
- PR-20、RB-11 按 [QuestieDB 1.1.18 Forever](https://github.com/Questie/QuestieDB/releases/tag/v1.1.18) 的 68 份文件重建实体、关系和坐标，核对 [Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf/tree/1b1f86ee0ea517ec9c8110b1dba2870ca3dc7a37/data/wowf) 全部 44 份输入。71091、71139、71427、71619 各更新训练师与商人两份数据。新增 4 条训练师关联，14 条既有商人关联补齐 71619 观测，地区不变。重建 12 项专业的 596 种材料。
- [DungeonsForever 2.3.0](https://www.curseforge.com/wow/addons/dungeonsforever/files/10673119) 发布包 SHA-256 为 `f7680cd90c0f3f1908c383551784656ff74aa1c794623bed68c54f865f47055e`。TipLines 已接受提示参数，沿用原版堆叠价和单件重试，保留装备比较、三语掉落核查与后台扫描间隔。
- [JTCM 1.2.5](https://www.curseforge.com/wow/addons/jtcm/files/10669837) 保留战斗显示、区域测试开关与冷却查看器适配。[Questie 12.23.0](https://www.curseforge.com/wow/addons/questie/files/10672398) 和 QuestieTrace 1.17.0 保留任务图标、地图、专业及追踪适配。指纹见 addon_fix/forerver/mapping.json。
- Plater v664 Forever 跳过无效单位和缺失的姓名板框体。TinyTooltip 1.1.5 在 INSPECT_READY 核对目标 GUID 和可检查状态，去除受限的距离查询。

## 2026-12-30 大脚聊天与插件适配

- [大脚 1.60.1.12](https://gitee.com/bigfoot-wow/forever/releases/tag/1.60.1.12) 核对整包 MD5、SHA-256 和 113 份上游文件。BigFootChat 代码、过滤和 Ace3 未变。沿用 BF-01 至 BF-04 的宿主配置、频道管理、受限聊天与属性通报适配，两张按钮材质仍使用 SOURCE.json 标注的旧包文件。
- [QuestEcho 5.3.7](https://www.curseforge.com/wow/addons/questecho/files/10737181) 发布包 SHA-256 为 `39449d6c0652a815f5007640b84f06ccad3b49b92938f3e113bd06979d83a648`。Core.lua 与 OptionsUI.lua 保留成功接取时朗读和任务窗口朗读的切换。QEFont.lua 的选项文字修复继续停用。
- [Accountant_Classic 2.34.00](https://www.curseforge.com/wow/addons/accountant-classic/files/10713368) 发布包 SHA-256 为 `55074efee1366937a662ef592c8a2ec4b4d4a17ba2105b1412893ced29479c2f`。保留光标修理钩子适配。[RareScanner 1.60.1.29](https://www.curseforge.com/wow/addons/rarescanner/files/10698670) 发布包 SHA-256 为 `3a821ff0cda7afae91662009b17ac3c5a7f0c89499f29fb509af470c384613b5`。沿用新增的副本扫描设置，保留三语藏书过滤与战斗地图分层。
- [DungeonsForever 2.3.9 作者提交](https://github.com/ayuanbro/DungeonsForever/tree/6d6547a5587adffac36c47e5b4dd0ba74fe2f732) 的 TOC 包含 16001，源码包 SHA-256 为 `243a1ff844c9320de652c7e92104e9a3247d64c402d5014204191f19eccae110`。对比 [2.3.7 发行包](https://www.curseforge.com/wow/addons/dungeonsforever/files/10723647) 更新 11 个文件。保留本地 Bindings.xml 和支持页安装范围。上游接管评分重试和框体状态管理，补丁补足单件反向比较、链接检查、原生顺序刷新和后台扫描间隔。复核三语掉落分组。
- PR-20、RB-11 使用 [QuestieDB 1.1.19 Forever](https://github.com/Questie/QuestieDB/releases/tag/v1.1.19) 的 70 个文件重建实体、关系及坐标。逐个核对 [Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf/tree/317277ba6363a43dc1262854d7a3598a868e70a8/data/wowf) 的 44 份输入，71091、71139、71427、71619 的训练师和商人文件有更新。新增 49 条配方与训练师关联，95 条原有商人关联补齐当期观测，地区未变。重建 12 个专业的 596 种材料。

## 2026-12-31 无限服副本手册和独立插件

- [DungeonsForever 2.3.11](https://www.curseforge.com/wow/addons/dungeonsforever/files/10749703) 作者 TOC 与发行版一致，支持 16001。SHA-256 为 `3859fb8ff75f8840578644d039ca9cf20edeed7d0168e54c75e30d4190da9b4c`。保留新版装备目录、进度、预设和职业战斗界面。Core.lua 仍每 5 秒检查手柄，按原适配改为 10 秒。BisUI.lua 的职业参数不变，继续在单件比较时传入悬停装备。三语掉落分组、提示框及专业数据指纹未变。
- [DialogueUI 1.0.7 f](https://www.curseforge.com/wow/addons/dialogueui/files/10739666) 已安装文件与原包一致，按发行文件 10739666 更新映射指纹。SHA-256 为 `32f4f7a73a9743dd86165fe3e5027bf4211796446069d61716844cb593aa40f3`。Accountant Classic 已回到 2.33.01，重新核对并更新至 [2.34.00](https://www.curseforge.com/wow/addons/accountant-classic/files/10713368)，继续移除光标修理检查钩子。
