---
name: prr-materials
description: 联动维护 wow_tools 的 PRR 与离线专业材料库。升级或重新收编 PRR、更新其配方和采集数据时使用。
---

# PRR 专业材料库

按仓库 [wow_tools 维护流程](../../../skills/wow-tools/SKILL.md) 完成 PRR 升级及本地适配后，用最终收编源码生成材料库。无限服以 PRR 的已列出配方和采集表为来源。以物品 ID 保留全部专业关系，包括烹饪和急救。游戏插件直接读生成的材料索引。时光服使用自己的客户端配方表，PRR 当前只收编于无限服。

每次涉及无限服的修复应先核对独立数据源，按 [数据库维护说明](../../../skills/wow-tools/data/forever-databases.md) 更新配方、训练师和商人资料。主包版本相同也要执行检查。离线材料表必须在最新配方生成后重建。

在仓库根目录使用现有 Lua 5.1 环境执行。

```powershell
C:\Users\Ray\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe skills/wow-tools/scripts/build_profession_materials.py .local-backups/profession-materials --flavor forerver --lua-module-root .local-backups/lua-test-runtime
```

无限服需要 `forerver-Item.csv`、`forerver-ItemSparse-zhCN.csv` 和 `forerver-SkillLine.csv` 作为物品元数据与专业 ID 的输入。缓存缺失或客户端版本更新时，按 [生成器](../../../skills/wow-tools/scripts/build_profession_materials.py) 的客户端版本下载 Wago Tools 对应 CSV。路径示例为 `https://wago.tools/db2/ItemSparse/csv?build=1.60.1.71309&locale=zhCN`。改动时光服数据时用 `--flavor titan` 和同服的 `titan-` 输入，另提供 `SkillLineAbility` 与 `SpellReagents`。

把生成的 `CharacterData.Materials.lua` 与 PRR 同批提交，运行统一本地验证。验证会检查收编版本和输入指纹，PRR 版本或数据变化后需要重新生成，即使专业关系相同。
