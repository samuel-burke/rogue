"""Writes src/server/Models/*.model.json from the uploaded mesh and texture IDs.

assets/roblox_ids.json was read from Studio after importing assets/car/car.glb
and assets/rocket/rocket.glb. Studio's importer turns a GLB half way round
about Y, so every part is turned back here. Positions: the car's are from the
chassis centre, the rocket's are from the pad, both facing -Z.

Run from the project folder: python3 tools/make_models.py
"""
import json

IDS = json.load(open("assets/roblox_ids.json"))
CAR_STATS = {  # colour, material, reflectance, transparency
    "Body": ([158, 162, 168], "SmoothPlastic", 0.22, 0),
    "Trim": ([29, 30, 33], "SmoothPlastic", 0.04, 0),
    "Glass": ([39, 30, 22], "SmoothPlastic", 0.18, 0.3),
    "LightsFront": ([237, 247, 255], "Neon", 0, 0),
    "LightsRear": ([255, 39, 25], "Neon", 0, 0),
    "Interior": ([48, 49, 53], "SmoothPlastic", 0, 0),
    "InteriorSeats": ([206, 206, 206], "SmoothPlastic", 0, 0),
    "Nozzles": ([173, 149, 118], "SmoothPlastic", 0.15, 0),
    "Tyre": ([29, 29, 30], "SmoothPlastic", 0, 0),
    "Rim": ([39, 40, 43], "SmoothPlastic", 0.1, 0),
    "Disc": ([206, 209, 214], "SmoothPlastic", 0.12, 0),
}
# The booster set is turned so its side with no grid fin faces the tower.
TURNED = ("BoosterSteel", "BoosterEngines", "StagingRing", "GridFinF", "GridFinL", "GridFinR")
HALF = [[-1, 0, 0], [0, 1, 0], [0, 0, -1]]
QUARTER = [[0, 0, 1], [0, 1, 0], [-1, 0, 0]]  # 180 then -90 about Y


def mesh_part(name, info, turn, look):
    x, y, z = info["position"]
    at = [round(r[0] * x + r[1] * y + r[2] * z, 3) for r in turn]
    colour, material, reflect, clear = look
    part = {
        "Name": name,
        "ClassName": "MeshPart",
        "Properties": {
            "MeshId": info["mesh"],
            "InitialSize": info["size"],
            "Size": info["size"],
            "CFrame": {"CFrame": {"position": at, "orientation": turn}},
            "Color": [round(c / 255, 4) for c in colour],
            "Material": material,
            "Reflectance": reflect,
            "Transparency": clear,
            "Anchored": True,
            "CanCollide": False,
            "CanTouch": False,
            "CanQuery": False,
            "CollisionFidelity": "Box",
        },
    }
    if info["maps"]:
        colour_map, normal, rough, metal = info["maps"]
        part["Children"] = [{
            "Name": "SurfaceAppearance",
            "ClassName": "SurfaceAppearance",
            "Properties": {
                "ColorMap": colour_map,
                "NormalMap": normal,
                "RoughnessMap": rough,
                "MetalnessMap": metal,
            },
        }]
    return part


def write(name, parts):
    model = {"ClassName": "Folder", "Children": parts}
    json.dump(model, open(f"src/server/Models/{name}.model.json", "w"), indent=1)


def car_look(name):
    if name.startswith("Wheel"):
        name = {"Rim": "Rim", "Disc": "Disc"}.get(name.split("_")[-1], "Tyre")
    return CAR_STATS[name]


write("Car", [mesh_part(n, i, HALF, car_look(n)) for n, i in sorted(IDS["RogueCar"].items())])
PLAIN = ([255, 255, 255], "SmoothPlastic", 0, 0)
write("Rocket", [
    mesh_part(n, i, QUARTER if n in TURNED else HALF, PLAIN)
    for n, i in sorted(IDS["RogueRocket"].items())
])

# The staff in base clothes. Studio gives each mesh its own centre, so the place
# on the body comes from parts.json.
if "RoguePeople" in IDS:
    pieces = json.load(open("assets/boxy/parts.json"))["pieces"]
    people = []
    for n, i in sorted(IDS["RoguePeople"].items()):
        info = pieces[n]
        part = mesh_part(n, {**i, "position": [0, 0, 0], "maps": []}, HALF,
                         # Fabric speckles under the alarm lights, and the hall's lamps
                         # wash out anything as pale as the render.
                         ([round(c * 0.66) for c in info["color"]], "SmoothPlastic", 0, 0))
        part["Properties"]["CFrame"]["CFrame"]["position"] = info["center"]
        part["Properties"]["Anchored"] = False
        people.append(part)
    write("People", people)

# The base's hardware. Same idea: Studio gives the meshes, parts.json the rest.
props = []
for key, source in (("RogueProps", "assets/props/parts.json"), ("RogueWater", "assets/props2/water_parts.json"), ("RogueMachines", "assets/props2/machine_parts.json"), ("RogueYard", "assets/props3/parts.json")):
    if key not in IDS:
        continue
    for prop in json.load(open(source))["props"].values():
        for n, info in prop["meshes"].items():
            i = IDS[key].get(n)
            if not i:
                continue
            part = mesh_part(n, {**i, "position": [0, 0, 0], "maps": []}, HALF,
                             (info["color"], info["material"].split(" or ")[0], 0, info.get("transparency") or 0))
            part["Properties"]["CFrame"]["CFrame"]["position"] = info["center"]
            part["Properties"]["Anchored"] = False
            props.append(part)
write("Props", props)

# The baked surfaces (assets/materials), one MaterialVariant each.
for name, surface in IDS["Surfaces"].items():
    look = {"BaseMaterial": surface["baseMaterial"], "StudsPerTile": surface["studsPerTile"]}
    for prop, image in zip(("ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap"), surface["maps"]):
        if image:
            look[prop] = image
    json.dump({"ClassName": "MaterialVariant", "Properties": look}, open(f"src/materials/{name}.model.json", "w"), indent=1)
