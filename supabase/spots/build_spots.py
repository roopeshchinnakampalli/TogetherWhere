#!/usr/bin/env python3
"""Makes spots.tsv, the places people can search for.

Towns come from GeoNames (CC BY 4.0) through the npm packages "cities.json" and "all-the-cities" (for the
number of people). Countries, states, US national parks and islands come from Natural Earth (public domain).
Well-known holiday regions that neither has are listed below.

    pip install shapely
    python3 supabase/spots/build_spots.py <folder with cities.json, admin1.json, population.tsv and Natural Earth's geojson>

population.tsv is all-the-cities as "country, name, lat, lon, people".
"""
import collections, json, math, pathlib, re, sys, unicodedata
import numpy as np
from shapely import STRtree, points
from shapely.geometry import shape

src = pathlib.Path(sys.argv[1])
US = "United States"
# name, region, latitude, longitude, picture
KNOWN = [
    ("Outer Banks", "North Carolina, " + US, 35.6, -75.47, "beach"), ("Cape Cod", "Massachusetts, " + US, 41.69, -70.29, "beach"),
    ("Martha's Vineyard", "Massachusetts, " + US, 41.39, -70.64, "beach"), ("The Hamptons", "New York, " + US, 40.91, -72.33, "beach"),
    ("Catskills", "New York, " + US, 42.1, -74.35, "mountains"), ("Adirondacks", "New York, " + US, 44.0, -74.3, "lake"),
    ("Lake Placid", "New York, " + US, 44.28, -73.982, "mountains"),
    ("Finger Lakes", "New York, " + US, 42.72, -76.9, "lake"), ("Hudson Valley", "New York, " + US, 41.75, -73.95, "countryside"),
    ("Poconos", "Pennsylvania, " + US, 41.1, -75.35, "lake"), ("Jersey Shore", "New Jersey, " + US, 39.75, -74.1, "beach"),
    ("Berkshires", "Massachusetts, " + US, 42.4, -73.25, "countryside"), ("White Mountains", "New Hampshire, " + US, 44.1, -71.4, "mountains"),
    ("Blue Ridge Mountains", "North Carolina, " + US, 35.77, -82.27, "mountains"), ("Florida Keys", "Florida, " + US, 24.73, -81.05, "island"),
    ("Napa Valley", "California, " + US, 38.5, -122.33, "countryside"), ("Sonoma Valley", "California, " + US, 38.35, -122.52, "countryside"),
    ("Big Sur", "California, " + US, 36.27, -121.81, "road_trip"), ("Lake Tahoe", "California, " + US, 39.05, -120.08, "lake"),
    ("Lake Powell", "Utah, " + US, 37.07, -111.24, "desert"), ("Columbia River Gorge", "Oregon, " + US, 45.69, -121.9, "road_trip"),
    ("Texas Hill Country", "Texas, " + US, 30.27, -98.87, "countryside"), ("Ozarks", "Arkansas, " + US, 36.2, -92.9, "lake"),
    ("Great Lakes", US, 45.0, -84.5, "lake"), ("Route 66", US, 35.2, -106.6, "road_trip"),
    ("Banff National Park", "Alberta, Canada", 51.5, -115.93, "mountains"), ("Jasper National Park", "Alberta, Canada", 52.87, -117.95, "mountains"),
    ("Muskoka", "Ontario, Canada", 45.05, -79.4, "lake"), ("Niagara Falls", "Ontario, Canada", 43.08, -79.08, "lake"),
    ("Riviera Maya", "Quintana Roo, Mexico", 20.5, -87.2, "beach"), ("Los Cabos", "Baja California Sur, Mexico", 22.97, -109.78, "beach"),
    ("Machu Picchu", "Cusco, Peru", -13.16, -72.54, "mountains"), ("Patagonia", "Argentina and Chile", -49.3, -72.9, "mountains"),
    ("Amalfi Coast", "Campania, Italy", 40.63, 14.6, "beach"), ("Tuscany", "Italy", 43.45, 11.1, "countryside"),
    ("Cinque Terre", "Liguria, Italy", 44.12, 9.71, "beach"), ("Lake Como", "Lombardy, Italy", 46.02, 9.26, "lake"),
    ("Lake Garda", "Italy", 45.65, 10.67, "lake"), ("Dolomites", "Italy", 46.41, 11.84, "mountains"),
    ("French Riviera", "France", 43.55, 7.02, "beach"), ("Provence", "France", 43.9, 5.6, "countryside"),
    ("Loire Valley", "France", 47.4, 0.8, "countryside"), ("French Alps", "France", 45.6, 6.7, "snow"),
    ("Swiss Alps", "Switzerland", 46.55, 8.0, "snow"), ("Black Forest", "Germany", 48.1, 8.2, "countryside"),
    ("Algarve", "Portugal", 37.1, -8.2, "beach"), ("Costa Brava", "Catalonia, Spain", 41.9, 3.1, "beach"),
    ("Costa del Sol", "Andalusia, Spain", 36.55, -4.7, "beach"), ("Scottish Highlands", "Scotland, United Kingdom", 57.1, -4.7, "mountains"),
    ("Lake District", "England, United Kingdom", 54.46, -3.09, "lake"), ("Cotswolds", "England, United Kingdom", 51.83, -1.8, "countryside"),
    ("Cornwall", "England, United Kingdom", 50.4, -4.9, "beach"), ("Ring of Kerry", "Ireland", 51.95, -9.9, "road_trip"),
    ("Dalmatian Coast", "Croatia", 43.4, 16.4, "beach"), ("Cappadocia", "Türkiye", 38.65, 34.84, "desert"),
    ("Lofoten", "Norway", 68.2, 13.9, "snow"), ("Serengeti National Park", "Tanzania", -2.33, 34.83, "camping"),
    ("Maasai Mara", "Kenya", -1.5, 35.14, "camping"), ("Kruger National Park", "South Africa", -24.0, 31.5, "camping"),
    ("Garden Route", "South Africa", -34.0, 22.8, "road_trip"), ("Goa", "India", 15.35, 74.0, "beach"),
    ("Kerala Backwaters", "Kerala, India", 9.5, 76.35, "lake"), ("Ladakh", "India", 34.2, 77.6, "mountains"),
    ("Mount Fuji", "Japan", 35.36, 138.73, "mountains"), ("Ha Long Bay", "Vietnam", 20.9, 107.1, "island"),
    ("Great Barrier Reef", "Queensland, Australia", -18.3, 147.7, "island"), ("Great Ocean Road", "Victoria, Australia", -38.7, 143.4, "road_trip"),
    ("Milford Sound", "New Zealand", -44.65, 167.9, "mountains"), ("Santorini", "Greece", 36.4, 25.43, "island"),
    ("Mykonos", "Greece", 37.45, 25.37, "island"), ("Phuket", "Thailand", 7.95, 98.34, "island"), ("Ko Samui", "Thailand", 9.51, 100.01, "island"),
]
PICTURES = {"Acadia National Park": "lake", "Shenandoah National Park": "mountains"}


