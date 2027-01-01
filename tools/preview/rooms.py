"""Pictures of the rooms as the server builds them, with the real meshes in place.

    python tools/preview/rooms.py -- world.json <out folder> [shot,shot] [spp=40] [wide=1440] [plain]

world.json comes from tools/preview/world.luau. Needs Blender or the bpy package.
Sizes, places and colours are the game's. The light is close, not exact, and
Roblox's own look (its materials, its fog) is not here.
"""
import json
import math
import os
import re
import sys

import bpy
from mathutils import Matrix as M, Vector as V

ARGS = sys.argv[sys.argv.index("--") + 1:]
WORLD, OUT = json.load(open(ARGS[0])), ARGS[1]
SPP = int(next((a[4:] for a in ARGS if a.startswith("spp=")), 40))
WANT = next((a.split(",") for a in ARGS[2:] if "=" not in a and a != "plain"), None)
A = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets")
FILES = {"RogueCar": "car/car.glb", "RogueProps": "props/props.glb", "RogueWater": "props2/props2_water.glb", "RogueMachines": "props2/props2.glb", "RogueYard": "props3/props3.glb",
         "RogueBasement": "basement/basement.glb", "RogueTower": "tower/tower.glb", "RogueGear": "gear/gear.glb", "RogueCountry": "country/country.glb", "RogueSilo": "silo/silo.glb",
         "RogueIndustry": "industry/industry.glb", "RogueTown": "town/town.glb",
         "RogueHides": "hides/hides.glb", "RogueHideGates": "hidegates/hidegates.glb", "RogueEon": "eon/eon.glb",
         "RogueEonLocks": "eonlocks/eonlocks.glb", "RogueRifle": "rifle/rifle.glb"}
# eye, what it looks at, lens in mm, how bright the sky is (a minus is dusk), exposure
SHOTS = {
    "power": ((18.5, -12.6, 25.5), (32, -15.5, 2), 20, .25, .9),
    "cooling": ((-6.6, -12.4, -28.5), (5.5, -14.6, 4), 20, .25, .9),
    "food": ((-10, -12.4, -22.5), (-27, -16, -10.5), 20, .25, 1.0),
    "freezers": ((-16.5, -13.2, -15.5), (-30, -15.8, -30), 20, .25, 1.0),
    "water": ((17.5, -11, -8), (33, -15, -24), 20, .25, .9),
    "control": ((39.8, 33.8, 31.6), (24.5, 29.4, 11), 19, .5, .8),
    "tower": ((34, 6, 96), (82, 33, 138), 19, -1.0, .9),
    "board": ((63.4, 7.6, 144.5), (74.5, 4.7, 133.5), 20, -1.0, .9),
    "hut": ((77.5, 6.2, 117.2), (88.5, 4.6, 123.6), 21, -1.0, .9),
    "drones": ((37, 9, 127), (47, 9.9, 120.6), 28, -1.0, .9),
}
SHOTS.update({n: tuple(tuple(v) if isinstance(v, list) else v for v in s) for n, s in WORLD.get("shots", {}).items()})   # drive.luau brings its own
to_bl = lambda p: V((p[0], -p[2], p[1]))
AX = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))          # game axes to Blender's
HALF = M.Diagonal(V((-1, 1, -1, 1)))

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# The meshes, each about its own middle, turned as Studio turns them.
meshes, baked, plain = {}, {}, {}
# Where the pictures of an atlas are not on this machine: about the colour of it, by name.
PLAIN = [("Brick", (.47, .33, .27)), ("Gate|Shutter|Mast|Stack|Truss|Drum|Rail", (.36, .39, .42)), ("Timber|Lookout|Jetty|Pole|Nailed|Crate|Planks|Semaphore", (.38, .30, .23)),
         ("Cover|Abut|Pier|Dam|Tunnel|Span|CoolTower", (.44, .45, .44)), ("Rock", (.30, .29, .27)), ("Sheet|Tank|Solar|Fan", (.42, .46, .48)), ("Red", (.42, .17, .13)), ("Green|Pipe", (.27, .34, .27)), ("Stone|WallTop|Clock|Shop|House", (.53, .51, .47))]
