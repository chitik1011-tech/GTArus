"""Generate Novograd's fictional road network and building footprints."""
import json
import math
from pathlib import Path
import random

rng = random.Random(72419)
out = Path("app/src/main/assets/street")
out.mkdir(parents=True, exist_ok=True)
axes = [-1000, -870, -735, -590, -460, -320, -185, -60, 60, 195, 330, 475, 620, 755, 875, 1000]
zs = [-1000, -865, -710, -575, -435, -300, -160, -35, 105, 235, 370, 510, 660, 800, 910, 1000]
roads, buildings, green = [], [], []


def bend(x, z):
    """Warp roads and parcels together, with small bends through the city centre."""
    return [
        round(x + (1 - abs(x) / 1000) * (16 * math.sin(z / 126) + 10 * math.sin((z + x) / 205)), 2),
        round(z + (1 - abs(z) / 1000) * (17 * math.sin(x / 153) + 9 * math.sin((x - z) / 197)), 2),
    ]


def road(a, b, width, kind="residential", drive=True):
    count = max(1, math.ceil(math.dist(a, b) / 19))
    points = [bend(*(a[k] + (b[k] - a[k]) * i / count for k in (0, 1))) for i in range(count + 1)]
    for p, q in zip(points, points[1:]):
        roads.append(p + q + [width, int(drive), kind, "asphalt" if drive else "paving_stones", 0])


def rect(x, z, w, d):
    return [bend(x - w / 2, z - d / 2), bend(x + w / 2, z - d / 2),
            bend(x + w / 2, z + d / 2), bend(x - w / 2, z + d / 2)]


def building(x, z, w, d, h, kind, material="concrete", roof="flat", wing=False):
    points = rect(x, z, w, d)
    if wing:
        points = [points[0], points[1], bend(x + w / 2, z - d * .10),
                  bend(x + w * .13, z - d * .10), bend(x + w * .13, z + d / 2), points[-1]]
    buildings.append(dict(p=points, h=h, k=kind, material=material, roof=roof))


def district(i, j, x, z):
    if i in (8, 9) and j in (5, 6, 7) or x > 470 and z < -170:
        return "industrial"
    if abs(x) < 225 and -175 < z < 320:
        return "downtown"
    if x < -220 and -530 < z < 450 or z > 465:
        return "suburban"
    return "residential"


# Layout uses a shared endpoint for each approaching lane at every intersection.
for i, x in enumerate(axes):
    for a, b in zip(zs, zs[1:]):
        major = i in (3, 7, 8, 11)
        road((x, a), (x, b), 13 if major else 8.6, "secondary" if major else "residential")
for j, z in enumerate(zs):
    for a, b in zip(axes, axes[1:]):
        major = j in (3, 7, 8, 11)
        road((a, z), (b, z), 13 if major else 8.6, "secondary" if major else "residential")

for i, (a, b) in enumerate(zip(axes, axes[1:])):
    for j, (c, d) in enumerate(zip(zs, zs[1:])):
        x, z = (a + b) / 2, (c + d) / 2
        w, depth = b - a, d - c
        neighborhood = district(i, j, x, z)
        if ((i * 7 + j * 11) % 8 == 0 and neighborhood != "industrial") or (i, j) == (7, 8):
            green.append(dict(p=rect(x, z, w - 24, depth - 24), k="park"))
            road((a + 11, z), (b - 11, z), 2.8, "footway", False)
            road((x, c + 11), (x, d - 11), 2.8, "footway", False)
            continue

        for corner, (sx, sz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
            px, pz = x + sx * w * .30, z + sz * depth * .30
            if neighborhood == "downtown":
                kind = ("shop", "office", "panel", "stalinka")[(corner + i + j) % 4]
                if kind == "shop":
                    building(px, pz, min(29, w * .24), 14, 5, kind, "brick", wing=corner % 2 == 0)
                elif kind == "office":
                    building(px, pz, min(25, w * .22), min(28, depth * .22),
                             rng.choice([17, 21, 24]), kind, "glass", wing=corner % 2 == 1)
                else:
                    building(px, pz, min(31, w * .25), min(22, depth * .21),
                             rng.choice([12, 15, 18, 22]), kind, "brick" if kind == "stalinka" else "concrete",
                             wing=rng.random() < .28)
            elif neighborhood == "industrial":
                kind = ("industrial", "industrial", "garage", "shop")[corner]
                building(px, pz, min(31, w * .27), min(27, depth * .25),
                         rng.choice([7.5, 9.0]) if kind == "industrial" else 4.7, kind, "metal",
                         "gabled" if kind == "industrial" else "flat")
            elif neighborhood == "suburban":
                width, length = rng.uniform(10, 14), rng.uniform(9, 14)
                building(px, pz, width, length, rng.choice([4.3, 5.2, 6.1]), "detached", "brick", "gabled")
                building(px - sx * (width / 2 + 5.5), pz + sz * 2, 4.8, 6.1, 2.8, "garage")
                building(px + sx * 1.8, pz - sz * (length / 2 + 11), width - 1, length - 2, 4.8,
                         "house", "plaster", "gabled")
            else:
                kind = ("house", "panel", "stall", "residential")[(corner + i + 2 * j) % 4]
                if kind == "stall":
                    kind = "shop" if (i + j) % 3 == 0 else "garage"
                building(px, pz, min(w * .23, rng.uniform(13, 23)), min(depth * .21, rng.uniform(12, 19)),
                         rng.uniform(4.5, 6.2) if kind in ("house", "shop", "garage") else rng.choice([9, 12, 15]),
                         kind, "concrete" if kind in ("garage", "panel") else "brick",
                         "gabled" if kind == "house" else "flat", wing=kind == "residential" and corner == 2)

        green.append(dict(p=rect(x, z, min(34, w * .29), min(34, depth * .29)), k="courtyard"))
        road((a + 11, z), (b - 11, z), 2.4, "footway", False)
        road((x, c + 11), (x, d - 11), 2.4, "footway", False)

# Validate the map before it reaches the APK. Every carriageway belongs to the same graph.
nodes = {}
for r in roads:
    if r[5]:
        p, q = tuple(r[:2]), tuple(r[2:4])
        nodes.setdefault(p, []).append(q)
        nodes.setdefault(q, []).append(p)
pending = [next(iter(nodes))]
seen = set(pending)
for p in pending:
    for q in nodes[p]:
        if q not in seen:
            seen.add(q)
            pending.append(q)
assert len(seen) == len(nodes)
assert sum(len(neighbors) >= 3 for neighbors in nodes.values()) > 180
assert len(roads) > 1000 and len(buildings) > 600
assert all(.4 < math.dist(r[:2], r[2:4]) < 22.5 for r in roads)
assert all(-1000 <= v <= 1000 for r in roads for v in r[:4])
data = dict(city="Novograd", roads=roads, buildings=buildings, green=green, water=[])
(out / "city.json").write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
print("CITY_GENERATED Novograd", len(roads), len(buildings), len(green), "intersections", sum(len(n) >= 3 for n in nodes.values()))
