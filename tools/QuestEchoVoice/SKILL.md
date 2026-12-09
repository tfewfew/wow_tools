---
name: questecho-audio
description: 维护并发布 QuestEcho 的语音归一化工具，原地替换 QuestEcho Ogg Vorbis 语音，并归档 MD5 映射、成品备份及报告。用于工具维护、处理已指定的语音包和部署到其他 Windows 机器。
---

# QuestEcho 语音处理

## 源码与发布

`src` 保存 Python 和 PowerShell 入口、[处理参数](src/parameters.json)及[运行环境部署说明](src/deployment.md)。按仓库维护流程加锁，从主干分支修改，运行统一检查，提交并推送临时分支，合入 `main` 并确认正式工作区与远端一致。Git 只跟踪源码、参数、文档和 `artifect/.gitignore`。运行依赖和模型按部署说明安装在本机。

无限服 `1.60.1.71139` 与 `1.60.1.71346` 使用 28 条原生 zhCN 对白的平均响度，目标为 −19.4 LUFS，真峰值限制为 −5 dBTP。保留原生对白作只读校准样本。新增客户端版本时先采样，再将响度更新到参数文件。改变成品参数时更新 `cache_profile`，并用上游原始语音重新处理。

## 原位替换

确认客户端版本和用户指定的 QuestEcho 语音包目录后，从仓库根目录运行。无限服中文包位于 `_forever_\Interface\AddOns\QuestEchoData-zhCN`。工具递归处理所给目录的 Ogg Vorbis 文件。

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\QuestEchoVoice\src\normalize.ps1 '<音频目录>'
~~~

- 扫描全批后并行处理。当前 MD5 命中成品时跳过，命中已处理的原始文件时使用校验通过的成品备份，新内容则按参数转换。成品直接原子替换安装目录里的同名文件。
- 复测响度、真峰值、解码时长、采样率和声道。波形差异超出阈值时，本地 SenseVoice 比对原件与候选文件的转写。未通过校验的条目保留原音。
- 跟进至命令退出并读取工具输出的报告路径。汇报 `normalized`、`restored`、`already_target`、`failed`、`text_mismatch` 和 `silent` 中实际出现的结果。退出码 `1` 表示存在未通过的条目。客户端在替换后重新启动时会读取安装目录中的成品。

## 本地产物归档

- `artifect/<客户端版本>-<缓存版本>/md5.sqlite3` 保存原始 MD5 到成品 MD5 的映射，`objects/<成品 MD5>.ogg` 保存已复核的成品备份，`reports/` 按音频目录归档批次报告。产物全部由 Git 忽略。迁机复用时，在工具退出后整体迁移该版本目录。
- 从旧布局升级时，入口会将 `.local-backups/questecho-audio-runtime` 里的对应版本映射和备份迁到 `artifect`，并导入语音目录里已有的报告。仅归档现有产物时，在上面的命令末尾加 `-ArchiveOnly`。已有的单独历史报告可放入同一音频目录对应的报告归档目录。
