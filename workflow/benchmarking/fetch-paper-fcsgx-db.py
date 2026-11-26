#!/usr/bin/env python3
"""Fetch only the paper's 2023-01-24 FCS-GX database; verify original size/MD5.

The manifest must already have been copied from the original analysis. Downloads
resume from .partial files and a READY marker is created only after all checks.
"""
import concurrent.futures
import datetime
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

BASE = 'https://ftp.ncbi.nlm.nih.gov/genomes/TOOLS/FCS/database/r2023-01-24/'


def log(message):
    print(datetime.datetime.now(datetime.timezone.utc).isoformat(), message, flush=True)


def digest(path):
    h = hashlib.md5()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(8 * 1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def main(directory):
    root = Path(directory).resolve()
    manifest = json.loads((root / 'all.manifest').read_text())
    if manifest.get('timeStamp') != '2023-01-24T16:18:22.220812':
        raise ValueError('Expected the exact paper database manifest')
    records = manifest['fileDetails']
    if len(records) != 8:
        raise ValueError('Expected eight files')

    def fetch(record):
        name = record['fileName']
        if not re.fullmatch(r'all\.[A-Za-z0-9_.]+', name) or record['hashAlgorithm'] != 'md5':
            raise ValueError('Invalid manifest file entry')
        path = root / name
        size, expected = record['fileSize'], record['hashValue']
        if path.exists():
            if path.stat().st_size != size or digest(path) != expected:
                raise ValueError('Existing file differs from manifest: ' + str(path))
            log('verified existing ' + name)
            return
        partial = root / (name + '.partial')
        log(f'downloading {name}, {size} bytes')
        subprocess.run(['curl', '--fail', '--location', '--silent', '--show-error',
                        '--retry', '5', '--retry-delay', '10', '--connect-timeout', '30',
                        '--continue-at', '-', '--output', str(partial), BASE + name], check=True)
        if partial.stat().st_size != size:
            raise ValueError('Downloaded size mismatch: ' + name)
        log('checking MD5 ' + name)
        if digest(partial) != expected:
            raise ValueError('Downloaded MD5 mismatch: ' + name)
        partial.replace(path)
        log('verified ' + name)

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(fetch, records))
    (root / 'READY').write_text(datetime.datetime.now(datetime.timezone.utc).isoformat() + '\n')
    log('all eight database files verified')


if __name__ == '__main__':
    main(sys.argv[1])
