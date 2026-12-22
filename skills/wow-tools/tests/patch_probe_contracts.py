"""Offline patch input, target and hash contracts. No game addon is loaded."""

import difflib
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory

import patch_probe


def check_patch_probe():
    with TemporaryDirectory(prefix='wow-tools-probe-contract-') as directory:
        root = Path(directory)
        addon = root / 'Fixture'
        addon.mkdir()
        name = 'Fixture/Module.lua'
        target = root / name
        toc = {'source': 'Init.lua\nModule.lua\n'}
        (addon / 'Init.lua').touch()
        before = b'local a = 1\r\nlocal b = 2\r\nreturn a + b\r\n'
        after = before.replace(b'a + b', b'a - b')
        diff = b''.join(difflib.diff_bytes(
            difflib.unified_diff, before.splitlines(True), after.splitlines(True),
            fromfile=b'a/Fixture/Module.lua', tofile=b'b/Fixture/Module.lua', n=1))
        (root / 'fix.patch').write_bytes(diff)

        def digest(data):
            return hashlib.sha256(data).hexdigest()

        manifest = dict(plugin='Fixture', id='arithmetic', patch='fix.patch',
                        patchSha256=digest(diff), loadOrder=['Init.lua', 'Module.lua'])

        def inspect(data):
            target.write_bytes(data)
            try:
                return patch_probe.probe(root, toc, root / 'manifest.json', manifest, [name], {name: digest(data)})
            finally:
                assert target.read_bytes() == data, 'Probe changed its input'

        offset = b'-- unrelated upstream change\r\n'
        expected = {name: dict(path=name, originalSha256=digest(offset + before),
                               patchedSha256=digest(offset + after))}
        assert inspect(offset + before) == inspect(offset + after) == expected
        for data, reason in [(before.replace(b'b = 2', b'b = 3'), 'hunk'),
                             (before + before, 'ambiguous'), (b'local =\r\n' + before, 'compilation')]:
            try:
                inspect(data)
            except ValueError as exc:
                assert reason in str(exc), str(exc)
            else:
                raise AssertionError(f'Expected patch rejection: {reason}')
