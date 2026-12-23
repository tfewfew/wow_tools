# 无限服 PRR 与 Raynna 独立数据库

每次 `addon_fix/repair.ps1` 联网检查无限服时查看 `upstream.entries` 的 `DB/` 项。锁定表为 [forever-databases.json](forever-databases.json)。版本相同也要查看安装指纹和实测文件变化。`compare` 表示需核对，`unverified` 表示查询未完成。修复时同批处理已确认的更新，不能在查询阶段直接写入游戏。只在同批已联网核对后用 `-LocalOnly` 复查。

## 准备输入

使用忽略目录 `.local-backups` 下的独立缓存。先核实来源、许可和目标客户端，再更新输入指纹。保留以前的审查依据，核对新旧差异后再接受生成结果。

- `prof.zip` 取自锁定表的 LibProfessionDB 正式包。`old.zip` 对应锁定的 `baseline` 提交中 PRR 的原始 ProfessionDB 包。当前基线为 1.10.1。新版取 Forever 树，核对许可、已有配方补值及本地审查。升级时对比旧版、PRR 主包与本服客户端。新条目须匹配教学法术、配方物品、专业、成品及材料。跨版本模拟器的训练师表不能替代本服观测。
- 取 [Efficient Games](https://github.com/JIVESCORP/eg-link-output-wowf) 锁定提交下 `data/wowf/` 的全部 `<构建号>/trainers.json` 和 `<构建号>/vendors.json`，保留子目录。按 Git blob 核对历史补录。升版时更新锁定表的完整提交及对应文件清单，排查删除、职业冲突、阵营和原有手工修正。数据遵循 CC BY 4.0。
- `quest.zip` 使用 [QuestieDB](https://github.com/Questie/QuestieDB/releases) 的 Forever 包。Raynna 的 `SOURCE.json` 记录发布包、TOC 及 [导出脚本](https://github.com/raynna/raynnabestiary/tree/840312fe5c2e134d46b21b2063d0ff5d4669c337/tools) 的提交与 SHA-256。将所列三个 Python 文件放入缓存根目录。更新脚本时重新审查导出逻辑。Lua 运行库目录需含 lupa.lua51 和 cbor2。
- Wago Tools 表按 `https://wago.tools/db2/<表名>/csv?build=<客户端版本>` 下载，ItemSparse 附加 `&locale=zhCN`。使用锁定表的文件名，按实际客户端同步更新材料生成器的构建号。核对已安装 DungeonsForeverProf 的 Meta.lua 和 Sources.lua，即使 TOC 没有变更。锁定表里的 `dungeonsForeverProf.build` 单独取自 Meta.lua 的 foreverBuild。当前客户端比商人快照新时，保留对应关联并标为早期版本。
- NorgannonDB 和 ClassicDB 有变化时按 Raynna 的 `REFERENCE-SOURCES.txt` 核对已授权副本范围、整库文件及剥皮数据，再重建相应表。保留分服、历史来源和许可说明。

## 生成及复查

在仓库根目录执行。下方 `$cache` 指向上述缓存，`$python` 指向本机 Python。原 `build_prr_recipe_details.py` 用于重现早期学习要求审查。现用刷新程序从 Git 读取审查基线，升级基线前复查新增配方、历史训练师关联、阵营和学习等级，确保原修正不会丢失。主包更新时核对其吸收的条目并同步调整生成器。

```powershell
$lua = '.local-backups/lua-test-runtime'
$prof = 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\DungeonsForeverProf\Data'
& $python skills/wow-tools/scripts/build_raynna_snapshot.py $cache --lua-module-root $lua
& $python skills/wow-tools/scripts/refresh_forever_data.py $cache --lua-module-root $lua
& $python skills/wow-tools/scripts/build_raynna_recipe_vendors.py (Join-Path $cache 'forerver-Item.csv') $prof $cache --lua-module-root $lua
& $python skills/wow-tools/scripts/build_profession_materials.py $cache --flavor forerver --lua-module-root $lua
```

逐项核查新增、消失及来源变更，更新维护表、版本及目录。确认后将生成文件按 LF 规范化的 SHA-256 写入锁定表 `generated`。重复生成并执行统一检查，核实原生查询接口、配方与材料、账号修正优先级。发布后按客户端同步，核对安装文件和报告。
