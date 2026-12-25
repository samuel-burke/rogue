"""The missile field: one silo mouth, its door leaf, the missile, and what stands around them.
Three silos share these meshes (src/server/SiloField.luau).

    tools/blender.sh -b -P assets/silo/build_silo.py -- [bake | glb] [norender] [only=near,far] [spp=24] [wide=900]

Without `bake` the pictures show plain colours, to judge the shapes. `bake` makes the atlas, the
GLB and parts.json, and `glb` makes pictures of those. Everything is written in studs and Roblox axes (+X east, +Y up, -Z to the base).
The origin of Mouth, Door, Missile and the numbers is the middle of the silo on the ground, with
the doors shut and the missile down. The door here is the south leaf: the north one is the same,
turned half round, and so are its ram and the ram's cylinder on the mouth.
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector, Euler
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "kit")]
import compat, bake
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opt = lambda k, d: next((a[len(k) + 1:] for a in ARGS if a.startswith(k + "=")), d)
SPP, WIDE, ONLY, SIZE = int(opt("spp", 24)), int(opt("wide", 900)), opt("only", ""), int(opt("size", 2048))
bpy.ops.wm.read_factory_settings(use_empty=True)
B = lambda v: Vector((v[0], -v[2], v[1]))
TAU, sin, cos = math.tau, math.sin, math.cos

LOOK = dict(
    Concrete=bake.concrete((.36, .35, .325), dirt=.75), Old=bake.concrete((.25, .245, .23), dirt=.8, bump=2.),
    Door=bake.paint((.115, .135, .115), wear=.55, dirt=.6, rough=.55, rust=.45), Olive=bake.paint((.10, .118, .085), wear=.4, dirt=.55, rough=.55),
    Shell=bake.paint((.56, .565, .54), wear=.10, dirt=.38, rough=.42, rust=.12), Shroud=bake.paint((.085, .10, .080), wear=.16, dirt=.35, rough=.46, rust=.1),
    Black=bake.paint((.022, .023, .025), wear=.15, dirt=.3, rough=.5), Red=bake.paint((.36, .032, .022), wear=.25, dirt=.4, rough=.45),
    Yellow=bake.paint((.55, .33, .02), wear=.55, dirt=.6), Hazard=bake.hazard(.62, wear=.55, dirt=.6), White=bake.paint((.55, .55, .52), wear=.3, dirt=.5),
    Galv=bake.steel((.33, .34, .34), rough=.5, dirt=.5, rust=.3), Steel=bake.steel((.42, .42, .42), rough=.36, rust=.3), Chrome=bake.steel((.62, .62, .62), rough=.14, dirt=.15, rust=0, bump=.1),
    Dark=bake.paint((.035, .037, .04), wear=.35, dirt=.5, rough=.55), Soot=bake.steel((.09, .085, .08), rough=.55, dirt=.7, rust=.2), Rubber=bake.rubber())
FLAT = dict(Hazard=(.55, .33, .02)); COLOR = {k: FLAT.get(k, v["col"]) for k, v in LOOK.items()}
MATS = {}
def mat(name):
    if name in MATS: return MATS[name]
    m = MATS[name] = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    if name == "Glow":
        b.inputs["Base Color"].default_value = (.12, .10, .08, 1); return m
    b.inputs["Base Color"].default_value = (*COLOR[name], 1); b.inputs["Roughness"].default_value = LOOK[name]["rough"]; b.inputs["Metallic"].default_value = LOOK[name]["metal"]
    return m

# TOOLS ---------------------------------------------------------------------------------
class Piece:
    def __init__(s): s.bm, s.mats = bmesh.new(), []
    def slot(s, m):
        if m not in s.mats: s.mats.append(m)
        return s.mats.index(m)
PIECES, HIGHS = {}, {}; NOW = None; HI = False; STACK = [Matrix()]
def start(name): global NOW; NOW = name; PIECES.setdefault(name, Piece())
class high:                    # inside this, everything is only baked on
    def __enter__(s): global HI; HI = True
    def __exit__(s, *_): global HI; HI = False
class at:                      # inside this, everything is moved and turned (degrees)
    def __init__(s, pos=(0, 0, 0), rot=(0, 0, 0), m=None): s.m = m or Matrix.Translation(pos) @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
    def __enter__(s): STACK.append(STACK[-1] @ s.m)
    def __exit__(s, *_): STACK.pop()
def put(m, bm, keep=False):
    p = (HIGHS if HI else PIECES).setdefault(NOW, Piece())
    if not keep: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if STACK[-1].to_3x3().determinant() < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    for v in bm.verts: v.co = B(STACK[-1] @ v.co)
    if isinstance(m, str):
        i = p.slot(m)
        for f in bm.faces: f.material_index = i
    else:
        ids = [p.slot(x) for x in m]
        for f in bm.faces: f.material_index = ids[f.material_index]
    me = bpy.data.meshes.new("t"); bm.to_mesh(me); p.bm.from_mesh(me); bpy.data.meshes.remove(me); bm.free()
def box(m, size, pos, rot=(0, 0, 0), bev=.05, top=(1, 1), n=1):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        t = top if v.co.y > 0 else (1, 1); v.co = Vector((v.co.x * size[0] * t[0], v.co.y * size[1], v.co.z * size[2] * t[1]))
    if bev and not HI: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=n, affect="EDGES", clamp_overlap=True)
    with at(pos, rot): put(m, bm)
def cyl(m, a, b, r, r2=None, seg=16, bev=0, caps=True):
    a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=caps, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
    if bev: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).z) < 1e-6], offset=bev, segments=1, affect="EDGES")
    with at(m=Matrix.Translation((a + b) / 2) @ q): put(m, bm)
def lathe(m, prof, seg=64, a0=0, a1=360, pick=None, closed=False):
    """prof: (radius, height) the outside is on the right as one goes along it. m: one, or one for each step."""
    ms = []; bm = bmesh.new(); full = a1 - a0 >= 360; n = seg if full else seg + 1; rows = []
    for r, y in prof:
        if r < 1e-4: v = bm.verts.new((0, y, 0)); rows.append([v] * n)
        else: rows.append([bm.verts.new((r * sin(math.radians(a0 + (a1 - a0) * i / seg)), y, -r * cos(math.radians(a0 + (a1 - a0) * i / seg)))) for i in range(n)])
    steps = list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if closed else [])
    for k, (u, w) in enumerate(steps):
        for i in range(seg):
            j = (i + 1) % n; vs = list(dict.fromkeys((w[i], w[j], u[j], u[i])))
            if len(vs) < 3: continue
            f = bm.faces.new(vs); name = m if isinstance(m, str) else m[k]
            if pick: name = pick(k, i, name)
            if name not in ms: ms.append(name)
            f.material_index = ms.index(name)
    if not full and closed: bm.faces.new([r[0] for r in rows]); bm.faces.new([r[-1] for r in rows][::-1])
    put(ms, bm, keep=not closed)
def extrude(m, P, long, pos=(0, 0, 0), rot=(0, 0, 0), bev=0):
    """An outline in x and y, `long` along z, half to each side."""
    bm = bmesh.new(); a = [bm.verts.new((x, y, -long / 2)) for x, y in P]; b = [bm.verts.new((x, y, long / 2)) for x, y in P]; n = len(P)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    if bev and not HI: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
    with at(pos, rot): put(m, bm)
def hose(m, pts, r=.07, seg=7, steps=4):
    P = [Vector(p) for p in pts]; line = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(steps):
            t = k / steps; line.append(.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    pipe(m, line + [P[-1]], r, seg)
def pipe(m, line, r, seg=7):
    line = [Vector(p) for p in line]; bm = bmesh.new(); rows = []; nor = None
    for i, p in enumerate(line):
        d = (line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]).normalized()
        nor = (d.orthogonal() if nor is None else nor - d * nor.dot(d)).normalized(); bi = d.cross(nor)
        rows.append([bm.verts.new(p + (nor * cos(k / seg * TAU) + bi * sin(k / seg * TAU)) * r) for k in range(seg)])
    for u, w in zip(rows, rows[1:]):
        for k in range(seg): bm.faces.new((u[k], u[(k + 1) % seg], w[(k + 1) % seg], w[k]))
    bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1]); put(m, bm)
def bolt(spot, way, r=.09, h=.07, m="Steel", washer=True):
    with high():
        s, w = Vector(spot), Vector(way).normalized()
        if washer: cyl(m, s, s + w * h * .4, r * 1.6, seg=16)
        cyl(m, s, s + w * h * 1.4, r, seg=6)
def ringbolts(R, y, n, way=(0, 1, 0), r=.09, m="Steel", off=0.):
    for i in range(n):
        a = TAU * (i + off) / n; bolt((R * sin(a), y, -R * cos(a)), way if way != "out" else (sin(a), 0, -cos(a)), r, m=m)
def on_round(R, deg, y=0): a = math.radians(deg); return at(m=Matrix.Translation((R * sin(a), y, -R * cos(a))) @ Matrix.Rotation(-a, 4, "Y"))   # then -Z is out, X along

# THE MOUTH -------------------------------------------------------------------------------
C = 4.2                            # COLLAR in SiloField.luau
start("SiloMouth_Body")
# The apron, the footing, the cast collar with a sloping top edge, and down to the liner.
lathe(["Old", "Old", "Old", "Concrete", "Concrete", "Concrete", "Concrete", "Concrete", "Concrete", "Concrete", "Concrete"],
      [(13.55, 0), (13.5, .08), (10.95, .13), (10.45, .15), (10.36, .92), (10.16, 1.1), (9.06, 1.24), (8.94, 1.34), (8.80, 3.62), (8.42, 4.02), (7.9, 4.04), (6.9, 4.04)], 72)
for x in (-6.9, 6.9):               # the piers under the ends of the runway
    for z in (-15.4, 15.4):
        box("Concrete", (2.3, 1.0, 2.3), (x, .45, z), bev=.1); box("Concrete", (1.75, 2.9, 1.7), (x, 2.3, z), bev=.09, top=(.86, .86))
with high():                        # what the boards of the formwork left, and the holes of their ties
    for i in range(24):
        for y in (1.95, 3.05):
            with on_round(8.93 - (y - 1.34) * .061, i * 15 + 7.5, y): cyl("Dark", (0, 0, .05), (0, 0, -.012), .1, seg=14)
start("SiloMouth_Steel")
# The liner: a machined ring on the concrete, a seal in it, and the wall of the tube with its hoops.
lathe(["Steel", "Steel", "Steel", "Steel", "Rubber", "Rubber", "Rubber", "Steel", "Steel"], [(7.95, 4.03), (7.92, 4.2), (7.86, 4.24), (7.44, 4.24), (7.42, 4.3), (7.32, 4.34), (7.2, 4.3), (7.18, 4.24), (6.72, 4.24), (6.66, 4.16)], 72)
wall = [(6.66, 4.16), (6.66, 3.32), (6.42, 3.28), (6.42, 3.17), (6.60, 3.13), (6.60, 2.87), (6.42, 2.83), (6.42, 2.72), (6.70, 2.68), (6.70, 1.62), (6.52, 1.56), (6.52, 1.34), (6.70, 1.28), (6.70, .10)]
lathe(["Yellow"] + ["Dark"] * 7 + ["Galv"] * 5, wall, 72)
ringbolts(7.68, 4.24, 48, r=.075)
with on_round(6.66, 180):           # the ladder down the tube, on the side that is seen from the base
    for s in (-.5, .5):
        pipe("Yellow", [(s, y, z) for y, z in ((4.0, .02), (4.55, .1), (4.62, .3), (4.3, .42), (.15, .42))], .065, 6)
    for y in (.6, 1.25, 1.9, 2.55, 3.2, 3.85): cyl("Yellow", (-.5, y, .42), (.5, y, .42), .05, seg=6, caps=False)
# The runway: a welded girder on each side, the rail head on it, stiffeners, stops.
for s in (-1, 1):
    I = [(6.72, 3.55), (8.35, 3.55), (8.35, 3.68), (7.5, 3.74), (7.42, 4.02), (8.32, 4.08), (8.32, 4.2), (8.12, 4.2), (8.12, 4.42), (7.86, 4.42), (7.86, 4.2), (6.96, 4.2), (6.96, 4.34), (6.8, 4.34), (6.8, 4.2), (6.72, 4.2), (6.72, 4.08), (7.0, 4.02), (6.98, 3.74), (6.72, 3.68)]
    extrude("Galv", [(x * s, y) for x, y in I], 33)
    for k in range(-5, 6):
        z = k * 2.95
        if abs(z) < 5: continue
        for e in (-1, 1): box("Galv", (.5, .36, .1), (s * (7.32 + e * .52), 3.88, z), bev=0)
    for e in (-1, 1):
        box("Galv", (2.35, .14, 1.9), (s * 6.95, 3.5, e * 15.4), bev=.03)
        for bx in (6.05, 7.85):
            for bz in (14.75, 16.05): bolt((s * bx, 3.57, e * bz), (0, 1, 0), .1)
        box("Yellow", (2.0, 1.5, .34), (s * 7.2, 4.62, e * 16.35), bev=.06, top=(.8, 1)); extrude("Yellow", [(0, 0), (.0, 1.0), (-.9, 0)] if e > 0 else [(0, 0), (.9, 0), (0, 1.0)], .16, (s * 7.2, 4.2, e * 16.45), (0, -90, 0))
        cyl("Rubber", (s * 7.2, 5.05, e * 16.2), (s * 7.2, 5.05, e * 15.86), .3, .24, 14)
    # The ram that pushes the far leaf: its cylinder lies on this side of the middle.
    x, y = s * 9.0, 5.02
    with at(rot=(0, 0 if s > 0 else 180, 0)):
        cyl("Olive", (9.0, y, -8.7), (9.0, y, -.35), .34, seg=18); cyl("Galv", (9.0, y, -.62), (9.0, y, -.1), .42, seg=18, bev=.04); cyl("Galv", (9.0, y, -8.95), (9.0, y, -8.5), .42, seg=18, bev=.04)
        for z in (-8.1, -5.4, -1.2):
            box("Dark", (.95, .9, .34), (8.98, 4.55, z), bev=.04); cyl("Galv", (9.0, y, z - .2), (9.0, y, z + .2), .4, seg=18)
        box("Dark", (.9, .16, 8.4), (8.75, 4.08, -4.6), bev=.03)
        for z in (-7.2, -4.2, -1.8): box("Dark", (.5, .7, .16), (8.66, 3.72, z), bev=.02)
        hose("Rubber", [(9.0, 5.36, -8.4), (9.25, 5.75, -8.3), (9.7, 5.2, -7.9), (9.62, 3.6, -7.0), (9.35, 1.9, -5.6), (9.6, 1.2, -4.9)], .085, 6, 3)
        hose("Rubber", [(9.0, 5.42, -.9), (9.3, 5.62, -1.0), (9.62, 5.0, -1.5), (9.5, 3.6, -3.2), (9.25, 1.9, -5.0), (9.55, 1.2, -4.6)], .085, 6, 3)
        box("Olive", (.62, .9, 1.4), (9.62, 1.62, -4.75), bev=.05)
# The drain round the footing, the trunk of cables to the cabinet, a junction box, eyes to lift by.
lathe(["Galv"] * 3, [(11.05, .10), (11.03, .17), (10.55, .19), (10.53, .1)], 72)
with high():
    for i in range(144):
        with on_round(10.79, i * 2.5): box("Rubber", (.16, .02, .34), (0, .185, 0), bev=0)
for k, r in enumerate((.15, .15, .11)):
    o = k * .4 - .4
    pipe("Galv", [(-11.3 + o * .5, .3, -9.9), (-10.7 + o * .5, .3, -9.0 - o * .3), (-7.35 + o * .72, .3 + 0, -7.35 - o * .72 + .1), (-7.0 + o * .72, .55, -7.0 - o * .72 + .1), (-6.9 + o * .72, 1.35, -6.9 - o * .72 + .1), (-6.62 + o * .72, 1.75, -6.62 - o * .72 + .1), (-6.42 + o * .72, 3.1, -6.42 - o * .72 + .1)], r, 8)
with on_round(9.08, -45):
    box("Olive", (1.7, 1.1, .5), (0, 3.05, 0), bev=.05); box("Galv", (1.7, .14, .34), (0, 1.75, -.12), bev=.02)
    for bx in (-.7, .7):
        for by in (2.65, 3.45): bolt((bx, by, -.25), (0, 0, -1), .06)
for a in (28, 152, 208, 332):
    with on_round(8.6, a): pipe("Yellow", [(-.3, 3.5, .1), (-.3, 3.72, -.55), (0, 3.78, -.7), (.3, 3.72, -.55), (.3, 3.5, .1)], .07, 6)
for i in range(12):                 # the cans of the lamps in the apron
    with on_round(12.4, i * 30):
        lathe(["Galv"] * 4, [(.68, .09), (.62, .26), (.5, .28), (.47, .24), (.47, .12)], 12)
        for k in range(4): bolt((.57 * cos(k * TAU / 4 + .7), .26, .57 * sin(k * TAU / 4 + .7)), (0, 1, 0), .035, .03, washer=False)
start("SiloMouth_Ring")             # the lamps round the tube: bars with a gap between two
for i in range(12): lathe("Glow", [(6.60, 2.9), (6.5, 2.92), (6.5, 3.08), (6.60, 3.1)][::-1], 5, i * 30 + 3, i * 30 + 27)
start("SiloLamp_Glow"); lathe("Glow", [(.46, 0), (.44, .1), (.3, .19), (0, .22)], 12)

# THE DOOR: the south leaf, shut --------------------------------------------------------------
start("SiloDoor_Body")
Y0, Y1 = 4.36, 5.74
# One armoured slab: undercut at the bottom, a long slope at the outer end.
side = [(.06, Y0 + .02), (.06, Y0 + .5), (.30, Y0 + .54), (.30, Y1 - .16), (.42, Y1), (6.95, Y1), (7.80, Y1 - .52), (7.80, Y0 + .24), (7.5, Y0), (.4, Y0)]
extrude("Door", [(-z, y) for z, y in side], 15.4, (0, 0, 0), (0, 90, 0), bev=.07)
# The edge where the leaves meet is bare: laminated steel with a tongue and a seal.
box("Steel", (15.0, .46, .10), (0, Y0 + .27, .07), bev=.02); box("Steel", (14.9, .56, .1), (0, Y1 - .5, .27), bev=.02); box("Rubber", (14.8, .12, .12), (0, Y0 + .56, .14), bev=.03)
with high():
    for y in (Y0 + .12, Y0 + .27, Y0 + .42): box("Dark", (14.9, .03, .02), (0, y, .015))
    for i in range(18): bolt((-7.2 + i * .847, Y1 - .5, .22), (0, 0, -1), .07)
# On top: an apron of paint, the armour plate with a seam all round, ribs, a hatch, four eyes.
box("Hazard", (15.0, .05, .86), (0, Y1 + .01, .9), bev=0)
box("Door", (13.6, .16, 4.9), (0, Y1 + .06, 4.15), bev=.06)
for x in (-6.0, -2.0, 2.0, 6.0):
    extrude("Door", [(-1.62, .1), (-1.35, .42), (4.9, .42), (5.55, -.02), (5.55, -.1), (-1.62, -.1)], .34, (x, Y1 + .1, 3.2), (0, -90, 0), bev=.04)
    with high():
        for s in (-1, 1): box("Door", (.1, .06, 4.7), (x + s * .2, Y1 + .15, 4.1), (0, 0, s * 45))
for x in (-4.0, 4.0):
    with at((x, Y1 + .14, 4.1)): lathe(["Door"] * 3 + ["Dark"] + ["Galv"] * 3, [(1.12, 0), (1.10, .12), (1.02, .17), (.86, .17), (.84, .10), (.78, .16), (.3, .24), (0, .25)], 28)
    ring = [(x + 1.0 * cos(k * TAU / 16), Y1 + .31, 4.1 + 1.0 * sin(k * TAU / 16)) for k in range(16)]
    for p in ring[::1]: bolt(p, (0, 1, 0), .055, .05)
    cyl("Yellow", (x - .42, Y1 + .52, 4.1), (x + .42, Y1 + .52, 4.1), .05, seg=6)
    for s in (-1, 1): cyl("Yellow", (x + s * .42, Y1 + .3, 4.1), (x + s * .42, Y1 + .55, 4.1), .05, seg=6)
for x in (-6.9, 6.9):
    for z in (1.9, 6.35):
        extrude("Yellow", [(-.3, 0), (-.22, .42), (-.1, .54), (.1, .54), (.22, .42), (.3, 0)], .16, (x, Y1 - .02, z), (0, 90, 0), bev=.03)
        with high():
            for s in (-1, 1): cyl("Dark", (x + s * .07, Y1 + .3, z), (x + s * .095, Y1 + .3, z), .13, seg=16)
with high():
    for x in [-6.4 + i * .8 for i in range(17)]:
        for z in (1.95, 6.38):
            if min(abs(x - q) for q in (-6, -2, 2, 6)) > .3: cyl("Door", (x, Y1 + .12, z), (x, Y1 + .19, z), .07, .04, 12)
    for x in [-7.0 + i * 1.0 for i in range(15)]: cyl("Steel", (x, Y1 - .72, 7.78), (x, Y1 - .72, 7.86), .08, .06, 12)
box("Hazard", (15.0, .5, .05), (0, Y0 + .52, 7.81), bev=0)
# On each side: the bogies, two wheels in each, on the rail at 7.99.
for s in (-1, 1):
    for z in (1.5, 6.4):
        box("Dark", (.12, .62, 1.9), (s * 7.75, Y0 + .62, z), bev=.03); box("Olive", (.12, .5, 1.7), (s * 8.26, Y0 + .66, z), bev=.03); box("Dark", (.56, .14, 1.7), (s * 8.0, Y0 + .96, z), bev=.03)
        for e in (-.48, .48): cyl("Steel", (s * 7.84, 4.78, z + e), (s * 8.16, 4.78, z + e), .36, seg=18, bev=.04); cyl("Galv", (s * 8.14, 4.78, z + e), (s * 8.38, 4.78, z + e), .13, seg=10)
    cyl("Galv", (s * 7.68, Y0 + .7, 3.95), (s * 7.86, Y0 + .7, 3.95), .3, seg=16, bev=.03)
# The rod of its ram, and the lug that it pushes.
cyl("Chrome", (9.0, 5.02, -8.62), (9.0, 5.02, .55), .19, seg=14); cyl("Galv", (9.0, 5.02, .42), (9.0, 5.02, .98), .3, seg=14, bev=.04)
box("Dark", (1.5, .5, .5), (8.2, 5.02, .85), bev=.05); box("Dark", (.3, .95, 1.5), (7.75, 5.05, .95), bev=.04)
cyl("Steel", (9.0, 4.6, .8), (9.0, 5.44, .8), .11, seg=10)

# THE MISSILE -----------------------------------------------------------------------------------
TIP = 3.7
def skin(name, rows, seg=48, pick=None):  # rows: (under the tip, radius, material of what comes next)
    start(name); lathe([r[2] for r in rows[:-1]][::-1], [(r, TIP - d) for d, r, _ in rows][::-1], seg, pick=pick)
R, L = 2.6, 7.4; rho = (R * R + L * L) / (2 * R); og = lambda d: math.sqrt(rho * rho - (L - d) ** 2) + R - rho
nose = [(0, 0, "Black"), (.05, .17, "Black"), (.16, .27, "Black")] + [(d, og(d), "Black" if d < 1.0 else "Shroud") for d in (.55, 1.0, 1.6, 2.3, 3.1, 4.0, 5.0, 6.1)] + \
       [(7.36, 2.6, "Steel"), (7.38, 2.66, "Steel"), (7.62, 2.66, "Steel"), (7.64, 2.6, "Red"), (8.0, 2.6, "Shell"), (10.6, 2.6, "Steel"), (10.62, 2.67, "Steel"), (10.9, 2.67, "Steel"), (10.92, 2.6, "Black"), (12.7, 3.0, "Steel"), (12.72, 3.06, "Steel"), (13.0, 3.06, "Steel"), (13.02, 3.0, "Shell"), (15.2, 3.0, "Shell")]
skin("SiloMissile_Nose", nose)
quarter = lambda k, i, m: "Black" if m == "Roll" and (i // 12) % 2 == 0 else "Shell" if m == "Roll" else m
skin("SiloMissile_Body", [(15.2, 3.0, "Shell"), (17.8, 3.0, "Roll"), (20.6, 3.0, "Shell"), (22.4, 3.0, "Steel"), (22.42, 3.06, "Steel"), (22.7, 3.06, "Steel"), (22.72, 3.0, "Black"), (24.0, 3.0, "Steel"), (24.02, 3.06, "Steel"), (24.3, 3.06, "Steel"), (24.32, 3.0, "Shell"),
     (27.4, 3.0, "Red"), (27.8, 3.0, "Shell"), (31.6, 3.0, "Steel"), (31.62, 3.08, "Steel"), (31.9, 3.08, "Dark"), (33.0, 3.12, "Dark"), (33.0, 2.86, "Soot"), (32.5, 2.8, "Soot"), (32.5, .9, "Soot")], pick=quarter)
bell = [(32.3, .85), (32.7, .78), (33.1, 1.0), (33.7, 1.42), (34.3, 1.76), (35.0, 2.04)]
lathe(["Soot"] * 5 + ["Steel"] + ["Black"] * 5, [(r, TIP - d) for d, r in [*bell, *[(d, r - .09) for d, r in bell[::-1]]]][::-1], 32)
for d in (33.4, 34.0, 34.6): r = 1.24 + (d - 33.4) * .52; lathe("Steel", [(r, TIP - d - .06), (r + .08, TIP - d - .05), (r + .08, TIP - d + .05), (r - .02, TIP - d + .06)], 32)
for i in range(4):                       # what steers the bell
    a = math.radians(45 + 90 * i); q = lambda r, d: (r * sin(a), TIP - d, -r * cos(a)); cyl("Chrome", q(2.4, 32.6), q(1.52, 34.0), .09, seg=8); cyl("Dark", q(2.5, 32.45), q(2.05, 33.15), .17, seg=10)
def raceway(name, deg, r, d0, d1, clamps):
    start(name)
    with on_round(r, deg):
        extrude("Shell", [(-.36, .06), (-.26, -.24), (.26, -.24), (.36, .06)], d1 - d0, (0, TIP - (d0 + d1) / 2, 0), (90, 0, 0), bev=0)
        for d, k in ((d0, 1), (d1, -1)): extrude("Shell", [(.06 * k * 1, 0), (-.0, 0), (-.0, 0)] if False else [(.06, 0), (-.24, 0), (.06, .6 * k)] if k > 0 else [(.06, 0), (.06, .6 * k), (-.24, 0)], .52, (0, TIP - d, 0), (0, 90, 0))
        with high():
            for d in clamps: box("Steel", (.86, .16, .5), (0, TIP - d, -.02)); [bolt((s * .4, TIP - d, -.06), (0, 0, -1), .05, .05) for s in (-1, 1)]
for deg in (62, 242):
    raceway("SiloMissile_Nose", deg, 2.6, 8.2, 10.4, (8.6, 9.9)); raceway("SiloMissile_Nose", deg, 3.0, 13.3, 15.2, (14.1,)); raceway("SiloMissile_Body", deg, 3.0, 15.2, 31.3, (16, 18.4, 20.8, 23.4, 25.6, 28.2, 30.4))
start("SiloMissile_Nose")
def panel(r, deg, d, w, h, m, n=(4, 2), lift=.028, hinge=False):
    """A cover let into the skin, with its screws: a curved plate a hair proud of it."""
    half = math.degrees(w / 2 / r); y = TIP - d
    with high():
        e = .035; lathe("Dark", [(r + .006, y - h / 2 - e), (r + .012, y - h / 2 - e), (r + .012, y + h / 2 + e), (r + .006, y + h / 2 + e)], 8, deg - half - .8, deg + half + .8, closed=True)
        lathe(m, [(r - .02, y - h / 2), (r + lift, y - h / 2), (r + lift, y + h / 2), (r - .02, y + h / 2)], 8, deg - half, deg + half, closed=True)
        for i in range(n[0]):
            for q in (-1, 1):
                a = deg + half * .86 * (2 * i / (n[0] - 1) - 1)
                with on_round(r + lift, a, y + q * h * .40): cyl("Steel", (0, 0, .02), (0, 0, -.02), .045, seg=10)
        for i in range(n[1]):
            for q in (-1, 1):
                with on_round(r + lift, deg + q * half * .88, y + h * .4 * (2 * (i + 1) / (n[1] + 1) - 1)): cyl("Steel", (0, 0, .02), (0, 0, -.02), .045, seg=10)
for deg in (0, 118, 180, 300): panel(2.6, deg, 9.7, 1.5, 1.0, "Shell")
for deg in (330, 210): panel(2.6, deg, 9.3, .7, 1.5, "Shell", (2, 3))
with high():
    for i in range(36):                  # the bolts of the shroud's ring and of the joints
        for d, r in ((7.5, 2.66), (10.76, 2.67)):
            with on_round(r, i * 10, TIP - d): cyl("Dark", (0, 0, .03), (0, 0, -.035), .06, seg=8)
        with on_round(3.06, i * 10, TIP - 12.86): cyl("Dark", (0, 0, .03), (0, 0, -.035), .065, seg=8)
    for a in (0, 90, 180, 270):          # the shroud is in quarters: a strap over each joint
        for d0, d1 in zip([.9 + k * .32 for k in range(20)], [.9 + k * .32 for k in range(1, 21)]):
            t = math.radians(a + 45); p = lambda d: Vector((sin(t) * (og(d) + .006), TIP - d, -cos(t) * (og(d) + .006)))
            u, w = p(d0), p(d1); mid = (u + w) / 2; y = (u - w).normalized(); out = Vector((sin(t), 0, -cos(t))); z = (out - y * out.dot(y)).normalized(); x = y.cross(z)
            with at(m=Matrix.Translation(mid) @ Matrix((x, y, z)).transposed().to_4x4()):
                box("Shroud", (.2, (u - w).length * 1.04, .05), (0, 0, 0))
                if int(d0 * 100) % 64 < 33: cyl("Steel", (0, 0, .02), (0, 0, .05), .035, seg=8)
    for i in range(12):                  # slots in the black skirt
        with on_round(2.80, i * 30 + 15, TIP - 11.8): box("Rubber", (.5, .7, .04), (0, 0, 0), (12.5, 0, 0)); box("Steel", (.62, .06, .1), (0, .39, 0), (12.5, 0, 0))
start("SiloMissile_Body")
with high():                             # the case is wound in lengths: a weld round it, and two rows of rivets
    for d in (16.6, 21.6, 25.0, 26.9, 28.3, 31.0):
        lathe("Shell", [(2.99, TIP - d - .07), (3.022, TIP - d - .05), (3.022, TIP - d + .05), (2.99, TIP - d + .07)], 48)
    for i in range(60):
        for d in (15.4, 22.2, 24.5): 
            with on_round(3.0, i * 6, TIP - d): cyl("Steel", (0, 0, .02), (0, 0, -.022), .035, seg=8)
for deg in (0, 180): panel(3.0, deg, 25.6, 1.8, 1.3, "Shell"); panel(3.0, deg + 105, 29.6, 1.1, 1.8, "Shell", (3, 3))
with high():
    for i in range(36):
        for d, r in ((22.56, 3.06), (24.16, 3.06), (31.76, 3.08)):
            with on_round(r, i * 10, TIP - d): cyl("Dark", (0, 0, .03), (0, 0, -.035), .065, seg=8)
    for i in range(16):
        with on_round(3.0, i * 22.5 + 8, TIP - 23.35): box("Rubber", (.6, .55, .03), (0, 0, 0))

# AROUND IT ------------------------------------------------------------------------------------
start("SiloVent_Body")              # origin: under its middle
box("Concrete", (3.4, .5, 3.4), (0, .22, 0), bev=.08); box("Olive", (3.0, 1.35, 3.0), (0, 1.12, 0), bev=.06)
for i in range(4):
    with at(rot=(0, 90 * i, 0)):
        box("Dark", (2.35, .95, .06), (0, 1.13, -1.49), bev=0)
        for k in range(5): box("Olive", (2.3, .05, .26), (0, .76 + k * .185, -1.56), (-38, 0, 0), bev=0)
        for x in (-1.24, 1.24): box("Olive", (.12, 1.1, .14), (x, 1.13, -1.52), bev=.02)
        with high(): [bolt((x, y, -1.59), (0, 0, -1), .045, .04) for x in (-1.24, 1.24) for y in (.7, 1.13, 1.56)]
lathe(["Galv"] * 9, [(1.25, 1.78), (1.22, 1.92), (.98, 1.96), (.98, 2.5), (1.5, 2.44), (1.56, 2.52), (1.5, 2.72), (1.1, 2.98), (.5, 3.12), (0, 3.15)], 18)
for i in range(6):
    with on_round(1.24, i * 60 + 30, 2.2): box("Galv", (.08, .62, .5), (0, 0, .05), bev=0)
start("SiloCabinet_Body")           # 2.6 wide, 4 high, its doors to the base
box("Concrete", (3.0, .36, 1.9), (0, .15, 0), bev=.06); box("Olive", (2.6, 3.45, 1.35), (0, 2.03, .05), bev=.07); box("Olive", (2.9, .14, 1.75), (0, 3.84, -.02), (3, 0, 0), bev=.04)
for s in (-1, 1):
    box("Olive", (1.2, 3.0, .09), (s * .625, 2.05, -.66), bev=.03); box("Dark", (.1, .5, .12), (s * .16, 2.1, -.74), bev=.03); box("Steel", (.07, .7, .09), (s * .16, 1.95, -.8), bev=.02)
    for y in (.95, 2.05, 3.15): cyl("Galv", (s * 1.25, y - .16, -.68), (s * 1.25, y + .16, -.68), .06, seg=8)
    with high():
        for k in range(6): box("Dark", (.75, .035, .03), (s * .68, 3.1 + k * .07 - .1, -.71)); box("Dark", (.75, .035, .03), (s * .68, .95 + k * .07 - .1, -.71))
with high(): box("Yellow", (.55, .5, .03), (-.68, 2.45, -.71)); box("White", (.6, .3, .03), (.68, 2.5, -.71))
for k, x in enumerate((-.7, -.3, .1)): pipe("Galv", [(x, 1.2, .72), (x, 1.15, .95), (x, .4, .98), (x, .2, .98)], .1, 7)
cyl("Dark", (.8, 3.85, .1), (.8, 4.35, .1), .05, seg=6)
start("SiloBeacon_Body")            # the lamp is at 8.05, as before
box("Concrete", (1.5, .3, 1.5), (0, .12, 0), bev=.05); box("Galv", (1.0, .08, 1.0), (0, .3, 0), bev=0)
for x in (-.36, .36):
    for z in (-.36, .36): bolt((x, .34, z), (0, 1, 0), .06)
cyl("Galv", (0, .3, 0), (0, 7.1, 0), .24, .19, 12)
for i in range(4):
    with at(rot=(0, 90 * i + 45, 0)): extrude("Galv", [(.2, .3), (.62, .3), (.2, 1.0)], .06)
lathe(["Dark"] * 5, [(.24, 6.95), (.55, 7.1), (.66, 7.16), (.66, 7.42), (.56, 7.5), (0, 7.5)], 18)
lathe(["Dark"] * 4, [(.5, 8.56), (.62, 8.58), (.62, 8.68), (.3, 8.82), (0, 8.84)], 18)
for i in range(6): pipe("Dark", [(.62 * cos(i * TAU / 6), y, .62 * sin(i * TAU / 6)) for y in (7.4, 8.62)], .028, 5)
box("Olive", (.62, .9, .4), (0, 3.6, -.38), bev=.04); pipe("Rubber", [(0, 4.0, -.38), (0, 4.4, -.4), (0, 4.9, -.27), (0, 6.95, -.25)], .05, 6)
start("SiloBeacon_Glow"); lathe("Glow", [(.42, 7.5), (.44, 7.6), (.43, 8.2), (.34, 8.46), (.2, 8.56), (0, 8.57)], 18)
start("SiloFence_Body")             # 9 long, its post at the -X end
box("Concrete", (.8, .3, .8), (-4.5, .1, 0), bev=.05, top=(.8, .8)); extrude("Galv", [(-.17, -.17), (.17, -.17), (.17, -.11), (.05, -.09), (.05, .09), (.17, .11), (.17, .17), (-.17, .17), (-.17, .11), (-.05, .09), (-.05, -.09), (-.17, -.11)], 3.7, (-4.5, 1.95, 0), (90, 0, 0))
box("Dark", (.42, .07, .42), (-4.5, 3.83, 0), bev=.02)
for y, r in ((3.6, .075), (.5, .06)): cyl("Galv", (-4.4, y, 0), (4.5, y, 0), r, seg=8)
for i in range(20): box("Galv", (.045, 3.1, .045), (-4.12 + i * .447, 2.05, 0), bev=0)
for y in (1.1, 1.72, 2.34, 2.96): box("Galv", (8.8, .04, .04), (.05, y, .035), bev=0)
for y in (.5, 3.6): box("Dark", (.42, .2, .26), (-4.3, y, 0), bev=.03)
start("SiloPost_Body")              # the gate's bollard, 0.9 square and 5.2 high
box("Concrete", (1.5, .3, 1.5), (0, .1, 0), bev=.06); lathe(["Yellow", "Black", "Yellow", "Black", "Yellow", "Dark", "Dark", "Dark"], [(.45, .2), (.45, 1.9), (.45, 2.6), (.45, 3.3), (.45, 4.0), (.45, 4.9), (.52, 4.92), (.52, 5.08), (0, 5.24)], 18)
for y in (1.0, 3.2): box("Dark", (.3, .3, .5), (0, y, .52), bev=.03)
start("SiloGate_Body")              # one wing, 6.6 along +X from its hinge, alike on both sides
pipe("Galv", [(.1, .5, 0), (6.6, .5, 0), (6.6, 3.7, 0), (.1, 3.7, 0), (.1, .45, 0)], .09, 8); cyl("Galv", (.1, .5, 0), (6.6, 3.7, 0), .055, seg=7)
for i in range(13): box("Galv", (.045, 3.1, .045), (.55 + i * .47, 2.1, 0), bev=0)
box("Red", (2.2, .95, .08), (3.4, 2.5, -.09), bev=.02); box("Red", (2.2, .95, .08), (3.4, 2.5, .09), bev=.02); cyl("Rubber", (6.2, .3, -.09), (6.2, .3, .09), .28, seg=14)
start("SiloBoard_Body")             # the count: the glass is 15 by 5.6, its foot at 7
for s in (-1, 1):
    x = s * 7.0
    extrude("Galv", [(-.3, -.3), (.3, -.3), (.3, -.2), (.08, -.16), (.08, .16), (.3, .2), (.3, .3), (-.3, .3), (-.3, .2), (-.08, .16), (-.08, -.16), (-.3, -.2)], 12.2, (x, 6.2, .5), (90, 0, 0)); box("Concrete", (1.7, .5, 1.7), (x, .2, .5), bev=.08); box("Galv", (1.1, .1, 1.1), (x, .48, .5), bev=0)
    for bx in (-.42, .42):
        for bz in (.08, .92): bolt((x + bx, .53, bz), (0, 1, 0), .07)
box("Olive", (15.9, 6.5, .7), (0, 9.8, .5), bev=.1)
for y, h in ((12.82, .45), (6.78, .45)): box("Dark", (15.9, h, .5), (0, y, -.02), bev=.06)
for s in (-1, 1): box("Dark", (.45, 6.0, .5), (s * 7.72, 9.8, -.02), bev=.06)
box("Dark", (16.1, .12, 1.7), (0, 13.12, -.45), (-7, 0, 0), bev=.03)
for s in (-1, 1): extrude("Dark", [(0, 0), (-1.2, 0), (0, -1.1)], .08, (s * 7.95, 13.02, -.1), (0, 90, 0))
for i in range(3):
    x = -5 + i * 5; box("Olive", (3.6, 3.4, .16), (x, 9.8, .9), bev=.04)
    with high():
        for k in range(9): box("Dark", (2.6, .1, .05), (x, 8.7 + k * .27, .98))
for y in (7.6, 12.0): box("Galv", (13.6, .4, .3), (0, y, .98), bev=.03)
hose("Rubber", [(6.2, 6.6, .6), (6.3, 5.4, .8), (6.75, 4.6, .95), (6.8, .5, .9)], .1)
def sign(name, w, h, foot, back):
    start(name); y = foot + h / 2
    box(back, (w, h, .1), (0, y, 0), bev=.03)
    with high():
        for s in (-1, 1): box("White", (w - .3, .09, .02), (0, y + s * (h / 2 - .19), -.06)); box("White", (.09, h - .3, .02), (s * (w / 2 - .19), y, -.06))
    for s in (-1, 1):
        x = s * (w / 2 - .7); extrude("Galv", [(-.12, -.1), (.12, -.1), (.12, .1), (-.12, .1)], foot + h - .1, (x, (foot + h - .1) / 2, .18), (90, 0, 0)); box("Concrete", (.8, .3, .8), (x, .1, .18), bev=.05)
        for q in (-.3, .3): bolt((x, y + q * h, -.05), (0, 0, -1), .06, .04)
    for q in (-.3, .3): box("Galv", (w - .5, .16, .08), (0, y + q * h, .08), bev=0)
sign("SiloSignField_Body", 8, 3.4, 3.9, "Olive"); sign("SiloSignArea_Body", 7, 2.6, 3.9, "Red")
for n in ("07", "08", "09"):         # on the collar's north face, over its curve
    start(f"SiloNumber{n}_Body"); box("Door", (4.4, 2.0, .12), (0, 2.4, -9.02), (3.5, 0, 0), bev=.04)
    for s in (-1, 1): box("Galv", (.3, 1.6, .5), (s * 1.9, 2.4, -8.8), bev=0); [bolt((s * 2.0, 2.4 + q, -9.08 - q * .06), (0, 0, -1), .07) for q in (-.8, .8)]
start("SiloSlab_Body")               # a slab of the service lane, 8 by 8
box("Old", (7.9, .16, 7.9), (0, .05, 0), bev=.05)
with high():
    for s in (-1, 1): box("Galv", (.12, .02, 7.8), (s * 3.88, .13, 0)); box("Galv", (7.8, .02, .12), (0, .13, s * 3.88))

# OBJECTS ------------------------------------------------------------------------------------------
sc = bpy.context.scene; objs, highs, info = {}, {}, {}
def make(name, p):
    me = bpy.data.meshes.new(name); p.bm.to_mesh(me); [me.materials.append(mat(m)) for m in p.mats]
    for f in me.polygons: f.use_smooth = True
    compat.auto_smooth(me, math.radians(32)); o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); return o
MAIN = {"Mouth_Body": ("Concrete", [128, 126, 120]), "Mouth_Steel": ("Metal", [112, 114, 114]), "Door": ("Metal", [84, 92, 84]), "Missile_Nose": ("Metal", [80, 86, 78]), "Missile_Body": ("Metal", [186, 187, 182]), "Slab": ("Concrete", [108, 107, 102]),
        "Post": ("Metal", [180, 138, 40]), "SignArea": ("Metal", [150, 42, 34]), "Number": ("Metal", [40, 41, 42]), "Fence": ("Metal", [128, 130, 130]), "Gate": ("Metal", [128, 130, 130]), "Beacon": ("Metal", [120, 122, 122])}
for i, (name, p) in enumerate(PIECES.items()):
    o = objs[name] = make(name, p); me = o.data; me.calc_loop_triangles(); co = [v.co for v in me.vertices]
    lo, hi = [min(c[k] for c in co) for k in range(3)], [max(c[k] for c in co) for k in range(3)]
    plain = p.mats == ["Glow"]; look = next((v for k, v in MAIN.items() if name.startswith("Silo" + k)), ("Metal", [84, 92, 78]))
    info[name] = dict(size=[round(hi[0] - lo[0], 3), round(hi[2] - lo[2], 3), round(hi[1] - lo[1], 3)], center=[round((hi[0] + lo[0]) / 2, 3), round((hi[2] + lo[2]) / 2, 3), round(-(hi[1] + lo[1]) / 2, 3)],
                      color=[58, 56, 50] if plain else look[1], material="SmoothPlastic" if plain else look[0], triangles=len(me.loop_triangles), **({"plain": True} if plain else {}))
    if name in HIGHS: highs[name] = [make(name + "_high", HIGHS[name])]
for n, i in info.items(): print(f"  {n:22} {i['triangles']:6} {i['size']}")
once = sum(i["triangles"] for i in info.values()); many = dict(SiloLamp=36, SiloDoor=6, SiloMissile=3, SiloMouth=3, SiloVent=6, SiloCabinet=3, SiloBeacon=3, SiloFence=29, SiloSlab=8, SiloPost=2, SiloGate=2)
print("TRIANGLES", once, "MESHES", len(info), "ON THE FIELD", sum(i["triangles"] * many.get(n.split("_")[0], 1) for n, i in info.items()), flush=True)

if "bake" in ARGS:
    # Each apart from the others, or they would throw dirt on each other. Nose and body stay
    # together, and the two halves of the mouth.
    spots = {}
    for n in objs: spots.setdefault({"SiloNumber07_Body": "n7"}.get(n, n.split("_")[0]), len(spots))
    where = lambda n: Vector((spots[{"SiloNumber07_Body": "n7"}.get(n, n.split("_")[0])] % 5 * 60, spots[{"SiloNumber07_Body": "n7"}.get(n, n.split("_")[0])] // 5 * 60, 0))
    for n, o in objs.items():
        for x in [o, *highs.get(n, [])]: x.location = where(n)
    sc.view_layers.update()
    def north(n, x, y, z, deg=0):    # a word that reads right for somebody north of it; deg: round the missile
        a = math.radians(deg); out = B((sin(a), 0, -cos(a))); up = Vector((0, 0, 1)); right = up.cross(out); m = Matrix((right, up, out)).transposed().to_4x4()
        m.translation = B((x, y, z)) + where(n); return m
    def ground(n, x, y, z): m = Matrix(((-1, 0, 0), (0, -1, 0), (0, 0, 1))).to_4x4(); m.translation = B((x, y, z)) + where(n); return m
    pale, dark = (.62, .62, .57), (.03, .03, .03); nose_, body_ = "SiloMissile_Nose", "SiloMissile_Body"
    def wrap(text, deg, d, tall, tint, r=2.6): a = math.radians(deg); return (text, north(nose_, sin(a) * r, TIP - d, -cos(a) * r, deg), tall, tint, .5)
    words = [wrap("CAUTION", 0, 8.7, .42, dark), wrap("CAUTION", 180, 8.7, .42, dark), wrap("DO NOT LIFT HERE", 270, 8.5, .22, (.36, .03, .02)), wrap("M-4", 112, 8.7, .42, dark),
             wrap("LIFT POINT", 20, 6.75, .26, pale, 2.58), wrap("LIFT POINT", 200, 6.75, .26, pale, 2.58), wrap("RE-ENTRY VEHICLE", 345, 6.0, .22, pale, 2.5), wrap("STAGE 3", 40, 9.0, .34, dark), wrap("STAGE 2", 0, 14.2, .5, dark, 3), wrap("STAGE 2", 180, 14.2, .5, dark, 3),
             wrap("STAGE 1", 0, 28.6, .7, dark, 3), wrap("STAGE 1", 180, 28.6, .7, dark, 3), wrap("M-4", 135, 19.2, 1.1, dark, 3), wrap("M-4", 315, 19.2, 1.1, dark, 3), wrap("NO STEP", 316, 26.2, .3, (.36, .03, .02), 3),
             ("MISSILE FIELD", north("SiloSignField_Body", 0, 6.25, -.05), .95, pale, .3), ("SILOS 07  08  09", north("SiloSignField_Body", 0, 4.95, -.05), .7, pale, .3),
             ("RESTRICTED", north("SiloSignArea_Body", 0, 5.68, -.05), .85, pale, .3), ("AREA", north("SiloSignArea_Body", 0, 4.62, -.05), .75, pale, .3),
             ("07", north("SiloNumber07_Body", 0, 2.4, -9.05), 1.45, pale, .4), ("08", north("SiloNumber08_Body", 0, 2.4, -9.05), 1.45, pale, .4), ("09", north("SiloNumber09_Body", 0, 2.4, -9.05), 1.45, pale, .4),
             ("KEEP CLEAR", ground("SiloDoor_Body", 0, 5.9, 5.55), .62, (.45, .29, .05), .2), ("STOP", north("SiloGate_Body", 3.4, 2.5, -.13), .62, pale, .1), ("STOP", north("SiloGate_Body", 3.4, 2.5, .13, 180), .62, pale, .1),
             ("DANGER", north("SiloCabinet_Body", -.68, 2.45, -.72), .17, dark, .1), ("LCC 07-09", north("SiloCabinet_Body", .68, 2.5, -.72), .12, dark, .1), ("STATUS", north("SiloBoard_Body", 0, 12.84, -.27), .3, pale, .2)]
    c = where("SiloMouth_Body")
    def joints(g, p, nrm, _):        # the saw cuts in the apron, and the seams between two boards on the collar
        x, y, z = g.xyz(p); dx, dy = g.m("SUBTRACT", x, c.x), g.m("SUBTRACT", y, c.y); r = g.m("SQRT", g.m("ADD", g.m("MULTIPLY", dx, dx), g.m("MULTIPLY", dy, dy))); a = g.m("ARCTAN2", dy, dx)
        cut = lambda n, wide, o=0.: g.ramp(g.m("MULTIPLY", g.m("PINGPONG", g.m("ADD", a, 9. + o), math.pi / n), r), wide, wide * .4)
        flat = g.m("MULTIPLY", cut(6, .06, .26), g.m("MULTIPLY", g.m("GREATER_THAN", r, 11.1), g.m("LESS_THAN", r, 13.6)))
        up = g.m("MULTIPLY", g.m("MAXIMUM", cut(12, .035), g.ramp(g.m("ABSOLUTE", g.m("SUBTRACT", z, 2.5)), .03, .01)), g.m("MULTIPLY", g.m("GREATER_THAN", z, 1.35), g.m("MULTIPLY", g.m("LESS_THAN", z, 3.6), g.m("LESS_THAN", r, 9.0))))
        up = g.m("MULTIPLY", up, g.m("GREATER_THAN", r, 8.75)); return g.m("MULTIPLY", g.m("MAXIMUM", flat, up), .8)
    def scorch(g, p, nrm, _):        # old soot over the mouth's lip
        x, y, z = g.xyz(p); dx, dy = g.m("SUBTRACT", x, c.x), g.m("SUBTRACT", y, c.y); r = g.m("SQRT", g.m("ADD", g.m("MULTIPLY", dx, dx), g.m("MULTIPLY", dy, dy)))
        return g.m("MULTIPLY", g.m("MULTIPLY", g.ramp(r, 9.4, 6.8), g.ramp(z, 3.4, 4.1)), g.ramp(g.noise(p, .9), .35, .7, .1, .55))
    ARMS = ("SiloMissile", "SiloDoor", "SiloNumber")     # what is looked at closest has a sheet to itself
    second = {n for n in objs if n.startswith(ARMS)}; near = lambda w, ns: any((w[1].translation - where(n)).length < 45 and abs((w[1].translation - where(n)).x) < 30 for n in ns)
    big = {"SiloMissile_Nose": 1.35, "SiloCabinet_Body": 1.3, "SiloSignField_Body": 1.3, "SiloSignArea_Body": 1.2, "SiloNumber07_Body": 1.2, "SiloNumber08_Body": 1.2, "SiloNumber09_Body": 1.2, "SiloSlab_Body": .8, "SiloBoard_Body": .75, "SiloBeacon_Body": 1.1}
    for sheet, ns in (("Silo", [n for n in objs if n not in second]), ("SiloMissile", [n for n in objs if n in second])):
        bake.atlas([objs[n] for n in ns], LOOK, HERE, sheet, SIZE, highs={n: h for n, h in highs.items() if n in ns}, reach=.14, decals=[w for w in words if near(w, ns)],
                   marks=[(joints, (.05, .047, .042)), (scorch, (.03, .028, .026))] if sheet == "Silo" else [], samples=int(opt("bspp", 16)), weight=big)
        import numpy
        for side, steps in (("Roughness", 32), ("Metalness", 16)):    # fine noise nobody sees, and a third of the file
            im = bpy.data.images[f"{sheet}_{side}"]; px = numpy.empty(len(im.pixels), "f"); im.pixels.foreach_get(px)
            im.pixels.foreach_set(numpy.round(px * steps) / steps); im.update(); im.save()
        for n in ns:
            if not info[n].get("plain"): info[n]["atlas"] = sheet
    for o in [*objs.values(), *[h for hs in highs.values() for h in hs]]: o.location = (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs.values(): o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "silo.glb"), export_format="GLB", use_selection=True, export_yup=True)
    props = {}
    for n, i in info.items(): q = props.setdefault(n.split("_")[0], dict(file="silo.glb", triangles=0, meshes={})); q["meshes"][n] = i; q["triangles"] += i["triangles"]
    json.dump(dict(convention="As assets/tower/parts.json. Studs, Roblox axes; a mesh goes at propCFrame * CFrame.new(center). The origin of Mouth, Door, Missile and the numbers is the middle of the silo on the ground, doors shut, missile down. The door is the south leaf: turn it half round for the north one.",
                   atlas="Silo", atlases=["Silo", "SiloMissile"], totalTriangles=once, props=props), open(os.path.join(HERE, "parts.json"), "w"), indent=1)
if "glb" in ARGS:                    # pictures of what the last bake wrote
    bpy.ops.object.select_all(action="DESELECT"); bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "silo.glb"))
    for o in list(bpy.context.selected_objects):
        n = o.name.split(".")[0]; o.data.transform(o.matrix_world); objs[n].data = o.data; bpy.data.objects.remove(o)
        if info[n].get("plain"): objs[n].data.materials[0] = mat("Glow")
    ARGS.append("bake")
if "norender" in ARGS: sys.exit()

# PICTURES: two silos open, one shut, as SiloField.luau puts them ------------------------------------
for hs in highs.values():
    for h in hs: h.hide_render = "bake" in ARGS
if "Glow" in MATS:
    b = next(n for n in MATS["Glow"].node_tree.nodes if n.type == "BSDF_PRINCIPLED"); compat.plug(b, "Emission").default_value = (1, .5, .16, 1); b.inputs["Emission Strength"].default_value = 9
RED = MATS["Glow"].copy(); b = next(n for n in RED.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); compat.plug(b, "Emission").default_value = (1, .04, .02, 1)
stage = bpy.data.collections.new("stage"); sc.collection.children.link(stage)
def stand(prop, x, z, y=0, turn=0, by=1.):
    for n, o in objs.items():
        if n.split("_")[0] == prop:
            for src in [o] + ([] if "bake" in ARGS else highs.get(n, [])):
                c = bpy.data.objects.new(n, src.data); stage.objects.link(c); c.location = B((x, y, z)); c.rotation_euler.z = math.radians(turn); c.scale.x = by
                if n == "SiloBeacon_Glow": c.material_slots[0].link = "OBJECT"; c.material_slots[0].material = RED
for o in objs.values(): o.hide_render = True
for h in [h for hs in highs.values() for h in hs]: h.hide_render = True
def silo(x, name, isOpen, away=0):
    s, up = (8.4, 11) if isOpen else (0, 0)
    stand("SiloMouth", x, 0); stand("SiloDoor", x, s); stand("SiloDoor", x, -s, 0, 180); stand("SiloMissile", x, 0, up + away); stand("SiloNumber" + name, x, 0)
    stand("SiloVent", x - 11.6, 11.4); stand("SiloVent", x + 11.6, 11.4); stand("SiloBeacon", x + 11, -10.4); stand("SiloCabinet", x - 11.6, -10.9)
    for i in range(12): stand("SiloLamp", x + 12.4 * sin(i * TAU / 12), -12.4 * cos(i * TAU / 12), .22)
silo(36, "07", True); silo(69, "08", True); silo(102, "09", False)
def run(x0, z0, x1, z1):
    long = math.hypot(x1 - x0, z1 - z0); n = max(1, round(long / 9)); t = -math.degrees(math.atan2(z1 - z0, x1 - x0))
    for i in range(n): f = (i + .5) / n; stand("SiloFence", x0 + (x1 - x0) * f, z0 + (z1 - z0) * f, 0, t, long / n / 9)
W, E, N, S = 19, 117, -22, 21
run(W, N, 45.5, N); run(59.5, N, E, N); run(E, N, E, S); run(E, S, W, S); run(W, S, W, N)
stand("SiloPost", 45.5, N); stand("SiloPost", 59.5, N); stand("SiloGate", 45.2, N + .6, 0, 180); stand("SiloGate", 59.8, N + .6); stand("SiloBoard", 75.5, N + 1.2); stand("SiloSignField", 40, N - .4); stand("SiloSignArea", 107, N - .4)
for x in (52.5, 85.5):
    for k in range(5 if x < 60 else 4): stand("SiloSlab", x, N + 4 + k * 8 + (0 if x < 60 else 8))
def quick(name, col, rough): m = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; return m
def flat(m, x0, x1, z0, z1, y):
    bpy.ops.mesh.primitive_plane_add(size=1); o = bpy.context.object; o.scale = (x1 - x0, z1 - z0, 1); o.location = B(((x0 + x1) / 2, y, (z0 + z1) / 2)); o.data.materials.append(m)
gravel = quick("gravel", (.16, .145, .12), .95); nt = gravel.node_tree; no = nt.nodes.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 900; bu = nt.nodes.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = .5; nt.links.new(no.outputs[0], bu.inputs["Height"]); nt.links.new(bu.outputs[0], next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED").inputs["Normal"])
flat(quick("grass", (.035, .045, .025), 1), -500, 600, -400, 700, -.02); flat(gravel, W, E, N, S, .01); flat(quick("road", (.045, .046, .05), .85), -80, 200, -47, -25, 0); flat(quick("glass", (.004, .004, .005), .25), 0, .01, 0, .01, -5)
for x in (36, 69, 102): bpy.ops.mesh.primitive_circle_add(vertices=48, radius=6.7, fill_type="NGON"); o = bpy.context.object; o.location = B((x, .12, 0)); o.data.materials.append(quick("hole", (.004, .004, .005), .6))
bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.scale = (15, .16, 5.6); o.location = B((75.5, 9.8, N + 1.2)); o.data.materials.append(quick("screen", (.004, .004, .005), .25))
sc.render.engine = "CYCLES"; bake._gpu(sc); sc.cycles.samples = SPP; sc.cycles.use_denoising = True
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.16, .22, .34, 1); bg.inputs[1].default_value = .55; compat.filmic(sc, .9)
def lamp(kind, pos, to, e, size, col, spot=0):
    l = bpy.data.lights.new("l", kind); l.energy, l.color = e, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); o.location = B(pos)
    if kind == "AREA": l.size = size
    else: l.shadow_soft_size = size
    if spot: l.spot_size = math.radians(spot); l.spot_blend = .6
    o.rotation_euler = (B(to) - B(pos)).to_track_quat("-Z", "Y").to_euler(); return o
lamp("SUN", (-60, 60, -50), (60, 0, 0), .9, .05, (.70, .80, 1))
for x in (52.5, 85.5): lamp("SPOT", (x, 25, 18), (x, 0, -3), 26000, .8, (.80, .89, 1), 130)
for x in (36, 69): lamp("POINT", (x, 1.2, 0), (x, 5, 0), 900, .8, (1, .62, .3)); lamp("POINT", (x + 11, 8.2, -11.4), (x, 5, 0), 160, .3, (1, .1, .05))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.clip_end = 2000
def shot(name, pos, to, lens, ratio=.62):
    if ONLY and name not in ONLY.split(","): return
    cam.lens = lens; co.location = B(pos); co.rotation_euler = (B(to) - B(pos)).to_track_quat("-Z", "Y").to_euler()
    sc.render.resolution_x, sc.render.resolution_y = WIDE, int(WIDE * ratio); sc.render.filepath = os.path.join(HERE, "renders", name + ".png"); bpy.ops.render.render(write_still=True)
shot("near", (18, 9.5, -27), (37, 6.6, 0), 32); shot("door", (47, 13, -15), (36, 5.6, -1), 34); shot("far", (60, 26, -62), (64, 3, 0), 34); shot("shut", (118, 12, -26), (100, 4, 0), 30)
shot("gate", (52.5, 7, -50), (60, 5.5, -10), 32); shot("number", (30, 5, -24), (36, 3, -9), 50); shot("top", (69, 34, -26), (69, 3, 0), 40)
shot("mouth", (26.5, 15, 3), (36.5, 3.5, .5), 28)
if not ONLY or "missile" in ONLY:
    stand("SiloMissile", 0, -60, 40); lamp("SPOT", (-30, 40, -110), (0, 22, -60), 60000, 3, (1, .92, .8), 60); lamp("SPOT", (40, 10, -90), (0, 25, -60), 24000, 3, (.6, .75, 1), 60)
    shot("missile", (-14, 24, -112), (0, 25.5, -60), 44, 1.5)
