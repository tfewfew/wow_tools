# tgaWatcher

Windows 下直接浏览 ZIP 中的 TGA 纹理。应用只读取 ZIP，预览时无需解包。

## 打开

从仓库根目录在 PowerShell 运行以下命令。Windows x64 需要 .NET Framework 4.8 或更新版本。

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tgaWatcher\build.ps1
~~~

双击生成的 tgaWatcher.exe，选择「打开 ZIP」，也可以将 ZIP 拖进窗口或作为命令行参数传入。继续拖入另一个 ZIP 会关闭当前包，从新包的第 1 页开始浏览。在单图预览窗口里也可以拖入 ZIP，切换时会自动关闭单图预览。

## 浏览

- 按 ZIP 内完整路径排序，每页 30 张。可用上一页、下一页或输入页码跳转。
- 工具栏可将缩略图设为 75%–200%。单击缩略图可在单图窗口查看原始尺寸、适合窗口，或按 25%–800% 缩放。
- 棋盘格显示透明区域。将鼠标停在缩略图上可看包内路径和尺寸。
- 支持常见的真彩色、灰度、索引色 TGA 和 RLE 压缩。单张图上限为 16,777,216 像素，无法读取的条目会保留位置并显示提示。
