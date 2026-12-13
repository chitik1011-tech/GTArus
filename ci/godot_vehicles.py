"""Build traffic and player LODs from the authored Vinish.dev car collection."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import time
from urllib.request import Request, urlopen

from optimize_mobile_textures import optimize


BASE = "https://models.vinish.dev/realistic-cars/"
LICENSE = "https://creativecommons.org/licenses/by/4.0/"
# SHA-256 of each original downloadable GLB. Credits come from the pinned files.
CARS = {
    "sedan": ("executive-sedan", "ebee0b15f33ea53442b8f0b803cceacba636f935bdc89b78220f4d18671b408c"),
    "coupe": ("rear-engine-sports-coupe", "ab2e27716de230bd603964772bba723e72a6b6c1aebe9d1bb87cedf9415f078e"),
    "saloon": ("sport-sedan", "f17f4ab1b646743e5593266262b447744ea82aaf096d8a24863b1010bab6d7bf"),
    "compact": ("hot-hatchback", "fab901c9018e8c95d7157cb88427a458e865028d5547f00065310147cc5366ab"),
    "suv": ("luxury-suv", "40990c9f7c06e5407d8f52186ec2a393322e339acfaf88cd8a50e382daa5f8b8"),
    "offroader": ("boxy-off-roader", "e05c64f1b8f131c1a1d88d55c506afc008bbd5378a8523123dc006c5812aba7e"),
    "fastback": ("electric-fastback", "d7dae8863d0b6fc4fd42a6201b19f86cb67f3e3497fbe385d602396941939929"),
    "tourer": ("grand-tourer", "7998bce260ca45c5f0a5a9eea5ceb06c76c0f61399e1e2394c4dcaca0383c9c4"),
    "supercar": ("mid-engine-supercar", "153bb0ff391dbcd816acb2f22cec30e212f65fffd6477ed903a20783cfbc2e3a"),
    "muscle": ("muscle-coupe", "f3fc9864f2850c3cd62e9655f8529ce2a0641f1b863b9a9c1196dc4a9c9fc890"),
    "retro": ("retro-city-car", "6f4f02a70a4460b4aefcc96e1a3d57f11b21c9a1278f70aece40046a727d4da4"),
    "limousine": ("luxury-limousine", "24e1f842ff96a02e149367f7cc8776ef4d7e05d20f7ec94f6845887077effaab"),
}


def document(blob):
    magic, version, size, length, tag = struct.unpack_from('<4sIII4s', blob)
    if (magic, version, size, tag) != (b'glTF', 2, len(blob), b'JSON') or length > size - 28:
        raise ValueError('Invalid vehicle GLB header')
    binary, kind = struct.unpack_from('<I4s', blob, 20 + length)
    if kind != b'BIN\0' or binary + length + 28 != size:
        raise ValueError('Invalid vehicle binary length')
    doc = json.loads(blob[20:20 + length])
    if any('uri' in entry for entry in doc['buffers'] + doc.get('images', [])):
        raise ValueError('Vehicle GLB must be self-contained')
    return doc


def fetch(root, name):
    slug, digest = CARS[name]
    url = BASE + slug + '.glb'
    request = Request(url, headers={'User-Agent': 'Mozilla/5.0 (GTArus asset importer)'})
    for attempt in range(3):
        try:
            with urlopen(request, timeout=60) as response:
                blob = response.read(8 * 1024 * 1024)
            break
        except OSError:
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)
    if hashlib.sha256(blob).hexdigest() != digest:
        raise ValueError('Vehicle SHA-256 mismatch: ' + slug)
    metadata = document(blob)['asset']['extras']
    if metadata['licenseUrl'] != LICENSE or metadata['author'] != 'vinish.dev':
        raise ValueError('Unexpected license: ' + slug)
    (root / (name + '.glb')).write_bytes(blob)
    return (f"{name}: {metadata['credit']} {LICENSE} Source: {url} "
            "Modified in Blender: paint, traffic materials, simplified geometry and textures.")


def validate(doc, hero):
    # Reused wheel meshes cost one draw per instance. Count all nodes, not unique meshes.
    triangles = surfaces = 0
    wheels = set()
    for node in doc['nodes']:
        if 'mesh' not in node:
            continue
        name = node.get('name', '')
        if name.startswith('Wheel_'):
            wheels.add(name)
            x, y, z = node['translation']
            if not (.5 < abs(x) < 1.2 and .2 < y < .55 and .8 < abs(z) < 2.2
                    and (x > 0) == name.endswith('L') and (z > 0) == name.startswith('Wheel_F')):
                raise ValueError('Invalid wheel pivot: ' + name)
        for part in doc['meshes'][node['mesh']]['primitives']:
            count = doc['accessors'][part['indices']]['count']
            if part.get('mode', 4) != 4 or count < 3 or count % 3:
                raise ValueError('Invalid vehicle triangles')
            triangles += count // 3
            surfaces += 1
    if hero and wheels != {'Wheel_FL', 'Wheel_FR', 'Wheel_RL', 'Wheel_RR'}:
        raise ValueError(f'Hero wheel nodes lost: {wheels}')
    if not hero and (doc.get('images') or surfaces > 12):
        raise ValueError(f'Traffic material budget exceeded: {surfaces}')
    if not 500 < triangles <= (85000 if hero else 16000):
        raise ValueError(f'Invalid vehicle triangle count: {triangles}')
    return triangles, surfaces


def pack(tool, root, name, hero):
    src = root / (name + ('.hero.glb' if hero else '.traffic.glb'))
    result = root / 'products' / (name + ('_hero.glb' if hero else '.glb'))
    flags = ['-kn', '-km'] if hero else ['-mm']
    subprocess.run([tool, '-i', str(src), '-o', str(result), '-noq', '-si',
                    '0.43' if hero else '0.075', '-se', '0.05' if hero else '0.10', '-sa', *flags],
                   check=True, timeout=90)
    if hero:
        optimize(result, 1024)
    blob = result.read_bytes()
    triangles, surfaces = validate(document(blob), hero)
    print('BOULEVARD_CAR_OK', result.name, triangles, 'tris', surfaces, 'surfaces', len(blob), flush=True)
    return result


def prepare_vehicles(tool, props):
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        (root / 'products').mkdir()
        with ThreadPoolExecutor(max_workers=3) as pool:
            credits = list(pool.map(lambda name: fetch(root, name), CARS))
        subprocess.run(['blender', '-b', '-t', '2', '--factory-startup', '--python-exit-code', '1',
                        '--python', str(Path(__file__).with_name('blender_vehicle_import.py')),
                        '--', '--batch', str(root), *CARS], check=True, timeout=600)
        products = [pack(tool, root, name, hero) for name in CARS for hero in (True, False)]
        for path in products:
            shutil.copyfile(path, props / path.name)
        return credits
