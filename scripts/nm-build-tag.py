#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""The NativeMetal build tag (patch 0032 of patches/nativemetal-nm): sha256-12 over everything this repository feeds
into the AIR compiler's output, so that the compiler revision (the disk shader cache's key and every cache file's
header) changes whenever any of it changes, without a hand-made bump.

  python3 scripts/nm-build-tag.py NM_COMMIT [REPO_ROOT]     prints the tag (12 lower-case hex digits)

Hashed, in this order, each as "<name>\\n<bytes>\\n":
  NM_COMMIT (NativeMetal's base commit, nm.yml env),
  pins/inputs.json mesa_nm: base, tree, pin, series_sha256 (the Mesa pin),
  every patches/nativemetal-nm/*.patch and every patch of the Mesa series mesa_nm names (mesa_nm.series; none when it
  is empty, as in the A/B variant mesaup), names sorted bytewise.
Every NativeMetal patch counts, also those that change no compiler file: one stale cache entry costs a wrong picture,
one extra cold compile costs milliseconds."""
import hashlib, json, os, re, sys

if len(sys.argv) not in (2, 3) or not re.fullmatch(r'[0-9a-f]{40}', sys.argv[1]):
    sys.exit('usage: nm-build-tag.py NM_COMMIT(40 hex) [REPO_ROOT]')
root = sys.argv[2] if len(sys.argv) == 3 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
h = hashlib.sha256()


def part(name, data):
    h.update(name.encode() + b'\n' + data + b'\n')


part('nm_commit', sys.argv[1].encode())
pin = json.load(open(os.path.join(root, 'pins', 'inputs.json')))['mesa_nm']
for k in ('base', 'tree', 'pin', 'series_sha256'):
    part('mesa_nm.' + k, str(pin[k]).encode())
n = 0
for d in ['patches/nativemetal-nm'] + ([pin['series']] if pin.get('series') else []):
    names = sorted((x for x in os.listdir(os.path.join(root, d)) if x.endswith('.patch')), key=lambda s: s.encode())
    if not names:
        sys.exit('no patches in ' + d)
    for x in names:
        part(d + '/' + x, open(os.path.join(root, d, x), 'rb').read())
        n += 1
tag = h.hexdigest()[:12]
assert re.fullmatch(r'[0-9a-f]{12}', tag)
print(tag)
print('nm-build-tag: %s over nm %s, mesa_nm %s / %s, %d patches' % (tag, sys.argv[1][:12], str(pin['base'])[:12], str(pin['tree'])[:12], n),
      file=sys.stderr)
