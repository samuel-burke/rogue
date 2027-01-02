"""Writes src/server/Models/*.model.json from the uploaded mesh and texture IDs.

assets/roblox_ids.json was read from Studio after importing assets/car/car.glb
and assets/rocket/rocket.glb. Studio's importer turns a GLB half way round
about Y, so every part is turned back here. Positions: the car's are from the
chassis centre, the rocket's are from the pad, both facing -Z.

The vehicles come from assets/vehicles, key RogueVehicles (docs/BLENDER_MODELS.md).
Until they are uploaded the car's shell and doors, the truck's parts and the eight staff come from
assets/doors and assets/boxy2, under the keys RogueDoors and RogueStaff. A set is
written only when every mesh in it has an id: the game wears the older one until
the new one's file is there.

The basement, the tower and the gear (assets/basement, tower, gear) go to the
other props, each prop once all of its meshes are there, so nothing is seen half.

Run from the project folder: python3 tools/make_models.py

    python3 tools/make_models.py --pretend /tmp/models

writes there what it would write once those three sets are uploaded, with made-up
ids, for the tests (ROGUE_MODELS=/tmp/models lune run tests_pure/run) and for
tools/preview/rooms.py. Nothing in the project changes.
"""
import json
import math
import os
import sys

IDS = json.load(open("assets/roblox_ids.json"))
SETS = {"RogueBasement": "basement", "RogueTower": "tower", "RogueGear": "gear", "RogueCountry": "country",
        # With baked surfaces (docs/BLENDER_MODELS.md). An id has its four `maps` then.
        "RogueSilo": "silo", "RogueAir": "air", "RogueEon": "eon", "RogueIndustry": "industry", "RogueTown": "town", "RogueGates": "yard", "RogueHides": "hides", "RogueHideGates": "hidegates", "RogueRoadside": "roadside", "RogueCity": "city", "RogueKite": "kite", "RogueSiege": "siege", "RogueDamage": "damage", "RogueVehicles": "vehicles", "RoguePatrol": "patrol2", "RogueRifle": "rifle", "RogueVesper": "vesper", "RogueHalberd": "halberd", "RogueBreakwater": "breakwater", "RogueFineGuns": "fineguns"}
SETS = {k: n for k, n in SETS.items() if os.path.exists(f"assets/{n}/parts.json")}
OUT = "src/server/Models"
if "--pretend" in sys.argv:
    OUT = sys.argv[sys.argv.index("--pretend") + 1]
    os.makedirs(OUT, exist_ok=True)
    for key, name in SETS.items():
        IDS[key] = {
            n: {"mesh": f"rbxassetid://0?{n}", "size": i["size"], "maps": ["rbxassetid://0"] * 4 if "atlas" in i else []}
            for p in json.load(open(f"assets/{name}/parts.json"))["props"].values() for n, i in p["meshes"].items() if "of" not in i
        }
    IDS["RogueHelicopter"] = {
        n: {"mesh": f"rbxassetid://0?{n}", "size": i["size"], "maps": [] if i.get("plain") else [f"rbxassetid://0?Helicopter_{side}" for side in ("Color", "Normal", "Roughness", "Metalness")]}
        for n, i in json.load(open("assets/helicopter/parts.json"))["parts"].items()
    }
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


# Seen from far off, and mostly thin bars, which a simpler shape would lose.
FAR = ("TowerMast", "TowerDeck")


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
        # AlphaMode is Overlay by itself: where the colour picture is clear, the part's own
        # Color is seen (assets/machine).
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


def placed(name, info, center, look):
    """For the sets where Studio gives the mesh and parts.json the place."""
    size = [max(v, 0.001) for v in info["size"]]  # a flat disc comes back as 0
    part = mesh_part(name, {**info, "size": size, "position": [0, 0, 0], "maps": info.get("maps", [])}, HALF, look)
    part["Properties"]["CFrame"]["CFrame"]["position"] = center
    part["Properties"]["Anchored"] = False
    return part


def stale(key, source, wanted):
    """Says so if a set has a baked surface now and its ids are from before that: its meshes
    have other UVs, so they need a new upload, with the four pictures."""
    if source.get("atlas") and key in IDS and any(not IDS[key][n].get("maps") for n in wanted if n in IDS[key]):
        print(f"{key}: the ids are of the plain meshes. Upload the new GLB for the surface \"{source['atlas']}\".")


def baked(key, n, info):
    """A mesh of a baked set. With `of` it is another one again: that one's id, its own
    size and place, and half round if `turn` says so."""
    i = IDS[key][info.get("of", n)]
    if "of" in info:
        i = {**i, "size": info["size"]}
    part = placed(n.split("#")[0], i, info["center"], (info["color"], info["material"], 0, info.get("transparency") or 0))
    if info.get("turn"):
        part["Properties"]["CFrame"]["CFrame"]["orientation"] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    return part