def features(name):
    return [(shape(f["geometry"]), {k.lower(): v for k, v in f["properties"].items()}) for f in json.loads((src / f"{name}.json").read_text())["features"] if f["geometry"]]


def plain(text):
    return "".join(c for c in unicodedata.normalize("NFKD", text) if not unicodedata.combining(c)).lower().strip()


rows = []  # name, region, lat, lon, rank, picture or None
countries = features("ne_10m_admin_0_countries_lakes")
country = {}
for _, p in countries:
    code = p["iso_a2_eh"] if p["iso_a2_eh"] != "-99" else p["iso_a2"]
    country.setdefault(code, p["admin"].replace("United States of America", US).replace("Turkey", "Türkiye"))
    if p["type"] != "Lease" and p["pop_est"] > 0 and p["continent"] != "Antarctica":
        rows.append((country[code] if code != "-99" else p["admin"], p["continent"].replace("Seven seas (open ocean)", ""), p["label_y"], p["label_x"], 95, None))
country |= {"BQ": "Caribbean Netherlands", "GF": "French Guiana", "GP": "Guadeloupe", "MQ": "Martinique", "RE": "Réunion", "YT": "Mayotte",
            "SJ": "Svalbard", "CX": "Christmas Island", "CC": "Cocos Islands", "TK": "Tokelau", "XK": "Kosovo", "GI": "Gibraltar", "BV": "Bouvet Island"}

states = [(g, p) for g, p in features("ne_10m_admin_1_states_provinces_lakes") if p["iso_a2"] == "US"]
for g, p in states:
    rows.append((p["name"], US, p["latitude"], p["longitude"], 88, None))
state_tree = STRtree([g for g, _ in states])

for name, region, lat, lon, picture in KNOWN:
    rows.append((name, region, lat, lon, 85, picture))

