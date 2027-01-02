#!/usr/bin/env python3
"""Puts the surfaces of shared/RealSkins.luau into src/shared/Paints.model.json.

    python3 tools/make_real_paints.py model [name ...]
    python3 tools/make_real_paints.py list            the pictures to upload, and how big each is

Run it after `make_paints.py model`, `make_more_paints.py model` and `make_epic_paints.py model`.
It reads assets/paints_real/ids.json, {"Billet": "rbxassetid://123", "Billet_Normal": "...", ...},
by file name without .png. These are laid out in a way of their own, so nothing of the plain gun's
can stand in: a skin goes in only with all four of its pictures.

Each needs its gun's mesh too (assets/fineguns, key RogueFineGuns in assets/roblox_ids.json, then
tools/make_models.py). This says so if that is not there. The skin is then plain paint in the game.
"""
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = f"{ROOT}/assets/paints_real"
GUNS = {"Retention": "Sidearm", "Billet": "Sidearm", "SlowBurn": "Sidearm", "FieldIssue": "Sidearm",
        "Treeline": "Rifle", "LayoutBlue": "Rifle", "Oxblood": "Rifle", "Armature": "Rifle",
        "LadderNine": "Shotgun", "Deckhand": "Shotgun", "FirstWall": "Shotgun", "Breakthrough": "Shotgun"}
MAPS = ("Normal", "Roughness", "Metalness")


def write_model(only):
    ids = json.load(open(f"{OUT}/ids.json"))
    path = f"{ROOT}/src/shared/Paints.model.json"
    folder = json.load(open(path)) if os.path.exists(path) else {"ClassName": "Folder", "Children": []}
    new, left_out = {}, []
    for name in only or GUNS:
        missing = [n for n in (name, *(f"{name}_{m}" for m in MAPS)) if n not in ids]
        if missing:
            left_out.append(f"{name} (no {', '.join(missing)})")
            continue
        new[name] = {"Name": name, "ClassName": "SurfaceAppearance", "Properties": {"ColorMap": ids[name], **{f"{m}Map": ids[f"{name}_{m}"] for m in MAPS}}}
    folder["Children"] = [c for c in folder["Children"] if c["Name"] not in new] + [new[n] for n in sorted(new)]
    json.dump(folder, open(path, "w"), indent=1)
    print(f"{len(new)} surfaces added, {len(folder['Children'])} in all. Left out: {len(left_out)}" + "".join(f"\n  {n}" for n in left_out))
    have = json.load(open(f"{ROOT}/assets/roblox_ids.json")).get("RogueFineGuns", {})
    props = json.load(open(f"{ROOT}/assets/fineguns/parts.json"))["props"]
    for gun in sorted({GUNS[n] for n in new}):
        gone = [n for n in props[f"Fine{gun}"]["meshes"] if n not in have]
        if gone:
            print(f"NOT READY: the {gun} skins need {', '.join(gone)} (assets/fineguns/fineguns.glb)")


def list_pictures():
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".png"))
    for name in files:
        with open(f"{OUT}/{name}", "rb") as f:
            wide, high = struct.unpack(">II", f.read(24)[16:])
        print(f"{name:28} {wide} x {high}  {os.path.getsize(f'{OUT}/{name}') / 1e6:5.1f} MB")
    print(len(files), "pictures")


if __name__ == "__main__":
    if sys.argv[1:2] == ["model"]:
        write_model(sys.argv[2:])
    elif sys.argv[1:2] == ["list"]:
        list_pictures()
    else:
        sys.exit(__doc__)
