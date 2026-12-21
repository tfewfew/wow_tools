"""Refresh the audited Forever data without repeating or discarding historical reviews."""
import argparse
import base64
import csv
from collections import Counter, defaultdict
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import zipfile

from build_prr_recipe_details import PROFESSIONS, TRAINER_SKILL_NAMES, lua, teaching_item_index, write_utf8

REPO = Path(__file__).resolve().parents[3]
ROOT = REPO / 'addon/forerver/wow_tools'
PINS = json.loads((REPO / 'skills/wow-tools/data/forever-databases.json').read_bytes())
RAY = json.loads((ROOT / 'raynna_bestiary/SOURCE.json').read_bytes())['data']['QuestieDB']
FACTIONS = {'A': 'Alliance', 'H': 'Horde', 'AH': 'Neutral'}


def checked(path, expected):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f'Unexpected input: {path}')
    return data


def observations(directory, kind):
    for relative, blob in sorted(PINS['efficientGames']['blobs'].items()):
        build, file = relative.split('/')
        if file != kind + '.json':
            continue
        data = (directory / relative).read_bytes()
        if hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest() != blob:
            raise ValueError('Unexpected Efficient Games blob ' + relative)
        snapshot = json.loads(data)
        meta = snapshot['meta']
        if (meta['product'], meta['clientBuild'], meta['dataset'], meta['schemaVersion']) != ('wowf', build, kind, 1):
            raise ValueError('Unexpected dataset identity ' + relative)
        yield build, snapshot[kind]


def baseline(relative):
    source = PINS['baseline'] + ':addon/forerver/wow_tools/prr/' + relative
    return subprocess.check_output(['git', '-C', str(REPO), 'show', source]).decode('utf-8-sig')


def profession_db(archive, runtime):
    # Only the locale-independent Forever core is applicable. The library's
    # cross-expansion teacher lists are not observations on this client.
    runtime.execute("""
        local lib = {}
        function LibStub() return lib end
        function lib:IsGameVersion(v) return v == 'Forever' end
        core, borrowed = {}, {}
        function lib:LoadCore(profession, rows)
            for id, row in pairs(rows) do row.profession = profession; core[id] = row end
        end
        function lib:LoadBorrowed(field, donor, ids)
            if field == 'requiredSkill' then for _, id in ipairs(ids) do borrowed[id] = donor end end
        end
        function lib:LoadEnchantsCore() end
    """)
    for name in PROFESSIONS:
        runtime.execute(archive.read('ProfessionDB/Data/Forever/_core/' + name + '.lua'))
    return runtime.globals().core, runtime.globals().borrowed


def additions(tables, ns, core, borrowed, previous):
    # New library rows require an exact client teaching spell, output and reagent match.
    items = {int(row['ID']): row for row in tables['ItemSparse']}
    taught = teaching_item_index(tables)
    products = {int(row['SpellID']): int(row['EffectItemType']) for row in tables['SpellEffect']
                if int(row['Effect']) == 24}
    reagents = {int(row['SpellID']): {int(row[f'Reagent_{i}']): int(row[f'ReagentCount_{i}'])
                                    for i in range(8) if int(row[f'Reagent_{i}']) > 0}
                for row in tables['SpellReagents']}
    ranges = {(int(row['Spell']), int(row['SkillLine'])): (int(row['TrivialSkillLineRankLow']),
                                                         int(row['TrivialSkillLineRankHigh']))
              for row in tables['SkillLineAbility']}
    result = {}
    for spell, row in sorted(core.items()):
        if ns.Database.Recipes[spell] or previous[spell]:
            continue
        book = items[row.itemId]
        rank = int(book['RequiredSkillRank'])
        yellow, gray = ranges[spell, row.profession]
        if (borrowed[spell] or row.teaches != spell or row.itemId not in taught[spell]
                or products.get(spell) != row.craftedItemId or not row.craftedItemId
                or int(book['RequiredSkill']) != row.profession or rank != row.requiredSkill
                or not 0 < rank <= yellow <= gray or reagents[spell] != dict(row.reagents.items())):
            raise ValueError(f'Check library recipe {spell} against the current client')
        material = ','.join(f'{k}:{v}' for k, v in sorted(reagents[spell].items()))
        result[spell] = dict(item=row.craftedItemId, profession=row.profession, skill=rank,
                             yellow=yellow, gray=gray, reagents=material, recipeItem=row.itemId,
                             recipeItemBound=book['Bonding'] == '1')
    return result


