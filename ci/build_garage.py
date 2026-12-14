"""Regenerate the CC BY garage with Blender 3.4 and gltfpack 0.25 on PATH."""
import hashlib
import subprocess
import tempfile
import urllib.request
from pathlib import Path

from optimize_mobile_textures import optimize

HERE = Path(__file__).resolve().parent
GARAGE = HERE.parent / 'godot' / 'garage'


def build():
    credits = (GARAGE / 'credits.txt').read_text().splitlines()
    with tempfile.TemporaryDirectory() as work:
        raw = Path(work) / 'source'
        raw.mkdir()
        names = []
        for url, sha in zip(credits[4::3], credits[5::3], strict=True):
            assert url.startswith('https://models.vinish.dev/')
            path = raw / Path(url).name
            urllib.request.urlretrieve(url, path)
            if hashlib.sha256(path.read_bytes()).hexdigest() != sha:
                raise ValueError(f'Updated source, review license before building {path.name}')
            names.append(path.stem)
        subprocess.run(['blender', '--background', '--python-exit-code', '1', '--python',
                        HERE / 'garage_blender.py', '--', raw, work, *names], check=True)
        for name in names:
            dst = GARAGE / (name + '.glb')
            subprocess.run(['gltfpack', '-i', Path(work) / dst.name, '-o', dst, '-si',
                            '0.36', '-sa', '-kn', '-km', '-noq'], check=True)
            optimize(dst, 256)


if __name__ == '__main__':
    build()
