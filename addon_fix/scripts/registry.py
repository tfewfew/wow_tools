"""Inspect installed addons against the server-specific patch registry."""

import argparse
import hashlib
import json
from pathlib import Path
import re
from string import ascii_lowercase
import subprocess
import sys
from contextlib import contextmanager, ExitStack
from datetime import datetime, timezone

if __package__:
    from . import patch_probe
else:
    import patch_probe


ROOT = Path(__file__).resolve().parents[1]
INTERFACES = {'titan': '38002', 'forerver': '16001'}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def contained(root, relative):
    path = (root / relative).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(f'Path escapes its root: {relative}')
    return path


def read_toc(addon, interface):
    candidates = sorted(addon.glob('*.toc'), key=lambda path: (path.stem != addon.name, path.name))
    for path in candidates:
        source = path.read_text(encoding='utf-8-sig')
        metadata = dict(line[3:].split(':', 1) for line in source.splitlines() if line.startswith('## ') and ':' in line)
        interfaces = metadata.get('Interface', '').replace(' ', '').split(',')
        if interface in interfaces:
            return {'version': metadata.get('Version', '').strip(), 'toc': path.name, 'source': source}
    return None


def version_parts(version):
    match = re.fullmatch(r'[vV]?(\d+(?:\.\d+)*)', version)
    if not match:
        return None
    parts = tuple(int(part) for part in match[1].split('.'))
    return parts + (0,) * (8 - len(parts))


def at_or_after(version, threshold):
    if version == threshold:
        return True
    current, first = version_parts(version), version_parts(threshold)
    return current is not None and first is not None and current >= first


def evidence_matches(addons_root, record):
    for entry in record['files']:
        path = contained(addons_root, entry['path'])
        actual = sha256(path) if path.is_file() else None
        if actual != entry['sha256']:
            return False
    return True


def load_mapping(flavor):
    server = ROOT / flavor
    mapping = json.loads((server / 'mapping.json').read_text(encoding='utf-8-sig'))
    if mapping['schemaVersion'] != 1 or mapping['client'] != flavor:
        raise ValueError(f'Invalid registry identity for {flavor}')
    for plugin, patches in mapping['plugins'].items():
        if not plugin or '/' in plugin or '\\' in plugin or plugin in ('.', '..'):
            raise ValueError(f'Invalid addon name {plugin}')
        identifiers = [patch['id'] for patch in patches]
        if len(set(identifiers)) != len(identifiers):
            raise ValueError(f'Duplicate patch identifiers for {plugin}')
        for patch in patches:
            if patch['skipFromVersion'] and not patch['fixedEvidence']:
                raise ValueError(f'Missing fixed-version evidence for {plugin}/{patch["id"]}')
            for evidence in patch['fixedEvidence']:
                if not evidence['version'] or not evidence['reason'].strip() or not evidence['files']:
                    raise ValueError(f'Incomplete fix evidence for {plugin}/{patch["id"]}')
                for entry in evidence['files']:
                    contained(server / plugin, entry['path'].removeprefix(plugin + '/'))
                    if not entry['path'].startswith(plugin + '/') or (entry['sha256'] is not None and not re.fullmatch(r'[0-9a-f]{64}', entry['sha256'])):
                        raise ValueError(f'Invalid fix evidence for {plugin}/{patch["id"]}')
            for relative in patch['variants']:
                manifest_path = contained(server / plugin, relative)
                manifest = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
                if manifest['schemaVersion'] != 1 or manifest['plugin'] != plugin or manifest['id'] != patch['id']:
                    raise ValueError(f'Manifest identity mismatch in {manifest_path}')
                patch_path = contained(manifest_path.parent, manifest['patch'])
                if sha256(patch_path) != manifest['patchSha256']:
                    raise ValueError(f'Patch hash mismatch in {patch_path}')
                paths = [entry['path'] for entry in manifest['files']]
                if len(paths) != len(set(paths)):
                    raise ValueError(f'Duplicate file paths in {manifest_path}')
                for entry in manifest['files']:
                    if not entry['path'].startswith(plugin + '/') or '..' in Path(entry['path']).parts:
                        raise ValueError(f'Wrong addon target in {manifest_path}: {entry["path"]}')
                    for key in ('originalSha256', 'patchedSha256'):
                        if not re.fullmatch(r'[0-9a-f]{64}', entry[key]):
                            raise ValueError(f'Invalid {key} in {manifest_path}')
            for requirement in patch.get('requires', []):
                candidates = mapping['plugins'].get(requirement['plugin'], [])
                if not any(item['id'] == requirement['patch'] for item in candidates):
                    raise ValueError(f'Unknown patch requirement for {plugin}/{patch["id"]}')
    for plugin, package in mapping.get('verifiedPackages', {}).items():
        variants = {v for patch in mapping['plugins'].get(plugin, []) for v in patch['variants']}
        if not set(package['manifests']).issubset(variants):
            raise ValueError(f'Unknown release manifest for {flavor}/{plugin}')
    return mapping