def surface(folder, atlas, kept={}):
    """The four pictures of an atlas (docs/BLENDER_MODELS.md), where they lie on this machine. Nil without them."""
    file = os.path.join(A, folder, "textures", atlas + "_%s.png")
    if atlas in kept or not os.path.exists(file % "Color"): return kept.get(atlas)
    m = bpy.data.materials.new(atlas); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    for kind, plug in (("Color", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic"), ("Normal", None)):
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(file % kind)
        if kind != "Color": t.image.colorspace_settings.name = "Non-Color"
        if plug: nt.links.new(t.outputs[0], b.inputs[plug]); continue
        n = nt.nodes.new("ShaderNodeNormalMap"); nt.links.new(t.outputs[0], n.inputs["Color"]); nt.links.new(n.outputs[0], b.inputs["Normal"])
    kept[atlas] = m; return m
ids = json.load(open(os.path.join(A, "roblox_ids.json")))
by_id = {i["mesh"]: (key, name) for key in FILES if key in ids for name, i in ids[key].items()}
wanted = {}
for p in WORLD["parts"]:
    if p.get("mesh"):
        made_up = re.match(r"rbxassetid://0\?(.+)", p["mesh"])
        wanted[p["mesh"]] = (None, made_up[1]) if made_up else by_id.get(p["mesh"])
for key, file in [*FILES.items(), ("RogueIndustry", "industry/industry2.glb")]:
    names = {n: m for m, k in wanted.items() if k and k[0] in (key, None) for n in [k[1]]} if os.path.exists(os.path.join(A, file)) else {}
    if not names:
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(A, file))
    parts = json.load(open(os.path.join(A, os.path.dirname(file), "parts.json"))) if key in ("RogueIndustry", "RogueTown", "RogueHides", "RogueHideGates", "RogueEon") else {"props": {}}
    atlas = {n: q.get("atlas", parts.get("atlas")) for q in parts["props"].values() for n, i in q["meshes"].items() if not i.get("plain")}
    for o in set(bpy.data.objects) - before:
        if o.type == "MESH" and o.name in names and names[o.name] not in meshes:
            me = o.data.copy()
            me.transform(AX.inverted() @ o.matrix_world)                      # back to the game's axes
            lo = V([min(v.co[k] for v in me.vertices) for k in range(3)]); hi = V([max(v.co[k] for v in me.vertices) for k in range(3)])
            me.transform(HALF @ M.Translation(-(lo + hi) / 2))
            own = o.data.materials[0] if o.data.materials else None; me.materials.clear()
            if own and own.use_nodes and any(n.type == "TEX_IMAGE" for n in own.node_tree.nodes): baked[names[o.name]] = own      # its pictures are in the file
            meshes[names[o.name]] = (me, hi - lo)
            if o.name in atlas and not baked.get(names[o.name]):
                if not surface("industry", atlas[o.name]): plain[names[o.name]] = next((c for w, c in PLAIN if re.search(w, o.name)), (.48, .49, .48))
                baked[names[o.name]] = surface("industry", atlas[o.name])   # both are baked there
        bpy.data.objects.remove(o)

LOOK = {"Pavement": (0, .92), "Asphalt": (0, .9), "Brick": (0, .92), "Wood": (0, .8), "WoodPlanks": (0, .85), "Slate": (0, .85), "Pebble": (0, .95), "Rock": (0, .95), "Grass": (0, .95), "LeafyGrass": (0, .95), "Metal": (.3, .55), "DiamondPlate": (.7, .45), "Concrete": (0, .92), "Ground": (0, .95), "Fabric": (0, .95), "Glass": (0, .08), "SmoothPlastic": (.05, .55), "Ice": (0, .2)}
# How strong the dark and light patches are, how fine, how bumpy.
GRAIN = {"Pavement": (.45, .3, .2), "Concrete": (.5, .22, .1), "Ground": (.55, .3, .4), "Asphalt": (.45, .16, .25), "Brick": (.4, .2, .5), "Metal": (.35, .35, .05), "CorrodedMetal": (.75, .5, .25), "Wood": (.45, .6, .2), "WoodPlanks": (.5, .5, .3),
         "Slate": (.5, .35, .7), "Pebble": (.5, 1.5, .8), "Rock": (.5, .3, .8), "Grass": (.4, .5, .3), "LeafyGrass": (.7, 1.6, .9), "Fabric": (.45, .5, .1), "DiamondPlate": (.3, .4, .2)}
def grain(nt, b, c, kind):
    """Wear in the world's own space: worn paint, bricks, planks, needles."""
    new, link = nt.nodes.new, nt.links.new
    def maths(op, a, k):
        n = new("ShaderNodeMath"); n.operation = op; link(a, n.inputs[0])
        if hasattr(k, "node"): link(k, n.inputs[1])
        else: n.inputs[1].default_value = k
        return n.outputs[0]
    amount, fine, bump = GRAIN[kind]
    g = new("ShaderNodeNewGeometry"); pos = g.outputs["Position"]
    n = new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = fine; n.inputs["Detail"].default_value = 8; n.inputs["Roughness"].default_value = .62; link(pos, n.inputs["Vector"])
    fleck = new("ShaderNodeTexNoise"); fleck.inputs["Scale"].default_value = fine * 9; fleck.inputs["Detail"].default_value = 4; link(pos, fleck.inputs["Vector"])
    tone = maths("ADD", maths("MULTIPLY", n.outputs[0], 1.5), maths("MULTIPLY", fleck.outputs[0], .5))     # about 1 in the middle
    tone = maths("ADD", maths("MULTIPLY", maths("SUBTRACT", tone, 1), 2 * amount), 1)
    high = fleck.outputs[0]
    if kind in ("Brick", "WoodPlanks"):                                      # laid along the wall, whichever way it looks
        side = new("ShaderNodeVectorMath"); side.operation = "CROSS_PRODUCT"; side.inputs[1].default_value = (0, 0, 1); link(g.outputs["Normal"], side.inputs[0])
        u = new("ShaderNodeVectorMath"); u.operation = "DOT_PRODUCT"; link(side.outputs[0], u.inputs[0]); link(pos, u.inputs[1])
        xyz = new("ShaderNodeSeparateXYZ"); link(pos, xyz.inputs[0]); uv = new("ShaderNodeCombineXYZ"); link(u.outputs["Value"], uv.inputs[0]); link(xyz.outputs[2], uv.inputs[1])
        t = new("ShaderNodeTexBrick"); link(uv.outputs[0], t.inputs["Vector"]); t.inputs["Scale"].default_value = 1
        wide, tall, gap = (1.15, .42, .035) if kind == "Brick" else (9, .85, .05)
        t.inputs["Brick Width"].default_value, t.inputs["Row Height"].default_value, t.inputs["Mortar Size"].default_value = wide, tall, gap
        t.inputs["Color1"].default_value, t.inputs["Color2"].default_value, t.inputs["Mortar"].default_value = (.72,) * 3 + (1,), (1.15,) * 3 + (1,), ((1.1,) if kind == "Brick" else (.25,)) * 3 + (1,)
        tone = maths("MULTIPLY", tone, t.outputs[0]); high = maths("SUBTRACT", high, maths("MULTIPLY", t.outputs[1], 1.0))
    mul = new("ShaderNodeVectorMath"); mul.operation = "SCALE"; mul.inputs[0].default_value = c
    link(tone, mul.inputs["Scale"]); out = mul.outputs[0]
    if kind == "CorrodedMetal":                                             # rust comes through
        r = new("ShaderNodeValToRGB"); r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = .5, .62; link(n.outputs[0], r.inputs[0])
        m = new("ShaderNodeMixRGB"); link(r.outputs[0], m.inputs[0]); link(out, m.inputs[1]); m.inputs[2].default_value = (.09, .035, .016, 1); out = m.outputs[0]
        b.inputs["Metallic"].default_value = .1; b.inputs["Roughness"].default_value = .85
    link(out, b.inputs["Base Color"])
    k = new("ShaderNodeBump"); k.inputs["Strength"].default_value = bump; k.inputs["Distance"].default_value = .12; link(high, k.inputs["Height"]); link(k.outputs[0], b.inputs["Normal"])

mats = {}
def material(p):
    key = (tuple(round(c, 3) for c in p["color"]), p["material"], round(p["clear"], 2))
    if key in mats:
        return mats[key]
    m = bpy.data.materials.new("m"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    c = [v ** 2.2 for v in p["color"]]
    metal, rough = LOOK.get(p["material"], (.05, .6))
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = metal; b.inputs["Roughness"].default_value = rough
    if p["material"] == "Neon":
        plug = "Emission Color" if "Emission Color" in b.inputs else "Emission"
        b.inputs[plug].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 2.2
    elif p["material"] in GRAIN:                                          # Roblox's own materials are not here: something like them
        grain(nt, b, c, p["material"])
    if p["clear"] > 0:
        b.inputs["Alpha"].default_value = max(.06, 1 - p["clear"])
    mats[key] = m
    return m

def basic(kind):
    if kind == "Cylinder": bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=.5, depth=1, rotation=(0, math.pi / 2, 0))
    elif kind == "Ball": bpy.ops.mesh.primitive_uv_sphere_add(radius=.5)
    else: bpy.ops.mesh.primitive_cube_add(size=1)
    bpy.ops.object.transform_apply(rotation=True)
    o = bpy.context.object; me = o.data.copy()
    if kind == "Cylinder":
        for f in me.polygons: f.use_smooth = len(f.vertices) == 4
    if kind == "Wedge":                                                    # high at the back (+Z), nothing at the front
        for v in me.vertices:
            if v.co.y > 0 and v.co.z < 0: v.co.y = -.5
    if kind == "CornerWedge":                                              # one high corner: right and front
        for v in me.vertices:
            if v.co.y > 0 and not (v.co.x > 0 and v.co.z < 0): v.co.y = -.5
        import bmesh
        bm = bmesh.new(); bm.from_mesh(me)
        top = [v.co.copy() for v in bm.verts]; bm.clear()
        for co in {tuple(round(x, 3) for x in t) for t in top}: bm.verts.new(co)
        bmesh.ops.convex_hull(bm, input=bm.verts); bm.normal_update(); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    bpy.data.objects.remove(o); return me
BASIC = {k: basic(k) for k in ("Block", "Cylinder", "Ball", "Wedge", "CornerWedge")}

def matrix(at):
    x, y, z, *r = at
    return M(((r[0], r[1], r[2], x), (r[3], r[4], r[5], y), (r[6], r[7], r[8], z), (0, 0, 0, 1)))
def put(name, me, at, scale, mat):
    o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    o.matrix_world = AX @ matrix(at) @ M.Diagonal(V((*scale, 1)))
    if not me.materials: me.materials.append(None)
    o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = mat
    return o
FONT = None
missing = set()
for p in WORLD["parts"]:
    if p.get("mesh") in plain and min(p["color"]) > .97: p = {**p, "color": plain[p["mesh"]], "material": "Concrete"}
    if p["name"] in ("Hill", "Horizon", "Window") or p["class"] == "TrussPart": continue
    mat = material(p)
    if p.get("mesh"):
        made = meshes.get(p["mesh"])
        if not made: missing.add(p["name"]); continue
        me, size = made
        put(p["name"], me, p["at"], [a / max(b, 1e-4) for a, b in zip(p["size"], size)], baked.get(p["mesh"]) or mat)
    else:
        put(p["name"], BASIC[p["class"][:-4] if p["class"] in ("WedgePart", "CornerWedgePart") else p.get("shape") if p.get("shape") in BASIC else "Block"], p["at"], p["size"], mat)
    if p.get("text") and ("Sign" in p["name"] or "NamePlate" in p["name"] or p.get("ink")):                              # words on signs, on the part's front
        cu = bpy.data.curves.new("t", "FONT"); cu.body = "\n".join(p["text"]); cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.size = min(p["size"][1] * .62 / len(p["text"]), p["size"][0] * 1.35 / max(map(len, p["text"])))
        o = bpy.data.objects.new("t", cu); scene.collection.objects.link(o)
        o.matrix_world = AX @ matrix(p["at"]) @ M.Translation(V((0, 0, -p["size"][2] / 2 - .02))) @ M.Rotation(math.pi, 4, "Y")
        t = bpy.data.materials.new("t"); t.use_nodes = True
        if p.get("ink"):                                                   # a display: it glows in its own colour
            ink = [c ** 2.2 for c in p["ink"]]; q = t.node_tree.nodes["Principled BSDF"]; q.inputs["Base Color"].default_value = (*ink, 1); q.inputs["Emission Color"].default_value = (*ink, 1); q.inputs["Emission Strength"].default_value = p.get("glow", 0); cu.materials.append(t); continue
        t.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.02, .025, .03, 1) if sum(p["color"]) > 1.5 else (.7, .68, .6, 1); cu.materials.append(t)
