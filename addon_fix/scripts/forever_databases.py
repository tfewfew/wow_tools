"""Read-only checks for the Forever PRR and Raynna inputs, independent of addon versions."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / 'addon/forerver/wow_tools'
LOCK = REPO / 'skills/wow-tools/data/forever-databases.json'
SOURCES = {
    'LibProfessionDB': ('curse', 'libprofessiondb'),
    'QuestieDB': ('github', 'Questie/QuestieDB'),
    'NorgannonDB': ('github', 'zmarotrix/NorgannonDB'),
    'EfficientGames': ('tree', 'JIVESCORP/eg-link-output-wowf'),
    'ClassicDB': ('tree', 'cmangos/classic-db'),
}


def read_tree(project):
    # Fetch only commit/tree metadata. History can be backfilled without a new build.
    url = 'https://github.com/' + project
    folder = 'Full_DB' if project == 'cmangos/classic-db' else 'data/wowf'
    with tempfile.TemporaryDirectory(prefix='wow-db-') as temp:
        subprocess.run(['git', 'clone', '--quiet', '--depth=1', '--filter=blob:none', '--no-checkout',
                        url + '.git', temp], capture_output=True, check=True, timeout=90)
        listing = subprocess.check_output(['git', '-C', temp, 'ls-tree', '-r', 'HEAD', folder],
                                          text=True, encoding='utf8', timeout=15)
        commit = subprocess.check_output(['git', '-C', temp, 'rev-parse', 'HEAD'], text=True, timeout=15).strip()
    files = {}
    for line in listing.splitlines():
        info, path = line.split('\t', 1)
        if (re.fullmatch(r'data/wowf/\d+(?:\.\d+)+/(trainers|vendors)\.json', path)
                or re.fullmatch(r'Full_DB/ClassicDB_.*\.sql\.gz', path)):
            files[path.removeprefix('data/wowf/')] = info.split()[-1]
    if not files:
        raise ValueError('No matching database files in ' + project)
    return {'files': files, 'version': commit, 'url': url + '/tree/' + commit + '/' + folder}


def metadata():
    pins = json.loads(LOCK.read_bytes())
    prr = json.loads((ROOT / 'prr/RECIPE-SOURCES.json').read_bytes())
    ray = json.loads((ROOT / 'raynna_bestiary/SOURCE.json').read_bytes())['data']
    if (prr['professionDB'] != pins['professionDB']
            or prr['efficientGames']['commit'] != pins['efficientGames']['commit']
            or prr['refresh']['efficientGamesCommit'] != pins['efficientGames']['commit']
            or prr['refresh']['client'] != pins['client']
            or prr['refresh']['questieVersion'] != ray['QuestieDB']['version']):
        raise ValueError('PRR and Raynna input locks disagree')
    return pins, ray


def validate():
    pins, ray = metadata()
    materials = (ROOT / 'character_info/CharacterData.Materials.lua').read_text('utf8').splitlines()[:5]
    for name in ('forerver-Item.csv', 'forerver-ItemSparse-zhCN.csv', 'forerver-SkillLine.csv'):
        if not any(pins['client'] in line and pins['tables'][name] in line for line in materials):
            raise ValueError('PRR materials have stale client data: ' + name)
    # The client can ship before either observation source publishes its data.
    observations = pins['efficientGames']
    builds = {path.split('/')[0] for path in observations['blobs']}
    for build in builds | {pins['dungeonsForeverProf']['build'], pins['client']}:
        if not re.fullmatch(r'1\.60\.1\.\d+', build) or int(build.split('.')[-1]) > int(pins['client'].split('.')[-1]):
            raise ValueError('Unexpected Forever build: ' + build)
    if not builds or observations['latestBuild'] != max(builds, key=lambda b: int(b.split('.')[-1])):
        raise ValueError('Check the latest Efficient Games observation build')
    for build in builds:
        for kind in ('trainers', 'vendors'):
            if build + '/' + kind + '.json' not in observations['blobs']:
                raise ValueError(f'Missing Forever {build} {kind} snapshot')
    for filename in ray['QuestieDB']['generated']:
        with (ROOT / 'raynna_bestiary' / filename).open(encoding='utf8') as file:
            if ray['QuestieDB']['tocSHA256'] not in file.read(512):
                raise ValueError('Stale Raynna file: ' + filename)
    for path, digest in pins['generated'].items():
        if hashlib.sha256((ROOT / path).read_bytes().replace(b'\r\n', b'\n')).hexdigest() != digest:
            raise ValueError('Rebuild and verify Forever database: ' + path)


def check(report, results, release_for):
    pins, ray = metadata()
    entries = {}

    def add(name, current, release, matches):
        status = 'unverified' if 'error' in release else 'version-match' if matches else 'compare'
        entries['DB/' + name] = dict(release, installed=current, status=status)

    for name, source in SOURCES.items():
        result = release_for(results[source], 'forerver', False)
        if source[0] == 'tree':
            if name == 'ClassicDB':
                fixed = pins['classicDB']
                expected = {fixed['file']: fixed['blob']}
                current = fixed['blob']
            else:
                expected = pins['efficientGames']['blobs']
                current = pins['efficientGames']['commit']
            files = result.get('files', {})
            summary = {k: v for k, v in result.items() if k != 'files'}
            if files:
                summary['changedFiles'] = sorted(k for k in files.keys() | expected.keys()
                                                 if files.get(k) != expected.get(k))
            add(name, current, summary, files == expected)
        elif name == 'LibProfessionDB':
            fixed = pins['professionDB']
            add(name, fixed['version'], result, fixed['release'].endswith('/' + str(result.get('fileId'))))
        else:
            version = ray[name]['version']
            add(name, version, result, result.get('version', '').lstrip('v') == version)

    build = report.get('clientVersion')
    add('ClientTables', pins['client'], {'version': build, 'url': 'https://wago.tools/db2/'} if build else
        {'error': 'Missing Forever client build'}, build == pins['client'])
    prof = pins['dungeonsForeverProf']
    try:
        root = Path(report['addonsRoot'])
        for name, directory, expected in [
                ('DungeonsForeverProf', root / 'DungeonsForeverProf/Data', prof['files']),
                ('QuestieDB-TOC', root / 'QuestieDB', {'QuestieDB_Forever.toc': ray['QuestieDB']['tocSHA256']})]:
            try:
                actual = {file: hashlib.sha256((directory / file).read_bytes()).hexdigest() for file in expected}
                add(name, 'pinned', {'version': 'installed', 'url': str(directory), 'sha256': actual}, actual == expected)
            except OSError as exc:
                add(name, 'pinned', {'error': str(exc)}, False)
    except (TypeError, KeyError):
        add('InstalledInputs', 'pinned', {'error': 'Missing AddOns directory'}, False)
    return entries
