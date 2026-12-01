---
name: icon-maker
description: 创建、维护和归档 wow_tools 的游戏图标材质效果，包括 AI 生成、算法转换及两服产物预览。
---

# IconMaker

- 源码按效果放在 `src/<效果名>/`。AI 生成的效果使用 `ai_` 前缀，算法或批处理工具生成的效果使用 `tool_` 前缀。现有折中哑光算法命名为 `tool_soft`。
- ZIP、来源及校验记录、预览图等产物按同名效果放在 `artifect/<效果名>/<客户端>/`。时光服用 `titan`，无限服用 `forerver`。两服即使使用同一来源，也分别保留各自的产物目录。产物留在本地，源码和维护规则进入 Git。
- 生成或预览只写本地归档。用户明确要求应用时，才使用仓库的客户端资源安装入口，并按所选客户端校验和备份原版。

## 原版素材

`origin.zip` 来自 AcidWeb 发布的 Clean Icons – Mechagnome Edition `12.1.5.70688-V5-1`。[上游发布页](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/tag/12.1.5.70688-V5-1) · [原始 ZIP 下载](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/download/12.1.5.70688-V5-1/CleanIcons-MechagnomeEdition-12.1.5.70688-V5-1.zip)

初始化工程时，若 `tools/IconMaker/origin.zip` 缺失，从上游下载原始 ZIP，按版本记录核对 SHA-256 后原样保存为该文件。ZIP 由 Git 忽略，留在本地。[版本和 SHA-256](../../skills/wow-tools/scripts/clean-icons-release.json)

每个算法从 `origin.zip` 读取原图。转换结果写入各效果的 `artifect` 子目录，保持基准包字节一致。

## tool_soft

使用安装了 Pillow 和 NumPy 的 Python 3.11+。在仓库根目录运行下列命令，从 `origin.zip` 生成两服的折中哑光包。只生成单服时将 `all` 换成 `titan` 或 `forerver`。

```powershell
python .\tools\IconMaker\src\tool_soft\matte-clean-icons.py --flavor all
```

客户端资源校验和安装方式见[仓库 README](../../README.md#第三方图标资源)。
