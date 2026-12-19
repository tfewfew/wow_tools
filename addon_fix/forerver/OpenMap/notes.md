# 无限服 OpenMap

2026-12-01 采用 OpenMap v0.8.15 无限服发布包，源码基线为 `0c8c81273e454ae2a0079c9cdbe444fcf054d9c0`。官方 ZIP 的 SHA-256 为 `dcbd732fe653958556add04cf0d84893d92a44e8ba8a088a016cab0be105a342`。发布版延后战斗中的地图图标点击设置，并修正标题栏搜索框的层级。安装时合入发布版的文件变化，保留现有打包副本的中文地名、副本名称适配及资源。[发布包](https://github.com/openmap-world/openmap/releases/tag/v0.8.15)

`Map/Stitch.lua` 与 v0.8.14 原始基线哈希一致，继续应用 `texture-fade-steps`，以逐帧更新缩小地图时的瓦片淡入。

2026-12-01 在已安装 v0.8.15 上复核 TOC、`Map/Combat.lua` 和标题栏搜索框层级。官方 v0.8.15 已提供战斗中的地图图标点击处理及搜索框层级修正，自 v0.8.15 起停用 v0.8.14 打包副本的一次性升级补丁及配套缩放变体。已安装副本的 `NameCN.lua` 加载和 `Map/Nav.lua` 的副本及战场中文搜索名沿用现有实现。历史升级差异见 [7fad0f5](https://github.com/tfewfew/wow_tools/commit/7fad0f5)。

`questie-map-refresh` 移植 PR #529 最终版的游戏运行代码。采用提交 `8207e9d9fe4432e3adb5d550ebe687871eaca9e4` 和 `ae28ba14cae983cf1a7c4757a9687083544fa072`，补丁输出与后者的 `Map/Extras.lua` 指纹一致。地图刷新超过 8 毫秒后，OpenMap 补绘的邻区视野外图标会排队，并以约 3 毫秒的单帧预算继续放置。视野内图标仍立即放置，Questie 自己的全量图标扫描沿用原逻辑。[PR #529](https://github.com/openmap-world/openmap/pull/529)

`remember-reopen-zoom` 处理快速关闭和重开地图时丢失缩放。无限服 71139 的原生 `MapCanvasScrollControllerMixin:OnHide` 会清除当前缩放和滚动值。OpenMap 关闭时改为保存已绘制的视图，战斗中读取其独立视图。关闭时取消该次打开的延迟恢复，恢复过程中再次关闭沿用上次保存值。继续按原有重开选项和任务详情规则恢复视图。[无限服原生源码](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_MapCanvas/MapCanvas_ScrollContainerMixin.lua#L225)

同一地图重新载入地图画面时，原生 `MapCanvasMixin:SetMapID` 会在画面资源 ID 变化后重新布局画布并重置缩放。OpenMap 的 `ResetView` 改为沿用该地图最后绘制的中心点和缩放。不同地图继续使用原有的切换逻辑。此项还提供从上一版缩放补丁直接升级的变体。[地图画面的刷新入口](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_MapCanvas/Blizzard_MapCanvas.lua#L59)

2026-12-05 核对「以玩家为中心，保持缩放」的主城缩放。滚轮按指针位置允许主城的 1.5 倍缩放上限，重开和同图重新布局却按视图中心重新限幅，中心落在城市矩形外便会缩小。恢复原视图、同一玩家地图上重新居中及同图重新布局时，恢复入口共用当前设置的主城上限。跨区域重新居中沿用目的地限幅，任务详情继续走现有地图规则。v0.8.16 已吸收此前的快速重开和同图刷新修复，其恢复入口仍按中心限幅。[v0.8.16 源码](https://github.com/openmap-world/openmap/blob/fa2df50540b31a25c8b4e5ae632e3edc444b2932/OpenMap/Map/WorldMap.lua#L1107)

2026-12-05 奥格瑞玛交任务后重开偶尔显示贫瘠之地整区。原 ResetView 只在首帧或同一底图时查找保存视图，OnMapShown 的下一帧补恢复也只执行一次。若普通开图后底图再次切换，新底图会按整幅地图适配，也可能因底图 ID 未通过 SavedView 的目标地图判断而错过恢复。原生 HandleUserActionToggleSelf 标记普通开图，在原有底图跟随等待期内允许重置后再次恢复。重新取玩家坐标并将保存倍率应用到底图。指定地图的原生入口、鼠标操作和关闭会取消恢复。任务详情显示时暂缓，普通开图尚在恢复期时等详情收起再试。[无限服开图入口](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_WorldMap/QuestLogOwnerMixin.lua#L23)

2026-12-08 采用 [OpenMap v0.8.17 无限服发布包](https://www.curseforge.com/wow/addons/openmap/files/10052842)，ZIP SHA-256 为 475a4fd1e8409d91e769068452ed0053d74726df003b23534c064250e5afafee。沿用新版跟随模式、洞穴图层、训练师图标和窗口锁定。保留本机的中文名称数据及加载声明。

Map/Extras.lua 的视野外标记队列与 8 毫秒刷新门槛、3 毫秒单帧放置预算由上游吸收，从 0.8.17 起停用 questie-map-refresh。瓦片淡入仍沿用原逐帧补丁。缩放补丁在新版跟随与洞穴视图入口中保留普通开图延迟换底图恢复及同一地图的主城缩放上限，支持官方包及当前中文副本。

## 2026-12-14 核对 v0.8.19

[Forever 正式包](https://github.com/openmap-world/openmap/releases/tag/v0.8.19) 的 ZIP SHA-256 为 `d38b5c9333a774394f3fae0a4e52d93767b39af466efc8a7d4a0570603bd3fe3`。WorldMap 的城市归属判断和视图尺寸重试仍未覆盖普通开图换底图后的倍率恢复。按原版和中文搜索副本分别登记缩放修复，保留 NameCN、导航搜索和副本中文显示。Stitch 与 v0.8.18 相同，沿用逐帧淡入。

Extras 的刷新预算与 v0.8.18 一致。v0.8.17、v0.8.18 和 v0.8.19 均已内置视野外图标队列，移除 v0.8.15 的分帧刷新补丁，保留停止版本和三次源码核对记录。

## 2026-12-17 更新至 v0.8.19.1

[Forever 正式包](https://github.com/openmap-world/openmap/releases/tag/v0.8.19.1) 的 ZIP SHA-256 为 `57a8c4f2671d6dc1f88b548e54bc8ac032e3a94a0d989c99027c449592ab829c`，TOC 声明 16001。相对 v0.8.19 仅更新 8 个文件。使用 `sync-addon-release.ps1 -ReleaseName openmap-forever -Flavor forerver -ArchivePath <ZIP>` 校验版本、指纹及中文 TOC，再备份和更新。保留 NameCN、导航搜索、副本中文显示、WorldMap 缩放及 Stitch 淡入修复。

新版在 Extras 后加载 QuestieLayer。Questie 12.21.0 提供图标枚举、坐标变换、视口及图标层级接口，支持共享图层。Extras 继续按 8 毫秒阈值和每帧 3 毫秒预算补绘视野外图标，维持 v0.8.17 起的停用边界。

## 2026-12-19 更新至 v0.8.19.2

[Forever 正式包](https://github.com/openmap-world/openmap/releases/tag/v0.8.19.2) 的 SHA-256 为 `c92e6148282f5e78794d8a0c396f19d0c2732885e881b68f962d50c4f5a6fe17`。相对 v0.8.19.1 更新 6 个文件，TOC 仍声明 16001。沿用[中文加载项](toc-cn.patch)，保留中文搜索和副本名称、重开缩放和逐帧淡入。

Extras 仍按 8 毫秒阈值和每帧 3 毫秒预算补绘视野外图标。共享图层改用 Questie.API，已核对 Questie 12.21.0 的 WorldMapIcons.lua。OpenMap 的战斗独立视图和手柄视图暂不显示共享图层的任务图标，普通世界地图继续通过公开接口设置坐标、视口和图层。

## 2026-12-19 战斗地图标记

无限服 v0.8.19.2 进入战斗视图时将暴雪地图画布的透明度设为零。Questie 12.21.0 的共享定位点和 RareScanner 1.60.1.24 的地图容器原先都留在这张画布上。

- [OpenMap](combat-map-layers/0.8.19.2/manifest.json) 在战斗画布就绪后通过 `WowTools.OpenMapCollect` 请求容器。两个插件各自通过 `WowTools.OpenMapLayer` 提供容器，也可在稍后创建时单独接入。退出视图时先恢复父级、锚点、层级和缩放，再隐藏战斗画布。
- [Questie](../Questie/combat-map-layer/12.21.0/manifest.json) 保留原生定位点，把世界标记放进一个可随画布移动的子框体。沿用 Questie.API 的区域变换和视口余量，标记仍由 Questie 创建和回收。小地图和手柄视图保持原样。
- [RareScanner](../RareScanner/combat-map-layer/1.60.1.24/manifest.json) 提供已有的 mapFrame。拖动由画布带动，连续缩放结束后才校正活动标记的尺寸。两个插件均不加入 OpenMap 的定时图标扫描。

战斗中使用 `/openmap combatcheck` 可记录两个容器的父级、可见性、有效透明度和缩放。没有生成标记时，Questie 可以还没有容器。