print("no mesh for", sorted(missing))

# The hills and the water, which are terrain in the game (tools/preview/country.luau).
if WORLD.get("land"):
    L = WORLD["land"]; rows = L["rows"]; n = len(rows[0]); lane = L["lane"]; q = L["step"]
    verts = [(L["x0"] + j * q, -(L["z0"] + i * q), h - .6) for i, row in enumerate(rows) for j, h in enumerate(row)]
    faces = []
    for i in range(len(rows) - 1):
        for j in range(n - 1):
            x, z = L["x0"] + (j + .5) * q, L["z0"] + (i + .5) * q
            mouth = lane["z0"] - 5 < z < lane["z1"] + 5 and min(abs(x - lane["x0"]), abs(x - lane["x1"])) < q * 1.6
            if not mouth and max(rows[i][j], rows[i][j + 1], rows[i + 1][j], rows[i + 1][j + 1]) > 0: faces.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1))
    me = bpy.data.meshes.new("Land"); me.from_pydata(verts, [], faces); me.update()
    for f in me.polygons: f.use_smooth = True
    m = bpy.data.materials.new("Land"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = .95
    geo = nt.nodes.new("ShaderNodeNewGeometry"); sep = nt.nodes.new("ShaderNodeSeparateXYZ"); ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = .62, .82
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = (.105, .115, .12, 1), (.05, .075, .043, 1)
    nt.links.new(geo.outputs["Normal"], sep.inputs[0]); nt.links.new(sep.outputs[2], ramp.inputs[0]); nt.links.new(ramp.outputs[0], b.inputs["Base Color"])
    me.materials.append(m); scene.collection.objects.link(bpy.data.objects.new("Land", me))
    m = bpy.data.materials.new("Water"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (.008, .025, .04, 1); b.inputs["Roughness"].default_value = .12
    for r in WORLD["water"]:
        me = bpy.data.meshes.new("Water"); me.from_pydata([(r["x0"], -r["z0"], -8), (r["x1"], -r["z0"], -8), (r["x1"], -r["z1"], -8), (r["x0"], -r["z1"], -8)], [], [(3, 2, 1, 0)]); me.materials.append(m)
        scene.collection.objects.link(bpy.data.objects.new("Water", me))

# What the screens show, painted by board.py: a glowing sheet just off its part.
SHEET = {"Bottom": ((1, 0, 0), (0, 0, 1), (0, -1, 0)), "Front": ((-1, 0, 0), (0, 1, 0), (0, 0, -1)), "Back": ((1, 0, 0), (0, 1, 0), (0, 0, 1)), "Top": ((1, 0, 0), (0, 0, -1), (0, 1, 0)), "Left": ((0, 0, 1), (0, 1, 0), (-1, 0, 0)), "Right": ((0, 0, -1), (0, 1, 0), (1, 0, 0))}
for g in WORLD.get("guis", []):
    right, up, out = (V(v) for v in SHEET[g["face"]]); half = V(g["size"]) / 2
    w, h, off = abs(right.dot(half)), abs(up.dot(half)), abs(out.dot(half)) + .03
    me = bpy.data.meshes.new("Sheet"); me.from_pydata([out * off + right * w * a + up * h * b for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new()
    for i, c in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))): uv.data[i].uv = c
    m = bpy.data.materials.new("Sheet"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(g["image"]); t.extension = "EXTEND"
    e = nt.nodes.new("ShaderNodeEmission"); e.inputs["Strength"].default_value = .75 if "plain" in ARGS else 1.5; clear = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader"); o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(t.outputs[0], e.inputs[0]); nt.links.new(t.outputs[1], mix.inputs[0]); nt.links.new(clear.outputs[0], mix.inputs[1]); nt.links.new(e.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], o.inputs[0])
    me.materials.append(m); sheet = bpy.data.objects.new("Sheet", me); scene.collection.objects.link(sheet); sheet.matrix_world = AX @ matrix(g["at"])

# The crew, in a pose: the meshes of assets/boxy2 on their joints. RS is the right
# shoulder, in degrees, and so on, as in shared/MoveData.luau.
if WORLD.get("people"):
    crew = json.load(open(os.path.join(A, "boxy2", "parts.json"))); J = crew["joints"]
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.join(A, "boxy2", "crew2.glb")); body = {}
    for o in set(bpy.data.objects) - before:
        if o.type == "MESH":
            me = o.data.copy(); me.transform(AX.inverted() @ o.matrix_world); me.materials.clear(); body[o.name] = me
        bpy.data.objects.remove(o)
    turn = lambda d: M.Rotation(math.radians(d[1]), 4, "Y") @ M.Rotation(math.radians(d[2]), 4, "Z") @ M.Rotation(math.radians(d[0]), 4, "X")
    CHAIN = [("Waist", "W", "LowerTorso", "UpperTorso"), ("Neck", "N", "UpperTorso", "Head")] + [(s + j, s[0] + k, (s if a in ("UpperArm", "LowerArm", "UpperLeg", "LowerLeg") else "") + a, s + b) for s in ("Right", "Left") for j, k, a, b in (("Shoulder", "S", "UpperTorso", "UpperArm"), ("Elbow", "E", "UpperArm", "LowerArm"), ("Wrist", "I", "LowerArm", "Hand"), ("Hip", "H", "LowerTorso", "UpperLeg"), ("Knee", "K", "UpperLeg", "LowerLeg"), ("Ankle", "A", "LowerLeg", "Foot"))]
    for one in WORLD["people"]:
        at = {"LowerTorso": matrix(one["at"]) @ M.Translation(V((0, 2.18, 0)))}
        for joint, key, a, b in CHAIN:
            left = joint.startswith("Left"); info = J[joint.replace("Left", "Right")]; flip = V((-1, 1, 1)) if left else V((1, 1, 1))
            c0, c1 = (V([v * f for v, f in zip(info[n.replace("Left", "Right")], flip)]) for n in (a, b))
            at[b] = at[a] @ M.Translation(c0) @ turn(one["pose"].get(key, (0, 0, 0))) @ M.Translation(-c1)
        for name, color in crew["people"][one["slot"] - 1]["meshes"].items():
            limb = name.split("_")[0]
            for n in ([limb] if limb in at else ["Right" + limb, "Left" + limb]):
                put(name, body[name], list(at[n].translation) + [v for r in at[n].to_3x3() for v in r], (1, 1, 1), material({"color": [v / 255 for v in color], "material": "Fabric", "clear": 0}))

# Light that can be seen in the air (a Beam): a faint cone.
for g in WORLD.get("beams", []):
    a, b = to_bl(g["a"]), to_bl(g["b"]); way = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=48, radius1=g["w0"] / 2, radius2=g["w1"] / 2, depth=way.length, end_fill_type="NOTHING"); o = bpy.context.object
    o.matrix_world = M.Translation((a + b) / 2) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
    m = bpy.data.materials.new("Cone"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    e = nt.nodes.new("ShaderNodeEmission"); e.inputs[0].default_value = (*[c ** 2.2 for c in g["color"]], 1); e.inputs[1].default_value = .55
    clear = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader"); mix.inputs[0].default_value = .13; out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(clear.outputs[0], mix.inputs[1]); nt.links.new(e.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs[0]); o.data.materials.append(m); o.visible_shadow = False

FACE = {"Bottom": (0, -1, 0), "Top": (0, 1, 0), "Front": (0, 0, -1), "Back": (0, 0, 1), "Left": (-1, 0, 0), "Right": (1, 0, 0)}
for l in WORLD["lights"]:
    at = matrix(l["at"]); where = at.translation; color = [c ** 2.2 for c in l["color"]]
    if l["class"] == "PointLight":
        d = bpy.data.lights.new("l", "POINT"); d.energy = l["brightness"] * l["range"] ** 1.6 * 2.2; d.shadow_soft_size = .4; way = V((0, -1, 0))
    else:
        n = V(FACE[l.get("face") or "Front"]); way = at.to_3x3() @ n
        if l["class"] == "SpotLight":
            d = bpy.data.lights.new("l", "SPOT"); d.energy = l["brightness"] * l["range"] ** 1.6 * 6; d.spot_size = math.radians(min(l["angle"], 170)); d.shadow_soft_size = .3
        else:
            d = bpy.data.lights.new("l", "AREA"); d.shape = "RECTANGLE"; d.energy = l["brightness"] * l["range"] ** 1.6 * 9
            s = l["size"]; d.size, d.size_y = max(s[0], .3), max(s[2], .3)
        where = where + way * (max(abs(n.x) * l["size"][0], abs(n.y) * l["size"][1], abs(n.z) * l["size"][2]) / 2 + .12)
    d.color = color
    o = bpy.data.objects.new("l", d); scene.collection.objects.link(o)
    if l["class"] == "SurfaceLight" and abs(way.y) > .9:                    # lies along the part it is on
        x = (at.to_3x3() @ V((1, 0, 0))).normalized(); z = V((0, -way.y, 0)); y = z.cross(x)
        o.matrix_world = AX @ M.Translation(where) @ M((x, y, z)).transposed().to_4x4()
    else:
        o.matrix_world = AX @ M.Translation(where) @ V(way).to_track_quat("-Z", "Y").to_matrix().to_4x4()

w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; sky = w.node_tree.nodes["Background"]
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam
cam.data.clip_end = 3000
R = scene.render; R.engine = "CYCLES"; scene.cycles.samples = SPP; scene.cycles.use_denoising = True; scene.cycles.max_bounces = 5; scene.cycles.transparent_max_bounces = 64
W = int(next((a[5:] for a in ARGS if a.startswith("wide=")), 1440)); R.resolution_x, R.resolution_y = W, W * 9 // 16; R.use_persistent_data = True
scene.view_settings.view_transform = "Standard" if "plain" in ARGS else "AgX" if "AgX" in [i.identifier for i in type(scene.view_settings).bl_rna.properties["view_transform"].enum_items] else "Filmic"
os.makedirs(OUT, exist_ok=True)
for name, (eye, to, lens, bright, exposure) in SHOTS.items():
    if WANT and name not in WANT: continue
    cam.data.lens = lens; cam.location = to_bl(eye); cam.rotation_euler = (to_bl(to) - to_bl(eye)).to_track_quat("-Z", "Y").to_euler()
    sky.inputs[0].default_value = (.42, .55, .75, 1) if bright > 0 else (.16, .22, .34, 1); sky.inputs[1].default_value = abs(bright); scene.view_settings.exposure = exposure
    R.filepath = os.path.join(OUT, name + ".png"); bpy.ops.render.render(write_still=True)
