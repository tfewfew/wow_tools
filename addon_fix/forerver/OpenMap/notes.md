# 无限服 OpenMap

2026-12-01 采用 OpenMap v0.8.15 无限服发布包，源码基线为 `0c8c81273e454ae2a0079c9cdbe444fcf054d9c0`。官方 ZIP 的 SHA-256 为 `dcbd732fe653958556add04cf0d84893d92a44e8ba8a088a016cab0be105a342`。发布版延后战斗中的地图图标点击设置，并修正标题栏搜索框的层级。安装时合入发布版的文件变化，保留现有打包副本的中文地名、副本名称适配及资源。[发布包](https://github.com/openmap-world/openmap/releases/tag/v0.8.15)

`Map/Stitch.lua` 与 v0.8.14 原始基线哈希一致，继续应用 `texture-fade-steps`，以逐帧更新缩小地图时的瓦片淡入。

`release-0.8.15` 记录本机 v0.8.14 打包副本的升级差异。以 v0.8.14 上游提交 `216ca6e0babc5f8f2f7c52e23f9457d7ef4b8c0a` 进行三方合并，保留 `Map/Nav.lua` 的副本和战场中文搜索名，以及 TOC 的 `NameCN.lua` 加载声明。`Map/WorldMap.lua` 与 `Map/Nav.lua` 的发布版变化随 `remember-reopen-zoom` 的 v0.8.14 变体合入。可用 `addon_fix/repair.ps1 -Flavor forerver -Plugin OpenMap` 对匹配指纹的副本一次应用。

`questie-map-refresh` 移植 PR #529 最终版的游戏运行代码。采用提交 `8207e9d9fe4432e3adb5d550ebe687871eaca9e4` 和 `ae28ba14cae983cf1a7c4757a9687083544fa072`，补丁输出与后者的 `Map/Extras.lua` 指纹一致。地图刷新超过 8 毫秒后，OpenMap 补绘的邻区视野外图标会排队，并以约 3 毫秒的单帧预算继续放置。视野内图标仍立即放置，Questie 自己的全量图标扫描沿用原逻辑。[PR #529](https://github.com/openmap-world/openmap/pull/529)

`remember-reopen-zoom` 处理快速关闭和重开地图时丢失缩放。无限服 71139 的原生 `MapCanvasScrollControllerMixin:OnHide` 会清除当前缩放和滚动值。OpenMap 关闭时改为保存已绘制的视图，战斗中读取其独立视图。关闭时取消该次打开的延迟恢复，恢复过程中再次关闭沿用上次保存值。继续按原有重开选项和任务详情规则恢复视图。[无限服原生源码](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_MapCanvas/MapCanvas_ScrollContainerMixin.lua#L225)

同一地图重新载入地图画面时，原生 `MapCanvasMixin:SetMapID` 会在画面资源 ID 变化后重新布局画布并重置缩放。OpenMap 的 `ResetView` 改为沿用该地图最后绘制的中心点和缩放。不同地图继续使用原有的切换逻辑。此项还提供从上一版缩放补丁直接升级的变体。[地图画面的刷新入口](https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/Blizzard_MapCanvas/Blizzard_MapCanvas.lua#L59)
