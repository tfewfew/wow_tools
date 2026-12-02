---
name: icon-maker-ai-pixel-gpt
description: 用内置 ImageGen 参考像素风格重绘原版图标并同批归档提示词和成果。
---

# ai_pixel_gpt

从 `origin.zip` 取原图作为 ImageGen 的第一张输入，像素风参考作为第二张输入。多图先排成图板，在本次提示词里写明外框尺寸、方格坐标和图标顺序。分别按图标原尺寸和 32 像素检查轮廓、色块与辨识度。

生成图、输入图板、风格参考、实际发送的提示词和对照图一同归档到 `artifect/ai_pixel_gpt/<客户端>/<请求时间戳>/`。无限服首版样图已有 `run-prompt.txt`，与蓝光剑、红药瓶和火球的样图同放在 `artifect/ai_pixel_gpt/forerver/`。