def whole(key, name, wanted):
    """True if every wanted mesh has been uploaded."""
    if isinstance(wanted, dict):
        wanted = {i.get("of", n) for n, i in wanted.items()}
    missing = sorted(n for n in wanted if n not in IDS.get(key, {}))
    if key in IDS and missing:
        print(f"{name} NOT written, no id for:", ", ".join(missing))
    return not missing


def write(name, parts, attributes=None):
    model = {"ClassName": "Folder", "Children": parts}
    if attributes:
        model["attributes"] = attributes  # Rojo wants this one in small letters
    json.dump(model, open(f"{OUT}/{name}.model.json", "w"), indent=1)


def hinge_of(prop):
    """For client/CarDoors.luau."""
    hinge = prop["hinge"]
    return {
        "Hinge": {"Vector3": hinge["pivot"]},
        "Axis": {"Vector3": hinge["axis"]},
        "Angle": {"Float64": round(math.radians(hinge["degrees"]), 5)},
    }


def car_look(name):
    if name.startswith("Wheel"):
        name = {"Rim": "Rim", "Disc": "Disc"}.get(name.split("_")[-1], "Tyre")
    return CAR_STATS[name]


# The vehicles (assets/vehicles). The car is worn only whole: its shell, both doors and
# the wheel. It takes the place of RogueCar and of the shell in RogueDoors.
vehicles = json.load(open("assets/vehicles/parts.json"))["props"] if "RogueVehicles" in SETS else {}
new_car = {n: p for n, p in vehicles.items() if n.startswith("Car")}
is_new_car = "RogueVehicles" in IDS and whole("RogueVehicles", "The new car", {n: i for p in new_car.values() for n, i in p["meshes"].items()})
if is_new_car:
    write("Car", [baked("RogueVehicles", n, i) for n, i in new_car["CarWheels"]["meshes"].items()])
    shell = []
    for name, prop in new_car.items():
        for n, info in prop["meshes"].items() if name != "CarWheels" else ():
            part = baked("RogueVehicles", n, info)
            if "hinge" in prop:
                part["attributes"] = hinge_of(prop)
            shell.append(part)
    write("CarShell", shell)
else:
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

# The eight staff. Each mesh carries who wears it and in what colour (Crew.luau).
if "RogueStaff" in IDS:
    data = json.load(open("assets/boxy2/parts.json"))
    if whole("RogueStaff", "Staff", data["pieces"]):
        staff = []
        for n, info in sorted(data["pieces"].items()):
            # Clothes are darkened as above. Crew.luau shades the skin itself.
            dim = 0.66 if info["tone"] == "own" else 1
            part = placed(n, IDS["RogueStaff"][n], info["center"],
                          ([round(c * dim) for c in info["color"]], "SmoothPlastic", info["reflectance"], 0))
            part["attributes"] = {"Tone": info["tone"]}
            for person in data["people"]:
                if n in person["meshes"]:
                    colour = [round(round(c * dim) / 255, 4) for c in person["meshes"][n]]
                    part["attributes"][f"Slot{person['slot']}"] = {"Color3": colour}
            staff.append(part)
        write("Staff", staff, {"Slots": len(data["people"])})

# The car with its doors cut out, and the doors, from the chassis centre. The
# truck's parts go with the other props.
truck_parts = {}
if "RogueDoors" in IDS:
    doors = json.load(open("assets/doors/parts.json"))["props"]
    car_parts = {n: p for n, p in doors.items() if n.startswith("Car")}
    truck_parts = {n: p for n, p in doors.items() if n.startswith("Truck")}
    if not is_new_car and whole("RogueDoors", "CarShell", [n for p in car_parts.values() for n in p["meshes"]]):
        shell = []
        for prop in car_parts.values():
            for n, info in prop["meshes"].items():
                layer = n.split("_")[1]
                # The same paint as the rest of the car.
                look = CAR_STATS.get({"Seats": "InteriorSeats"}.get(layer, layer)) or (info["color"], info["material"], 0.12, 0)
                part = placed(n, IDS["RogueDoors"][n], info["center"], look)
                if "hinge" in prop:
                    part["attributes"] = hinge_of(prop)
                shell.append(part)
        write("CarShell", shell)
    if not whole("RogueDoors", "The truck", [n for p in truck_parts.values() for n in p["meshes"]]):
        truck_parts = {}

# Which of the vehicles' other props are whole. The older one of the same name goes.
new_props = {n for n, p in vehicles.items() if not n.startswith("Car") and n != "Wheel" and "RogueVehicles" in IDS and whole("RogueVehicles", n, p["meshes"])}
truck_parts = {n: p for n, p in truck_parts.items() if n not in new_props}

