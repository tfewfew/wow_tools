---
name: icon-maker
description: 创建、维护和归档 wow_tools 的游戏图标材质效果，包括 AI 生成、算法转换及两服产物预览。
---

# IconMaker

- 技能和脚本按效果放在 `src/<效果名>/`。AI 生成的效果使用 `ai_` 前缀，算法或批处理工具生成的效果使用 `tool_` 前缀。现有折中哑光算法命名为 `tool_soft`。
- ZIP、来源及校验记录、预览图等产物按同名效果放在 `artifect/<效果名>/<客户端>/`。时光服用 `titan`，无限服用 `forerver`。两服即使使用同一来源，也分别保留各自的产物目录。产物留在本地，源码和维护规则进入 Git。
- AI 每次请求实际发送的提示词与对应产物一同归档到 `artifect/<效果名>/<客户端>/<请求时间戳>/`。
- 生成或预览只写本地归档。用户明确要求应用时，按下方流程安装到所选客户端并备份当前材质。

## 原版素材

`origin.zip` 来自 AcidWeb 发布的 Clean Icons – Mechagnome Edition `12.1.5.70688-V5-1`。[上游发布页](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/tag/12.1.5.70688-V5-1) · [原始 ZIP 下载](https://github.com/AcidWeb/Clean-Icons-Mechagnome-Edition/releases/download/12.1.5.70688-V5-1/CleanIcons-MechagnomeEdition-12.1.5.70688-V5-1.zip)

初始化工程时，若 `tools/IconMaker/origin.zip` 缺失，从上游下载原始 ZIP，按版本记录核对 SHA-256 后原样保存为该文件。ZIP 由 Git 忽略，留在本地。[版本和 SHA-256](../../skills/wow-tools/scripts/clean-icons-release.json)

每个算法从 `origin.zip` 读取原图。转换结果写入各效果的 `artifect` 子目录，保持基准包字节一致。

## tool_soft

使用安装了 Pillow 和 NumPy 的 Python 3.11+。在仓库根目录运行下列命令，从 `origin.zip` 生成两服的折中哑光包。只生成单服时将 `all` 换成 `titan` 或 `forerver`。

```powershell
python .\tools\IconMaker\src\tool_soft\matte-clean-icons.py --flavor all
```

## ai_pixel_gpt

使用内置 ImageGen 和像素风参考生成样图。首版样图和实际使用的提示词已同批归档。[ai_pixel_gpt 技能](src/ai_pixel_gpt/SKILL.md)

## ai_prompt

使用 OpenAI 图片编辑 API 批量处理 6×6 图板。新请求指定提示词文件，续跑读取该请求的快照。交付目录按请求时间戳保存 ZIP 和实际使用的提示词。[ai_prompt 技能](src/ai_prompt/SKILL.md)

## 安装、校验和恢复

直接运行已发布的 [sync-clean-icons.ps1](../../skills/wow-tools/scripts/sync-clean-icons.ps1)。安装和校验使用客户端锁，两个客户端可独立操作。修改发布脚本或同步正式工作区时沿用仓库加锁流程。

| 风格 | 安装参数 |
| --- | --- |
| 原版 `origin` | 默认从 `tools/IconMaker/origin.zip` 安装 |
| 像素版 `tool_pixel` | `-Pixel -ArchivePath <对应客户端的像素 ZIP>`，ZIP 与同名 `.zip.json` 放在一起 |
| 哑光版 `tool_soft` | `-Matte -Python <含 Pillow 和 NumPy 的 Python 3.11+>`，由 `origin.zip` 生成对应客户端归档 |

每次明确选择 `-Flavor forerver`（无限服）或 `-Flavor titan`（时光服）。原版和哑光版可按需用 `-Flavor all`。脚本核对 ZIP 的 SHA-256、客户端、ZIP 条目和解包数量。安装记录与包指纹和目录数量一致时跳过替换。安装时将当前目录归档到 `.local-backups/<时间>-clean-icons/<客户端>/ICONS`，再换入带安装记录的新目录。换入失败时尝试恢复备份。

在仓库根目录执行下列命令可将无限服恢复到原版。加 `-VerifyOnly` 可核对安装记录和目录数量，像素版和哑光版沿用对应风格参数。此前安装的目录会在下一次安装时获得记录。完成后完整重启游戏客户端，再查看图标效果。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\wow-tools\scripts\sync-clean-icons.ps1 -Flavor forerver
```

## tool_pixel

使用安装了 Pillow 和 NumPy 的 Python 3.11+。按 Pixel Beads 的像素大小模式进行最近邻采样。默认将像素格以最近邻放回原图尺寸后输出 TGA。无限服 3 px 包使用原色，亮度、对比度和饱和度均为 0。

从仓库根目录运行以下命令，可从锁定原包重建无限服 3 px ZIP。已有同名产物时指定新的输出文件名。

```powershell
python .\tools\IconMaker\src\tool_pixel\pixelize-icons.py .\tools\IconMaker\origin.zip .\tools\IconMaker\artifect\tool_pixel\forerver\CleanIcons-Forever-12.1.5.70688-V5-1-Pixel3px.zip --pixel-size 3
```

调整像素大小使用 `--pixel-size`。需要改变颜色时可传入 `--brightness`、`--contrast` 或 `--saturation`。使用单图输入时，加 `--native-png` 可导出 1× PNG 像素格并预览。产物和同名 `.zip.json` 校验记录归档到对应客户端目录。
