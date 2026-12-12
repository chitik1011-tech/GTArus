"""Rebuild the bundled 512px ETC1 road textures on Linux x86-64 with Pillow.

Asphalt Track by Dimitrios Savva (Poly Haven), CC0 1.0.
https://polyhaven.com/a/asphalt_track
"""

import ctypes
import hashlib
import io
from pathlib import Path
import random
import struct
import tempfile
import urllib.request
import zipfile

from PIL import Image, ImageChops, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SIZE = 512
SOURCE = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/asphalt_track/asphalt_track_{}_1k.jpg"
MAPS = {
    "diff": "05c4e79cd99160075969d37bfc6ef72be262153a410bb45510b2c23f7303894c",
    "nor_gl": "18caf02427a7cd9cd577ceae5aa9daa7bb3ffba60598e2df8aaf75d1925a8a94",
    "rough": "0646d0cfbe6bf9ea4a8a9e43aec826e7ec32a10b8aff61bf5a4ec02b1bc3c363",
}
NATIVES = ("https://repo.maven.apache.org/maven2/com/badlogicgames/gdx/gdx-platform/1.13.1/"
           "gdx-platform-1.13.1-natives-desktop.jar")
NATIVES_SHA = "67372d5858f6964bdf5782fb7c961c174371f543dd387df3031d17d4b98aa965"


def fetch(url, expected_hash):
    with urllib.request.urlopen(url, timeout=40) as response:
        data = response.read()
    if hashlib.sha256(data).hexdigest() != expected_hash:
        raise ValueError(f"Checksum mismatch: {url}")
    return data


def image(kind, mode):
    with Image.open(io.BytesIO(fetch(SOURCE.format(kind), MAPS[kind]))) as source:
        return source.convert(mode).resize((SIZE, SIZE), Image.Resampling.LANCZOS)


def asphalt_color():
    base = image("diff", "L").point(lambda p: round(9 + 156 * (p / 255) ** 0.62))
    cracks = Image.new("L", base.size)
    pen = ImageDraw.Draw(cracks)
    rng = random.Random(2873)
    for x, y, length in [(123, 32, 120), (381, 207, 135), (251, 419, 58)]:
        path = [(x, y)]
        for _ in range(length // 5):
            x += rng.randint(-7, 7)
            y += 5
            path.append((x, y))
        pen.line(path, fill=18, width=2)
        bx, by = path[len(path) // 2]
        pen.line([(bx, by), (bx + 10, by + 7), (bx + 29, by + 9), (bx + 38, by + 21)], fill=14)
    return ImageOps.colorize(ImageChops.subtract(base, cracks), (0, 0, 0), (248, 253, 255))


def packed_material():
    normal_x, normal_y, _ = image("nor_gl", "RGB").split()
    return Image.merge("RGB", (normal_x, normal_y, image("rough", "L")))


def save_etc1_ktx(path, source, encode):
    levels = SIZE.bit_length()
    # KTX 1.1 uses GL_ETC1_RGB8_OES with no uncompressed type/format.
    header = struct.pack("<13I", 0x04030201, 0, 1, 0, 0x8D64, 0x1907,
                         SIZE, SIZE, 0, 0, 1, levels, 0)
    with path.open("wb") as handle:
        handle.write(b"\xabKTX 11\xbb\r\n\x1a\n" + header)
        for level in range(levels):
            edge = SIZE >> level
            pixels = source.resize((edge, edge), Image.Resampling.BOX).tobytes()
            byte_count = ((edge + 3) // 4) ** 2 * 8
            compressed = ctypes.create_string_buffer(byte_count)
            if encode(pixels, edge, edge, 3, edge * 3, compressed) != 0:
                raise RuntimeError(f"ETC1 encoding failed for {path.name} level {level}")
            handle.write(struct.pack("<I", byte_count))
            handle.write(compressed.raw)
    print(path.name, path.stat().st_size, hashlib.sha256(path.read_bytes()).hexdigest())


def main():
    output = ROOT / "app/src/main/assets/street"
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temporary, zipfile.ZipFile(io.BytesIO(fetch(NATIVES, NATIVES_SHA))) as archive:
        library = Path(temporary) / "libgdx64.so"
        library.write_bytes(archive.read(library.name))
        encode = ctypes.CDLL(str(library)).etc1_encode_image
        encode.argtypes = [ctypes.c_char_p, *([ctypes.c_uint] * 4), ctypes.c_void_p]
        encode.restype = ctypes.c_int
        save_etc1_ktx(output / "road_albedo.ktx", asphalt_color(), encode)
        save_etc1_ktx(output / "road_normal_roughness.ktx", packed_material(), encode)


if __name__ == "__main__":
    main()
