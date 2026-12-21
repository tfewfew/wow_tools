"""Regenerate Raynna's three hosted projections with its pinned upstream exporters."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile

from refresh_forever_data import ROOT, RAY, checked, write_utf8


def generate(directory, lua_root, stage):
    tools = stage / 'tools'
    tracker, codex = stage / 'RaynnaTracker', stage / 'RaynnaCodex'
    for path in (tools, tracker, codex):
        path.mkdir()
    package = directory / 'quest.zip'
    checked(package, RAY['packageSHA256'])
    with zipfile.ZipFile(package) as archive:
        archive.extractall(stage)
    toc = stage / 'QuestieDB/QuestieDB_Forever.toc'
    checked(toc, RAY['tocSHA256'])
    env = dict(os.environ, PYTHONPATH=str(lua_root.resolve()), PYTHONUTF8='1')
    for file, fingerprint in RAY['tools'].items():
        src = checked(directory / file, fingerprint).decode('utf8')
        if file == 'build_codex_forever.py':
            # Extract just the coordinate exporter. The original also clones
            # an unrelated crafting dataset, which the host replaces with PRR.
            src = (src[:src.index('if not SOURCE.exists()')]
                   + src[src.index('def lua('):src.index('records=[]')]
                   + src[src.index('source=args.questie_toc'):src.index('for file in [')])
        (tools / file).write_text(src, encoding='utf8')
        args = ['--source', toc.parent] if file == 'build_metadata.py' else ['--questie-toc', toc]
        subprocess.run([sys.executable, tools / file, *args], env=env, check=True)
    for name in RAY['generated']:
        src = ((tracker if name == 'Metadata.lua' else codex) / name).read_text('utf8')
        if RAY['tocSHA256'] not in src:
            raise ValueError(f'Wrong QuestieDB input for {name}')
        body = '\n'.join(line for line in src.splitlines() if not line.startswith('A.RequiredItems='))
        write_utf8(ROOT / 'raynna_bestiary' / name,
                   'WoWTools.raynnaBestiary.RegisterSource(function(...)\n' + body + '\nend)\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--lua-module-root', required=True, type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temporary:
        generate(args.directory, args.lua_module_root, Path(temporary))