def older_baselines(plugin_root, variants, selected):
    """Report old, ordinary baselines only. Never modify the patch archive here."""
    builds = {}
    protected = set()
    current = None
    for path, manifest, _, unknown in variants:
        version = version_parts(manifest['version'])
        if version is None:
            continue
        # Some modules publish multiple different sources with the same TOC version.
        match = re.fullmatch(r'[vV]?(\d+(?:\.\d+)*)(?:-(\d{8})(?:-([a-z]))?)?', path.parent.name)
        standard = match and version_parts(match[1]) == version
        key = (version, match[2] or '', match[3] or '') if standard else (version, '', '')
        if path == selected:
            current = key
        # Preserve all matching inputs, alternate packages, upgrade paths and their base.
        if (not unknown or not standard or key in builds or path.name != 'manifest.json'
                or manifest['patch'] != 'fix.patch' or (path.parent / 'audit.json').exists()):
            protected.add(key)
        builds[key] = path
    if current is None:
        return []
    older = sorted((key for key in builds if key < current), reverse=True)
    return [builds[key].relative_to(plugin_root).as_posix()
            for key in older[2:] if key not in protected]


def probe_source(variants, root, toc, hashes):
    """Use one direct baseline, including its equivalent LF/CRLF variants."""
    version = toc['version']
    direct = [v for v in variants if v[0].name in ('manifest.json', 'manifest-cn.json')
              and not re.search(r'-(?:after-|.*upgrade|.*trial|restore-)', v[0].parent.name)]
    if not direct:
        raise ValueError('No direct baseline available')
    candidates = [v for v in direct if v[1]['version'] == version] or direct
    if version and not at_or_after(version, candidates[-1][1]['version']):
        raise ValueError('Older or non-comparable release requires review')
    # Mapping order distinguishes dated builds that share a TOC version.
    latest = candidates[-1][0].parent
    siblings = sorted((v for v in candidates if v[0].parent == latest), key=lambda v: len(v[3]))
    if len(siblings) > 1:
        diffs = {path.with_name(m['patch']).read_bytes().replace(b'\r\n', b'\n') for path, m, _, _ in siblings}
        if len(diffs) != 1:
            raise ValueError('Multiple distinct patches for this build')
    errors = []
    for path, manifest, _, unknown in siblings:
        try:
            files = patch_probe.probe(root, toc, path, manifest, unknown, hashes)
            return path, manifest, files
        except ValueError as error:
            errors.append(f'{path.name}: {error}')
    raise ValueError(' | '.join(errors))


