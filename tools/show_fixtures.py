"""Draws the doors of Fixtures.luau on their models, shut and open, to look at without Studio.

    lune run tools/show_fixtures out.json
    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/show_fixtures.py -- out.json folder
"""
import bpy, json, math, os, sys
from mathutils import Matrix, Vector

source, folder = sys.argv[sys.argv.index("--") + 1:]
data = json.load(open(source))
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
FILES = dict(Freezer="basement/basement.glb", Container="props3/props3.glb", RadioHut="tower/tower.glb", Cupboard="tower/tower.glb")
TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Y up to Z up

def paint(name, color):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in color], 1); b.inputs["Roughness"].default_value = .6
    return m

for prop, file in FILES.items():
    for way in ("Shut", "Open"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(root, file))
        for o in list(bpy.data.objects):
            if o.type == "MESH" and not o.name.startswith(prop + "_"): bpy.data.objects.remove(o)
        if prop == "Freezer":  # that file has its fronts the other way round
            for o in bpy.data.objects: o.matrix_world = Matrix.Rotation(math.pi, 4, "Z") @ o.matrix_world
        for i, p in enumerate(data[prop + way]):
            bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object
            x, y, z, *r = p["at"]
            m = Matrix(((*r[0:3], x), (*r[3:6], y), (*r[6:9], z), (0, 0, 0, 1)))
            o.matrix_world = TURN @ m @ Matrix.Diagonal((*p["size"], 1))
            o.data.materials.append(paint(f"p{i}", p["color"]))
        s = bpy.context.scene
        front = data[prop + way][0]["at"]
        middle = TURN @ Vector(front[:3]); far = max(3, front[1]) * 2.6
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); s.collection.objects.link(cam); s.camera = cam
        cam.location = middle + Vector((far * .55, -far, far * .3)); cam.rotation_euler = (middle - cam.location).to_track_quat("-Z", "Y").to_euler()
        for at, power in (((far, -far * 1.4, far * 1.6), 3.2), ((-far, -far, far), 1.2)):
            l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = power
            l.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler(); s.collection.objects.link(l)
        s.world = bpy.data.worlds.new("w"); s.world.color = (.25, .25, .27)
        s.render.engine = "CYCLES"; s.cycles.samples = 16; s.cycles.device = "CPU"
        s.render.resolution_x, s.render.resolution_y = 520, 520
        s.render.filepath = os.path.join(folder, f"{prop}{way}.png"); bpy.ops.render.render(write_still=True)
