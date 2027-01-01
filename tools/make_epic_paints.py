#!/usr/bin/env python3
"""Puts the surfaces of shared/EpicSkins.luau into src/shared/Paints.model.json.

    python3 tools/make_epic_paints.py model [--glow] [name ...]
    python3 tools/make_epic_paints.py list            the pictures to upload, and how big each is

Run it after `make_paints.py model` and `make_more_paints.py model`. It reads
assets/paints_epic/ids.json, {"Marquee": "rbxassetid://123", "Marquee_Normal": "...", ...}, by
file name without .png. Each of these skins has its own color, normal, roughness and
metalness. Without the last three the plain thing's are used. What has no color picture yet is
left out, and a hurt vehicle is then plain paint.

Lure_Glow and Embers_Glow say where the gun shines by itself
(SurfaceAppearance.EmissiveMaskContent). They go in only with --glow, as in make_more_paints.py.
"""
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = f"{ROOT}/assets/paints_epic"
GUNS = {"Marquee": "Sidearm", "DryCreek": "Sidearm", "NightTide": "Sidearm", "Geode": "Sidearm",
        "Lure": "Rifle", "Handbill": "Rifle", "Strata": "Rifle", "ThinIce": "Rifle",
        "Sunken": "Shotgun", "Embers": "Shotgun", "Lamellar": "Shotgun", "Payload": "Shotgun"}
CARS = {"Hedgerow": "Bulwark", "Whitewash": "Goliath", "Tusk": "Packer", "Razzle": "Longhaul", "Sol": "Unit07", "NearMiss": "Anvil"}
MAPS = ("Normal", "Roughness", "Metalness")
STATES = ("", "Dented", "Smashed")


def surfaces():
    """Name of the surface, and the mesh it is for."""
    for name, gun in GUNS.items():
        yield name, f"Air{gun}_Body"
    for name, vehicle in CARS.items():
        for state in STATES:
            yield name + state, f"{vehicle}{state}Body_Body"


def write_model(only):
    has_glow, only = "--glow" in only, [n for n in only if n != "--glow"]
    ids, meshes = json.load(open(f"{OUT}/ids.json")), {}
    for group in json.load(open(f"{ROOT}/assets/roblox_ids.json")).values():
        if isinstance(group, dict):
            meshes.update({n: i for n, i in group.items() if isinstance(i, dict) and i.get("maps")})
    path = f"{ROOT}/src/shared/Paints.model.json"
    folder = json.load(open(path)) if os.path.exists(path) else {"ClassName": "Folder", "Children": []}
    new, left_out = {}, []
    for name, mesh in surfaces():
        if only and not any(name.startswith(n) for n in only):
            continue
        plain = dict(zip(MAPS, meshes[mesh]["maps"][1:])) if mesh in meshes else {}
        maps = {m: ids.get(f"{name}_{m}", plain.get(m)) for m in MAPS}
        if name not in ids or not all(maps.values()):
            left_out.append(f"{name} ({'no picture' if name not in ids else 'no ' + ', '.join(m for m in MAPS if not maps[m])})")
            continue
        new[name] = {"Name": name, "ClassName": "SurfaceAppearance", "Properties": {"ColorMap": ids[name], **{f"{m}Map": i for m, i in maps.items()}}}
        if has_glow and f"{name}_Glow" in ids:
            new[name]["Properties"].update(EmissiveMaskContent={"Content": {"Uri": ids[f"{name}_Glow"]}}, EmissiveStrength=3)
    folder["Children"] = [c for c in folder["Children"] if c["Name"] not in new] + [new[n] for n in sorted(new)]
    json.dump(folder, open(path, "w"), indent=1)
    print(f"{len(new)} surfaces added, {len(folder['Children'])} in all. Left out: {len(left_out)}" + "".join(f"\n  {n}" for n in left_out))


def list_pictures():
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".png"))
    for name in files:
        with open(f"{OUT}/{name}", "rb") as f:
            wide, high = struct.unpack(">II", f.read(24)[16:])
        print(f"{name:34} {wide} x {high}  {os.path.getsize(f'{OUT}/{name}') / 1e6:5.1f} MB")
    print(len(files), "pictures")


if __name__ == "__main__":
    if sys.argv[1:2] == ["model"]:
        write_model(sys.argv[2:])
    elif sys.argv[1:2] == ["list"]:
        list_pictures()
    else:
        sys.exit(__doc__)
