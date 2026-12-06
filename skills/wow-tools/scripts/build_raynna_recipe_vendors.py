"""Build Raynna's offline Forever recipe vendor supplement from pinned inputs."""

import argparse
from collections import defaultdict
import csv
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys


BUILD = '1.60.1.71139'
ITEM_SHA256 = '0f3a75bdd765a2138181e771f68a93be8a0f5124468164c40615b1e664582744'
EFFICIENT_COMMIT = '0b2a341c4e28f2a8a1e1bced558f52327f9ed82c'
VENDOR_FILES = {
    BUILD: 'a5120d82160106ce6f131cf1d7d1e56369aeb90d92240240b927b78cc783dd7f',
    '1.60.1.71037': 'fa17ca4f08e059da99e6e2d79a794019463eff07ef25d3ce7ce35d98c42cd3ae',
    '1.60.1.70959': 'fd8045bbfcea4857748721d4fd752e1298b657c707606ac7d11d4c595ae8e7c3',
    '1.60.1.70862': '7d87dd1b6bfef2236883d07e49fe21f4b1a9437d71aae4a85d470c3196537095',
}
# QuestieDB 1.1.5 Forever baked X-Item-277716-14, see REFERENCE-SOURCES.txt.
QUESTIE_ADDITIONS = {277716: {3168}}
PROF_FILES = {
    'Meta.lua': 'ca0bf36539e34212ad60bb1923502a7120d790b10cbc6aa6bce366072162b256',
    'Sources.lua': '5e7fd3d294b43e284a63442db4acbfc770feb34e623ebc2adf7b5ffe286aaadf',
}
REPO = Path(__file__).resolve().parents[3]
VENDOR_PATH = 'addon/forerver/wow_tools/raynna_bestiary/RecipeVendors.lua'
OUTPUT = REPO / VENDOR_PATH
LEGACY_VENDOR_COMMIT = '8109df69593f26cc678643f341df8e81cb0a3e32'
ITEM_OFFER = re.compile(r'item:(\d+)(?:#\d+)?')


def read_pinned(path, expected):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f'{path} does not match the pinned input SHA256')
    return data.decode('utf-8-sig')


def dungeon_vendor_areas(prof_data, recipe_ids):
    from lupa.lua51 import LuaRuntime

    lua = LuaRuntime()
    lua.execute('DF_NS = { IsForever = true }')
    for filename, fingerprint in PROF_FILES.items():
        lua.execute(read_pinned(prof_data / filename, fingerprint), name=filename)
    data = lua.globals().DF_NS.Data
    if data.meta.contractVersion != 1 or data.meta.branch != 'forever' or data.meta.foreverBuild != BUILD:
        raise ValueError('Unsupported DungeonsForeverProf vendor layout')

    areas = defaultdict(dict)

    def add(item_id, npc_id, area_id):
        if item_id in recipe_ids and isinstance(npc_id, int) and npc_id > 0:
            if not areas[item_id].get(npc_id):
                areas[item_id][npc_id] = area_id or 0

    for item_id, source in data._loaders['sources']().vendorOffers.items():
        for offer in source.offers.values():
            add(item_id, offer.npcID, offer.areaID)

    return areas


def observed_merchants(directory, build, recipe_ids):
    data = json.loads(read_pinned(directory / build / 'vendors.json', VENDOR_FILES[build]))
    meta = data['meta']
    if meta['clientBuild'] != build or meta['product'] != 'wowf' or meta['dataset'] != 'vendors':
        raise ValueError(f'Invalid Forever vendor observations for {build}')

    observations = defaultdict(set)
    for npc_id, vendor in data['vendors'].items():
        for key, offer in vendor.get('entries', {}).items():
            match = ITEM_OFFER.fullmatch(key)
            if not match:
                continue
            item_id = int(match[1])
            if item_id != offer['itemId']:
                raise ValueError(f'Conflicting item ID for vendor {npc_id}, offer {key}')
            if item_id in recipe_ids:
                observations[item_id].add(int(npc_id))
    return observations


