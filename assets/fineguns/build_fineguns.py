"""build_fineguns.py SIDEARM.glb RIFLE.glb SHOTGUN.glb: puts the three newly laid out guns in one fineguns.glb and writes parts.json.

The same shapes as AirSidearm, AirRifle and AirShotgun, with two differences: each gun has a whole
picture to itself (shared/RealSkins.luau), and the triggers are turned the right way. Run with a
Python that has bpy, from the project folder.
"""
import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
bpy.ops.wm.read_factory_settings(use_empty=True)
for path in sys.argv[1:4]:
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(path))
meshes = sorted((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: o.name)
plain = bpy.data.materials.new("Fine")
for thing in meshes:
    thing.name = thing.name.replace("Air", "Fine", 1)
    thing.data.name = thing.name
    thing.data.materials.clear()
    thing.data.materials.append(plain)
for other in [o for o in bpy.data.objects if o.type != "MESH"]:
    bpy.data.objects.remove(other)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=f"{HERE}/fineguns.glb", export_format="GLB", use_selection=True, export_tangents=False)

old = {}
for name in ("air", "rifle"):
    old.update(json.load(open(f"{ROOT}/assets/{name}/parts.json"))["props"])
props = {}
for gun in ("Sidearm", "Rifle", "Shotgun"):
    wanted = {n.replace("Air", "Fine", 1): {**i, "plain": True} for n, i in old[f"Air{gun}"]["meshes"].items() if not n.endswith("Glow")}
    for name, info in wanted.items():
        thing = next(o for o in meshes if o.name == name)
        size = [thing.dimensions[0], thing.dimensions[2], thing.dimensions[1]]
        assert all(abs(a - b) < 0.002 for a, b in zip(size, info["size"])), (name, size, info["size"])
        thing.data.calc_loop_triangles()
        info["triangles"] = len(thing.data.loop_triangles)
    props[f"Fine{gun}"] = {"note": f"Air{gun} again, laid out on a picture of its own. Worn by client/Paint.luau with the skins of shared/RealSkins.luau.", "triangles": sum(i["triangles"] for i in wanted.values()), "meshes": wanted}
json.dump({"convention": "Studs, Roblox axes, front -Z. A mesh goes at the thing's CFrame * CFrame.new(center). Studio's importer turns a GLB half round about Y.", "props": props}, open(f"{HERE}/parts.json", "w"), indent=1)
print({n: p["triangles"] for n, p in props.items()})