def npc_fields(toc):
    import cbor2
    encoded = re.findall(rb'^## X-Npc-(\d+)-(S|1|13): ([^\r\n]+)', toc, re.M)
    rows = defaultdict(dict)
    for npc, key, value in encoded:
        if key == b'S':
            row = cbor2.loads(base64.b64decode(value))
            rows[int(npc)].update(row if isinstance(row, dict) else dict(enumerate(row, 1)))
        else:
            rows[int(npc)][int(key)] = cbor2.loads(base64.b64decode(value))
    return rows


def read_trainers(directory, ns):
    teachers, positions = defaultdict(set), {}
    for build, trainers in observations(directory, 'trainers'):
        for key, npc in trainers.items():
            if not npc.get('tradeskill'):
                continue
            for spell, service in npc.get('services', {}).items():
                spell, npc_id = int(spell), int(key)
                recipe = ns.Database.Recipes[spell]
                if (not recipe or service.get('spellId') != spell or service.get('step')
                        or service.get('skillRank', 0) <= 0
                        or service.get('skill') not in TRAINER_SKILL_NAMES.get(recipe.profession, set())):
                    continue
                teachers[spell].add(npc_id)
                for pos in npc.get('positions', []):
                    if pos.get('uiMap') and all(0 <= pos[k] <= 1 for k in ('mapX', 'mapY')):
                        positions[npc_id] = dict(mapID=pos['uiMap'], x=pos['mapX'], y=pos['mapY'])
                        break
    return teachers, positions


