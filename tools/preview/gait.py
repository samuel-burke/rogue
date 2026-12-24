"""How the crew stands, walks, runs and lands, drawn from src/shared/GaitPose.luau.

    python tools/preview/gait.py -- poses.json <out.png> [spp=16] [rows=stand,walk,run] [size=300]

poses.json comes from tools/preview/gait.luau. Needs the bpy package and Pillow. Each
pose is drawn from the side and from three quarters. The bodies are the crew's own
meshes (assets/boxy2). The light is close to the game's, not the same.
"""
import json
import math
import os
import sys
import tempfile

import bpy
from mathutils import Matrix as M, Vector as V
from PIL import Image, ImageDraw, ImageFont

ARGS = sys.argv[sys.argv.index("--") + 1:]
opt = lambda n, d: next((a[len(n) + 1:] for a in ARGS if a.startswith(n + "=")), d)
SHOTS, OUT = json.load(open(ARGS[0])), ARGS[1]
ROWS = opt("rows", "stand,slow,walk,run,other,air").split(",")
SIZE = int(opt("size", 300))
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "boxy2")
PEOPLE = {p["slot"]: p["meshes"] for p in json.load(open(os.path.join(A, "parts.json")))["people"]}
AX = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))                # game axes to Blender's
LABEL = {"stand": "Standing", "slow": "Slow, 6 studs a second", "walk": "Walk, 13 studs a second", "run": "Run, 24 studs a second", "other": "Other ways", "air": "Jump and land"}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=os.path.join(A, "crew2.glb"))
source = {}
for o in list(bpy.data.objects):
    if o.type == "MESH":
        me = o.data.copy(); me.transform(AX.inverted() @ o.matrix_world); me.materials.clear(); me.materials.append(None); source[o.name] = me
    bpy.data.objects.remove(o)

mats = {}
def material(rgb, rough=.85):
    key = (*rgb, rough)
    if key not in mats:
        m = bpy.data.materials.new("m"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*[(c / 255) ** 2.2 for c in rgb], 1); b.inputs["Roughness"].default_value = rough; mats[key] = m
    return mats[key]

def matrix(at):
    x, y, z, *r = at
    return M(((r[0], r[1], r[2], x), (r[3], r[4], r[5], y), (r[6], r[7], r[8], z), (0, 0, 0, 1)))

def dress(shot):
    """The crew member `look`, each mesh on the part it belongs to."""
    made = []
    for name, rgb in PEOPLE[shot["look"]].items():
        part = name.split("_")[0]
        for base in ([part] if part in shot["parts"] else ["Left" + part, "Right" + part]):
            o = bpy.data.objects.new(name, source[name]); scene.collection.objects.link(o)
            o.matrix_world = AX @ matrix(shot["parts"][base]); o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = material(tuple(rgb)); made.append(o)
    return made

bpy.ops.mesh.primitive_plane_add(size=200); floor = bpy.context.object; floor.data.materials.append(material((96, 96, 94), .9))
line = material((150, 128, 60), .9)                                                     # a stripe a stud, to judge the steps by
for i in range(-12, 13):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, i, .002)); o = bpy.context.object; o.scale = (3.2, .03, .004); o.data.materials.append(line)
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.34, .37, .42, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .55
def aim(o, to): o.rotation_euler = (V(to) - o.location).to_track_quat("-Z", "Y").to_euler()
def lamp(at, power, color, size):
    d = bpy.data.lights.new("L", "AREA"); d.energy, d.color, d.size = power, color, size
    o = bpy.data.objects.new("L", d); scene.collection.objects.link(o); o.location = at; aim(o, (0, 0, 2.5))
lamp((9, 6, 11), 1700, (1, .94, .85), 4); lamp((-9, 4, 7), 420, (.7, .82, 1), 6); lamp((-3, -10, 9), 900, (1, .9, .8), 3)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam; cam.data.type = "ORTHO"
VIEWS = {"side": (30, 0, 3.4), "three": (17, 22, 9)}
R = scene.render; R.engine = "CYCLES"; scene.cycles.samples = int(opt("spp", 16)); scene.cycles.use_denoising = True; scene.cycles.max_bounces = 3
R.resolution_x, R.resolution_y = SIZE, int(SIZE * 1.12); scene.view_settings.view_transform = "Filmic"; scene.view_settings.exposure = .55

try: big, small = (ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", s) for s in (int(SIZE * .075), int(SIZE * .055)))
except OSError: big = small = ImageFont.load_default()
rows = [[s for s in SHOTS if s["row"] == r] for r in ROWS]
wide, tall, head = max(map(len, rows)), int(SIZE * 1.12), int(SIZE * .16)
sheet = Image.new("RGB", (SIZE * wide, (tall * 2 + head) * len(rows)), (24, 26, 30)); pen = ImageDraw.Draw(sheet)
with tempfile.TemporaryDirectory() as folder:
    for i, row in enumerate(rows):
        top = i * (tall * 2 + head); pen.text((10, top + head * .22), LABEL[ROWS[i]], fill=(235, 235, 230), font=big)
        for j, shot in enumerate(row):
            made = dress(shot); high = max(0, shot["parts"]["HumanoidRootPart"][1] - 3)
            for k, (name, at) in enumerate(VIEWS.items()):
                cam.location = V(at) + V((0, 0, high)); aim(cam, (0, 0, 2.55 + high)); cam.data.ortho_scale = 6.4
                R.filepath = os.path.join(folder, "p.png"); bpy.ops.render.render(write_still=True)
                sheet.paste(Image.open(R.filepath).convert("RGB"), (j * SIZE, top + head + k * tall))
            pen.text((j * SIZE + 8, top + head + 6), shot["name"], fill=(235, 235, 230), font=small)
            for o in made: bpy.data.objects.remove(o)
sheet.save(OUT)
print("saved", OUT)
