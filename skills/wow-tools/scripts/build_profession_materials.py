"""Generate offline materials for Forever PRR and the Titan client."""

import argparse
import csv
from collections import defaultdict
from hashlib import sha256
import json
from pathlib import Path
import sys


BUILDS = {"titan": "3.80.2.71312", "forerver": "1.60.1.71309"}
PRR_PATH = Path("addon/forerver/wow_tools/prr")
PRR_FILES = (
    "constants/addon.lua", "database/recipes.lua", "database/fixes.lua", "database/recipe_details.lua",
    "dataflows/recipe_index.lua", "database/gathering.lua", "database/gathering_wowhead.lua",
)
MATERIALS_PATH = "wow_tools/character_info/CharacterData.Materials.lua"
PROFESSIONS = {
    171: "炼金", 164: "锻造", 333: "附魔", 202: "工程", 182: "草药",
    773: "铭文", 755: "珠宝", 165: "制皮", 186: "采矿", 393: "剥皮",
    197: "裁缝", 185: "烹饪", 129: "急救", 356: "钓鱼", 794: "考古",
}
# Native Trade Goods subclasses from each client's ItemSubClass table.
MATERIAL_SUBCLASSES = {6: 393, 7: 186, 8: 185, 9: 182, 12: 333}
# Raw fish and shellfish can lack crafting tags. Fishing zones and pools were
# checked against AzerothCore WotLK fishing, gameobject and reference loot:
# https://github.com/azerothcore/azerothcore-wotlk/tree/b0049ff41b7eab2f03699eee2c1b6567daf7c2d8/data/sql/base/db_world
# Forever Whimsyfin (251524) is a fish in Item and an ingredient in recipe 1252566.
FISHING_MATERIALS = {
    4603, 6289, 6291, 6303, 6308, 6317, 6358, 6359, 6361, 6362, 6522, 7973, 8365, 8959,
    12238, 13422, 13754, 13755, 13756, 13757, 13758, 13759, 13760, 13888, 13889, 13890,
    13893, 21071, 21153, 24476, 27422, 27425, 27429, 27435, 27437, 27438, 27439, 27515,
    27516, 33823, 33824, 35285, 36781, 40199, 41800, 41801, 41802, 41803, 41805, 41806,
    41807, 41808, 41809, 41810, 41812, 41813, 41814, 43571, 43572, 43646, 43647, 43652,
    45909, 251524,
}


def prr_source_stamp(repo):
    root = repo / PRR_PATH
    source = (root / "SOURCE.json").read_text(encoding="utf-8-sig")
    version = json.loads(source)["version"]
    digest = sha256(source.encode())
    for file in PRR_FILES:
        digest.update(file.encode())
        digest.update((root / file).read_text(encoding="utf-8-sig").encode())
    return f"-- Source: bundled PRR {version} (SHA-256 {digest.hexdigest()})"


def check_prr_materials(repo):
    catalog = repo / "addon/forerver" / MATERIALS_PATH
    if prr_source_stamp(repo) not in catalog.read_text(encoding="utf-8-sig").splitlines():
        raise SystemExit("PRR changed. Regenerate the Forever catalog using the prr-materials skill.")


def prr_materials(repo, materials, item_classes, profession_for, lua_runtime):
    lua = lua_runtime()
    lua.execute("""
        ns = {}
        WoWTools = {prr = {RegisterSource = function(fn) fn("wow_tools", ns) end}}
    """)
    for file in PRR_FILES:
        path = repo / PRR_PATH / file
        lua.execute(path.read_text(encoding="utf-8-sig"), name="@" + str(path))
    ns = lua.globals().ns
    for recipe in ns.Dataflows.RecipeIndex.AllRecipes().values():
        profession = profession_for(recipe.profession)
        if profession and recipe.reagents is not None:
            for reagent in recipe.reagents.values():
                if reagent[1] > 0 and reagent[2] > 0:
                    materials[reagent[1]].add(profession)

    nodes = ns.Database.Gathering
    loot = ns.Database.GatheringWowhead
    gathering = ((nodes.Nodes[nodes.Objects[object_id]].profession, source)
                 for object_id, source in loot.Objects.items() if nodes.Objects[object_id] is not None)
    for profession, source in gathering:
        add_gathering_loot(materials, item_classes, source.loot, profession)
    for source in loot.Npcs.values():
        add_gathering_loot(materials, item_classes, source.loot, 393)


