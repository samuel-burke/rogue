"""Draws the part version of the helicopter (src/client/HeliFigure.luau), to look at without Studio.

    lune run tools/show_helicopter out.json
    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/show_helicopter.py -- out.json folder [quarter side below back]
"""
import bpy, json, math, os, sys
from mathutils import Matrix, Vector

source, folder, *only = sys.argv[sys.argv.index("--") + 1:]
TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Y up to Z up
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene

def paint(color, material, clear):
    m = bpy.data.materials.new("m"); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = (*[v ** 2.2 for v in color], 1)
    b.inputs["Base Color"].default_value = c
    b.inputs["Roughness"].default_value = .45 if material == "SmoothPlastic" else .4
    b.inputs["Metallic"].default_value = .6 if material == "Metal" else 0
    b.inputs["Alpha"].default_value = 1 - clear
    if material == "Neon":
        b.inputs["Emission Color" if "Emission Color" in b.inputs else "Emission"].default_value = c; b.inputs["Emission Strength"].default_value = 3
    return m

def shape(kind):
    if kind == "Cylinder":  # Roblox lays them along X
        bpy.ops.mesh.primitive_cylinder_add(radius=.5, depth=1, vertices=24)
        bpy.context.object.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    elif kind == "Wedge":  # full at the back (+Z) and the bottom
        h = .5
        v = [(-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h), (-h, h, h), (h, h, h)]
        mesh = bpy.data.meshes.new("w"); mesh.from_pydata(v, [], [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)])
        bpy.context.collection.objects.link(o := bpy.data.objects.new("w", mesh)); return o
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    return bpy.context.object

paints = {}
for p in json.load(open(source)):
    o = shape(p["shape"]); x, y, z, *r = p["at"]
    o.matrix_world = TURN @ Matrix(((*r[0:3], x), (*r[3:6], y), (*r[6:9], z), (0, 0, 0, 1))) @ Matrix.Diagonal((*p["size"], 1))
    key = (*p["color"], p["material"], p["clear"])
    paints[key] = paints.get(key) or paint(p["color"], p["material"], p["clear"])
    o.data.materials.append(paints[key])
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); s.collection.objects.link(cam); s.camera = cam; cam.data.lens = 45
for at, power in (((-30, 40, 50), 3), ((40, 30, 25), 1.1), ((0, -40, 30), 1.4), ((0, 0, -40), .5)):
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = power
    l.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler(); s.collection.objects.link(l)
s.world = bpy.data.worlds.new("w"); s.world.use_nodes = True
s.world.node_tree.nodes["Background"].inputs[0].default_value = (.2, .25, .32, 1)
s.view_settings.view_transform = "Standard"
s.render.engine = "CYCLES"; s.cycles.samples = 24; s.cycles.device = "CPU"
s.render.resolution_x, s.render.resolution_y = 1400, 800
for name, at in {"quarter": (17, 28, 9), "side": (42, -3, 2), "below": (14, 24, -16), "back": (-16, -34, 9)}.items():
    if only and name not in only: continue
    cam.location = at; cam.rotation_euler = (Vector((0, -2.5, .8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    s.render.filepath = os.path.join(folder, f"parts_{name}.png"); bpy.ops.render.render(write_still=True)
