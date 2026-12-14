"""Package city-10km with the pinned Godot 4.4.1 Android debug runtime and imports."""
import argparse
import hashlib
from pathlib import Path
import re
import struct
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED

PROJECT = Path(__file__).resolve().parents[1] / 'godot'
BASE = {
    'e647409f077f8fbf90950355349cdfaeff3d48b0fabc9ab0af8fe74a0cba03a4': ('com.gtarus.cityx', 'GTArus 10 VK'),
    '510454fe480284085b6c90b0594e4096bf3ff8e822760ca509bdc54fbe9d3993': ('com.gtarus.cityg', 'GTArus 10 GL'),
}
UID = '.godot/uid_cache.bin'
TARGET = re.compile(rb'^path(?:\.etc2)?="res://([^"\n]+)"', re.M)


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def merge_uids(*blobs):
    table = {}
    for data in blobs:
        offset = 4
        for _ in range(struct.unpack_from('<I', data)[0]):
            key, length = struct.unpack_from('<QI', data, offset)
            offset += 12
            name = data[offset:offset + length]
            offset += length
            if name.startswith(b'res://tests/'):
                continue
            if key in table and table[key] != name:
                raise ValueError(f'UID collision for {name!r}')
            table[key] = name
        if offset != len(data):
            raise ValueError('Malformed Godot UID cache')
    return struct.pack('<I', len(table)) + b''.join(
        struct.pack('<QI', key, len(name)) + name for key, name in table.items())


def replace_utf16(data, old, new, count):
    old, new = (s.encode('utf-16le') for s in (old, new))
    if len(old) != len(new) or data.count(old) != count:
        raise ValueError('Unexpected Android resource table')
    return data.replace(old, new)


def overlay(source, addon, output, app_id, title):
    with ZipFile(source) as base, ZipFile(output, 'w', compression=ZIP_DEFLATED, compresslevel=3) as out:
        for entry in base.infolist():
            name = entry.filename
            if name.startswith('META-INF/') and name.endswith(('.RSA', '.SF', '.MF')):
                continue
            if name.startswith('assets/tests/') or name.endswith(('.gd.remap', '.gdc', '-main.scn')):
                continue
            if name in ('assets/main.tscn.remap', 'assets/' + UID):
                continue
            data = base.read(entry)
            if name == 'AndroidManifest.xml':
                data = replace_utf16(data, 'com.gtarus.godot', app_id, 3)
            elif name == 'resources.arsc':
                data = replace_utf16(data, 'GTArus Godot', title, 42)
            out.writestr(name, data, compress_type=entry.compress_type)
        out.writestr('assets/' + UID, merge_uids(base.read('assets/' + UID), (addon / UID).read_bytes()))
        for path in [*sorted(PROJECT.glob('*.gd')), PROJECT / 'main.tscn',
                     PROJECT / 'garage/catalog.gd', PROJECT / 'garage/credits.txt']:
            out.write(path, 'assets/' + path.relative_to(PROJECT).as_posix())
        for glb in (PROJECT / 'garage').glob('*.glb'):
            if digest(glb) != digest(addon / 'garage' / glb.name):
                raise ValueError('Mismatched garage import for ' + glb.name)
        for path in sorted((addon / 'garage').glob('*.import')):
            remap = path.read_bytes().split(b'[deps]')[0].rstrip() + b'\n'
            remap = re.sub(rb'^path\.s3tc=.*\n', b'', remap, flags=re.M)
            target, = TARGET.findall(remap)
            out.writestr('assets/garage/' + path.name, remap)
            out.write(addon / target.decode(), 'assets/' + target.decode(), compress_type=ZIP_STORED)


def verify(apk, app_id, title):
    with ZipFile(apk) as package:
        members = set(package.namelist())
        if len(members) != len(package.namelist()) or package.testzip():
            raise ValueError('Corrupt archive or duplicate member')
        needed = {'assets/main.tscn', 'assets/city.gd', 'assets/project.binary', 'assets/garage/credits.txt',
                  'lib/arm64-v8a/libgodot_android.so', 'lib/x86_64/libgodot_android.so'}
        needed.update('assets/garage/' + f.name + '.import' for f in (PROJECT / 'garage').glob('*.glb'))
        redirects = 0
        for name in members:
            if name.startswith('assets/') and name.endswith(('.import', '.remap')):
                target, = TARGET.findall(package.read(name))
                needed.add('assets/' + target.decode())
                redirects += 1
        if needed - members:
            raise ValueError('Missing resources ' + str(needed - members))
        print(f'{len(members)} ZIP members, {redirects} verified Godot imports and remaps')
    manifest = subprocess.check_output(['aapt', 'dump', 'xmltree', apk, 'AndroidManifest.xml'], text=True)
    if f'package="{app_id}"' not in manifest or f'"{app_id}.fileprovider"' not in manifest or 'com.gtarus.godot' in manifest:
        raise ValueError('Invalid package or provider authority')
    labels = subprocess.check_output(['aapt', 'dump', 'strings', apk], text=True)
    if title not in labels:
        raise ValueError('Invalid application label')
    print(app_id, title, digest(apk), apk.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('base', 'addon', 'debug_key', 'apk'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    identity = BASE.get(digest(args.base))
    if not identity or args.base.resolve() == args.apk.resolve():
        parser.error('Use an unmodified 49166921499 debug or compatibility APK and a new output path')
    args.apk.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.apk.parent) as work:
        raw, aligned, signed = (Path(work) / (s + '.apk') for s in ('raw', 'aligned', 'signed'))
        overlay(args.base, args.addon, raw, *identity)
        subprocess.run(['zipalign', '-P', '16', '4', raw, aligned], check=True)
        subprocess.run(['apksigner', 'sign', '--ks', args.debug_key, '--ks-key-alias', 'androiddebugkey',
                        '--ks-pass', 'pass:android', '--out', signed, aligned], check=True)
        subprocess.run(['apksigner', 'verify', '--verbose', signed], check=True)
        subprocess.run(['zipalign', '-c', '-P', '16', '4', signed], check=True)
        verify(signed, *identity)
        signed.replace(args.apk)
        print('Verified', args.apk)


if __name__ == '__main__':
    main()
