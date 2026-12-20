#!/usr/bin/env python3
"""Print an updated lock for review. Never apply changes automatically."""
from hashlib import sha256
from pathlib import Path
from subprocess import check_output
import json
import re
import sys


def fetch(url, *headers):
    args = ['curl', '-fsSL', '--proto', '=https', '--retry', '3', '--max-time', '120']
    for header in headers:
        args += ['-H', header]
    return check_output([*args, url])


locked = dict(line.split('=', 1) for line in (Path(__file__).resolve().parents[1] / 'upstream.lock').read_text().splitlines() if '=' in line)
driver = sys.argv[1] if len(sys.argv) == 2 else locked['DRIVER']
if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', driver) or len(sys.argv) > 2:
    raise SystemExit('Usage: python3 scripts/refresh.py [stable-driver-version]')
registry = 'https://ghcr.io/v2/trycua/linux/manifests/'
token = json.loads(fetch('https://ghcr.io/token?service=ghcr.io&scope=repository:trycua/linux:pull'))['token']
headers = ['Authorization: Bearer '+token, 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json']
index = json.loads(fetch(registry+'24.04-disk', *headers))
if index['annotations'].get('ai.cua.doctor.status') != 'pass':
    raise SystemExit('Cua has not marked this disk as passing.')
image, = [m for m in index['manifests'] if m['platform']['architecture']=='amd64' and m['platform']['os']=='linux']
digest = image['digest']
manifest = fetch(registry+digest, *headers)
if 'sha256:'+sha256(manifest).hexdigest() != digest:
    raise SystemExit('Incorrect OCI manifest digest')
layer, = json.loads(manifest)['layers']
if not layer['mediaType'].endswith('tar+gzip'):
    raise SystemExit('Unexpected disk format')
sums = fetch('https://github.com/trycua/cua/releases/download/cua-driver-rs-v'+driver+'/SHA256SUMS')
archive = 'cua-driver-rs-'+driver+'-linux-x86_64.tar.gz'
checksum, = [v.split()[0] for v in sums.decode().splitlines() if v.split()[-1].lstrip('*')==archive]
revision = index['annotations']['org.opencontainers.image.revision']
out = dict(REVISION=revision, MANIFEST=digest.removeprefix('sha256:'), LAYER=layer['digest'].removeprefix('sha256:'), DRIVER=driver, DRIVER_SHA256=checksum)
for field, value in out.items():
    if field != 'DRIVER' and not re.fullmatch(r'[0-9a-f]{40}' if field == 'REVISION' else r'[0-9a-f]{64}', value):
        raise SystemExit('Invalid value in '+field)
print('# ghcr.io/trycua/linux:24.04-disk, linux/amd64')
print('\n'.join(f'{field}={value}' for field, value in out.items()))
