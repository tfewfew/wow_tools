# Windows 部署

使用 64 位 Python 3.12。入口优先使用 Codex 本机运行库，其次查找 PATH 上的 Python。也可以把 `QUESTECHO_AUDIO_PYTHON` 指向选定的 `python.exe`。

从仓库根目录部署以下依赖。示例通过 PyPI 准备带有相应滤镜的 FFmpeg，通过 sherpa-onnx 官方发布页获取 SenseVoice。依赖和模型留在 Git 忽略的 `.local-backups`。

~~~powershell
$qePython = 'C:\path\to\python.exe'
$qeRuntime = Join-Path (Get-Location) '.local-backups\questecho-audio-runtime'
$qePackages = Join-Path $qeRuntime 'python'
New-Item -Path $qeRuntime -ItemType Directory -Force | Out-Null
& $qePython -m pip install --only-binary=:all: --target $qePackages 'imageio-ffmpeg==0.8.2' 'sherpa-onnx==2.0.3' 'numpy>=1.26,<3'
if ($LASTEXITCODE -ne 0) { throw 'Python dependency installation failed.' }
$qeFfmpeg = Get-ChildItem -LiteralPath (Join-Path $qePackages 'imageio_ffmpeg\binaries') -Filter 'ffmpeg*.exe' -File |
    Select-Object -First 1
if (-not $qeFfmpeg) { throw 'FFmpeg executable is missing.' }
Copy-Item -LiteralPath $qeFfmpeg.FullName -Destination (Join-Path $qeRuntime 'ffmpeg.exe') -Force

$qeModel = 'sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17'
$qeArchive = Join-Path $qeRuntime "$qeModel.tar.bz2"
curl.exe --fail --location --retry 2 "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/$qeModel.tar.bz2" --output $qeArchive
if ($LASTEXITCODE -ne 0) { throw 'SenseVoice model download failed.' }
if ((Get-FileHash -LiteralPath $qeArchive -Algorithm SHA256).Hash -ne '7D1EFA2138A65B0B488DF37F8B89E3D91A60676E416F515B952358D83DFD347E') {
    throw 'SenseVoice model archive checksum mismatch.'
}
tar.exe -xf $qeArchive -C $qeRuntime "$qeModel/model.int8.onnx" "$qeModel/tokens.txt"
if ($LASTEXITCODE -ne 0) { throw 'SenseVoice model extraction failed.' }
$env:QUESTECHO_AUDIO_PYTHON = $qePython
~~~

也可以使用自带 `ebur128`、`asisdr`、`highpass`、`equalizer`、`alimiter` 和 `libvorbis` 的 FFmpeg Windows 版本。将可执行文件放在 `$qeRuntime\ffmpeg.exe` 后，用 `-h filter=ebur128`、`-h filter=asisdr` 和 `-h encoder=libvorbis` 检查接口。SenseVoice 在本机 CPU 上运行，转写无需账户或网络调用。[FFmpeg 滤镜](https://ffmpeg.org/ffmpeg-filters.html) · [SenseVoice 官方模型](https://k2-fsa.github.io/sherpa/onnx/sense-voice/pretrained.html)

## 并发与复测

默认每阶段使用最多 24 个工作线程，每个工作线程有缓冲的文件读写。文字复核最多并发 4 条。超过限制范围的峰值会优先保护，部分高动态片段可能低于响度目标。失败项保留原始文件并列入报告。

## 客户端响度基准

无限服 `wowf 1.60.1.71139` 用本机 CASC 的 zhCN 原生对白校准。样本是八个种族的 26 条标准 NPC 问候和 2 条首领对白。逐条测量 EBU R128 综合响度，算术平均为 −19.425 LUFS，范围 −25.8 至 −12.5 LUFS。工具固定采用 −19.4 LUFS。样本和提取工具留在校准机器。

2026-12-09 从无限服 `wowf 1.60.1.71346` 的本地 CASC 重新提取同一批 zhCN 对白。28 条样本与 `1.60.1.71139` 逐字节一致，复测平均响度仍为 −19.425 LUFS。新版本继续采用 −19.4 LUFS，可按原始和成品的 MD5 复用相同参数下的既有成品。

文件 ID 为 547893、547899、550408、550409、550438、550447、552133、552141、553117、553160、556543、556550、556573、556579、557764、557770、557846、557847、561521、561523、562840、562849、562904、562906、563116、563123、563172、563174。相同对白通道增益下可对比文件响度，QuestEcho 和游戏的音量设置也会影响实际播放响度。
