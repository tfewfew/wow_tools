"""Compile sources and initialize client API contracts."""

import argparse
import ast
from pathlib import Path
import sys
import xml.etree.ElementTree as ET


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--lua-module-root', type=Path)
    parser.add_argument('--addon-fix-addons-root', '--dungeons-forever-addons-root', dest='addon_fix_addons_root', type=Path)
    parser.add_argument('--addon-fix-flavor', choices=['titan', 'forerver'], default='forerver')
    parser.add_argument('--installed-client', action='append', nargs=2, default=[], metavar=('FLAVOR', 'ADDONS'))
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[3]
    if args.lua_module_root:
        sys.path.insert(0, str(args.lua_module_root.resolve()))
    try:
        from lupa.lua51 import LuaRuntime
    except ImportError as error:
        raise SystemExit('Lua 5.1 is required. Select an existing lupa.lua51 installation with --lua-module-root.') from error

    python_files = list((repo / 'tools/wowAuto/character-create').glob('*.py'))
    python_files += list((repo / 'tools/IconMaker/src').rglob('*.py'))
    python_files += list((repo / 'tools/QuestEchoVoice/src').glob('*.py'))
    python_files += list(Path(__file__).parent.glob('*.py'))
    python_files += list((repo / 'addon_fix/scripts').glob('*.py'))
    for path in python_files:
        ast.parse(path.read_text(encoding='utf-8-sig'), filename=str(path))
    print(f'PASS: Python syntax and AST ({len(python_files)} files).')
    from third_party_catalog import sync_catalogs
    sync_catalogs(repo)
    print('PASS: third-party maintenance tables and runtime version/date catalogs.')
    from build_profession_materials import check_prr_materials
    check_prr_materials(repo)
    print('PASS: offline material catalog matches the bundled PRR revision.')

    compiler = LuaRuntime().eval('''function(source, name)
        local chunk, message = loadstring(source, name)
        assert(chunk, message)
    end''')
    sys.path.insert(0, str(repo / 'addon_fix/scripts'))
    import registry as addon_fix_registry
    import upstream
    upstream.validate_sources()
    sys.path.insert(0, str(repo / 'skills/wow-tools/tests'))
    from patch_probe_contracts import check_patch_probe
    check_patch_probe()
    print('PASS: patch context, reverse detection, CRLF, staging hashes and conflict checks.')
    if args.addon_fix_addons_root:
        args.installed_client.append((args.addon_fix_flavor, args.addon_fix_addons_root))
    # validate_installed loads the registry for its own client.
    for flavor in addon_fix_registry.INTERFACES.keys() - {client for client, _ in args.installed_client}:
        addon_fix_registry.load_mapping(flavor)
    for flavor, directory in args.installed_client:
        root = Path(directory).resolve()
        if flavor not in addon_fix_registry.INTERFACES or not root.is_dir():
            parser.error(f'Invalid installed client: {flavor} {root}')
        count = addon_fix_registry.validate_installed(flavor, root, compiler)
        print(f'PASS: addon_fix installed Lua syntax, TOC dependencies and {flavor} interfaces ({count} files).')
        questie = root / 'Questie'
        if (questie / 'Modules/QuestieProfessions.lua').is_file():
            runtime = LuaRuntime()
            runtime.globals().TEST_QUESTIE_ROOT = questie.as_posix()
            runtime.globals().TEST_FLAVOR = flavor
            fixture = repo / 'addon/tests/QuestieProfessions.Interfaces.lua'
            runtime.execute(fixture.read_text(encoding='utf-8-sig'), name='@' + str(fixture))
        questie_trace = root / 'QuestieTrace'
        if flavor == 'forerver' and (questie_trace / 'Modules/Trackers/SkillLines.lua').is_file():
            runtime = LuaRuntime()
            runtime.globals().TEST_QUESTIETRACE_ROOT = questie_trace.as_posix()
            fixture = repo / 'addon/tests/QuestieTraceSkills.Interfaces.lua'
            runtime.execute(fixture.read_text(encoding='utf-8-sig'), name='@' + str(fixture))
    print('PASS: addon_fix source bindings, server mappings, plugin ownership and patch hashes.')
    lua_count = xml_count = inline_count = 0
    for flavor, interface in [('titan', '38002'), ('forerver', '16001')]:
        addon = repo / 'addon' / flavor / 'wow_tools'
        toc = (addon / 'wow_tools.toc').read_text(encoding='utf-8-sig')
        metadata = dict(line[3:].split(':', 1) for line in toc.splitlines() if line.startswith('## ') and ':' in line)
        assert metadata['Interface'].strip() == interface, f'{flavor} TOC interface mismatch'
        for line in toc.splitlines():
            relative = line.strip()
            if relative and not relative.startswith('#'):
                assert (addon / relative.replace('\\', '/')).is_file(), f'Missing TOC dependency {flavor}/{relative}'
        for path in addon.rglob('*.lua'):
            compiler(path.read_text(encoding='utf-8-sig'), '@' + str(path))
            lua_count += 1
        for path in addon.rglob('*.xml'):
            tree = ET.parse(path)
            xml_count += 1
            for node in tree.iter():
                tag = node.tag.rsplit('}', 1)[-1]
                if tag in ('Script', 'Include') and node.get('file'):
                    child = path.parent / node.get('file').replace('\\', '/')
                    assert child.is_file(), f'Missing XML dependency {child}'
                if tag == 'Scripts':
                    for handler in node:
                        body = ''.join(handler.itertext()).strip()
                        if body:
                            compiler('return function(self, ...)\n' + body + '\nend', '@' + str(path))
                            inline_count += 1
        for fixture in ['TitanCompatibility.Tests.lua' if flavor == 'titan' else 'ForeverCompatibility.Tests.lua',
                        'LsToastsLibraries.Tests.lua', 'LsToasts.Interfaces.lua', 'CharacterRecord.Interfaces.lua',
                        'ChatItemHover.Interfaces.lua', 'AuctionVendorPrice.Interfaces.lua']:
            runtime = LuaRuntime()
            runtime.globals().TEST_ROOT = repo.as_posix()
            runtime.globals().TEST_FLAVOR = flavor
            path = repo / 'addon/tests' / fixture
            runtime.execute(path.read_text(encoding='utf-8-sig'), name='@' + str(path))
        runtime = LuaRuntime()
        runtime.globals().TEST_ROOT = repo.as_posix()
        runtime.globals().TEST_FLAVOR = flavor
        runtime.globals().TEST_THIRD_PARTY_DISABLED = True
        runtime.globals().TEST_PROFESSIONS_PRELOADED = flavor == 'forerver'
        path = repo / 'addon/tests/ForeverCompatibility.Tests.lua'
        runtime.execute(path.read_text(encoding='utf-8-sig'), name='@' + str(path))
        if flavor == 'forerver':
            runtime = LuaRuntime()
            runtime.globals().TEST_ROOT = repo.as_posix()
            runtime.globals().TEST_FLAVOR = flavor
            runtime.globals().TEST_PLUGIN_LANGUAGE = 'en'
            runtime.globals().TEST_PROFESSIONS_PRELOADED = True
            runtime.execute(path.read_text(encoding='utf-8-sig'), name='@' + str(path))
            runtime = LuaRuntime()
            runtime.globals().TEST_ROOT = repo.as_posix()
            runtime.globals().TEST_FLAVOR = flavor
            runtime.globals().TEST_PRR_AUTO_LANGUAGE = True
            runtime.execute(path.read_text(encoding='utf-8-sig'), name='@' + str(path))
    for path in (repo / 'addon/tests').glob('*.lua'):
        compiler(path.read_text(encoding='utf-8-sig'), '@' + str(path))
        lua_count += 1
    for fixture in ['BagIntegration.Interfaces.lua', 'CategoryCollapse.Interfaces.lua', 'PrrDatabase.Interfaces.lua']:
        runtime = LuaRuntime()
        runtime.globals().TEST_ROOT = repo.as_posix()
        path = repo / 'addon/tests' / fixture
        runtime.execute(path.read_text(encoding='utf-8-sig'), name='@' + str(path))
    print(f'PASS: Lua 5.1 compilation ({lua_count} files), XML/dependencies ({xml_count} files), inline Lua ({inline_count} handlers).')


if __name__ == '__main__':
    main()
