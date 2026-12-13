"""Force runtime-loaded surface textures to GPU compression and mipmaps."""
from pathlib import Path
import re
for path in Path("godot/assets/materials").glob("*.jpg.import"):
    s=path.read_text()
    s=re.sub(r"(?m)^compress/mode=.*$","compress/mode=2",s)
    s=re.sub(r"(?m)^mipmaps/generate=.*$","mipmaps/generate=true",s)
    s=re.sub(r"(?m)^detect_3d/compress_to=.*$","detect_3d/compress_to=0",s)
    if "_normal.jpg.import" in path.name:
        s=re.sub(r"(?m)^compress/normal_map=.*$","compress/normal_map=1",s)
    path.write_text(s)
    print("VRAM_TEXTURE",path.name)
