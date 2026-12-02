---
name: icon-maker-ai-prompt
description: 用 OpenAI 图片编辑 API 生成 IconMaker 图标包，按请求时间戳归档 ZIP 和实际提示词。
---

# ai_prompt

从 IconMaker 的锁定版 `origin.zip` 生成图标包。使用 `gpt-image-2` 的 Low 档和单张原版图板输入。每张图板是 1024×1024，排 36 个 128×128 图标，图标间留 32 px，四周留 48 px。按原位裁切，保留原版文件名和透明通道，内容相同的原图共用生成结果。

发起新请求时用 `--prompt-file` 指定一个 UTF-8 文件，内容包含本次风格要求和 6×6 图板布局。沿用某次交付时可直接指定该目录的 `prompt.txt`。脚本在拼装前保存本次提示词，续跑使用同一份快照。要更换提示词，请发起新请求。

使用带 Pillow 的 Python 3.11+。从仓库根目录运行，要求本地已有 `tools/IconMaker/origin.zip`。调用 API 的步骤读取当前进程的 `OPENAI_API_KEY`。如果它已配在 Windows 用户环境变量里，在当前 PowerShell 中可以这样读取。

```powershell
$env:OPENAI_API_KEY = [Environment]::GetEnvironmentVariable('OPENAI_API_KEY', 'User')
$iconMakerAi = '.\tools\IconMaker\src\ai_prompt\ai_prompt.py'
$iconMakerPrompt = '<本次完整提示词文件>'
python $iconMakerAi run --flavor forerver --prompt-file $iconMakerPrompt --budget-usd 17
```

`run` 自动执行全部步骤。每次启动 `prepare` 或新 `run` 时生成一个香港时间的请求时间戳。记下输出的 `Request` 值，续跑时在命令后加 `--request <时间戳>`。`--flavor titan` 使用时光服的独立输出目录。默认同时请求 4 张图板，可用 `--workers` 指定 1 至 8。预算根据返回的 token 用量和待提交图板的预估成本计算。API 请求结果不明确时，会为该次请求保留预估费用。

也可以分阶段执行。单独运行 `prepare` 只读取原图、拼装图板和快照提示词。

```powershell
python $iconMakerAi prepare --flavor forerver --prompt-file $iconMakerPrompt
$iconMakerRequest = '<prepare 输出的时间戳>'
python $iconMakerAi generate --flavor forerver --request $iconMakerRequest
python $iconMakerAi collect --flavor forerver --request $iconMakerRequest
python $iconMakerAi crop --flavor forerver --request $iconMakerRequest
python $iconMakerAi publish --flavor forerver --request $iconMakerRequest
```

`generate` 跳过已有响应或已回收的图板。`collect` 从响应提取 PNG，检查图板尺寸、分隔带和图标格，拒收的响应会移入 `rejected`。用同一个时间戳续跑会只补缺失的图板。`crop` 按固定坐标输出 TGA。`publish` 校验完整 ZIP 的原版文件名、数量与 CRC，再发布 ZIP 和提示词。

交付目录为 `tools/IconMaker/artifect/ai_prompt/<客户端>/<请求时间戳>/`，只包含 `CleanIcons-<客户端>-<原版版本>-AI-Prompt.zip` 和与该 ZIP 对应的 `prompt.txt`。图板、中间结果、用量和校验记录放在 `.local-backups/IconMaker/ai_prompt/<客户端>/<请求时间戳>/`。

## 无限服透明光标

`cursor_alpha.py` 使用原版光标 ZIP 和提取时保存的光标图块计划。需要 Pillow 和 NumPy。准备步骤将 6×6 图板保存为 RGBA，沿用图标图板的格子位置，格间和画布边缘保持全透明。用支持透明输出的图像编辑工具逐板重绘，放回原请求目录后按板号回收。

```powershell
python .\tools\IconMaker\src\ai_prompt\cursor_alpha.py prepare --work "<请求目录>" --source "<原版光标 ZIP>" --schedule "<atlas/plan.json>" --schedule "<standalone/plan.json>" --prompt "<提示词>"
python .\tools\IconMaker\src\ai_prompt\cursor_alpha.py collect --work "<请求目录>" --board 1 --image "<重绘图板 PNG>"
python .\tools\IconMaker\src\ai_prompt\cursor_alpha.py publish --work "<请求目录>" --destination "<交付目录>"
```

回收时对齐图块，打包时保留源 BLP 的每一级 Alpha、图集坐标和文件路径。归档包括光标 ZIP 和实际提示词，核验记录保存在请求目录。
