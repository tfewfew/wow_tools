# tool_pixel_fit

从同一批原图与 `ai_pixel_gpt` 重绘图拟合参数，用本地 Python 转换完整的 Clean Icons 包。配置以 32×32 网格处理 128×128 图标，每格对应 4 px。强边缘格会取近邻原色。高光使用独立色板，暗边保护用于避免相邻亮格填平暗线。工具调整其余色块的亮度曲线、对比度和饱和度，再以最近邻放回原尺寸并保留原透明度。

首版使用 16 对训练图和 4 对留出图。拟合以色调和色彩幅度的分位数、相邻像素的变化、粗色板的分布作为度量。选择配置时只使用训练图。报告还列出原图与 3 px 最近邻基线的表现。这个度量用来比较风格特征，重绘图中的形状变化由人工在对照图中核对。

使用安装了 Pillow 和 NumPy 的 Python 3.11+。从仓库根目录执行，程序核对 `origin.zip` 的 SHA-256，然后写出完整 ZIP 及对应的 `.zip.json`。另存新版时指定新的输出文件名。

```powershell
python .\tools\IconMaker\src\tool_pixel_fit\pixel-fit.py pack .\tools\IconMaker\artifect\tool_pixel_fit\forerver\CleanIcons-Forever-12.1.5.70688-V5-1-PixelFit.zip --flavor forerver
```

源包默认使用 `tools/IconMaker/origin.zip`，参数默认使用本目录的 `profile.json`。可用 `--source` 和 `--profile` 指定文件。时光服生成时使用 `--flavor titan` 并把输出放到相应目录。

`fit` 从数据目录的 `source`、`ai` 和 `split.json` 读取配对输入，并写出配置、报告和逐张预览。配对输入在无限服归档的 `samples` 目录，4 px 对照图、逐张 PNG 和保留率报告在 `4px-preview` 目录。

```powershell
python .\tools\IconMaker\src\tool_pixel_fit\pixel-fit.py fit .\tools\IconMaker\artifect\tool_pixel_fit\forerver\samples --profile .\work\pixel-fit-profile.json --report .\work\pixel-fit-report.json --preview-dir .\work\pixel-fit-previews
```