def inspect(flavor, addons_root, *, probe=True):
    mapping = load_mapping(flavor)
    # A single installed file often appears in several historical manifests.
    # Never reuse file observations across inspections or deployment writes.
    installed_hashes = {}
    inventory = {}
    tocs = {}
    if addons_root.is_dir():
        for addon in sorted(addons_root.iterdir()):
            if addon.is_dir():
                toc = read_toc(addon, INTERFACES[flavor])
                tocs[addon.name] = toc
                inventory[addon.name] = {key: toc[key] for key in ('version', 'toc')} if toc else {'version': None, 'toc': None}
    results = []
    for plugin, patches in mapping['plugins'].items():
        installed = inventory.get(plugin)
        for patch in patches:
            result = {'plugin': plugin, 'patch': patch['id'], 'description': patch['description'],
                      'version': installed and installed['version'], 'requires': patch.get('requires', [])}
            results.append(result)
            if installed is None:
                result.update(status='absent')
                continue
            if not installed['toc']:
                result.update(status='review', reason='Missing compatible TOC.')
                continue
            threshold = patch['skipFromVersion']
            if threshold and not installed['version']:
                result.update(status='review', reason='Cannot evaluate a stop version without an installed version.')
                continue
            if threshold and installed['version'] != threshold and (version_parts(installed['version']) is None or version_parts(threshold) is None):
                result.update(status='review', reason='Version range uses a non-numeric version. Review applicability explicitly.')
                continue
            if threshold and at_or_after(installed['version'], threshold):
                evidence = patch['fixedEvidence']
                verified = any(evidence_matches(addons_root, record) for record in evidence)
                result.update(status='retired' if verified else 'review', skipFromVersion=threshold,
                              reason='Recorded fix evidence matches.' if verified else 'Source changed since the recorded fix. Review the current implementation.')
                if verified and patch['variants']:
                    # Three records merit review. Confirm release continuity against upstream.
                    versions = {version_parts(e['version']) for e in evidence
                                if at_or_after(e['version'], threshold) and at_or_after(installed['version'], e['version'])}
                    if len(versions - {None}) >= 3 and version_parts(installed['version']) in versions:
                        result['retirementReview'] = True
                continue
            variants = []
            for relative in patch['variants']:
                manifest_path = contained(ROOT / flavor / plugin, relative)
                manifest = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
                pending = []
                unknown = []
                for entry in manifest['files']:
                    relative_file = entry['path']
                    if relative_file not in installed_hashes:
                        path = contained(addons_root, relative_file)
                        installed_hashes[relative_file] = sha256(path) if path.is_file() else None
                    actual = installed_hashes[relative_file]
                    if actual == entry['originalSha256']:
                        pending.append(entry)
                    elif actual != entry['patchedSha256']:
                        unknown.append(entry['path'])
                variants.append((manifest_path, manifest, pending, unknown))
            compatible = min((v for v in variants if not v[3]),
                             key=lambda v: v[1]['version'] != installed['version'], default=None)
            if compatible:
                manifest_path, manifest, pending, _ = compatible
                result.update(status='applicable' if pending else 'applied', manifest=str(manifest_path),
                              baselineVersion=manifest['version'], pendingFiles=pending)
                pinned = mapping.get('verifiedPackages', {}).get(plugin, {}).get('manifests', [])
                candidates = [v for v in older_baselines(ROOT / flavor / plugin, variants, manifest_path)
                              if v not in pinned]
                if candidates:
                    result['archiveCandidates'] = candidates
                if not installed['version']:
                    result['version'] = manifest['version']
            else:
                result.update(status='review', reason='Source differs from maintained baselines.',
                              variants=[{'manifest': str(path), 'unknownFiles': unknown} for path, _, _, unknown in variants])
                if not probe:
                    continue
                try:
                    path, manifest, observed = probe_source(variants, addons_root, tocs[plugin], installed_hashes)
                except (OSError, ValueError, subprocess.SubprocessError) as error:
                    result.update(probe='conflict', reason=str(error))
                    continue
                files = [observed.get(e['path'], e) for e in manifest['files']]
                pending = [e for e in files if installed_hashes[e['path']] == e['originalSha256']]
                result.pop('variants')
                result.pop('reason')
                result.update(status='applicable' if pending else 'applied', manifest=str(path),
                              baselineVersion=manifest['version'], pendingFiles=pending,
                              probe='clean' if pending else 'present', observedFiles=files)
    indexed = {(item['plugin'], item['patch']): item for item in results}
    for _ in results:
        changed = False
        for result in results:
            if result['status'] != 'applicable':
                continue
            for requirement in result['requires']:
                dependency = indexed[(requirement['plugin'], requirement['patch'])]
                if dependency['status'] not in ('applied', 'applicable', 'retired'):
                    result.pop('archiveCandidates', None)
                    changed = True
                    result.update(status='review', reason=f'Required repair {dependency["plugin"]}/{dependency["patch"]} needs resolution first.')
                    break
        if not changed:
            break
    return {'client': flavor, 'addonsRoot': str(addons_root), 'installed': inventory, 'patches': results}


