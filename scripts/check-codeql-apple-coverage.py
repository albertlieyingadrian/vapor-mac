"""Validate a traced Apple CodeQL database against the Git checkout and default suite."""
import json
from pathlib import Path
import subprocess
import sys
from urllib.parse import unquote, urlsplit
from zipfile import ZipFile


def source_path(value, root, expected):
    parsed = urlsplit(value)
    if parsed.scheme not in ('', 'file') or parsed.netloc not in ('', 'localhost'):
        return None
    path = Path(unquote(parsed.path))
    if path.is_absolute():
        return path.relative_to(root).as_posix() if path.is_relative_to(root) else None
    relative = path.as_posix()
    if relative in expected:
        return relative
    # CodeQL stores POSIX absolute paths without the leading slash in src.zip.
    archived = Path('/') / path
    return archived.relative_to(root).as_posix() if archived.is_relative_to(root) else None


def verify(database, sarif):
    root = Path.cwd().resolve()
    tracked = subprocess.check_output(['git', 'ls-files', '-z', 'Sources', 'Vendor']).decode().split('\0')
    expected = {name for name in tracked if name.endswith('.swift')}
    for product in ('VaporApp', 'VaporIOS'):
        if not any(name.startswith(f'Sources/{product}/') for name in expected):
            raise ValueError(f'No tracked Swift sources for {product}')

    [archive_path] = database.rglob('src.zip')
    archived = set()
    with ZipFile(archive_path) as archive:
        for entry in archive.infolist():
            name = source_path(entry.filename, root, expected)
            if name in expected:
                if archive.read(entry) != (root / name).read_bytes():
                    raise ValueError(f'Archived source differs from checkout: {name}')
                archived.add(name)
    if missing := expected - archived:
        raise ValueError(f'Swift source missing from database: {sorted(missing)}')

    rules, extracted, errors = set(), set(), set()
    [sarif_path] = sarif.glob('*.sarif')
    [run] = json.loads(sarif_path.read_text())['runs']
    if run['tool']['driver']['name'] != 'CodeQL':
        raise ValueError('Expected CodeQL results')
    for tool in (run['tool']['driver'], *run['tool'].get('extensions', [])):
        rules.update(rule['id'] for rule in tool.get('rules', []))
    for invocation in run['invocations']:
        if invocation['executionSuccessful'] is not True:
            raise ValueError('The security query invocation failed')
        for note in invocation.get('toolExecutionNotifications', []):
            diagnostic = note.get('descriptor', {}).get('id')
            if diagnostic not in ('swift/diagnostics/extraction-errors', 'swift/diagnostics/successfully-extracted-files'):
                continue
            for location in note.get('locations', []):
                artifact = location['physicalLocation']['artifactLocation']
                name = source_path(artifact.get('uri', ''), root, expected)
                if name in expected:
                    (errors if diagnostic.endswith('extraction-errors') else extracted).add(name)
    required = set((root / 'scripts/codeql-swift-default-rules.txt').read_text().splitlines())
    if missing := required - rules:
        raise ValueError(f'Default Swift queries missing: {sorted(missing)}')
    if errors or expected - extracted:
        raise ValueError(f'Typed extraction errors: {sorted(errors)}; missing: {sorted(expected-extracted)}')
    results = len(run['results'])
    for group in sorted({Path(name).parts[:2] for name in expected}):
        count = sum(Path(name).parts[:2] == group for name in extracted)
        print(f'{"/".join(group)}: {count} byte-matched, typed Swift sources')
    print(f'{len(expected)} shipping Swift sources, {len(rules)} rule descriptors, {results} results')


if __name__ == '__main__':
    verify(Path(sys.argv[1]), Path(sys.argv[2]))
