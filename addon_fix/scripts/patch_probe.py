"""Test a maintained diff against changed addon files without touching the installation."""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from functools import lru_cache


def check_targets(addon, toc, manifest):
    source = toc['source']
    for line in source.splitlines():
        name = line.split(' [', 1)[0].strip()
        if name and not name.startswith('#'):
            path = (addon / name.replace('\\', '/')).resolve()
            if not path.is_relative_to(addon.resolve()) or not path.is_file():
                raise ValueError(f'Missing TOC dependency {addon.name}/{name}')
    order = manifest.get('loadOrder', [])
    positions = [source.find(name.replace('/', '\\')) for name in order]
    if -1 in positions or positions != sorted(positions):
        raise ValueError(f'Check TOC load order for {addon.name}: {order}')


@lru_cache(maxsize=1)
def lua_compiler():
    # Compile only. Never execute a downloaded addon in the maintenance process.
    try:
        from lupa.lua51 import LuaRuntime
    except ImportError as error:
        raise ValueError('Lua 5.1 compiler unavailable for changed source') from error
    return LuaRuntime().eval('function(src, name) local fn, err = loadstring(src, name); return err end')


def compile_lua(data, name):
    error = lua_compiler()(data.decode('utf-8-sig'), '@' + name)
    if error:
        raise ValueError(f'Lua compilation failed: {error}')


def check_context(diff, name, data):
    # Git accepts the nearest occurrence of a repeated context. A moved hunk
    # must still identify exactly one location and one direction.
    section = diff.split(b'--- a/' + name.encode() + b'\n')
    if len(section) != 2:
        raise ValueError(f'Unsupported patch header for {name}')
    section = re.split(rb'(?m)^(?:diff --git |--- a/)', section[1], maxsplit=1)[0]
    hunks = re.split(rb'(?m)^@@ -[^\n]+\n', section)[1:]
    directions = set()
    source = b'\n' + data
    for index, hunk in enumerate(hunks, 1):
        lines = hunk.splitlines(keepends=True)
        before, after = (b''.join(line[1:] for line in lines if line[:1] in marks) for marks in (b' -', b' +'))
        # Anchor at the beginning of a line, including the first line.
        count = [source.count(b'\n' + block) if block else 0 for block in (before, after)]
        # Insertions at EOF can leave the complete old context inside the new block.
        if count == [1, 0] or (count == [1, 1] and after in before and before != after):
            directions.add('forward')
        elif count == [0, 1] or (count == [1, 1] and before in after and before != after):
            directions.add('reverse')
        else:
            raise ValueError(f'Conflicting or ambiguous hunk {index} in {name} (original/patched matches {count})')
    if len(directions) != 1:
        raise ValueError(f'Missing or partially applied hunks in {name}')
    return directions.pop()


def apply(stage, patch_path, names, reverse=False):
    # A user's TEMP can itself be inside a Git checkout. Never let git apply
    # silently skip paths because the staging directory is a subdirectory.
    env = dict(os.environ, GIT_CEILING_DIRECTORIES=str(stage.parent))
    for key in ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE'):
        env.pop(key, None)
    args = ['git', '-c', 'core.autocrlf=false', 'apply', '--whitespace=nowarn']
    if reverse:
        args.append('--reverse')
    args.extend('--include=' + name for name in names)
    result = subprocess.run([*args, str(patch_path)], cwd=stage, env=env, capture_output=True, timeout=30)
    if result.returncode:
        raise ValueError(result.stderr.decode('utf8', 'replace').strip()[:800] or 'git apply failed')


def check_loot_groups(root, manifest):
    # The audit appends code at EOF, but indexes groups defined much earlier.
    # A new category could otherwise move every subsequent source silently.
    for name in manifest['loadOrder']:
        if not name.endswith('/Data_DungeonLoot.lua'):
            continue
        path = root / manifest['plugin'] / name
        groups = re.findall(rb'(?m)^    \["([^"\r\n]+)"\] = \{|^        \{ "([^"\r\n]+)", "', path.read_bytes())
        signature = json.dumps([(g.decode(), s.decode()) for g, s in groups], ensure_ascii=False).encode()
        if not groups or hashlib.sha256(signature).hexdigest() != manifest.get('lootGroupsSha256'):
            raise ValueError(f'Loot group order changed or unverified: {name}')


def probe(root, toc, manifest_path, manifest, unknown, hashes):
    """Return observed file hashes and direction, or reject the entire variant."""
    check_targets(root / manifest['plugin'], toc, manifest)
    if manifest['id'] == 'dungeon-loot-audit':
        check_loot_groups(root, manifest)
    patch_path = manifest_path.parent / manifest['patch']
    diff = patch_path.read_bytes()
    if hashlib.sha256(diff).hexdigest() != manifest['patchSha256']:
        raise ValueError('Patch changed during inspection')
    # Normalize header lines only. A CR in a hunk belongs to the source file.
    diff = re.sub(rb'(?m)^(--- a/[^\r\n]+)\r$', rb'\1', diff)
    by_direction = {'forward': [], 'reverse': []}
    with tempfile.TemporaryDirectory(prefix='wow-tools-probe-') as directory:
        stage = Path(directory).resolve()
        for name in unknown:
            path = (root / name).resolve()
            if (not path.is_relative_to((root / manifest['plugin']).resolve())
                    or not path.is_file() or path.suffix.lower() != '.lua' or any(c in name for c in '*?[')):
                raise ValueError(f'Missing or unsupported target {name}')
            data = path.read_bytes()
            if hashlib.sha256(data).hexdigest() != hashes[name]:
                raise ValueError(f'Source changed during inspection: {name}')
            direction = check_context(diff, name, data)
            by_direction[direction].append(name)
            target = stage / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)

        observed = {}
        for direction, names in by_direction.items():
            if not names:
                continue
            reverse = direction == 'reverse'
            apply(stage, patch_path, names, reverse)
            for name in names:
                output = (stage / name).read_bytes()
                digest = hashlib.sha256(output).hexdigest()
                if digest == hashes[name]:
                    raise ValueError(f'git apply skipped {name}')
                if not reverse:
                    compile_lua(output, name)
                original, patched = (digest, hashes[name]) if reverse else (hashes[name], digest)
                observed[name] = dict(path=name, originalSha256=original, patchedSha256=patched)
            # Verify that reversing the operation restores every byte, including line endings.
            apply(stage, patch_path, names, not reverse)
            for name in names:
                if hashlib.sha256((stage / name).read_bytes()).hexdigest() != hashes[name]:
                    raise ValueError(f'Patch did not round-trip: {name}')
                if reverse:
                    compile_lua((stage / name).read_bytes(), name)
    return observed
