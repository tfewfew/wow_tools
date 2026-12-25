"""Read stable release metadata once per source for a repair batch. Never install packages."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
from threading import Lock
from urllib.parse import unquote
import forever_databases

SCRIPTS = Path(__file__).resolve().parents[2] / 'skills/wow-tools/scripts'
sys.path.insert(0, str(SCRIPTS))
from third_party_catalog import read_catalog

CLIENTS = {'titan': ('classic_titan', '3.80.2'), 'forerver': ('forever', '1.60.1')}
QUESTECHO = 'LeySure/QuestEcho-Forever'
# Requests are limited to maintained public projects. Never send local directory names.
GITHUB = {
    'Clean Icons': 'AcidWeb/Clean-Icons-Mechagnome-Edition',
    'ls_toasts': 'ls-/ls_Toasts', 'forever_faces': 'sorrow8/forever-3d-portraits',
    'pet_xp_bar': 'DustinChecketts/PetXPBarPlus',
    'DBM-Core': 'DeadlyBossMods/DeadlyBossMods', 'DBM-Party-Vanilla': 'DeadlyBossMods/DBM-Dungeons',
    'DBM-FlightTimers': 'DeadlyBossMods/DBM-FlightTimers', 'DBM-PvP': 'DeadlyBossMods/DBM-PvP',
    'DBM-Raids-BC': 'DeadlyBossMods/DBM-BurningCrusade', 'DBM-Raids-WoTLK': 'DeadlyBossMods/DBM-WotLK',
    'QuestieDB': 'Questie/QuestieDB', 'QuestieTrace': 'Questie/QuestieTrace',
    'OpenMap': 'openmap-world/openmap', 'TinyTooltip': 'notBrian2/TinyTooltip-Forever',
    'WeakAuras': 'WeakAuras/WeakAuras2', 'BGNext': 'pitcn/bgnext',
}
CURSE = {
    'prr': 'prr', 'raynna_bestiary': '1801816', 'better_vendor_ui': 'better-vendor-ui', 'lueur': 'lueur',
    'Questie': 'questie', 'QuestEcho': 'questecho', '!Pig': 'pig', 'JTCM': 'jtcm',
    'DBM-Raids-Vanilla': 'dbm-vanilla', 'DungeonsForever': 'dungeonsforever',
    'GatherLite': 'gatherlite', 'RareScanner': 'rarescanner', 'Accountant_Classic': 'accountant-classic',
    'Plater': 'plater-nameplates', 'DialogueUI': 'dialogueui', 'EasyFrames': 'easy-frames',
    'SpeedyAutoLoot': 'speedyautoloot', 'GoodRange': '1740353', 'ForeverBestiary': '1712376',
    'WhisperMessenger': '1494311', 'TotemTimers': '6384', 'XanDurability': '28561',
    'TitanBistooltip': 'titanbistooltip', 'GatherMate2': '405809', 'Auctionator': 'auctionator',
    'ClassicItemBorders': 'classic-item-borders', 'CandyBuckets': 'candy-buckets',
    'GatherBot': '487909', 'NoWCL': 'nowcl',
}
# Module names belonging to the same distribution share its release, not a second query.
FAMILIES = {
    'DungeonsForever': ('DungeonsForever', 'DF_CNLocale'), 'ForeverBestiary': ('ForeverBestiary',),
    'DBM-Core': ('DBM-GUI', 'DBM-StatusBarTimers', 'DBM-VPVEM', 'DBM-Midnight', 'DBM-Lairs-Midnight',
                 'DBM-Raids-Midnight', 'DBM-Brawlers'),
    'DBM-Party-Vanilla': ('DBM-Party-', 'DBM-WorldEvents', 'DBM-Delves-', 'DBM-Challenges'),
    'DBM-Raids-BC': ('DBM-Outlands',),
    'TitanBistooltip': ('TitanBistooltip_',), 'WeakAuras': ('WeakAuras',),
    'LycheeGroupForever': ('LycheeGroupForever_Group', 'LycheeGroupForever_Notes', 'LycheeGroupForever_UI'),
    'NoWCL': ('NoWCL_History',), 'Combuctor': ('Combuctor_Config',),
}


def request(url, *, redirect=False, timeout=12, connect_timeout=4):
    # Use the public release redirect even when anonymous GitHub API quota is exhausted.
    args = ['curl.exe', '-q', '-fsSL', '--proto', '=https', '--proto-redir', '=https',
            '--connect-timeout', str(connect_timeout), '--max-time', str(timeout), '--max-filesize', '16777216']
    if redirect:
        args += ['--head', '--output', 'NUL', '--write-out', '%{url_effective}']
    return subprocess.check_output(args + [url], stderr=subprocess.PIPE, timeout=timeout + 3)


# Both QuestEcho lookups can run concurrently in the same repair batch.
_questecho_lock = Lock()


@lru_cache(maxsize=1)
def _questecho_tags():
    base = f'https://github.com/{QUESTECHO}/releases'
    page = request(base).decode()
    # Only inspect the asset links of published releases, not tags mentioned in notes.
    pattern = re.compile(re.escape(base) + r'/expanded_assets/([\w.-]+)"')
    return [match[1] for section in page.split('<section')
            if '>Pre-release<' not in section and (match := pattern.search(section))]


def questecho_tags(pattern):
    with _questecho_lock:
        tags = _questecho_tags()
    return [tag for tag in tags if re.fullmatch(pattern, tag)]


def github(project):
    base = f'https://github.com/{project}/releases/'
    url = request(base + 'latest', redirect=True).decode()
    if not url.startswith(base + 'tag/'):
        raise ValueError('No stable release tag')
    tag = url[len(base + 'tag/'):]
    if project == QUESTECHO and not re.fullmatch(r'[vV]?\d+\.\d+\.\d+', tag):
        # The latest release can be a dialect pack or a separate data update.
        tags = questecho_tags(r'[vV]?\d+\.\d+\.\d+')
        if not tags:
            raise ValueError('Check the QuestEcho main addon releases manually')
        tag = max(tags, key=lambda value: tuple(map(int, value.lstrip('vV').split('.'))))
        url = base + 'tag/' + tag
    result = {'version': unquote(tag), 'url': url}
    if project == GITHUB['Clean Icons']:
        assets = request(base + 'expanded_assets/' + tag).decode()
        hashes = set(re.findall(r'sha256:([a-f0-9]{64})', assets))
        if len(hashes) != 1:
            raise ValueError('Verify icon archive digest manually')
        result['sha256'] = hashes.pop()
    return result


def mandarin_audio(project):
    base = f'https://github.com/{project}/releases'
    tags = questecho_tags(r'zhcn-\d{8}')
    if not tags:
        raise ValueError('Check the QuestEcho Mandarin audio releases manually')
    tag = max(tags)
    version = datetime.strptime(tag, 'zhcn-%Y%m%d').strftime('%Y.%m.%d')
    assets = request(f'{base}/expanded_assets/{tag}').decode()
    prefix = f'/{project}/releases/download/{tag}/QuestEchoData-zhCN-{version}.zip'
    parts = []
    for entry in assets.split('href="')[1:]:
        path = entry.partition('"')[0]
        if not re.fullmatch(re.escape(prefix) + r'(?:\.\d{3})?', path):
            continue
        digest = re.search(r'sha256:([a-f0-9]{64})', entry)
        if not digest:
            raise ValueError('Missing QuestEcho audio digest')
        parts.append({'url': 'https://github.com' + path, 'sha256': digest[1]})
    parts.sort(key=lambda item: item['url'])
    suffixes = [part['url'].split('.zip')[-1] for part in parts]
    if not parts or (suffixes != [''] and suffixes != [f'.{n+1:03d}' for n in range(len(parts))]):
        raise ValueError('Check the QuestEcho Mandarin archive parts')
    return {'version': version, 'url': f'{base}/tag/{tag}', 'parts': parts}


def bigfoot(branch):
    base = f'https://gitee.com/bigfoot-wow/{branch}/releases'
    page = request(base).decode()
    version = re.search(r'/releases/tag/([0-9.]+)["\']', page)
    if not version:
        raise ValueError('Missing BigFoot release')
    tag = version[1]
    prefix = f'{base}/download/{tag}/'
    data = json.loads(request(prefix + 'manifest.json'))
    if data['flavor'] != branch or data['version'] != tag:
        raise ValueError('Unexpected BigFoot release or client')
    files = request(prefix + 'files.json')
    if len(files) != data['files']['size'] or hashlib.md5(files).hexdigest() != data['files']['md5']:
        raise ValueError('Invalid BigFoot inventory digest')
    modules = {p.split('/')[2] for p in json.loads(files)['files'] if p.startswith('Interface/AddOns/')}
    return {'version': tag, 'url': base + '/tag/' + tag, 'commit': data['commit'],
            'md5': data['full']['md5'], 'modules': sorted(modules)}


def curse(project):
    path = project if project.isdigit() else 'wow/addons/' + project
    # CFWidget returns the full file history. Allow slow responses to finish in the shared batch.
    data = json.loads(request('https://api.cfwidget.com/' + path, timeout=55, connect_timeout=10))
    releases = [f for f in data['files'] if f['type'] == 'release']
    return sorted(releases, key=lambda f: f['uploaded_at'], reverse=True)


def author_toc(project):
    # The author can publish ahead of the CurseForge mirror. Surface both for source review.
    if project == 'Follen/LycheeGroupForever':
        path = 'main/addon/LycheeGroupForever/LycheeGroupForever.toc'
    else:
        path = 'master/DungeonsForever/DungeonsForever.toc'
    url = f'https://raw.githubusercontent.com/{project}/{path}'
    text = request(url).decode('utf-8-sig')
    version = re.search(r'(?m)^## Version:\s*(\d+\.\d+\.\d+)\s*$', text)
    if not version or not re.search(r'(?m)^## Interface:.*\b16001\b', text):
        raise ValueError('Check the author TOC and supported clients')
    return {'version': version[1], 'url': url}


def fetch(source):
    provider, project = source
    try:
        return {'github': github, 'bigfoot': bigfoot, 'curse': curse, 'toc': author_toc,
                'tree': forever_databases.read_tree, 'mandarin': mandarin_audio}[provider](project)
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError, IndexError) as exc:
        return {'error': str(exc)[:300]}


def resolve(name, flavor):
    if name == 'LycheeGroupForever' and flavor == 'forerver':
        # The author publishes a versioned TOC without GitHub release tags.
        return 'toc', 'Follen/LycheeGroupForever'
    if name == 'QuestEchoData-zhCN':
        return 'mandarin', QUESTECHO
    if name == 'bigfoot_channel':
        return 'bigfoot', CLIENTS[flavor][0]
    if name in GITHUB and not (name == 'TinyTooltip' and flavor == 'titan'):
        return 'github', GITHUB[name]
    if name in CURSE:
        return 'curse', CURSE[name]
    return None


def verified_packages(flavor):
    mapping = Path(__file__).resolve().parents[1] / flavor / 'mapping.json'
    return json.loads(mapping.read_bytes()).get('verifiedPackages', {})


def package_fingerprint(addons_root, flavor, name, package):
    """Compare shipped files, normalizing only the exact local fixes for this release."""
    originals = {}
    for relative in package['manifests']:
        path = Path(__file__).resolve().parents[1] / flavor / name / relative
        for item in json.loads(path.read_bytes())['files']:
            originals[item['path'], item['patchedSha256']] = item['originalSha256']
    root = Path(addons_root)
    files = sorted(p.relative_to(root).as_posix() for p in (root / name).rglob('*') if p.is_file())
    digest = hashlib.sha256()
    for relative in files:
        if relative == f'{name}/dd_author.toc':  # channel marker outside the release
            continue
        actual = hashlib.sha256((root / relative).read_bytes()).hexdigest()
        original = originals.get((relative, actual), actual)
        digest.update(f'{relative}\0{original}\n'.encode())
    return digest.hexdigest()


def validate_sources():
    """Validate the catalog-to-provider bindings without querying the network."""
    forever_databases.validate()
    for flavor in CLIENTS:
        table = SCRIPTS.parents[2] / 'addon' / flavor / 'THIRD_PARTY.md'
        for name in read_catalog(table):
            if not resolve(name, flavor):
                raise ValueError(f'Missing third-party source for {flavor}/{name}')
        for name, package in verified_packages(flavor).items():
            if (name not in CURSE or not package['version'] or not package['filename']
                    or not isinstance(package['fileId'], int) or not package['fileId']
                    or not all(re.fullmatch('[0-9a-f]{64}', package[key])
                               for key in ('filesSha256', 'packageSha256'))):
                raise ValueError(f'Invalid release identity for {flavor}/{name}')


def release_for(result, flavor, embedded):
    if not isinstance(result, list):
        return result
    client = CLIENTS[flavor][1]
    # Adopted components can target another client upstream. The host port still needs review.
    item = next((f for f in result if embedded or client in f['versions']), None)
    if item is None:
        return {'error': f'No matching stable release for {client}'}
    return {'version': item['display'], 'url': item['url'], 'fileId': item['id'],
            'filename': item['name'], 'clients': item['versions']}


def check(reports):
    _questecho_tags.cache_clear()
    plans = {}
    sources = set()
    for report in reports:
        flavor = report['client']
        root = SCRIPTS.parents[2] / 'addon' / flavor
        catalog = read_catalog(root / 'THIRD_PARTY.md')
        icons = json.loads((SCRIPTS / 'clean-icons-release.json').read_bytes())
        versions = {k: v['version'] for k, v in report['installed'].items() if k != 'wow_tools'}
        versions.update({k: v['version'] for k, v in catalog.items()})
        versions['Clean Icons'] = icons['version']
        lookup = {name: resolve(name, flavor) for name in versions}
        plans[flavor] = (versions, catalog, lookup, icons, root, report.get('addonsRoot'))
        sources.update(filter(None, lookup.values()))
        if 'QuestEcho' in versions:
            sources.add(('github', QUESTECHO))
        if flavor == 'forerver':
            sources.update(forever_databases.SOURCES.values())
        if flavor == 'forerver' and 'DungeonsForever' in versions:
            sources.add(('toc', 'ayuanbro/DungeonsForever'))
    with ThreadPoolExecutor(max_workers=8) as pool:
        ordered = sorted(sources)
        results = dict(zip(ordered, pool.map(fetch, ordered)))
    output = {}
    for flavor, (versions, catalog, lookup, icons, root, addons_root) in plans.items():
        packages = verified_packages(flavor)
        modules = results[lookup['bigfoot_channel']].get('modules', [])
        entries = {}
        for name, current in versions.items():
            source = lookup[name]
            if not source:
                owner = next((k for k, prefixes in FAMILIES.items()
                              if k in versions and name.startswith(prefixes)), None)
                if not owner and name in modules:
                    owner = 'bigfoot_channel'
                entries[name] = {'installed': current, 'package': owner,
                                 'status': 'component' if owner else 'unmapped'}
                continue
            release = release_for(results[source], flavor, name in catalog)
            entry = {k: v for k, v in release.items() if k != 'modules'}
            if name == 'QuestEcho':
                # The installer can ship a stable main addon ahead of CurseForge.
                author = results['github', QUESTECHO]
                tag = author.get('version', '').lstrip('vV')
                mirror = re.search(r'\d+\.\d+\.\d+', entry.get('version', ''))
                if re.fullmatch(r'\d+\.\d+\.\d+', tag) and (
                        not mirror or tuple(map(int, tag.split('.'))) > tuple(map(int, mirror[0].split('.')))):
                    entry = {**author, 'curseforge': entry}
                else:
                    entry['github'] = author
            if name == 'DungeonsForever' and flavor == 'forerver':
                entry['author'] = results['toc', 'ayuanbro/DungeonsForever']
            if name in modules:
                entry['alsoPackagedBy'] = 'bigfoot_channel'
            if name == 'BGNext' and addons_root:
                # Version refers to BGLite. The actual release tag is in X-BGNext-Version.
                entry['baseVersion'] = current
                try:
                    toc = (Path(addons_root) / 'BGNext/BGNext.toc').read_text(encoding='utf-8-sig')
                    version = re.search(r'(?m)^## X-BGNext-Version:\s*(\d+\.\d+\.\d+)\s*$', toc)
                    current = version[1] if version else None
                except OSError as exc:
                    entry['error'] = f'Cannot verify BGNext version: {exc}'
            entry['installed'] = current
            if 'error' in entry:
                entry['status'] = 'unverified'
            else:
                latest = entry['version']
                label = (current or '').split('（')[0].split(' [')[0].lstrip('vV')
                same = bool(label and re.search(r'(?<![\d.])' + re.escape(label) + r'(?![\da-zA-Z]|\.\d)', latest))
                if 'author' in entry:
                    same = same and label == entry['author'].get('version')
                if name == 'Clean Icons':
                    same = same and icons['sha256'] == entry['sha256']
                if name == 'bigfoot_channel':
                    metadata = json.loads((root / 'wow_tools/bigfoot_channel/SOURCE.json').read_bytes())
                    same = same and (metadata['upstreamCommit'], metadata['packageMD5']) == (entry['commit'], entry['md5'])
                if name in catalog and source[0] == 'curse':
                    metadata = json.loads((root / 'wow_tools' / name / 'SOURCE.json').read_bytes())
                    same = same and metadata['release'].endswith('/' + str(entry['fileId']))
                if name in packages:
                    # A date-based ZIP name can change while the TOC version stays the same.
                    package = packages[name]
                    same = (current == package['version'] and entry['fileId'] == package['fileId']
                            and entry['filename'] == package['filename'] and bool(addons_root))
                    if same:
                        try:
                            digest = package_fingerprint(addons_root, flavor, name, package)
                        except OSError as exc:
                            entry.update(status='unverified', error=f'Cannot verify installed files: {exc}')
                            entries[name] = entry
                            continue
                        entry['filesSha256'] = digest
                        same = digest == package['filesSha256']
                        if same:
                            entry['packageSha256'] = package['packageSha256']
                entry['status'] = 'version-match' if same else 'compare'
            entries[name] = entry
        if flavor == 'forerver':
            inventory = next(report for report in reports if report['client'] == flavor)
            entries.update(forever_databases.check(inventory, results, release_for))
        output[flavor] = {'checkedAt': datetime.now(timezone.utc).isoformat(timespec='seconds'), 'entries': entries}
    return output


if __name__ == '__main__':
    print(json.dumps(check(json.loads(sys.stdin.buffer.read().decode('utf-8-sig'))), ensure_ascii=True))
