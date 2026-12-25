"""Adds mesh ids read from Studio to assets/roblox_ids.json.

python3 tools/add_ids.py KEY parts.json < lines of "Name|meshId|x,y,z", and behind that
"|color,normal,roughness,metalness" for a mesh with a baked surface
Says which meshes are missing or a different size from parts.json.
"""
import json, sys

key, parts = sys.argv[1:3]
out = {}
for line in sys.stdin:
    bits = line.strip().split("|")
    if len(bits) in (3, 4):
        out[bits[0]] = {"mesh": "rbxassetid://" + bits[1], "size": [float(v) for v in bits[2].split(",")], "maps": ["rbxassetid://" + v for v in bits[3].split(",")] if len(bits) == 4 else []}
data = json.load(open(parts))
want = data.get("pieces") or data.get("parts") or {n: i for p in data["props"].values() for n, i in p["meshes"].items()}
print(len(out), "meshes. Not in parts.json:", [n for n in out if n not in want], "Missing:", [n for n in want if n not in out])
print("Other size:", [n for n in out if n in want and max(abs(a - b) for a, b in zip(want[n]["size"], out[n]["size"])) > 0.03])
ids = json.load(open("assets/roblox_ids.json"))
# A key of another set: its ids would be gone (Dec 25, RogueYard).
if key in ids and not set(ids[key]) & set(out):
    sys.exit(f"{key} is the name of another set already: {sorted(ids[key])[:3]}...")
ids[key] = out
json.dump(ids, open("assets/roblox_ids.json", "w"), indent=1)
