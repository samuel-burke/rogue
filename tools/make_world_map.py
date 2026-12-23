"""Makes src/shared/WorldMap.luau from Natural Earth's 110m countries.

Usage: python3 -I tools/make_world_map.py countries.geojson
Source (public domain): naturalearthdata.com, ne_110m_admin_0_countries
"""
import json, math, sys

LEFT, RIGHT, MIDDLE = 452, 1236, 242
SOUTH, NORTH = -56, 78
ROW = 5
OWN = {"United States of America": "United States", "Canada": "Canada", "Russia": "Russia", "China": "China",
       "India": "India", "Brazil": "Brazil", "Australia": "Australia", "Greenland": "Greenland"}

def miller(lat):
    return 1.25 * math.log(math.tan(math.pi / 4 + 0.4 * math.radians(lat)))
SCALE = (RIGHT - LEFT) / (2 * math.pi)
TOP = MIDDLE - SCALE * (miller(NORTH) - miller(SOUTH)) / 2
def project(p):
    lat = max(SOUTH, min(83, p[1]))
    return (LEFT + SCALE * math.radians(p[0] + 180), TOP + SCALE * (miller(NORTH) - miller(lat)))

def simplify(points, limit):
    if len(points) < 3:
        return points
    (ax, ay), (bx, by) = points[0], points[-1]
    length = math.hypot(bx - ax, by - ay)
    far, at = 0, 0
    for i in range(1, len(points) - 1):
        x, y = points[i]
        d = abs((bx - ax) * (ay - y) - (ax - x) * (by - ay)) / length if length > 1e-6 else math.hypot(x - ax, y - ay)
        if d > far:
            far, at = d, i
    if far <= limit:
        return [points[0], points[-1]]
    return simplify(points[:at + 1], limit)[:-1] + simplify(points[at:], limit)

def area(ring):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))) / 2

regions = {}
for feature in json.load(open(sys.argv[1]))["features"]:
    info = feature["properties"]
    if info["CONTINENT"] == "Antarctica":
        continue
    name = OWN.get(info["ADMIN"]) or info["SUBREGION"]
    shape = feature["geometry"]
    polygons = shape["coordinates"] if shape["type"] == "MultiPolygon" else [shape["coordinates"]]
    for polygon in polygons:
        ring = [project(p) for p in polygon[0]]
        if area(ring) >= 12:
            regions.setdefault(name, []).append(ring)

def num(v):
    return f"{v:.1f}".rstrip("0").rstrip(".")

out = ["--!strict",
       "-- The world for the map screens. Made by tools/make_world_map.py from Natural",
       "-- Earth (public domain). Coordinates are pixels on the 1680 x 480 map wall.",
       "-- paths: outline runs of x, y pairs, at most 50 points each.",
       "-- fills: x, y, width, height boxes.", "",
       "export type Region = { name: string, paths: { { number } }, fills: { { number } } }", "",
       "local REGIONS: { Region } = {"]
paths_total = fills_total = points_total = 0
for name in sorted(regions):
    out += ["\t{", f'\t\tname = "{name}",', "\t\tpaths = {"]
    for ring in regions[name]:
        half = len(ring) // 2
        line = simplify(ring[:half + 1], 1.1)[:-1] + simplify(ring[half:], 1.1)
        for i in range(0, len(line) - 1, 49):
            run = line[i:i + 50]
            out.append("\t\t\t{ " + ", ".join(f"{num(x)}, {num(y)}" for x, y in run) + " },")
            paths_total += 1; points_total += len(run)
    out += ["\t\t},", "\t\tfills = {"]
    y = math.floor(TOP) - 20
    while y < 470:
        spans = []
        for ring in regions[name]:
            mid, hits = y + ROW / 2, []
            for (ax, ay), (bx, by) in zip(ring, ring[1:]):
                if (ay > mid) != (by > mid):
                    hits.append(ax + (mid - ay) * (bx - ax) / (by - ay))
            hits.sort()
            spans += [[a, b] for a, b in zip(hits[::2], hits[1::2])]
        spans.sort()
        merged = []
        for a, b in spans:
            if merged and a <= merged[-1][1] + 1.5:
                merged[-1][1] = max(merged[-1][1], b)
            else:
                merged.append([a, b])
        for a, b in merged:
            if b - a >= 2:
                out.append(f"\t\t\t{{ {num(a)}, {y}, {num(b - a)}, {ROW} }},")
                fills_total += 1
        y += ROW
    out += ["\t\t},", "\t},"]
out += ["}", "", "return REGIONS", ""]
open("src/shared/WorldMap.luau", "w").write("\n".join(out))
print(sorted(regions), paths_total, points_total, fills_total, "top", TOP)
for city, lon, lat in [("New York",-74,40.7),("Los Angeles",-118,34),("Sao Paulo",-46.6,-23.5),("London",0,51.5),("Lagos",3.4,6.5),("Cairo",31.2,30),("Moscow",37.6,55.7),("Delhi",77.2,28.6),("Beijing",116.4,39.9),("Tokyo",139.7,35.7),("Sydney",151.2,-33.9),("Cape Town",18.4,-33.9)]:
    print(city, *map(round, project((lon, lat))))
