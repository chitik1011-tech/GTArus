"""Set GPU compression and mipmaps after Godot's initial import pass."""
from pathlib import Path
import argparse
import re


def configure(path):
    text = path.read_text()
    options = {'compress/mode': 2, 'mipmaps/generate': 'true', 'detect_3d/compress_to': 0}
    if path.with_suffix('').stem.endswith('_normal'):
        options['compress/normal_map'] = 1
    if path.parent.name == 'garage':
        options['compress/high_quality'] = 'false'
    for key, value in options.items():
        text, count = re.subn(r'(?m)^' + re.escape(key) + '=.*$', f'{key}={value}', text)
        if count != 1:
            raise ValueError(f'Unexpected Godot import option {key} in {path}')
    path.write_text(text)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project', nargs='?', type=Path, default=Path('godot'))
    project = parser.parse_args().project
    for folder, patterns in [('assets/materials', ['*.jpg.import']), ('garage', ['*.jpg.import', '*.png.import'])]:
        textures = [f for pattern in patterns for f in (project / folder).glob(pattern)]
        for texture in textures:
            configure(texture)
        print('VRAM_TEXTURE', folder, len(textures))
