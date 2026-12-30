# 时光服第三方插件维护表

本表为时光服插件来源、版本、适配及更新日期的维护入口。更新日期使用 Asia/Hong_Kong 的本仓库最后一次插件源码或适配修改日期。列表与维护表的排版、元数据整理沿用原日期。大脚组件未提供独立版本号，列表标注采用的官方整合包版本。所有路径相对 `wow_tools/`。

修改表内版本或日期后运行 `skills/wow-tools/scripts/third_party_catalog.py --write`，生成游戏内目录。统一本地检查验证两者一致。

| 模块 | 插件 | 来源 | 当前版本 | 上游基线 | 上次更新 | 本地适配 | 上次核对依据 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| bigfoot_channel | 大脚聊天 | [大脚官方 classic_titan](https://gitee.com/bigfoot-wow/classic_titan) | 3.80.2.285（整合包） | f50e9ec7b94381f613b7e1c5c1eb97719a15e1b0，整包和原文件指纹见 bigfoot_channel/SOURCE.json | 2026-12-30 | BF-01、BF-02、BF-03、BF-04 | 主窗口同步大脚世界频道分线，保留宿主公共频道过滤和角色设置，属性通报支持预览和追加 |
| ls_toasts | ls_Toasts | [ls-/ls_Toasts](https://github.com/ls-/ls_Toasts) | 120107.01 | 8ea01517cdb14d62d00ebdde07f2f0bbcc01d19a | 2026-12-14 | LS-01、LS-02、LS-03、LS-04、LS-05、LS-06 | 核对本服编辑模式磁吸和预览线接口，接入 LibEditMode 20 及锚点精度，保留宿主设置和本服拾取适配 |
| forever_faces | Forever 3D Portraits | [sorrow8/forever-3d-portraits](https://github.com/sorrow8/forever-3d-portraits) | 1.0.13 | 50e69889cb16a016e80d9866cf54566f8d467962 | 2026-12-12 | FF-01、FF-02、FF-03、FF-04、FF-05 | 核对本服头像尺寸及模型布局入口，复用已核验的 GetSize 返回值 |
| better_vendor_ui | Better Vendor UI | [Vaniron 官方发布包](https://www.curseforge.com/wow/addons/better-vendor-ui/files/10602593) | 1.3.5 | 上游未公布 Git commit，发布包 SHA256 和文件指纹见 better_vendor_ui/SOURCE.json | 2026-12-26 | BV-01、BV-02、BV-03 | 1.3.5 修正售卖确认、搜索与筛选，保留宿主入口、已学配方和中文设置 |
| pet_xp_bar | PetXPBarPlus | [DustinChecketts 官方发布包](https://github.com/DustinChecketts/PetXPBarPlus/releases/tag/v1.4.0) | 1.4.0 | 76f8e03d3e595039870fd5a28e5bd9233f9f0f32 | 2026-12-04 | PX-01、PX-02、PX-03 | 2026-12-04 核对 1.4.0 正式包和 tag，接入独立拖动定位、悬停经验文字、条形尺寸与等级徽章设置，保留收编配置和原生接口，并添加经验文字字号 |

## 客户端资源包

- **Clean Icons – Mechagnome Edition**。当前版本 `12.1.5.70688-V5-1`，2026-11-29 安装到 `_classic_titan_\Interface\ICONS`。核对时光服客户端 `3.80.2.70522` 和已安装的 33,412 张 TGA 图标。上游发布说明未单列时光服，当前已验证本地安装文件，游戏内图标显示待重启核对。[上游发布包](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/tag/12.1.5.70688-V5-1) · [锁定版本与 SHA-256](../../skills/wow-tools/scripts/clean-icons-release.json) · [安装与更新](../../README.md#第三方图标资源)
- 2026-12-01 增加哑光版转换。沿用该上游包的文件名、尺寸与透明度，对 33,412 张 TGA 压缩高光、降低饱和度并加入细笔触。部署入口沿用时光服客户端身份校验、备份和文件校验。[哑光版安装](../../README.md#第三方图标资源)

## 当前本地适配

- 角色数据现为 wow_tools「信息展示」内置页。内置边框素材经用户确认授权采用 !Pig 11.30 / 11.401，SHA-256 为 `92bfa33d4a513c418aabce644ffa846f085d804a00834430aecce9f1efaf93c4`。

- LS-06 减少拾取通知的同步开销。两服 TOC 加载的 `systems/forever/loot_item.lua` 先查合并目标，再检查物品过滤和可用数据，通过后才取弹窗。`core/toast.lua` 登录后分次预建最多四个可复用弹窗。`core/components/tooltip.lua` 核对完整链接后复用背包格位，格位失效时重新定位，未命中缓存在 `BAG_UPDATE_DELAYED` 清除。继续使用本服的背包范围、原生锚点与装备比较。 120105.08 接入掷骰事件后继续在分配弹窗前完成过滤，普通拾取沿用完整链接合并。

- FF-01 接入时光服独立的命名空间、TOC、统一设置、加载开关、账号配置、LDB/DBIcon 和原生单位头像挂接。使用本服 SetUnit(unit, blend)，等级圆环沿用本服原生处理。部署直接迁移 ForeverFacesDB 并归档独立插件目录。
- FF-02 在“3D头像 → 模型调试”配置模型来源、DisplayID/FileID、动画和 MipMap，保存到 wowDetectorDB.foreverFaces.db.style。手动修改即时应用，战斗中的结构调整在脱战后应用。页面显示模型状态与 ID，低模可填写客户端已有模型 ID。
  2026-11-16 修复提示直接挂接到各输入控件与按钮，布局后刷新原生滚动子区域。数值草稿在刷新时保留，回车、应用和焦点离开保存，Esc 恢复已保存值，重置清理草稿。
- FF-03 目标的目标及焦点的目标通过公开 UnitGUID 确认为本地玩家时，优先绑定 player 标识，其余继续使用原目标链。重新绑定期间保留原生头像，OnModelLoaded 可独立确认就绪，缓存通过 FileID 或清除旧模型后新出现的 DisplayID 确认。模型未显示、或已确认的模型 ID 消失时恢复原生头像并重试；单位就绪预报用于诊断。/ff debug 记录绑定标识、加载信号、模型可见性、透明度和 DisplayID。依据为 1.0.11 的异步加载分支及本服原生基线 7014c309a25338905c41dc3799a93f9719ebb533 的 TargetOfTargetMixin:Update、Unit.UnitGUID、Unit.IsUnitModelReadyForUI、FrameAPICharacterModelBase.SetUnit、GetDisplayInfo 和 SimpleModelAPI.ClearModel、GetModelFileID。
  按本服原生 UnitFrame_Update 与 UnitFramePortrait_Update 核对受保护目标链框体和头像纹理。 登录时在脱战阶段预建隐藏模型和布局，原生目标链保留职业图标重绘期间的 3D 绑定，真实单位和模型变化继续刷新。移除临时抓取命令和抓取记录。
- FF-04 将 3D 头像小地图图标默认设为隐藏。`forever_faces/Core.lua` 首次加载新版时更新既有账号的显隐值并记录迁移，后续按设置页保存的选择显示。`forever_faces/Minimap.lua` 继续通过 LibDBIcon 应用显隐。
- FF-05 `Portraits.lua` 在尺寸、可见性或 GUID 暂不可读时保留同一单位已显示的模型。原生目标与焦点、目标链、小队成员、首领分别按模板共用初始尺寸，尺寸变化后独立读取。按 7014c309a25338905c41dc3799a93f9719ebb533 的 Classic/TargetFrame.xml 和 Shared/PartyFrame.lua 核对各模板及小队框体池。
  原生单位框体在战斗前预建模型和锚点，切换时沿用纹理上次可读的显隐状态，清除旧单位的加载检查和重试。核对本服 Classic/UnitFrame.lua、PartyMemberFrame.lua 和 FrameAPICharacterModelBase.SetUnit(unit, blend)。正常返回 false 时最多短时重试三次，模型加载事件或新模型 ID 确认后显示。
  按 Classic/TargetFrame.lua、UnitDocumentation 和 SimpleFrameAPI 核对目标与焦点事件、原生头像及透明度接口。目标、焦点和目标链预建透明图层，切换事件直接核对当前单位并按需补查对应框体及目标链。脱战后 `/ff debug` 显示当前会话最近一次有目标切换的战斗计数。
- BF-01 保留收编宿主接入。`bigfoot_channel/Bootstrap.lua`、`core.lua`、`frame.xml` 将命名空间、媒体、加载事件及 Ace 设置接入 wow_tools，账号配置为 `wowDetectorDB.bigfootChannel`。插件开关在加载时控制初始化，旧命令进入统一设置。当前安装基线仍需这些接入。
- BF-02 保留频道及原配置接入。`ChannelFilter.lua`、`WorldChannel.lua`、`Copy.lua` 使用宿主设置，部署脚本直接迁移 BigFootChat 与 ChannelFilter 配置并归档独立目录。时光服继续保留其他插件依赖的独立 BigFoot 与 !!!Libs，避免重复接管。依据为 0fc692a、a98c774。
- LS-01 保留宿主隔离。`ls_toasts/Bootstrap.lua`、`Integration.lua` 及 XML 使用独立命名空间、内嵌媒体、宿主 Ace3、SharedMedia、LibEditMode 及统一设置，保存到 `wowDetectorDB.lsToasts.db`，停用时跳过业务初始化。直接迁移旧配置，兼容 `loot_items` 与旧锚点。当前上游基线使用独立插件加载和存储。
- LS-02 保留时光服接口适配。`ls_toasts/Integration.lua` 使用 TitanReforged 身份及本服 `C_Item.GetDetailedItemLevelInfo`，其余客户端 API 按时光服契约核对。依据为 326a5b4。
- LS-03 保留空闲和布局开销调整。`ls_toasts/core` 数字动画按需创建及取消 ticker，仅整数变化时写文本，回收时清理引用。队列追加破坏顺序时才排序，布局与可见性仅在变化时写入。依据为上游引入后的 3905341，更新时逐项核对数字任务、排序和锚点处理链。
- LS-04 修正金币战斗勿扰配置。`ls_toasts/Bootstrap.lua` 在首次读取既有账号配置时将各配置档的 `types.loot_gold.dnd` 设为 false，以 `goldCombatQueueMigrated` 记录已处理，后续设置仍可由用户修改。新配置沿用上游默认关闭勿扰，金币仍按原生 `PLAYER_MONEY` 和 `GetMoney` 的实际余额差记录。用户保存的勿扰开关曾使战斗拾取进入队列并累计至脱战后显示。
- LS-05 物品悬停复用本服背包提示。`core/components/tooltip.lua` 以完整物品链接在普通背包 0–4 定位当前格位，保留随机后缀、附魔和修正字段，通过 `GameTooltip:SetBagItem` 接入背包提示及其他插件挂接。物品不在背包时采用原始链接，锚点与装备比较分别复用本服 ContainerFrameItemButton_CalculateItemTooltipAnchors 和 COMPAREITEMS / alwaysCompareItems 条件。`systems/forever/loot_item.lua` 提供原生 UpdateTooltip 回调，回收弹窗时清除回调。 core/toast.lua 的悬停入口直接调用该回调，并在鼠标移开或弹窗回收时关闭所属提示。容器锚点不可用时沿用弹窗锚点，背包接口未生成内容时使用完整物品链接。按 classic_titan `7014c309a25338905c41dc3799a93f9719ebb533` 的容器与 GameTooltip 源码核对。
- BV-01 保留宿主接入。`better_vendor_ui/Bootstrap.lua` 与四个业务文件隔离命名空间、媒体、初始化及统一设置，配置为 `wowDetectorDB.betterVendorUI.db`。停用时跳过事件与运行控件，部署直接迁移 BetterVendorUIDB 并归档原目录。当前 1.3.5 发布包使用独立插件入口。
- BV-02 保留已学配方标记。`better_vendor_ui/BetterVendorUI.lua` 在完整与品质重绘中刷新图标去色及 136814 绿色勾，跟随学习和物品数据事件合并更新。已学配方标记由收编实现维护，旧独立插件补丁已从 addon_fix 移除。依据为 fd95272。
- BV-03 保留简体中文设置。`BetterVendorUI_Config.lua`、`BetterVendorUI_Options.lua` 及相关反馈统一中文标题、控件、确认、名单和提示，保留格式参数。依据为 12fc998。
- PX-01 保留宿主接入。`pet_xp_bar/Bootstrap.lua`、`PetXPBarPlus.lua`、`Options.lua` 使用 `WoWTools.petXPBar`、统一中文设置、账号 `wowDetectorDB.petXPBar.db` 和加载开关，保留 `/pxp`。停用时跳过运行框体、事件与计时器，部署直接迁移旧配置并归档独立插件。
- PX-02 保留时光服接口适配。`pet_xp_bar/Compat.lua` 使用本服 `GetMaxLevelForLatestExpansion`，经验条按本服 PetFrame、GetPetExperience 及 UNIT_PET_EXPERIENCE 接口加载，等级和经验事件刷新可见性。依据为 c70da89。
- PX-03 在宠物经验设置的「经验条文字」下增加字号，范围 8–24，默认 9。百分比及当前经验／所需经验共用字号。设置即时应用，保存到 `wowDetectorDB.petXPBar.db.xpTextFontSize`。1.4.0 原版在 `PetXPBarPlus.lua` 固定写入 9，`Options.lua` 提供等级字号及百分比精度控件。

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

## 2026-11-27 正式版更新核对

- Better Vendor UI 1.3.4（9833185）的商人事件增加搜索焦点、覆盖绑定及筛选显示，一并接入 1.3.3 的窗口缩放。上游 TOC 使用独立保存表，商人重绘仍无本地已学配方标记和简体中文设置，保留 BV-01 至 BV-03。两服沿用各自的商人和绑定接口，在关窗时清理焦点、筛选和覆盖绑定。

## 2026-11-30 正式版更新核对

- ls_Toasts 120105.08 使用上游提交 `c1a0ec40e75790815a318e0ab2a1ff3be1b9cd4d`，发布包 SHA-256 为 `a82c792cd7b5cd393ce088230e4328747fd96745995c14bc5e056c5d8a249ea9`。两服原生 LootDocumentation 均声明 LOOT_ITEM_ROLL_WON 的物品链接、数量、掷骰类型和点数，按各服现有拾取入口接入。保留宿主设置、金币勿扰迁移、背包悬停及拾取性能适配。发布包的 LibSharedMedia 差异为注释，沿用宿主库。

## 2026-12-01 时光服大脚整合包和 PIG 核对

- 时光服本机保留的大脚组件由 `3.80.2.275` / `3.80.2.275-fix` 对照升级到 `3.80.2.276`。已核对官方 manifest、两份增量和完整发布包指纹。更新 BigFoot 版本记录、`!!!Libs` 的 LibActionButton-1.0（154）和 LibButtonGlow-1.0（8）、HunterAssist、BGLite 2.4.4 的图标映射，以及 SpellActivationOverlay 2.8.9。保留后者原有的自定义事件诊断，新增其 TOC 声明的 `components/auracontainer.lua`，此文件在两份旧发布包中均不存在。AtlasLootMY 使用独立较新版本，MeetingHorn 已是 4.2.7 的独立版，沿用各自来源。其余保留组件与发布包业务源码一致，更新清单仅写入核对过的文件。[发布包](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.276) · [文件清单及指纹](../../skills/wow-tools/scripts/bigfoot-titan-release.json) · [部署脚本](../../skills/wow-tools/scripts/sync-bigfoot-titan.ps1)
- 大脚 `MBB.lua` 停止扫描、收纳及重新挂接其他小地图按钮，原图标左键打开大脚设置，右键保留原菜单。PIG 11.409 在时光服调用旧拾取接口，只有新版拾取事件分支才读取 `EncounterLootDropRollState`。修正后正常登录入口可继续初始化已启用的背包整合与地图收纳，PIG 将 `LibDBIcon10_MBB` 留在小地图上。[时光服补丁映射](../../addon_fix/titan/mapping.json)
- Clean Icons 官方最新仍为 `12.1.5.70688-V5-1`，发布资产 SHA-256 与锁定版本一致，两服沿用已核对的客户端资源。[资源版本](../../skills/wow-tools/scripts/clean-icons-release.json)

## 2026-12-01 当前版本补丁清理

- 两服以前的 PIG 全角色物品和制皮冷却补丁已在 `2bbb34b` 退出映射，角色数据已迁到 wow_tools「信息展示」。本次从各服删除 9 个遗留补丁变体，采用 11.409 的各服其他 PIG 修复继续适用。
- ls_Toasts 120105.08 的英文和简繁中文逐文件与官方 ZIP 核对，除 BOM 外一致。`Bootstrap.lua` 的来源 commit 与正式 tag 对齐。背包悬停及拾取性能改动仍由本仓库维护。
- Forever 3D Portraits v1.0.11 继续使用上游模型加载和显示处理。两个客户端已停用的离屏快照入口由 `Style.lua` 清除旧字段，其余模型调试参数继续使用。官方发布包不包含本地模型调试页。
- Accountant Classic v2.12.32 的原始 `Core/Core.lua` 仍挂接 CursorHasItem。Questie 12.16.0 的原版 `EventHandler.lua` 仍在技能事件刷新。PIG 11.409 和大脚 3.80.2.276 的拾取接口及小地图收纳按现有补丁继续维护。
- 大脚聊天仍需宿主配置、频道和聊天 API 接入。Better Vendor UI 1.3.4 的上游发布包仍无已学配方标记和简体中文设置。PetXPBarPlus 1.3.1 的官方包仍使用独立插件设置和通用客户端判断，保留本服接口适配。Clean Icons 官方版本与 SHA-256 均和锁定值一致。

## 2026-12-02 Questie 小地图标记

- 已安装的独立版 Questie 12.16.0 在「启用小地图标记」下新增「只显示任务标记」，由现有 QuestieConfig 配置保存。勾选时小地图保留任务接取、目标及交付标记，并隐藏城镇功能及手动标记。沿用各自的 TOC 和上游版本，文件基线见[补丁清单](../../addon_fix/titan/Questie/minimap-quest-icons-only/12.16.0/manifest.json)。

## 2026-12-04 正式版更新核对

- PetXPBarPlus 1.4.0 的发布包 SHA-256 为 `0bb348cf83a513da588e788710cad6cff1aa2b24e1f0184d84ca62db5b140182`。核对原版 TOC、Compat.lua、宠物 XP 事件和选项注册。官方 TOC 仍使用独立入口和 PetXPBarPlusDB，保留 PX-01 的宿主加载、统一中文设置、账号配置与旧配置迁移。沿用 PX-02 的本服等级上限、受限值检查及宠物经验接口。原版的 UIParent 定位已接入，既有 PetFrame 相对位置在原生框体显示后转换，并保留既有颜色、锁定和经验文字模式。
- Clean Icons 官方最新包仍为 `12.1.5.70688-V5-1`，GitHub 发布文件 SHA-256 与锁定值一致。沿用本服已核对的安装范围。
- Questie 12.18.0 保留职业面板关闭刷新及小地图「只显示任务标记」补丁。PIG 11.412 已在 RollFrame.lua 保护缺失的新版枚举，旧拾取补丁从 11.412 起停止，继续应用大脚小地图按钮排除。[补丁映射](../../addon_fix/titan/mapping.json)

## 2026-12-08 正式版与补丁核对

- Forever 3D Portraits 1.0.13 官方 ZIP 的 SHA-256 为 8932a54117c69e28e3c54501a13a6ab672e088d4c1c73d3b4642f0bd51c357b5。Portraits.lua 吸收窗口头像补载、空模型有限重试、手柄按钮过滤、幻化和试衣间遮挡处理。目标链继续使用本服模型就绪检查、公开 GUID、职业图标挂接和原生头像回退。上游 TOC 仍采用独立入口和配置，保留当前 FF 适配。
- 大脚 1.60.1.3 的聊天和频道过滤文件与 1.60.1.2 的官方清单逐项一致。新版库差异来自 !!!Libs/Ace3，沿用宿主配置入口、客户端接口及旧配置迁移。Clean Icons 12.1.5.70688-V5-1 的官方资产 SHA-256 与锁定值一致。

- 同步 AceConfigRegistry 和五个共用 AceGUI 文件。AceConfigDialog 与 CheckBox 沿用时光服各自的基线及宿主适配。PIG 11.417 的官方 RollFrame 仍有经典拾取分流和枚举保护，已追加原文件哈希，沿用 11.412 的停用边界。

## 2026-12-09 独立插件与资源核对

- PIG 11.419 正式包 10158589 的 SHA-256 为 c98654c86a3bc494cdb2b07db8d009919aebb2b4246923d1d6eee97c143c9887。新版 RollFrame.lua 与 11.417 指纹一致，沿用旧拾取补丁停用边界。MiniBut.lua 的原始指纹继续匹配现有大脚按钮补丁，部署保留其修复结果及本机打包标记。
- QuestieDB 采用 v1.1.12 Wrath 正式包，SHA-256 为 b0c5ac38bd55f3693fe2efb5032f457d2299ab049918f3630890a9673cbdcca6。升级前已将已安装的 1.1.11 文件与官方 Wrath 包逐项核对，新包保持时光服 TOC。Clean Icons 版本及 SHA-256 与锁定值一致，沿用本服资源范围。

## 2026-12-10 正式版与补丁复核

- 大脚时光服 3.80.2.277 的两段发布包分别按官方 MD5 核对，合并 ZIP 的 SHA-256 为 9cfed5a41463b5c43cd204d4dd646e34e5d29407c1f21090ac47d2a46dfc78b9。聊天及频道过滤文件清单与 3.80.2.276 一致。采用宿主 Ace3 同步及已核对的 BigFoot、SpellActivationOverlay 更新；已按独立渠道安装或基线不符的目录沿用各自来源。BGLite 现有副本有独立修改，继续使用现有本机副本。[发布包](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.277)
- AceDB 沿用两服原有设置入口并接入区域判断，Heading 接入上游受限值检查。时光服采用 AceConfigDialog 94 与 CheckBox 28，现有容器接入和 AceDBOptions 的多语言资源保留。
- SpellActivationOverlay 采用 3.1.4 的包内文件，variables/custom.lua 保留自定义事件诊断。整个适配沿用同一补丁，并记录新文件指纹。
- 独立版 Questie 12.19.0 采用 Wrath TOC 与 QuestieDB 1.1.12 契约，技能面板关闭刷新及小地图过滤按原生时光服接口重新适配。独立 PIG 11.420 仍含旧拾取枚举保护，现有大脚小地图按钮修复适用。Clean Icons 官方版本和资产哈希与锁定值一致。

## 2026-12-11 版本和安装核对

- 大脚 3.80.2.277 仍为本服正式版。Questie 12.19.1 的两项现有补丁原始文件指纹继续适用。QuestieDB 1.1.13 Wrath 包的 76 个文件与本机一致，官方发布资产和本服 Clean Icons 锁定指纹一致。


## 2026-12-11 独立插件与资源核对

- 两服安装的 DBM 经典旧世团本模块由 r837 升至 r840。逐个核对两个正式包的差异，两服受影响的 10 个文件均与 r837 对应文件字节一致。r840 包声明支持 38002 与 16001，TOC 保留两服的 DBM-Core 依赖。更新只针对已安装的 DBM-Raids-Vanilla 目录。[官方发布包](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10205406) · [部署指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)

- 大脚 3.80.2.278 的两段 ZIP 及合并包均通过官方大小和 MD5 校验。合并包 SHA-256 为 `a178e6d07fbe29745b16698aebfac70394f6ee26b12ecada995545cfffea4897`。时光服更新大脚核心版本、Questie 12.19.1 坐骑图标路径及 DBM-GUI 缺图的 Otravi 选项。本机 QuestieDB 1.1.13 和夏一可语音包 20 已与本次相关资源一致。拍卖助手本机 TOC 已有正确的本地分类，地图增强与战场助手安装副本各自保留现有加载声明。[大脚发布包](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.278) · [部署指纹](../../skills/wow-tools/scripts/bigfoot-titan-release.json)

## 2026-12-13 独立插件更新与收编版本核对

- [DBM-Core 12.1.28](https://github.com/DeadlyBossMods/DeadlyBossMods/releases/tag/12.1.28) 和 [DBM-Dungeons r274](https://github.com/DeadlyBossMods/DBM-Dungeons/releases/tag/r274) 的发布包分别与 GitHub 的 SHA-256 及 CurseForge 文件 10239585、10155878 的指纹一致。同步已安装模块的差异，随核心更新 DBM-VPVEM 到 d27dbf5。经典旧世团本模块采用 [r841](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10239613)，对照 r840 更新奥妮克希亚、TOC 和日志。[部署指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)
- [Questie 12.20.0](https://www.curseforge.com/wow/addons/questie/files/10255185) 的 QuestieDB 契约仍为 6。新版改动了任务分类查询及默认设置，手动标记的创建、显隐和设置入口仍需「只显示任务标记」补丁。保留技能面板关闭刷新。
- [QuestEcho 5.3.0](https://www.curseforge.com/wow/addons/questecho/files/10247936) 仍在打开任务时朗读正文。重新接入接取时机选项、队列去重和关窗保留，沿用现有 QuestEchoDB。
- [!Pig 11.423](https://www.curseforge.com/wow/addons/pig/files/10248592) 沿用大脚按钮补丁，RollFrame.lua 与 11.420 一致，继续从 11.412 停用拾取兼容补丁。QuestieDB 采用 [1.1.14 Wrath](https://github.com/Questie/QuestieDB/releases/tag/v1.1.14)，核对 38002 与发布包 SHA-256 `dc813c92bf5122e11cb41cb284ccb1d2c8c1da78c174718a21478cd7b9056439`。
- [燃烧远征 r22](https://www.curseforge.com/wow/addons/deadly-boss-mods-tbc/files/9354274) 和 [巫妖王之怒 r354](https://www.curseforge.com/wow/addons/deadly-boss-mods-wotlk/files/9182185) 按原包 r18 和 r351 逐文件比对，保留大脚的中文标题、分类、语言文件范围及本服 38002 加载声明。DBM-GUI 接入新版 VarianceEnabled3，继续移除缺少贴图的 Otravi 选项。
- 大脚 3.80.2.278 的官方清单与收编 commit 和整包 MD5 一致。ls_Toasts、Forever 3D Portraits、PetXPBarPlus 的发布标签所指提交和 Better Vendor UI 的发布包 SHA-256 与表中基线一致。Clean Icons 版本及资产指纹无变化，保留本机图标效果。

## 2026-12-14 弹窗布局与独立插件更新

- [ls_Toasts 120107.01](https://github.com/ls-/ls_Toasts/releases/tag/120107.01) 的 ZIP SHA-256 为 `04cac1db17514d4d04af3782916d75769779978e2496ac15d11baadffdc32ca2`。布局复制、删除、改名回调移至 defaults.lua，两个默认锚点入口都使用一位小数。内嵌的 LibEditMode 20 仍使用独立命名空间。核对 [本服 3.80.2.71312 的编辑模式](https://github.com/Gethe/wow-ui-source/tree/921149ecd55f8bf93e090e93d548772b0ba1783f/Interface/AddOns/Blizzard_EditMode) 中的 EditModeSystemMixin、GetMagneticFrameInfos 和 GetPreviewLineAnchors。
- 本版没有吸收表中的 LS 适配。保留内嵌媒体路径、宿主配置和迁移、动画与队列优化、拾取合并、金币设置及背包提示。本服继续复用宿主 Ace3 和 SharedMedia。上游包的 Ace 配置控件扩展及 WAV 注册变更不影响现用字体接口。
- [DBM 经典旧世团本 r844](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10291826) 的 DBM-Raids-Vanilla 与 r842 相比仅更新 TOC 和变更记录。已核对 DBM-Core 依赖及客户端接口，按[发布指纹](../../skills/wow-tools/scripts/dbm-raids-vanilla-release.json)仅更新已安装模块。Clean Icons 的版本和发布包 SHA-256 与锁定记录一致。
- 大脚 3.80.2.278、3D 头像、Better Vendor UI 和 PetXPBarPlus 的正式版本与表中基线一致。时光服保留 TitanReforged 身份和物品等级接口。

## 2026-12-14 装备比较提示与 TitanBistooltip

- [TitanBistooltip 4.20](https://www.curseforge.com/wow/addons/titanbistooltip/files/10214014) 正式包 SHA-256 为 `d5f54158240e4abe754b3ecedea49175f8a351df112d5a04d2ea22e8732ab2f1`。核心原为 [3.66](https://www.curseforge.com/wow/addons/titanbistooltip/files/9003116)，已装扩展的程序和数据逐文件匹配 3.66、3.99 或 4.20 的上游输入。仅更新已安装的九个目录，保留原保存变量，未新增可选 DropQuery 模块。
- 4.20 的 `hexin/Core.lua` 在开启智能定位后，由两个比较框的 OnShow 各自延迟按屏宽比例选边，未计算实际占宽。`ItemTooltips.lua` 在原生比较入口之后再核对主框和两个比较框的缩放与间距，不改写独立插件设置。

## 2026-12-15 插件更新与补丁复查

- [DBM-Core 12.1.30](https://github.com/DeadlyBossMods/DeadlyBossMods/releases/tag/12.1.30) 更新复合单位标识过滤和设置界面。按[发布包与文件指纹](../../skills/wow-tools/scripts/dbm-core-release.json)核对 12.1.29 到 12.1.30 的 23 个差异文件，保留本机其他文件。DBM-Dungeons r275、经典团本 r844、Questie 12.20.0、QuestEcho 5.3.1、ls_Toasts、3D 头像、Better Vendor UI、PetXPBarPlus 和 Clean Icons 已核对正式版本及适用客户端。
- [大脚 3.80.2.279](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.279) 两段压缩包和合并包通过大小及 MD5 核对，SHA-256 为 `627af47c6c8826943d817031849e355f903a3ad92a13b8dd1d79e445cdfaf568`。与 .278 的 114 个收编输入逐一比对，BF-01 至 BF-04 均未被上游吸收。保留宿主配置、受限值检查、频道入口、战报编辑框和现有 Ace3。沿用 SpellActivationOverlay 事件诊断及 DBM 计时条材质修正。
- [大脚独立组件](../../skills/wow-tools/scripts/bigfoot-titan-release.json) 采用本服 DBM-FlightTimers r4、MailMod 菜单、共享地图按钮、BGLite 数据引用及模板和匹配原版的 TOC 更新。WhisperPop 5.55 继续使用 WhisperPopDB，语言与 Broker 文件由 38002 的 TOC 通过 BigFoot5 子目录加载，避免覆盖原有 Wrath 定制文件。保留独立 BGLite 依赖、AtlasLoot 快捷按钮联动、MeetingHorn 4.2.9、独立客户端加载声明和 Questie 设置。
- [QuestieDB 1.1.15 Wrath](https://github.com/Questie/QuestieDB/releases/tag/v1.1.15) 的 38002 接口与契约 6 均已核对，按[发布指纹](../../skills/wow-tools/scripts/questiedb-wrath-release.json)更新 5 个文件。

## 2026-12-16 聊天和插件更新

- [大脚 3.80.2.280](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.280) 两个分卷和整包通过官方 MD5 及大小校验，整包 SHA-256 为 `68d3025c45b8f7ff53389661b22d3094313066d53936ed447fcbadf4f7f37ccc`。核对聊天、频道过滤、素材和库的 114 个输入。BF-01、BF-02、BF-04 仍需宿主接入。
- BF-03 部分由本版吸收。上游 `frame.xml` 已移除战报 OnUpdate，`statReport.lua` 的 displayReport 在点击时经 GetActiveChatBox 取编辑框。采用新版限制检查、频道切换和回复频道恢复逻辑，保留聊天过滤及本服战报适配。表情使用原生光标插入，移除旧的草稿重写钩子。
- 时光服沿用天赋树查询。更新死亡骑士符文条、窗体移动、密语管理和大脚错误处理，保留 WhisperPop 的 Wrath 文件。DBM 采用独立发布包，保留原有更新提醒。地下城模块按 [r275](https://github.com/DeadlyBossMods/DBM-Dungeons/releases/tag/r275) 的 38002 清单核对。
- [QuestEcho 普通话 2026.12.12](https://github.com/LeySure/QuestEcho-Forever/releases/tag/zhcn-20261212) 声明 38002 和 16001。两个分卷的 SHA-256 分别为 `6ff1477e65fdd3c4901c70f5a44fd01d08862ec90705aaa7e45a5228f522effb` 和 `db7696189bc01a07f7e08666c19a35a30b0f36c18ebcd871236e0aed8b47dba9`。时光服沿用官方原声和本服清单。

## 2026-12-18 大脚聊天

- [官方整合包 3.80.2.281](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.281) 已核对版本、提交、大小和 MD5，整包 SHA-256 为 `98767a3c2d839395a34f85807922ae96ee1642c9d6c770a0cf5418dc69e3e743`。频道过滤、设置、图标、攻略和战报文件的 Lua 5.1 编译结果除调试信息外均未变。时光服继续沿用独立 BigFoot 和 !!!Libs。
- 上游 `core.lua` 的 `ApplyWorldChannelMute` 限定主聊天窗口，战斗或聊天受限时延后同步。按钮根据原生订阅状态切换，设置页和自动加入共用同一入口。限制解除后重试加入，保留宿主频道设置及原有重试次数。
- BF-01 至 BF-04 仍需宿主适配。上游未接入 wowDetectorDB、统一设置、宿主频道过滤、战报检查或本服 Ace3 加载清单。
- 本机配套更新 Auctionator 360、Leatrix Maps 3.80.32、BGLite P7 记录容量、MailMod 和飞行计时事件保护。保留现用 Combuctor、Bagnon_Forever 及配套 BigFoot.toc、Config 和 Util 下的 BagManagement.lua，继续加载原 BagIntegration.lua，避免同时启用 Bagnonium。独立 Questie、DBM 和 wow_tools 的小地图修复分别按本机基线核对。
- [!Pig 11.426](https://www.curseforge.com/wow/addons/pig/files/10378967) 保留小地图补丁。[DBM 团本 r845](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10396064) 只更新时光服已安装的 Vanilla 模块。[TitanBistooltip 4.28](https://www.curseforge.com/wow/addons/titanbistooltip/files/10405830) 保留本机渠道标记。

## 2026-12-20 独立插件

- [!Pig 11.432](https://www.curseforge.com/wow/addons/pig/files/10468670)（SHA-256 `feb0825544f6a79e1690b322e4176864d5c8e41eb9e120dd279320f0bcbf010c`）支持 38002。RollFrame 的经典服拾取路径与 11.426 一致。MiniBut 新增对 Questie 菜单的判断，在 IsNoExclude 保留大脚按钮例外。新 General/load.xml 直接加载 Interaction.lua 和 RightPlus.lua。
- [TitanBistooltip 4.31](https://www.curseforge.com/wow/addons/titanbistooltip/files/10430086)（SHA-256 `74562b4028e720ef7518c2c3e5f17c5a319b512a80fd4d4a96c050e70c50062c`）合并物品信息回调，调整心愿清单的列宽。保留本机渠道标记和变更说明，仅部署客户端文件。

## 2026-12-21 独立插件

- [!Pig 11.433](https://www.curseforge.com/wow/addons/pig/files/10470238)（SHA-256 `f4281a7991bbfe2afb6757da11b9c6fd3d80edf6df5ed133b715576295626ce4`）支持 38002，保留合集设置及消耗品按钮改动。RollFrame.lua 和 MiniBut.lua 与 11.432 官方基线一致，沿用大脚小地图按钮适配。
- [DBM 团本 r846](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10483882)（SHA-256 `5a743f6babd642a976f6ecf5a077ab1dcfc7c2f42ddb3138c24baf35a29345a1`）与作者 GitHub 正式包指纹一致。更新已装的 DBM-Raids-Vanilla 模块，采用奥妮克希亚深呼吸计时改动。DBM-Azeroth 文件一致。

### 2026-12-22 大脚聊天 3.80.2.282

- BF-02 部分由上游吸收。BigFootChat/ChannelFilter.lua 和 frame.xml 已内置公共频道按钮，宿主继续使用原配置和过滤器，避免重复注册。core.lua 采用按频道名同步世界频道各分线的逻辑，沿用宿主配置和战斗限制。
- BF-04 采用新版 AceConfig 的 sorting 支持。BF-01、BF-03 的命名空间、加载开关、聊天保护和战报处理仍由宿主提供。

### 2026-12-23 QuestEcho 5.3.4

- [作者正式包](https://github.com/LeySure/QuestEcho-Forever/releases/tag/5.3.4) 支持 38002 和 16001，SHA-256 为 `88c07b20c208d31fba6be92f65456737a7897acd8ed01e87e6f1dce49f235f6c`。Core.lua 的 OnQuestDetail 仍会在打开任务时朗读，OptionsUI.lua 缺少接取时机选项。恢复接取后朗读、队列去重和关窗续播，沿用账号设置。QEFont.lua 与 5.3.1 的修复证据相符，继续停用旧文字补丁。
- 由 5.3.1 更新主插件，保留本服 12 月 12 日普通话包和资料片音频。

### 2026-12-23 大脚聊天 [3.80.2.283](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.283)

- 核对官方整包 MD5、SHA-256 及 115 个收编输入，原始指纹见 [SOURCE.json](wow_tools/bigfoot_channel/SOURCE.json)。BF-01 保留宿主命名空间、设置与加载开关。BF-04 的 Ace3 文件未变。
- BF-02 部分由上游吸收。ChannelFilter.lua 通过 ToggleChatChannel 同步主窗口的世界频道分线。沿用本仓库配置档、自动加入重试与消息过滤，公共频道屏蔽不改动原生勾选。按钮仍由宿主 frame.xml 加载，避免加载两份。
- BF-03 按时光服 GetTalentTabInfo 接口生成属性通报。同步两服的草稿保护，左键预览，Shift 加左键从聊天框末尾追加。战斗和聊天受限时不填入，插入失败只预览。
- 独立大脚更新三语版本文件及 36 份 TOC 说明。WhisperPop 继续加载 BigFoot5 目录，MBB 与 SpellActivationOverlay 上游源码未变。保留背包接入、独立 Questie 12.22.0 和 QuestieDB 1.1.16、定制 TOC 以及 Decursive 稳定版。

### 2026-12-24 时光服独立插件

- [!Pig 11.435](https://www.curseforge.com/wow/addons/pig/files/10572713) 的 SHA-256 为 `f8f2c612aa1d09566a98975b5159f5053e511cbd60e38bcfbc3a28e1902013af`。保留大脚按钮补丁。RollFrame.lua 仍为拾取骰子枚举提供回退，继续停用原拾取 API 修复。
- [DBM 团本 r847](https://www.curseforge.com/wow/addons/dbm-vanilla/files/10562040) 的 SHA-256 为 `a699a7452bd84dd13d443d3eaf0db5008af9e336a0a31705f29a39b562fd3150`。旧包 r846 与本机已装模块逐项匹配，仅同步 DBM-Raids-Vanilla 变化项，DBM-Azeroth 未变。
- [NoWCL 1.5.0.409](https://www.curseforge.com/wow/addons/nowcl/files/10567754) 的 SHA-256 为 `7b9618b326efc0b8e6aafde61a302a1ab1485044285e31e512e06bbd690b90a7`。同步主包和 NoWCL_History，保留原账号数据、渠道信息和额外资源。包内两个外部脚本未变，未执行。

## 2026-12-25 时光服独立插件

- [TitanBistooltip 4.40](https://www.curseforge.com/wow/addons/titanbistooltip/files/10595977) 正式包支持 3.80.2，SHA-256 为 `e2b4dbc48e55e9aa9042344b1417b57901d5f4e47d547526afadc3a0eda73ced`。与 4.38 逐文件比较，更新核心、职业配装与附魔数据、角色总览 1.9.7 和装备数据等 48 个文件。10 个模块的存档声明不变，保留渠道标记和本地额外文件，不安装外部更新脚本。

## 2026-12-26 商人增强与任务插件

- [Better Vendor UI 1.3.5](https://www.curseforge.com/wow/addons/better-vendor-ui/files/10602593) 发布包 SHA-256 为 `07f37ced48eb13caf97940d9f130eae4fd56409d44fdf8b06a0c67de7f79f155`。保留 BV-01 的命名空间、开关和账号存档，BV-02 的已学配方与品质标记，BV-03 的中文界面。上游仍使用独立 TOC 和保存变量，未实现宿主配方标记或中文设置。采用上游的商人交互检查、售卖确认与重试、数量框互斥、购买时保持筛选位置和战斗时释放 Ctrl+F。Leatrix Plus 不再允许插件写入排除名单，保留旧存档并显示风险提示。
- [Questie 12.22.1](https://www.curseforge.com/wow/addons/questie/files/10610807) 发布包 SHA-256 为 `39cc27a25234050e6cf196ab305e78b7b79e7b2940e740aeee55ec74d032d970`。Questie 和 QuestieTrace 共 576 个文件与作者 GitHub 组合包一致。节日任务与聊天链接有改动，现有补丁的目标文件未变。
- [QuestEcho 5.3.6](https://www.curseforge.com/wow/addons/questecho/files/10597653) 发布包 SHA-256 为 `1fcdbf1df054d8aadbec96a7cb7753bd61da12970c518ff5cea434f532f67eba`。保留新版本的语音变体选择和本地清单，重新适配接取任务时朗读。QEFont.lua 仍与停用选项文字修复的证据一致，未切换独立语音包。
- [QuestieDB 1.1.17 Wrath](https://github.com/Questie/QuestieDB/releases/download/v1.1.17/QuestieDB-1.1.17-Wrath.zip) 发布包 SHA-256 为 `e1eb2db8afaf40e9ba8c827a1906fcb556c62919c0fb9e433a545dec622e795f`，仅更新本服 TOC、区划数据和日志。

## 2026-12-28 大脚聊天与独立插件

- [大脚 3.80.2.284](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.284) 的 core.lua、frame.xml 和 ChannelFilter 更新了静音模板与限制事件。BF-01、BF-02 保留宿主命名空间、配置、快捷条和公共频道过滤。新版缺少的两张按钮材质沿用上版，来源与指纹见 SOURCE.json。BF-04 的共享 Ace3 接入保留。
- BF-03 部分由 3.80.2.284 吸收。statReport.lua 采用按职责与天赋分组的通报和三语字段，保留本服两种天赋返回格式、装等、受限值检查及 Shift 插入失败时预览。chatframe.lua 已有活动输入框检查。禁用时若聊天受限，等限制解除再恢复主窗口分线，保留按角色自动加入。
- 独立大脚组件按原包核对，只更新匹配的核心、动作条、聊天设置、冷却与邮件文件。保留本地 TOC、背包整合、材质和小地图按钮补丁。
- [Questie 12.23.0](https://www.curseforge.com/wow/addons/questie/files/10672398) 发布包 SHA-256 为 `6095b8230f8dc57ec837dfb32f3dd366a8962d48fda7897822e0b386f953c95e`。
- [TitanBistooltip 4.44](https://www.curseforge.com/wow/addons/titanbistooltip/files/10619439) 发布包 SHA-256 为 `862cab66ae7691145c06f7c845307ac248ffc5972dcba2aa28e9198caa08807c`。
- [NoWCL 1.5.0.434](https://www.curseforge.com/wow/addons/nowcl/files/10625285) 发布包 SHA-256 为 `3771b3c1349e584f0f4f3f59aa0bb0281e859da51b90be8efbe664d466d7221b`。
- [XanDurability 6.27](https://www.curseforge.com/wow/addons/xandurability/files/10627900) 发布包 SHA-256 为 `27c0299c92dfd49a3e81e45c3af99248370062b8c3ce76ce3797f0f0436d3b97`。
- QuestieTrace 1.17.0 随 Questie 更新。Questie 保留专业窗口、任务图标和骑乘提示适配。TitanBistooltip 保留渠道标记。新增的可选 Utility 默认自动售卖、修理和修改镜头，未安装。Plater v648j Titan 过滤无效单位及尚无 unitFrame 的姓名板。
- [QuestieDB 1.1.18 Wrath](https://github.com/Questie/QuestieDB/releases/tag/v1.1.18) 发布包 SHA-256 为 `ede5c9c13fe0ac6c07d9ee55ba3c07367138b178e3d869a070cf9ea7d5733dc7`。

## 2026-12-30 大脚聊天与插件适配

- [大脚 3.80.2.285](https://gitee.com/bigfoot-wow/classic_titan/releases/tag/3.80.2.285) 核对整包 MD5、SHA-256 和 113 份上游文件。BigFootChat 代码、过滤和 Ace3 未变。沿用 BF-01 至 BF-04 的宿主配置、频道管理、受限聊天与属性通报适配，两张按钮材质仍使用 SOURCE.json 标注的旧包文件。
- [QuestEcho 5.3.7](https://www.curseforge.com/wow/addons/questecho/files/10737181) 发布包 SHA-256 为 `39449d6c0652a815f5007640b84f06ccad3b49b92938f3e113bd06979d83a648`。Core.lua 与 OptionsUI.lua 保留成功接取时朗读和任务窗口朗读的切换。QEFont.lua 的选项文字修复继续停用。
- [QuestieDB 1.1.19 Wrath](https://github.com/Questie/QuestieDB/releases/tag/v1.1.19) 发布包 SHA-256 为 `a36c854c63209e8dd0825901d6323b44f7b41b72bf83206b29639d985bdcf954`。[NoWCL 1.5.0.452](https://www.curseforge.com/wow/addons/nowcl/files/10709483) 发布包 SHA-256 为 `c422755ab6b2e8c56fa948970b36c4caa5bf14f24669c5e9b1833fbc068b6604`。[TitanBistooltip 4.46](https://www.curseforge.com/wow/addons/titanbistooltip/files/10683591) 发布包 SHA-256 为 `7834e9eeb489326c0d04af1626d55542d72b363ea8c2cef1017955cd6f99c1a4`。
- 只更新与上一版整合包匹配的大脚核心和设置、MySlot 与 wMarker 文件。保留本机背包配置、独立任务插件和渠道标记。QuestEcho 已移除的 204 张图片按旧包指纹核对后备份。