@contextmanager
def mapping_lock(flavor):
    import msvcrt

    repo = ROOT.parent
    lock_name = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', '--git-path', f'addon-fix-{flavor}.lock'], text=True).strip()
    lock_path = (repo / lock_name).resolve()
    with lock_path.open('a+b') as lock:
        lock.seek(0)
        try:
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        except OSError as error:
            raise ValueError('Another source review is updating this server mapping. Retry after it finishes.') from error
        try:
            branch = subprocess.check_output(['git', '-C', str(repo), 'branch', '--show-current'], text=True).strip()
            if not branch or branch == 'main':
                raise ValueError('Record patch baselines on a maintenance branch before merging.')
            yield
        finally:
            lock.seek(0)
            msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)


def save_mapping(flavor, mapping):
    path = ROOT / flavor / 'mapping.json'
    replacement = path.with_suffix('.json.tmp')
    replacement.write_text(json.dumps(mapping, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    replacement.replace(path)


def baseline_directory(path, version):
    # A channel tag or descriptive TOC version is never used as a path.
    parent = path.parent.parent
    label = version.lstrip('vV') if version_parts(version) else path.parent.name
    if not (parent / label).exists():
        return parent / label
    stamp = datetime.now().strftime('%Y%m%d')
    for suffix in [''] + ['-' + letter for letter in ascii_lowercase]:
        target = parent / f'{label}-{stamp}{suffix}'
        if not target.exists():
            return target
    raise ValueError(f'No free baseline directory under {parent}')


def record_clean(flavor, addons_root):
    """Pin successful probes from this installation. Never accept hashes supplied in a report."""
    with mapping_lock(flavor), ExitStack() as rollback:
        mapping = load_mapping(flavor)
        recorded = []
        for result in inspect(flavor, addons_root)['patches']:
            if result['status'] != 'applicable' or result.get('probe') != 'clean':
                continue
            plugin = result['plugin']
            patch = next(item for item in mapping['plugins'][plugin] if item['id'] == result['patch'])
            path = Path(result['manifest'])
            manifest = json.loads(path.read_bytes())
            version = result['version'] or manifest['version']
            target = baseline_directory(path, version)
            data = path.with_name(manifest['patch']).read_bytes()
            if hashlib.sha256(data).hexdigest() != manifest['patchSha256']:
                raise ValueError(f'Patch changed while recording {path}')
            manifest.update(version=version, files=result['observedFiles'], patch='fix.patch')
            target.mkdir()
            rollback.callback(target.rmdir)
            diff = target / 'fix.patch'
            rollback.callback(diff.unlink, missing_ok=True)
            diff.write_bytes(data)
            output = target / 'manifest.json'
            rollback.callback(output.unlink, missing_ok=True)
            output.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
            patch['variants'].append(output.relative_to(ROOT / flavor / plugin).as_posix())
            recorded.append(str(output))
        if recorded:
            save_mapping(flavor, mapping)
            rollback.pop_all()
        return {'recorded': recorded}


def record_fixed(flavor, addons_root, review_file):
    with mapping_lock(flavor):
        return write_fixed_review(flavor, addons_root, review_file)


def write_fixed_review(flavor, addons_root, review_file):
    review = json.loads(review_file.read_text(encoding='utf-8-sig'))
    mapping = load_mapping(flavor)
    patch = next(item for item in mapping['plugins'][review['plugin']] if item['id'] == review['patch'])
    toc = read_toc(addons_root / review['plugin'], INTERFACES[flavor])
    if not toc or toc['version'] != review['version']:
        raise ValueError('The reviewed version differs from the installed version.')
    if not review['reason'].strip() or not review['files']:
        raise ValueError('Record the source-level reason and reviewed files.')
    affected = set()
    for relative in patch['variants']:
        manifest = json.loads(contained(ROOT / flavor / review['plugin'], relative).read_text(encoding='utf-8-sig'))
        affected.update(item['path'] for item in manifest['files'])
    if not affected.issubset(review['files']):
        raise ValueError('Review all affected source files before retiring this patch. Include removed paths as evidence.')
    current = next(item for item in inspect(flavor, addons_root, probe=False)['patches'] if item['plugin'] == review['plugin'] and item['patch'] == review['patch'])
    if current.get('manifest'):
        raise ValueError('This installation matches our own patch or its original baseline. It does not establish an independently fixed version.')
    files = []
    for relative in review['files']:
        if not relative.startswith(review['plugin'] + '/'):
            raise ValueError('Fix evidence must belong to the reviewed addon.')
        path = contained(addons_root, relative)
        files.append({'path': relative, 'sha256': sha256(path) if path.is_file() else None})
    record = {'version': review['version'], 'reason': review['reason'], 'files': files,
              'checkedAt': datetime.now(timezone.utc).isoformat(timespec='seconds')}
    threshold = patch['skipFromVersion']
    if threshold is None or at_or_after(threshold, review['version']):
        patch['skipFromVersion'] = review['version']
    patch['fixedEvidence'] = [item for item in patch['fixedEvidence'] if item['version'] != review['version']] + [record]
    save_mapping(flavor, mapping)
    return {'recorded': f'{review["plugin"]}/{review["patch"]}', 'skipFromVersion': patch['skipFromVersion']}


def validate_installed(flavor, addons_root, compiler):
    report = inspect(flavor, addons_root)
    count = 0
    for result in report['patches']:
        if result['status'] == 'absent':
            continue
        if result['status'] not in ('applied', 'retired'):
            raise ValueError(f'Unresolved {result["plugin"]}/{result["patch"]}: {result["status"]}')
        if result['status'] == 'retired':
            continue
        manifest = json.loads(Path(result['manifest']).read_text(encoding='utf-8-sig'))
        addon = addons_root / result['plugin']
        toc = read_toc(addon, INTERFACES[flavor])
        patch_probe.check_targets(addon, toc, manifest)
        for entry in manifest['files']:
            path = contained(addons_root, entry['path'])
            # The selected TOC was already checked for client identity, dependencies and load order.
            if path != contained(addon, toc['toc']):
                compiler(path.read_text(encoding='utf-8-sig'), '@' + str(path))
            count += 1
    return count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['inspect', 'record-clean', 'record-fixed', 'validate'])
    parser.add_argument('--flavor', choices=INTERFACES, required=True)
    parser.add_argument('--addons-root', type=Path)
    parser.add_argument('--lua-module-root', type=Path, default=ROOT.parent / '.local-backups/lua-test-runtime')
    parser.add_argument('--review-file', type=Path)
    args = parser.parse_args()
    if args.lua_module_root.is_dir():
        sys.path.insert(0, str(args.lua_module_root.resolve()))
    if args.command == 'validate':
        mapping = load_mapping(args.flavor)
        result = {'client': args.flavor, 'plugins': len(mapping['plugins'])}
    else:
        if args.addons_root is None:
            parser.error('--addons-root is required for installed-addon operations')
        if args.command == 'record-clean':
            result = record_clean(args.flavor, args.addons_root.resolve())
        elif args.command == 'record-fixed':
            if args.review_file is None:
                parser.error('--review-file is required')
            result = record_fixed(args.flavor, args.addons_root.resolve(), args.review_file)
        else:
            result = inspect(args.flavor, args.addons_root.resolve())
    print(json.dumps(result, ensure_ascii=True, indent=2))


if __name__ == '__main__':
    main()
