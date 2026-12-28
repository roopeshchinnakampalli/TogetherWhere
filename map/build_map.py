#!/usr/bin/env python3
"""Makes world.pmtiles, the map inside both apps, from Natural Earth (public domain).
It also copies style.json, so run it after changing that.

    pip install shapely tippecanoe
    python3 map/build_map.py <folder for the downloads>
"""
import json, math, pathlib, random, shutil, subprocess, sys, urllib.request
from shapely import STRtree, points
from shapely.geometry import shape, mapping, MultiLineString

ROOT = pathlib.Path(__file__).resolve().parent.parent
work = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "map-downloads")
work.mkdir(parents=True, exist_ok=True)


def load(name):
    file = work / f"{name}.json"
    if not file.exists():
        urllib.request.urlretrieve(f"https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/{name}.geojson", file)
    return [(shape(f["geometry"]), {k.lower(): v for k, v in f["properties"].items()}) for f in json.loads(file.read_text())["features"] if f["geometry"]]


def save(name, features):
    """features: (shape, first zoom it shows at)"""
    file = work / f"layer_{name}.geojson"
    with file.open("w") as out:
        for geometry, zoom in features:
            out.write(json.dumps({"type": "Feature", "properties": {}, "tippecanoe": {"minzoom": zoom}, "geometry": mapping(geometry)}) + "\n")
    return ["-L", f"{name}:{file}"]


def edges(polygon):
    parts = polygon.geoms if hasattr(polygon, "geoms") else [polygon]
    return MultiLineString([ring.coords for p in parts for ring in (p.exterior, *p.interiors)])


def ridges():
    """Small mountains, sprinkled evenly over the world's real ranges."""
    ranges = [g for g, p in load("ne_10m_geography_regions_polys") if p["featurecla"] == "Range/mtn"]
    tree, dice, found = STRtree(ranges), random.Random(7), []
    for step, zoom in ((1.5, 2), (0.75, 5)):
        lat = -60.0
        while lat < 80:
            wide = step / math.cos(math.radians(lat))
            lon = -180 + dice.random() * wide
            while lon < 180:
                spot = points(lon + dice.uniform(-.25, .25) * wide, lat + dice.uniform(-.25, .25) * step)
                if len(tree.query(spot, predicate="within")):
                    found.append((spot, zoom))
                lon += wide
            lat += step * 0.62
    return found


land = load("ne_10m_land")
layers = save("land", [(g, 0) for g, _ in land])
layers += save("coast", [(edges(g), 0) for g, _ in land])
layers += save("lakes", [(g, max(0, min(6, int(p["scalerank"])))) for g, p in load("ne_10m_lakes") if p["scalerank"] <= 7])
layers += save("rivers", [(g, max(2, min(6, int(p["scalerank"]) - 1))) for g, p in load("ne_10m_rivers_lake_centerlines") if p["scalerank"] <= 7])
layers += save("states", [(g, 3 if p["scalerank"] <= 2 else 5) for g, p in load("ne_10m_admin_1_states_provinces_lines") if p["scalerank"] <= 6])
layers += save("borders", [(g, 0) for g, _ in load("ne_10m_admin_0_boundary_lines_land")])
layers += save("ridges", ridges())

out = work / "world.pmtiles"
subprocess.run(["tippecanoe", "-q", "-f", "-o", str(out), "-Z0", "-z6", "--no-feature-limit", "--no-tile-size-limit", "-r1",
                "--simplification=3", "--no-tiny-polygon-reduction", "--full-detail=11", "-n", "Togetherwhere map",
                "-A", "Natural Earth", *layers], check=True)
for app in ("ios/Togetherwhere/Map", "android/app/src/main/assets"):
    (ROOT / app).mkdir(parents=True, exist_ok=True)
    shutil.copy(out, ROOT / app / "world.pmtiles")
    shutil.copy(ROOT / "map/style.json", ROOT / app / "style.json")
print(f"world.pmtiles: {out.stat().st_size / 1e6:.1f} MB")
