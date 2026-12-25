"""Draws the walking machine of Scenes/Figures.luau, to look at without Studio.

    lune run tools/show_machine out.json
    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/show_machine.py -- out.json folder [sheet ...]

Each sheet is one picture with a row of figures. Far and Night are what a player sees 60 studs off.
"""
import bpy, json, math, os, sys
from mathutils import Matrix, Vector

source, folder, *only = sys.argv[sys.argv.index("--") + 1:]
data = json.load(open(source))
TURN = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Y up to Z up
FRONT, SIDE, BACK, QUARTER = 180, 90, 0, 215

# Which figures, how far each is turned, whether there is a wall with a box in front.
SHEETS = {}
for who in ("Enemy", "Ours"):
    SHEETS[who + "Views"] = [(who + "Stand", FRONT), (who + "Stand", QUARTER), (who + "Stand", SIDE), (who + "Stand", BACK), (who + "Stand", QUARTER - 180)]
    SHEETS[who + "Moves"] = [(who + p, SIDE) for p in ("Walk1", "Walk2", "Walk3", "BlowUp", "BlowDown")] + [(who + "PryIn", SIDE, True), (who + "PryPull", SIDE, True)]
    SHEETS[who + "Rest"] = [(who + "Hang", QUARTER), (who + "Hang", SIDE), (who + "Slump", QUARTER), (who + "Slump", SIDE), (who + "Sit", SIDE), (who + "SitTurn", QUARTER), (who + "Aim", QUARTER)]
SHEETS["Fell"] = [("EnemyFell", SIDE), ("EnemyFell", 30), ("EnemyPryIn", 215, True), ("EnemyPryPull", 215, True), ("OursSlump", 145)]
SHEETS["Both"] = [("EnemyStand", QUARTER), ("OursStand", 145)]
SHEETS["Bare"] = [("EnemyBareStand", QUARTER), ("OursBareStand", 145), ("EnemyBlowUp", FRONT), ("OursBlowUp", QUARTER), ("OursPryPull", 215), ("EnemyBlowDown", 215)]
SHEETS["Night"] = SHEETS["Far"] = [("EnemyWalk1", QUARTER), ("OursStand", QUARTER), ("EnemyPryPull", BACK), ("OursBareStand", FRONT), ("EnemyBareWalk2", FRONT)]

def paint(color, material):
    m = bpy.data.materials.new("m"); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    color = (*[c ** 2.2 for c in color], 1)
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = {"SmoothPlastic": .45, "Metal": .38}.get(material, .7)
    b.inputs["Metallic"].default_value = .6 if material in ("Metal", "DiamondPlate", "CorrodedMetal") else 0
    if material == "Neon":
        b.inputs["Emission Color" if "Emission Color" in b.inputs else "Emission"].default_value = color; b.inputs["Emission Strength"].default_value = 4
    return m

def shape(kind):
    if kind == "Cylinder":  # Roblox lays them along X
        bpy.ops.mesh.primitive_cylinder_add(radius=.5, depth=1, vertices=24)
        bpy.context.object.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
    elif kind == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(radius=.5)
    elif kind == "Wedge":  # full at the back and the bottom, the slope to the front
        h = .5
        v = [(-h, -h, -h), (h, -h, -h), (h, -h, h), (-h, -h, h), (-h, h, h), (h, h, h)]
        f = [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]
        mesh = bpy.data.meshes.new("w"); mesh.from_pydata(v, [], f)
        bpy.context.collection.objects.link(o := bpy.data.objects.new("w", mesh)); return o
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
    return bpy.context.object

for sheet, row in SHEETS.items():
    if only and sheet not in only: continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene; far = sheet in ("Far", "Night"); dark = .1 if sheet == "Night" else 1
    gap = 10 if sheet == "Fell" else 8 if sheet.endswith("Moves") else 7
    paints = {}
    def box(size, at, color):
        bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object
        o.matrix_world = at @ Matrix.Diagonal((*size, 1)); o.data.materials.append(paint(color, "Concrete"))
    for i, (name, turn, *wall) in enumerate(row):
        # Facing the camera, which looks along +Y here.
        stand = Matrix.Translation(((i - (len(row) - 1) / 2) * gap, 0, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
        for p in data[name]:
            o = shape(p["shape"])
            x, y, z, *r = p["at"]
            o.matrix_world = stand @ TURN @ Matrix(((*r[0:3], x), (*r[3:6], y), (*r[6:9], z), (0, 0, 0, 1))) @ Matrix.Diagonal((*p["size"], 1))
            key = (*p["color"], p["material"])
            paints[key] = paints.get(key) or paint(p["color"], p["material"])
            o.data.materials.append(paints[key])
        if wall:  # RaidRules.JOBS: it stands 3.2 from the box, 4.4 up. The case and its lid (Raid.luau)
            box((3, .8, 3.8), stand @ Matrix.Translation((0, 3.55, 4.4)), (.36, .38, .36))
            box((2.7, .14, 3.5), stand @ Matrix.Translation((0, 3, 4.4)), (.55, .58, .5))
    box((400, 400, 1), Matrix.Translation((0, 0, -.5)), (.42, .42, .41))
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); s.collection.objects.link(cam); s.camera = cam
    wide = len(row) * gap
    if far:
        cam.location = (0, -60, 5); cam.rotation_euler = (math.radians(90), 0, 0)
        cam.data.sensor_fit = "VERTICAL"; cam.data.angle = math.radians(70)
        # The middle of a 1080 high screen, nothing scaled.
        s.render.resolution_x, s.render.resolution_y = 1920, 1080
        s.render.use_border = s.render.use_crop_to_border = True
        s.render.border_min_x, s.render.border_max_x, s.render.border_min_y, s.render.border_max_y = .33, .67, .38, .6
    else:
        cam.data.type = "ORTHO"; cam.data.ortho_scale = wide
        cam.location = (0, -60, 14); cam.rotation_euler = (Vector((0, 0, 4.7)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        s.render.resolution_x = 1800; s.render.resolution_y = int(1800 * 11.5 / wide)
    for at, power in (((30, -40, 50), 3), ((-40, -30, 25), 1.1), ((0, 40, 30), 1.4)):
        l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN")); l.data.energy = power * dark
        l.rotation_euler = (-Vector(at)).to_track_quat("-Z", "Y").to_euler(); s.collection.objects.link(l)
    s.world = bpy.data.worlds.new("w"); s.world.color = [c * dark for c in (.25, .25, .27)]
    s.view_settings.view_transform = "Standard"
    s.render.engine = "CYCLES"; s.cycles.samples = 24; s.cycles.device = "CPU"
    s.render.filepath = os.path.join(folder, sheet + ".png"); bpy.ops.render.render(write_still=True)
