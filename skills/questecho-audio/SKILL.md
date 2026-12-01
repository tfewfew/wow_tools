---
name: questecho-audio
description: 扫描并原地归一化 QuestEcho 的 Ogg Vorbis 语音目录，按 MD5 增量复用成品并在音频差异超阈值时本地复核文本。用于用户给出 QuestEcho 语音目录并要求处理，或要求在另一台 Windows 机器部署此工具。
---

# QuestEcho 语音归一化

用户指定音频目录后，从仓库根目录运行。工具会递归处理目录中的 Ogg Vorbis 文件，并原地覆盖复核通过的文件。

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\skills\questecho-audio\scripts\normalize.ps1 '<音频目录>'
~~~

- 首次在一台机器使用时，按[部署说明](references/deployment.md)安装并检查本地依赖。外部工具和模型只部署在本机。
- 扫描全批后并行处理。每条转换通过后先保存成品，再从成品拷贝并原子替换原文件。当前 MD5 命中成品时跳过，命中已转换的原始文件时直接复用备份。新内容才重新测量。
- 无限服 `1.60.1.71139` 使用 28 条原生 zhCN 对白的平均响度，目标为 −19.4 LUFS，真峰值限制为 −5 dBTP。均衡降低低频浑浊并轻抬咬字频段。以新客户端为基准时，先从该版本采样校准，再增加常量和调整缓存版本。
- 工具会复测响度、真峰值、时长、采样率和声道。候选文件与原音频的预期均衡、增益和限峰结果比较后，若 SI-SDR 低于 20 dB，由本地 SenseVoice 转写原件与候选文件并比对。文字相似度低于 90% 时保留原文件并写入报告。
- 跟进至命令退出，读取目标目录的 `questecho-audio-report.json`。汇报 `normalized`、`restored`、`already_target`、`failed` 和 `text_mismatch`，必要时说明 `silent` 及与基准的响度偏差。退出码 `1` 表示存在处理或文字复核失败项。