def legacy_vendor_areas(recipe_ids):
    from lupa.lua51 import LuaRuntime

    payload = subprocess.check_output(['git', '-C', str(REPO), 'show', f'{LEGACY_VENDOR_COMMIT}:{VENDOR_PATH}'])
    lua = LuaRuntime()
    lua.execute('WoWTools = { raynnaBestiary = { RegisterSource = function(load) data = {}; load("wow_tools", data) end } }')
    lua.execute(payload.decode('utf-8-sig'))
    return {item: {npc: row[1] for npc, row in offers.items() if row[1] > 0 or row[2] is None}
            for item, offers in lua.globals().data.RecipeVendors.items() if item in recipe_ids}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('items', type=Path, help='Wago Item CSV for ' + BUILD)
    parser.add_argument('prof_data', type=Path, help='DungeonsForeverProf 2.0.4 Data directory')
    parser.add_argument('observations', type=Path, help='Pinned Efficient Games data/wowf directory')
    parser.add_argument('--lua-module-root', type=Path)
    parser.add_argument('--output', type=Path, default=OUTPUT)
    args = parser.parse_args()
    if args.lua_module_root:
        sys.path.insert(0, str(args.lua_module_root.resolve()))

    table = csv.DictReader(io.StringIO(read_pinned(args.items, ITEM_SHA256)))
    recipe_ids = {int(row['ID']) for row in table if row['ClassID'] == '9'}
    areas = dungeon_vendor_areas(args.prof_data, recipe_ids)
    legacy_areas = legacy_vendor_areas(recipe_ids)
    observed = observed_merchants(args.observations, BUILD, recipe_ids)
    historical = defaultdict(set)
    for build in VENDOR_FILES:
        if build != BUILD:
            for item_id, npcs in observed_merchants(args.observations, build, recipe_ids).items():
                historical[item_id].update(npcs)
    supplement_ids = areas.keys() | legacy_areas.keys() | observed.keys() | historical.keys() | QUESTIE_ADDITIONS.keys()
    if not supplement_ids <= recipe_ids:
        raise ValueError('A vendor supplement uses a non-recipe item ID')

    lines = [
        'WoWTools.raynnaBestiary.RegisterSource(function(...)',
        '-- Generated by skills/wow-tools/scripts/build_raynna_recipe_vendors.py.',
        f'-- Forever {BUILD}, DungeonsForeverProf 2.0.4, Efficient Games {EFFICIENT_COMMIT}.',
        '-- Item ID -> NPC ID -> {area ID or 0, source (default DF, 1 EG current, 2 EG earlier, 3 Questie, 4 DF earlier)}.',
        'local _, Addon = ...',
        'Addon.RecipeVendors = {',
    ]
    count = 0
    for item_id in sorted(supplement_ids):
        area_by_npc = areas.get(item_id, {})
        earlier_areas = legacy_areas.get(item_id, {})
        sources = dict.fromkeys(earlier_areas, ',4')
        sources.update(dict.fromkeys(historical.get(item_id, ()), ',2'))
        sources.update(dict.fromkeys(area_by_npc, ''))
        sources.update(dict.fromkeys(QUESTIE_ADDITIONS.get(item_id, ()), ',3'))
        sources.update(dict.fromkeys(observed.get(item_id, ()), ',1'))
        entries = [
            f'[{npc_id}]={{{area_by_npc.get(npc_id) or earlier_areas.get(npc_id, 0)}{source}}}'
            for npc_id, source in sorted(sources.items())
        ]
        count += len(entries)
        lines.append(f'    [{item_id}] = {{' + ','.join(entries) + '},')
    lines.extend(('}', 'end)'))
    args.output.write_bytes(('\n'.join(lines) + '\n').encode('utf-8'))
    print(f'{len(recipe_ids)} recipe IDs checked, {len(supplement_ids)} with supplement, {count} vendor links.')


if __name__ == '__main__':
    main()