# The base's hardware. Same idea: Studio gives the meshes, parts.json the rest.
props = []
for key, source in (("RogueProps", "assets/props/parts.json"), ("RogueWater", "assets/props2/water_parts.json"), ("RogueMachines", "assets/props2/machine_parts.json"), ("RogueYard", "assets/props3/parts.json")):
    if key not in IDS:
        continue
    for prop_name, prop in json.load(open(source))["props"].items():
        for n, info in prop["meshes"].items() if prop_name not in new_props else ():
            i = IDS[key].get(n)
            if not i:
                continue
            part = mesh_part(n, {**i, "position": [0, 0, 0], "maps": []}, HALF,
                             (info["color"], info["material"].split(" or ")[0], 0, info.get("transparency") or 0))
            part["Properties"]["CFrame"]["CFrame"]["position"] = info["center"]
            part["Properties"]["Anchored"] = False
            props.append(part)
for prop in truck_parts.values():
    for n, info in prop["meshes"].items():
        props.append(placed(n, IDS["RogueDoors"][n], info["center"],
                            (info["color"], info["material"], 0, info.get("transparency") or 0)))
for key, name in SETS.items():
    if key not in IDS:
        continue
    for prop_name, prop in json.load(open(f"assets/{name}/parts.json"))["props"].items():
        if key == "RogueVehicles" and prop_name not in new_props or key != "RogueVehicles" and prop_name in new_props:
            continue
        if not whole(key, prop_name, prop["meshes"]):
            continue
        for n, info in prop["meshes"].items():
            part = baked(key, n, info)
            if key == "RoguePatrol" and "hinge" in prop:
                part["attributes"] = hinge_of(prop)
            if prop_name in FAR:
                part["Properties"]["RenderFidelity"] = "Precise"
            props.append(part)
write("Props", props)

# The walking machine. Each mesh hangs on a joint of src/client/Scenes/Figures.luau.
# Figures.luau colours the white ones. The surface has scratches and dirt, and is clear
# where the paint is, so one picture does for both.
MACHINE_LOOK = {
    "Armor": ([58, 63, 55], "SmoothPlastic", 0.05, 0), "Frame": ([34, 36, 38], "Metal", 0, 0),
    "Steel": ([128, 130, 132], "Metal", 0.1, 0), "Rubber": ([29, 29, 30], "SmoothPlastic", 0, 0),
    "Glow": ([255, 40, 26], "Neon", 0, 0),
}
if "RogueMachine" in IDS:
    source = json.load(open("assets/machine/parts.json"))
    pieces = source["parts"]
    stale("RogueMachine", source, [n for n, i in pieces.items() if i["material"] != "Glow"])
    if whole("RogueMachine", "Machine", pieces):
        write("Machine", [placed(n, IDS["RogueMachine"][n], i["center"], MACHINE_LOOK[i["material"]]) for n, i in sorted(pieces.items())])

# The pursuit helicopter (src/client/HeliFigure.luau, which colours what is lit).
if "RogueHelicopter" in IDS:
    pieces = json.load(open("assets/helicopter/parts.json"))["parts"]
    if whole("RogueHelicopter", "Helicopter", pieces):
        # With its baked surface it is white underneath: any other colour would tint the picture.
        look = lambda n, i: PLAIN if IDS["RogueHelicopter"][n].get("maps") else MACHINE_LOOK[i["material"]]
        write("Helicopter", [placed(n, IDS["RogueHelicopter"][n], i["center"], look(n, i)) for n, i in sorted(pieces.items())])

# EON's war machines (assets/warmachines, one set each). client/WarMachines.luau.
for key in [k for k in IDS if k.startswith("RogueWar")]:
    kind = key[len("RogueWar"):]
    pieces = json.load(open(f"assets/warmachines/{kind.lower()}.json"))["parts"]
    if whole(key, "War" + kind, pieces):
        write("War" + kind, [placed(n, IDS[key][n], i["center"], (i["color"], "SmoothPlastic" if i["material"] == "Body" else "Neon", 0, 0)) for n, i in sorted(pieces.items())])

if "--pretend" in sys.argv:
    sys.exit()

# The baked surfaces (assets/materials), one MaterialVariant each.
for name, surface in IDS["Surfaces"].items():
    look = {"BaseMaterial": surface["baseMaterial"], "StudsPerTile": surface["studsPerTile"]}
    for prop, image in zip(("ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap"), surface["maps"]):
        if image:
            look[prop] = image
    json.dump({"ClassName": "MaterialVariant", "Properties": look}, open(f"src/materials/{name}.model.json", "w"), indent=1)