seen = set()
for file in ("ne_10m_parks_and_protected_lands_area", "ne_10m_parks_and_protected_lands_point"):
    for g, p in features(file):
        kind = p["unit_type"]
        if kind not in ("National Park", "National Park and Preserve", "National Monument", "National Recreation Area", "National Preserve", "National Seashore", "National Lakeshore", "National Monument and Preserve"):
            continue
        name = f'{p["name"]} {kind}' if not p["name"].endswith(kind) else p["name"]
        if name in seen or "Unit" in name:
            continue
        seen.add(name)
        spot = g.representative_point()
        where = states[state_tree.nearest(spot)][1]["name"]
        rows.append((name, f"{where}, {US}", spot.y, spot.x, 80 if "Park" in kind else 45, PICTURES.get(name)))

country_tree = STRtree([g for g, _ in countries])
for g, p in features("ne_10m_geography_regions_polys"):
    name = p["name"] or ""
    if p["featurecla"] != "Island" or re.search(r"[.()]", name) or name.isupper():
        continue
    spot = g.representative_point()
    where = country.get(countries[country_tree.nearest(spot)][1]["iso_a2_eh"], "")
    rows.append((name, where, spot.y, spot.x, 78 - 3 * int(p["scalerank"]), "island"))

people = collections.defaultdict(list)
for line in (src / "population.tsv").read_text().splitlines():
    code, name, lat, lon, count = line.split("\t")
    people[code, plain(name)].append((float(lat), float(lon), int(count)))
admin1 = {a["code"]: a["name"] for a in json.loads((src / "admin1.json").read_text())}
for c in json.loads((src / "cities.json").read_text()):
    lat, lon = float(c["lat"]), float(c["lng"])
    near = [n for a, b, n in people[c["country"], plain(c["name"])] if abs(a - lat) + abs(b - lon) < 0.3]
    parts = [admin1.get(f'{c["country"]}.{c["admin1"]}', ""), country.get(c["country"], "")]
    region = ", ".join(p for i, p in enumerate(parts) if p and p != c["name"] and p not in parts[:i])
    rows.append((c["name"], region, lat, lon, round(11 * math.log10(max(near + [100]))), "city" if max(near + [0]) >= 400_000 else None))

# A picture that suits each place, from the ten covers
lat, lon = np.array([r[2] for r in rows], float), np.array([r[3] for r in rows], float)
spots = points(lon, lat)


def within(shapes):
    hit = np.zeros(len(rows), bool)
    hit[STRtree(shapes).query(spots, predicate="within")[0]] = True
    return hit


def near(shapes, degrees):
    hit = np.zeros(len(rows), bool)
    hit[STRtree(shapes).query(spots, predicate="dwithin", distance=degrees)[0]] = True
    return hit


regions = features("ne_10m_geography_regions_polys")
land = [part for g, _ in features("ne_10m_land") for part in getattr(g, "geoms", [g])]
mountains = within([g for g, p in regions if p["featurecla"] == "Range/mtn"])
desert = within([g for g, p in regions if p["featurecla"] == "Desert"])
small = within([g for g in land if g.area < 1.2]) & (abs(lat) < 30)
coast = near([line for g in land for line in [g.boundary]], 0.05)
lake = near([g for g, p in features("ne_10m_lakes") if p["scalerank"] <= 7], 0.04)


def picture(i):
    given = rows[i][5]
    if given: return given
    if abs(lat[i]) > 63: return "snow"
    if small[i]: return "island"
    if coast[i]: return "beach"
    if lake[i]: return "lake"
    if desert[i]: return "desert"
    if mountains[i]: return "mountains"
    return "camping" if "National" in rows[i][0] else "countryside"


best = {}
for i, (name, region, a, b, rank, _) in enumerate(rows):
    if len(name) > 60 or "(" in name: continue  # city districts and housing estates
    key = (plain(name), region)
    if key not in best or rank > best[key][4]:
        best[key] = (name, region[:90], f"{a:.3f}".rstrip("0"), f"{b:.3f}".rstrip("0"), rank, picture(i))
ordered = sorted(best.values(), key=lambda r: (-r[4], r[0], r[1]))
out = pathlib.Path(__file__).with_name("spots.tsv")
out.write_text("".join("\t".join(map(str, r)) + "\n" for r in ordered))
print(len(ordered), "places,", round(out.stat().st_size / 1e6, 1), "MB", collections.Counter(r[5] for r in ordered))