def add_gathering_loot(materials, item_classes, loot, profession):
    for entry in loot.split(";"):
        if entry:
            item = int(entry.split(":", 1)[0])
            # Keep gatherable materials and crafting reagents, excluding incidental drops.
            if item_classes.get(item) in {5, 7} or item in materials:
                materials[item].add(profession)


def generate(tables, flavor, build, repo, lua_runtime=None):
    sources = {}

    def rows(table, locale=None):
        suffix = f"-{locale}" if locale else ""
        path = tables / f"{flavor}-{table}{suffix}.csv"
        url = f"https://wago.tools/db2/{table}/csv?build={build}"
        if locale:
            url += f"&locale={locale}"
        sources[url] = sha256(path.read_bytes()).hexdigest()
        with path.open(encoding="utf-8-sig", newline="") as stream:
            yield from csv.DictReader(stream)

    parents = {int(row["ID"]): int(row["ParentSkillLineID"]) for row in rows("SkillLine")}
    active_professions = {skill for skill in PROFESSIONS if skill in parents}
    def profession_for(skill):
        while parents.get(skill, 0):
            skill = parents[skill]
        if skill in active_professions:
            return skill

    materials = defaultdict(set)
    icons, item_classes = {}, {}
    for row in rows("Item"):
        item = int(row["ID"])
        icons[item] = int(row["IconFileDataID"])
        item_class = int(row["ClassID"])
        item_classes[item] = item_class
        trade_skill = MATERIAL_SUBCLASSES.get(int(row["SubclassID"])) if item_class == 7 else None
        if trade_skill in active_professions:
            materials[item].add(trade_skill)
        if item in FISHING_MATERIALS and 356 in active_professions:
            materials[item].add(356)

    if flavor == "forerver":
        prr_materials(repo, materials, item_classes, profession_for, lua_runtime)
    else:
        spells = defaultdict(set)
        for row in rows("SkillLineAbility"):
            profession = profession_for(int(row["SkillLine"]))
            if profession:
                spells[int(row["Spell"])].add(profession)
        for row in rows("SpellReagents"):
            professions = spells.get(int(row["SpellID"]))
            if professions:
                for slot in range(8):
                    item = int(row[f"Reagent_{slot}"])
                    if item > 0 and item in icons and int(row[f"ReagentCount_{slot}"]) > 0:
                        materials[item].update(professions)

    item_labels = {
        int(row["ID"]): (row["Display_lang"], int(row["OverallQualityID"]))
        for row in rows("ItemSparse", "zhCN") if int(row["ID"]) in materials and row["Display_lang"]
    }
    lines = ["-- Generated by skills/wow-tools/scripts/build_profession_materials.py."]
    if flavor == "forerver":
        lines.append(prr_source_stamp(repo))
    for url, digest in sorted(sources.items()):
        lines.append(f"-- {url} (SHA-256 {digest})")
    lines += ["local module = WoWTools.modules.character_info", "module.materialProfessions = {"]
    for skill, label in PROFESSIONS.items():
        if skill in active_professions:
            lines.append(f'    {{{skill}, "{label}"}},')
    lines += ["}", "module.materialsByItem = {"]
    for item, professions in sorted(materials.items()):
        skills = ", ".join(f"[{skill}]=true" for skill in sorted(professions))
        name, quality = item_labels.get(item, ("", "nil"))
        label = json.dumps(" ".join(name.split()), ensure_ascii=False) if name else "nil"
        icon = icons.get(item, 0)
        icon = icon if icon > 0 else "nil"
        lines.append(f"    [{item}]={{name={label}, icon={icon}, quality={quality}, professions={{{skills}}}}},")
    lines += ["}", ""]
    target = repo / "addon" / flavor / MATERIALS_PATH
    target.write_bytes("\n".join(lines).encode("utf-8"))
    print(f"{flavor}: {len(materials)} materials, {len(active_professions)} professions ({build})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tables", type=Path, help="Directory with client exports, including <flavor>-ItemSparse-zhCN.csv")
    parser.add_argument("--flavor", choices=("all", *BUILDS), default="all")
    parser.add_argument("--lua-module-root", type=Path, help="Directory with the existing lupa.lua51 package")
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    lua_runtime = None
    if args.flavor != "titan":
        if args.lua_module_root:
            sys.path.insert(0, str(args.lua_module_root.resolve()))
        from lupa.lua51 import LuaRuntime
        lua_runtime = LuaRuntime
    for flavor, build in BUILDS.items():
        if args.flavor in ("all", flavor):
            generate(args.tables, flavor, build, repo, lua_runtime)


if __name__ == "__main__":
    main()
