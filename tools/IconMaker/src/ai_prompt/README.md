# ai_prompt

从 IconMaker 的锁定版 `origin.zip` 生成 80 年代复古地下城风格图标。使用 [已确认的提示词](prompt.txt)、`gpt-image-2` 的 Low 档和单张原版图板输入。每张图板是 1024×1024，排 36 个 128×128 图标，图标间留 32 px，四周留 48 px。提示词以 4 px 方块作为每个图标的视觉颗粒尺度。按原位裁切，保留原版文件名和透明通道，内容相同的原图共用生成结果。

使用带 Pillow 的 Python 3.11+。从仓库根目录运行，要求本地已有 `tools/IconMaker/origin.zip`。调用 API 的步骤读取当前进程的 `OPENAI_API_KEY`。如果它已配在 Windows 用户环境变量里，在当前 PowerShell 中可以这样读取。

```powershell
$env:OPENAI_API_KEY = [Environment]::GetEnvironmentVariable('OPENAI_API_KEY', 'User')
$iconMakerAi = '.\tools\IconMaker\src\ai_prompt\ai_prompt.py'
python $iconMakerAi run --flavor forerver --budget-usd 17
```

`run` 自动执行全部步骤。每次启动 `prepare` 或新 `run` 时生成一个香港时间的请求时间戳。记下输出的 `Request` 值，续跑时在命令后加 `--request <时间戳>`。`--flavor titan` 使用时光服的独立输出目录。默认同时请求 4 张图板，可用 `--workers` 指定 1 至 8。预算根据返回的 token 用量和待提交图板的预估成本计算。API 请求结果不明确时，会为该次请求保留预估费用。

也可以分阶段执行。单独运行 `prepare` 只读取原图、拼装图板和快照提示词。

```powershell
python $iconMakerAi prepare --flavor forerver
$iconMakerRequest = '<prepare 输出的时间戳>'
python $iconMakerAi generate --flavor forerver --request $iconMakerRequest
python $iconMakerAi collect --flavor forerver --request $iconMakerRequest
python $iconMakerAi crop --flavor forerver --request $iconMakerRequest
python $iconMakerAi publish --flavor forerver --request $iconMakerRequest
```

`generate` 跳过已有响应或已回收的图板。`collect` 从响应提取 PNG，检查图板尺寸、分隔带和图标格，拒收的响应会移入 `rejected`。用同一个时间戳续跑会只补缺失的图板。`crop` 按固定坐标输出 TGA。`publish` 校验完整 ZIP 的原版文件名、数量与 CRC，再发布 ZIP 和提示词。

交付目录为 `tools/IconMaker/artifect/ai_prompt/<客户端>/<请求时间戳>/`，只包含 `CleanIcons-<客户端>-<原版版本>-AI-Prompt.zip` 和与该 ZIP 对应的 `prompt.txt`。图板、中间结果、用量和校验记录放在 `.local-backups/IconMaker/ai_prompt/<客户端>/<请求时间戳>/`。