def refresh(directory):
    from lupa.lua51 import LuaRuntime
    target = ROOT / 'prr'
    audit = json.loads(baseline('RECIPE-SOURCES.json'))
    original = baseline('database/recipe_details.lua')
    tables = {}
    for name, sha in PINS['tables'].items():
        data = checked(directory / name, sha)
        key = name.removeprefix('forerver-').split('.')[0].removesuffix('-zhCN')
        tables[key] = list(csv.DictReader(io.StringIO(data.decode('utf-8-sig'))))
    archive = zipfile.ZipFile(io.BytesIO(checked(directory / 'prof.zip', PINS['professionDB']['packageSHA256'])))
    runtime = LuaRuntime()
    runtime.execute("""ns = {Database = {}, Constants = {HIDDEN_PROFESSIONS = {}},
        db = {scanned = {}, fixes = {}, settings = {developer = true}}}
        WoWTools = {prr = {RegisterSource = function(fn) fn('wow_tools', ns) end}}""")
    for path in ['database/recipes.lua', 'database/fixes.lua', 'database/trainers.lua', 'dataflows/recipe_index.lua']:
        runtime.execute((target / path).read_bytes())
    runtime.execute(original)
    ns = runtime.globals().ns
    core, borrowed = profession_db(archive, runtime)
    previous_archive = zipfile.ZipFile(io.BytesIO(checked(directory / 'old.zip', audit['professionDB']['packageSHA256'])))
    previous, _ = profession_db(previous_archive, LuaRuntime())
    extra = additions(tables, ns, core, borrowed, previous)
    teachers, positions = read_trainers(directory, ns)
    with zipfile.ZipFile(io.BytesIO(checked(directory / 'quest.zip', RAY['packageSHA256']))) as questie:
        toc = questie.read('QuestieDB/QuestieDB_Forever.toc')
    if hashlib.sha256(toc).hexdigest() != RAY['tocSHA256']:
        raise ValueError('Wrong QuestieDB Forever TOC')
    fields = npc_fields(toc)
    verification = audit['learningVerification']
    factions = verification['trainerFactions']['records']
    details = {k: {name: value for name, value in row.items() if name != 'trainers'}
               for k, row in ns.Database.RecipeDetails.items()}
    trainers = {}
    for npc, info in ns.Database.Trainers.items():
        trainers[npc] = {k: info[k] for k in ('name', 'mapID', 'x', 'y', 'faction') if info[k] is not None}
    added = {}
    for spell, row in ns.Database.RecipeDetails.items():
        if row.trainers:
            previous = {t.npcID for t in row.trainers.values()}
            if teachers[spell] - previous:
                added[spell] = sorted(teachers[spell] - previous)
            teachers[spell].update(previous)
        if any(hasattr(v, 'items') for v in details[spell].values()):
            raise ValueError(f'Review nested baseline fields for {spell}')
    for spell, ids in teachers.items():
        if not ns.Database.RecipeDetails[spell] or not ns.Database.RecipeDetails[spell].trainers:
            added[spell] = sorted(ids)
        details.setdefault(spell, {})['trainers'] = [{'npcID': i} for i in sorted(ids)]
        for npc in sorted(ids - trainers.keys()):
            row = fields[npc]
            faction = (row.get(13) or b'').decode()
            # Questie has no friendlyToFaction on Gur'dok. PRR lists both factions.
            if npc == 256658 and not faction and ns.Database.ProfessionTrainers.Npcs[npc].faction == '':
                faction = 'AH'
            trainers[npc] = dict(name=row[1].decode(), **positions[npc], faction=FACTIONS[faction])
            factions[str(npc)] = faction
    promoted = 0
    for record in verification['referenceTrainers']:
        old = set(record['rejectedCrossExpansionNPCIDs'])
        verified = old & teachers.get(record['spellID'], set())
        if verified:
            record['verifiedForeverNPCIDs'] = sorted(verified)
            record['rejectedCrossExpansionNPCIDs'] = sorted(old - verified)
            promoted += len(verified)
    coverage = audit['coverage']
    coverage['learningVerification']['referencePairsVerified'] += promoted
    coverage['learningVerification']['rejectedReferencePairs'] -= promoted
    coverage.update(recipes=len(details), trainers=len(trainers), trainerRecipes=len(teachers),
                    trainerFactions=dict(Counter(t['faction'] for t in trainers.values())))
    audit['updatedAt'] = PINS['updatedAt']
    audit['historicalProfessionDB'] = audit['professionDB']
    audit['professionDB'] = PINS['professionDB']
    audit['historicalEfficientGames'] = audit['efficientGames']
    audit['efficientGames'] = dict(audit['efficientGames'], commit=PINS['efficientGames']['commit'],
                                   inputs={'data/wowf/' + name: hashlib.sha256((directory / name).read_bytes()).hexdigest()
                                           for name in PINS['efficientGames']['blobs'] if name.endswith('/trainers.json')})
    audit['refresh'] = dict(baseline=PINS['baseline'], client=PINS['client'], inputs='skills/wow-tools/data/forever-databases.json',
                            efficientGamesCommit=PINS['efficientGames']['commit'], addedTrainers=added,
                            promotedPairs=promoted, addedRecipes=sorted(extra), questieVersion=RAY['version'],
                            factionSource='Npc fields 1 and 13, with PRR ProfessionTrainers neutral fallback for 256658')
    lines = original.split('ns.Database.RecipeDetails =')[0].replace('LibProfessionDB MIT', 'LibProfessionDB (historic MIT, current GPL-3.0)')
    lines += '-- Refreshed by skills/wow-tools/scripts/refresh_forever_data.py.\n'
    for spell, row in extra.items():
        lines += f'ns.Database.Recipes[{spell}] = ns.Database.Recipes[{spell}] or {lua(row)}\n'
    for name, records in [('RecipeDetails', details), ('Trainers', trainers)]:
        lines += 'ns.Database.' + name + ' = {\n'
        for key, row in sorted(records.items()):
            lines += f'    [{key}] = {lua(dict(sorted(row.items())) if name == "RecipeDetails" else row)},\n'
        lines += '}\n'
    lines += 'ns.Database.RecipeCalibration =' + original.split('ns.Database.RecipeCalibration =')[1]
    write_utf8(target / 'database/recipe_details.lua', lines)
    write_utf8(target / 'RECIPE-SOURCES.json', json.dumps(audit, ensure_ascii=False, indent=2) + '\n')
    write_utf8(target / 'LICENSE-ProfessionDB-GPL.txt', archive.read('ProfessionDB/LICENSE').decode().replace('\r\n', '\n').rstrip() + '\n')
    print(len(extra), 'new recipes,', sum(map(len, added.values())), 'new trainer pairs,', len(trainers), 'teachers')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--lua-module-root', type=Path)
    args = parser.parse_args()
    if args.lua_module_root:
        sys.path.insert(0, str(args.lua_module_root.resolve()))
    refresh(args.directory)
