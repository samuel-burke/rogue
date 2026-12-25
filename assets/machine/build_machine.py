"""Builds EON's walking machine: rigid pieces for the skeleton in src/client/Scenes/Figures.luau.

Run: tools/blender.sh -b -P build_machine.py -- <outdir> [norender | quick] [spp=48] [size=2048] [views=walk,ally]

The surface is baked (assets/kit/bake.py), one atlas "Machine" for all of it. The paint of
Armor and Frame is clear in it: MeshPart.Color is the paint, so src/client/Scenes/Figures.luau
makes one olive and the next one white, and the scratches, the rust and the dirt stay on both.
quick: no bake and no files, to look at the shapes.

Everything is written in Roblox axes, in studs, from the joint that a piece hangs on
(+X its right, +Y up, front -Z). One mesh for each bone and material.
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector, Euler
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "kit")); import bake
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__))
SPP = next((int(a[4:]) for a in ARGS if a.startswith("spp=")), 48)
SIZE = next((int(a[5:]) for a in ARGS if a.startswith("size=")), 2048)
VIEWS = next((a[6:].split(",") for a in ARGS if a.startswith("views=")), None)
bpy.ops.wm.read_factory_settings(use_empty=True)

B = lambda v: Vector((v[0], -v[2], v[1]))          # Roblox to Blender
FRAME = [("LowerTorso", None, (0, 0, 0)), ("UpperTorso", "LowerTorso", (0, .4, 0)), ("Head", "UpperTorso", (0, 2.5, -.9)), ("Ally", "UpperTorso", (0, 2.5, -.9)), ("Turret", "UpperTorso", (1.0, 3.02, .28))]
for s, n in ((-1, "Left"), (1, "Right")):
    FRAME += [(n+"UpperArm", "UpperTorso", (1.95*s, 2.2, 0)), (n+"LowerArm", n+"UpperArm", (0, -2, 0)),
              (n+"UpperLeg", "LowerTorso", (.75*s, -.2, 0)), (n+"LowerLeg", n+"UpperLeg", (0, -2.2, 0)), (n+"Foot", n+"LowerLeg", (0, -2.2, 0))]
GEO = {}
def bucket(bone, mat): return GEO.setdefault((bone, mat), bmesh.new())

def put(bone, mat, bm, at, rot, mirror):
    r = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
    for v in bm.verts:
        p = r @ v.co + Vector(at)
        v.co = B((p[0]*mirror, p[1], p[2]))
    if mirror > 0: pass
    me = bpy.data.meshes.new("t"); bm.normal_update(); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bucket(bone, mat).from_mesh(me); bpy.data.meshes.remove(me); bm.free()

def each(bone):
    """'*UpperArm' is made for both sides, the left one mirrored."""
    return [(bone, 1)] if bone[0] != "*" else [("Right"+bone[1:], 1), ("Left"+bone[1:], -1)]

def box(bone, mat, size, at, rot=(0, 0, 0), bev=.06, top=(1, 1), low=(1, 1), push=0, both=False):
    """top, low: the ends made narrower in x and z. push: the top moved in z. both: a second one across."""
    for name, m in each(bone):
        for side in ((m, -m) if both else (m,)):
            bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
            for v in bm.verts:
                up = v.co.y > 0; t = top if up else low
                v.co = Vector((v.co.x*size[0]*t[0], v.co.y*size[1], v.co.z*size[2]*t[1] + (push if up else 0)))
            if bev: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
            put(name, mat, bm, at, rot, side)

def rod(bone, mat, a, b, r, r2=None, seg=12, both=False, bev=0):
    a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
    for name, m in each(bone):
        for side in ((m, -m) if both else (m,)):
            bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
            if bev: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).z) < 1e-6], offset=bev, segments=1, affect="EDGES")
            for v in bm.verts: v.co = q @ v.co + (a + b)/2
            put(name, mat, bm, (0, 0, 0), (0, 0, 0), side)

def hose(bone, pts, r=.07, both=False, mat="Rubber"):
    P = [Vector(p) for p in pts]; line = []
    for i in range(len(P)-1):
        p0, p1, p2, p3 = P[max(i-1, 0)], P[i], P[i+1], P[min(i+2, len(P)-1)]
        for k in range(4):
            t = k/4; line.append(.5*((2*p1) + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3))
    line.append(P[-1])
    for a, b in zip(line, line[1:]): rod(bone, mat, a, b + (b-a)*.12, r, seg=6, both=both)

def piston(bone, a, b, r=.12, both=False):
    a, b = Vector(a), Vector(b); m = a.lerp(b, .58)
    rod(bone, "Frame", a, m, r, seg=10, both=both); rod(bone, "Steel", m, b, r*.55, seg=8, both=both)
    rod(bone, "Frame", a - Vector((r*1.3, 0, 0)), a + Vector((r*1.3, 0, 0)), r*1.15, seg=8, both=both); rod(bone, "Frame", b - Vector((r*1.3, 0, 0)), b + Vector((r*1.3, 0, 0)), r*1.05, seg=8, both=both)

def bolts(bone, spots, way, r=.055, both=False):
    for s in spots: rod(bone, "Steel", s, Vector(s) + Vector(way)*.05, r, seg=6, both=both)

# PELVIS
L = "LowerTorso"
rod(L, "Frame", (-1.0, -.2, 0), (1.0, -.2, 0), .34, bev=.05); rod(L, "Rubber", (0, .1, 0), (0, .62, 0), .5, .46)
box(L, "Armor", (1.25, .62, 1.2), (0, .08, 0), bev=.09, low=(.72, .8)); box(L, "Armor", (.62, .85, .16), (0, -.32, -.56), (-9, 0, 0), bev=.04, low=(.55, 1)); box(L, "Armor", (.7, .7, .16), (0, -.22, .58), (9, 0, 0), bev=.04, low=(.6, 1))
box(L, "Frame", (.34, .5, .9), (.78, .16, 0), both=True, bev=.05)

# TRUNK
T = "UpperTorso"
for i in range(4): rod(T, "Rubber", (0, .04 + .19*i, 0), (0, .2 + .19*i, 0), .5 - .02*i, .54 - .02*i, seg=14)
piston(T, (.52, .02, -.32), (.72, .98, -.42), .1, both=True); piston(T, (.5, .02, .34), (.7, .98, .5), .1, both=True)
box(T, "Frame", (2.3, 1.5, 1.35), (0, 1.62, .06), bev=.1, low=(.62, .74))
box(T, "Armor", (1.36, 1.26, .34), (.72, 1.9, -.76), (-9, 7, 1), bev=.07, low=(.86, .8), both=True)             # chest plates
box(T, "Armor", (.94, .56, .24), (0, 1.06, -.66), (15, 0, 0), bev=.05, low=(.66, 1)); box(T, "Frame", (.3, .95, .2), (0, 1.92, -.82), (-10, 0, 0), bev=.04)
box(T, "Armor", (2.5, .3, 1.5), (0, 2.52, .12), (-5, 0, 0), bev=.09, top=(.74, .72)); box(T, "Armor", (.3, .95, 1.05), (1.24, 1.6, .1), (0, 0, -13), bev=.06, both=True)
for i in range(4): box(T, "Frame", (.5, .055, .1), (.66, 1.52 + .1*i, -.93 - .012*i), (-13, 11, 0), bev=0, both=True)                 # vents
rod(T, "Frame", (1.12, 2.2, 0), (1.62, 2.2, 0), .5, seg=16, bev=.05, both=True); rod(T, "Steel", (1.3, 2.2, 0), (1.42, 2.2, 0), .53, seg=16, both=True)
box(T, "Armor", (1.5, 1.55, .62), (0, 1.72, 1.0), bev=.09, top=(.86, .8)); box(T, "Frame", (.42, 1.25, .5), (.94, 1.66, .92), bev=.07, both=True)   # pack
for i in range(5): box(T, "Frame", (.95, .07, .08), (0, 1.3 + .19*i, 1.33 - .03*i), (18, 0, 0), bev=0)
rod(T, "Rubber", (.98, 2.1, 1.02), (.98, 2.62, 1.12), .13, .15, seg=10, both=True)
# the turret's post, over the shoulder
rod(T, "Frame", (1.0, 2.35, .28), (1.0, 2.86, .28), .24, .19, seg=12); box(T, "Armor", (.66, .16, .7), (1.0, 2.68, .28), bev=.04)
rod(T, "Steel", (-.55, 2.4, 1.08), (-.55, 3.85, 1.2), .035, .015, seg=6); rod(T, "Frame", (-.55, 2.36, 1.08), (-.55, 2.62, 1.1), .08, seg=8)
hose(T, [(.35, 2.55, 1.0), (.5, 2.95, .7), (.5, 2.92, .1), (.3, 2.6, -.35)], .065, both=True); hose(T, [(1.0, 1.1, .95), (1.22, .75, .55), (.95, .45, .1), (.55, .35, -.1)], .07, both=True)
rod(T, "Frame", (0, 2.3, .1), (0, 2.6, -.62), .3, .26, seg=12)
bolts(T, [(.35, 2.35, -.98), (1.02, 2.33, -.86), (.42, 1.62, -.9)], (0, 0, -1), both=True)

# HEAD: a wide low box with no face. The slit lies deep in it.
def skull(H):
    rod(H, "Rubber", (0, .02, .42), (0, .08, -.02), .3, seg=12)
    box(H, "Armor", (1.56, .36, 1.22), (0, .36, -.24), (3, 0, 0), bev=.07, top=(.88, .86), push=.04); box(H, "Armor", (1.42, .22, 1.06), (0, -.14, -.2), (-4, 0, 0), bev=.06, low=(.8, .84))
    box(H, "Frame", (1.44, .32, .98), (0, .1, -.22), bev=.03); box(H, "Armor", (.18, .52, .8), (.78, .13, -.12), bev=.05, top=(1, .8), both=True); rod(H, "Steel", (.86, .15, -.06), (.93, .15, -.06), .15, seg=10, both=True)
    rod(H, "Frame", (.95, .15, -.06), (.9, .15, -.06), .08, seg=8, both=True)
skull("Head"); box("Head", "Glow", (1.2, .1, .05), (0, .115, -.725), bev=0)
rod("Head", "Frame", (.46, .5, -.42), (.46, .5, -.84), .095, seg=8); rod("Head", "Glow", (.46, .5, -.835), (.46, .5, -.857), .06, seg=8)
# Ours: a tall clear visor in place of the slit, and nothing that stares.
skull("Ally"); box("Ally", "Frame", (1.3, .56, .1), (0, .14, -.75), bev=.04); box("Ally", "Glow", (1.12, .36, .05), (0, .15, -.795), bev=.0, top=(.94, 1), low=(.94, 1))

# TURRET: turns on its post on the right shoulder. It fires from (0, .22, -1.42), and the lamp is what it aims by.
R = "Turret"
rod(R, "Steel", (0, -.16, 0), (0, -.06, 0), .24, seg=14); box(R, "Frame", (.62, .5, .84), (0, .2, .1), bev=.05); box(R, "Armor", (.16, .56, .96), (.36, .22, .08), bev=.05, low=(1, .8), both=True); box(R, "Armor", (.6, .13, .8), (0, .5, .12), bev=.04, top=(.84, .84))
for x in (-.12, .12): rod(R, "Frame", (x, .22, -.3), (x, .22, -.95), .085, seg=10); rod(R, "Steel", (x, .22, -.9), (x, .22, -1.32), .052, seg=10); rod(R, "Frame", (x, .22, -1.24), (x, .22, -1.42), .078, seg=10)
box(R, "Frame", (.44, .24, .16), (0, .22, -.36), bev=.03); rod(R, "Frame", (0, .46, -.3), (0, .46, -.5), .09, seg=10); rod(R, "Glow", (0, .46, -.49), (0, .46, -.515), .062, seg=10)
box(R, "Frame", (.3, .34, .4), (.0, .1, .62), bev=.04); hose(R, [(.1, .1, .8), (.2, -.2, .86), (.12, -.55, .72)], .06)

# ARMS
A = "*UpperArm"
rod(A, "Frame", (-.36, 0, 0), (.3, 0, 0), .43, seg=16, bev=.05); box(A, "Armor", (1.04, .5, 1.42), (.06, .36, 0), (0, 0, -4), bev=.09, top=(.88, .84)); box(A, "Armor", (.26, .95, 1.3), (.5, -.08, 0), (0, 0, 4), bev=.07, low=(1, .84)); box(A, "Frame", (.04, .5, .5), (.65, -.06, 0), (0, 0, 4), bev=0)
rod(A, "Frame", (0, -.2, 0), (0, -1.75, 0), .23, seg=12); box(A, "Armor", (.76, 1.12, .84), (.03, -1.0, -.02), bev=.07, low=(.92, .92)); piston(A, (0, -.45, .5), (0, -1.86, .4), .1)
hose(A, [(-.2, -.1, -.35), (-.26, -.7, -.42), (-.24, -1.4, -.36), (-.2, -2.0, -.24)], .055); bolts(A, [(.41, -.62, -.24), (.41, -.62, .2), (.39, -1.36, -.02)], (1, 0, 0))
F = "*LowerArm"
rod(F, "Frame", (-.36, 0, 0), (.36, 0, 0), .3, seg=14, bev=.04); rod(F, "Steel", (.35, 0, 0), (.41, 0, 0), .16, seg=10); rod(F, "Frame", (0, -.1, 0), (0, -2.05, 0), .2, seg=12)
box(F, "Armor", (.92, 1.46, 1.0), (.02, -1.05, .02), bev=.08, top=(.94, .94), low=(.88, .86)); box(F, "Armor", (.16, 1.0, .56), (.5, -1.0, 0), bev=.05); box(F, "Frame", (.5, .06, .06), (0, -.72, -.5), bev=0); box(F, "Frame", (.5, .06, .06), (0, -.86, -.5), bev=0); box(F, "Frame", (.5, .1, .56), (0, -1.78, 0), bev=.03)
piston(F, (-.36, -.25, .42), (-.2, -1.9, .3), .085); rod(F, "Rubber", (0, -1.8, 0), (0, -2.05, 0), .19, .16, seg=10)
box(F, "Frame", (.3, .5, .62), (0, -2.26, 0), bev=.06, low=(.9, .86)); box(F, "Armor", (.12, .4, .52), (.18, -2.24, 0), bev=.03)
for z in (-.22, 0, .22):
    rod(F, "Steel", (-.1, -2.5, z), (.1, -2.5, z), .075, seg=8); box(F, "Frame", (.15, .36, .15), (-.01, -2.68, z), (0, 0, -7), bev=.03); rod(F, "Steel", (-.12, -2.86, z), (.06, -2.86, z), .062, seg=8); box(F, "Frame", (.12, .32, .13), (-.09, -3.0, z), (0, 0, -24), bev=.03, low=(.6, .7))
box(F, "Frame", (.13, .34, .15), (-.2, -2.36, -.28), (22, 0, -30), bev=.03); box(F, "Frame", (.11, .28, .12), (-.31, -2.6, -.36), (12, 0, -12), bev=.03, low=(.6, .7))

# LEGS
U = "*UpperLeg"
rod(U, "Frame", (-.34, 0, 0), (.42, 0, 0), .4, seg=16, bev=.05); rod(U, "Steel", (.41, 0, 0), (.47, 0, 0), .22, seg=12); rod(U, "Frame", (0, -.2, 0), (0, -2.1, 0), .27, seg=12)
box(U, "Armor", (1.0, 1.52, .8), (.02, -1.04, -.2), bev=.08, top=(.96, .9), low=(.9, .9)); box(U, "Armor", (.18, 1.2, .8), (.53, -1.0, .02), bev=.06); box(U, "Frame", (.52, .3, .06), (.02, -1.3, -.6), bev=.02); piston(U, (0, -.4, .42), (0, -2.0, .4), .13)
hose(U, [(-.28, -.2, .22), (-.36, -.9, .32), (-.34, -1.6, .3), (-.24, -2.2, .18)], .06); bolts(U, [(.32, -.48, -.58), (-.28, -.48, -.58), (.3, -1.62, -.56), (-.26, -1.62, -.56)], (0, 0, -1))
K = "*LowerLeg"
rod(K, "Frame", (-.4, 0, 0), (.4, 0, 0), .34, seg=16, bev=.05); rod(K, "Steel", (.39, 0, 0), (.45, 0, 0), .18, seg=10); box(K, "Armor", (.72, .66, .24), (0, .02, -.42), (-4, 0, 0), bev=.06, top=(.86, 1), low=(.9, 1))
rod(K, "Frame", (0, -.2, .04), (0, -2.15, .04), .22, seg=12); box(K, "Armor", (.88, 1.52, .66), (0, -1.12, -.16), (2, 0, 0), bev=.08, top=(.96, .94), low=(.84, .84)); box(K, "Armor", (.64, .9, .36), (0, -.82, .38), (-5, 0, 0), bev=.07, low=(.8, .7)); box(K, "Frame", (.12, .8, .05), (0, -1.1, -.505), (2, 0, 0), bev=0)
piston(K, (.24, -.7, .3), (.16, -2.05, .36), .085, both=False); piston(K, (-.24, -.7, .3), (-.16, -2.05, .36), .085, both=False)
G = "*Foot"
rod(G, "Frame", (-.34, 0, 0), (.34, 0, 0), .24, seg=14, bev=.04); box(G, "Frame", (.5, .3, .8), (0, -.12, .02), bev=.05); box(G, "Armor", (1.0, .3, 1.0), (0, -.14, -.42), (-7, 0, 0), bev=.07, top=(.7, .7), push=.08)
box(G, "Rubber", (1.1, .15, 1.0), (0, -.36, -.12), bev=.03); box(G, "Rubber", (.44, .15, .62), (.255, -.35, -.93), bev=.04, both=True); box(G, "Armor", (.42, .16, .5), (.255, -.22, -.92), (-7, 0, 0), bev=.05, top=(.8, .7), both=True); box(G, "Rubber", (.6, .15, .5), (0, -.35, .58), bev=.04)

# WHAT IS ONLY IN THE PICTURE: panels let into the plates, their screws, grilles. No triangles.
FINE, TREES = {}, {}
def side(name, mat, spots, out):
    """The side of the plate that most of these look at, as (point, normal). Most plates are
    narrower at one end, so a panel has to lean along."""
    from mathutils.bvhtree import BVHTree
    if (name, mat) not in TREES: TREES[name, mat] = BVHTree.FromBMesh(bucket(name, mat))
    found = {}
    for p in spots:
        at, normal, face, _ = TREES[name, mat].ray_cast(p + out*.13, -out, .26)
        if at and normal.dot(out) > .9: found.setdefault(face, []).append((at, normal))
    return max(found.values(), key=len)[0] if found else (spots[0], out)
def skin(bone, size, at, rot, face="-z", wide=.8, tall=.8, off=(0, 0), screws=True, slats=0, mat="Armor", high=.022, r=.026):
    """A thin panel on one face of a plate that box() made. wide, tall: its share of that face."""
    w, h, d = size; turn = {"-z": Matrix.Identity(3), "+z": Matrix.Rotation(math.pi, 3, "Y"), "+x": Matrix.Rotation(-math.pi/2, 3, "Y"), "-x": Matrix.Rotation(math.pi/2, 3, "Y"), "+y": Matrix.Rotation(math.pi/2, 3, "X")}[face]
    if face[1] == "x": w, d = d, w
    if face[1] == "y": h, d = d, h
    pw, ph = w*wide, h*tall
    def add(kind, name, m, fill):
        bm = bmesh.new(); fill(bm)
        r_ = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
        out = r_ @ turn @ Vector((0, 0, -1)); out = B((out[0]*m, out[1], out[2]))
        def spot(x, y): q = r_ @ turn @ Vector((x + off[0], y + off[1], -d/2)) + Vector(at); return B((q[0]*m, q[1], q[2]))
        point, normal = side(name, mat, [spot(pw*a, ph*b) for a in (-.35, 0, .35) for b in (-.35, 0, .35)], out)
        for v in bm.verts: p = spot(v.co.x, v.co.y); v.co = p + out*((point - p).dot(normal)/out.dot(normal) - v.co.z)
        bm.normal_update(); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); me = bpy.data.meshes.new("t"); bm.to_mesh(me); FINE.setdefault((name, mat), {}).setdefault(kind, bmesh.new()).from_mesh(me); bpy.data.meshes.remove(me); bm.free()
    def slab(bm, x, y, a, b, t):
        g = bmesh.ops.create_cube(bm, size=1)["verts"]
        for v in g: v.co = Vector((x + v.co.x*a*(1 if v.co.z > 0 else .97), y + v.co.y*b*(1 if v.co.z > 0 else .97), v.co.z*t*2))
    def panel(bm): slab(bm, 0, 0, pw, ph, high)
    def grille(bm):
        for i in range(slats): slab(bm, 0, ph*((i + .5)/slats - .5)*.8, pw*.8, ph*.42/slats, high*2)
    def heads(bm):
        for x in (-1, 1):
            for y in (-1, 1):
                g = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=r, depth=high*4)["verts"]
                for v in g: v.co += Vector((x*(pw/2 - r*2.2), y*(ph/2 - r*2.2), 0))
    for name, m in each(bone):
        add(mat, name, m, panel)
        if screws: add("Steel", name, m, heads)
        if slats: add("Frame", name, m, grille)
for s in (1, -1): skin(T, (1.36, 1.26, .34), (.72*s, 1.9, -.76), (-9, 7*s, 1*s), wide=.74, tall=.36, off=(0, .27)); skin(T, (1.36, 1.26, .34), (.72*s, 1.9, -.76), (-9, 7*s, 1*s), wide=.5, tall=.2, off=(.1*s, -.42), slats=3, screws=False)
skin(T, (.94, .56, .24), (0, 1.06, -.66), (15, 0, 0), wide=.5, tall=.55); skin(T, (2.5, .3, 1.5), (0, 2.52, .12), (-5, 0, 0), "+y", wide=.56, tall=.42)
skin(T, (1.5, 1.55, .62), (0, 1.72, 1.0), (0, 0, 0), "+z", wide=.8, tall=.24, off=(0, .56))
for h in ("Head", "Ally"): skin(h, (1.56, .36, 1.22), (0, .38, -.24), (3, 0, 0), "+y", wide=.55, tall=.55); skin(h, (.18, .52, .8), (.78, .13, -.12), (0, 0, 0), "+x", wide=.5, tall=.3, off=(.1, .13))
skin(R, (.16, .56, .96), (.36, .22, .08), (0, 0, 0), "+x", wide=.7, tall=.6); skin(R, (.16, .56, .96), (-.36, .22, .08), (0, 0, 0), "-x", wide=.7, tall=.6)
skin(A, (1.04, .5, 1.42), (.06, .36, 0), (0, 0, -4), "+y", wide=.6, tall=.6); skin(A, (.26, .95, 1.3), (.5, -.08, 0), (0, 0, 4), "+x", wide=.8, tall=.3, off=(0, -.24)); skin(A, (.76, 1.12, .84), (.03, -1.0, -.02), (0, 0, 0), wide=.66, tall=.7); skin(A, (.76, 1.12, .84), (.03, -1.0, -.02), (0, 0, 0), "+x", wide=.6, tall=.35, off=(0, -.26), slats=4)
skin(F, (.92, 1.46, 1.0), (.02, -1.05, .02), (0, 0, 0), wide=.7, tall=.42, off=(0, -.25)); skin(F, (.16, 1.0, .56), (.5, -1.0, 0), (0, 0, 0), "+x", wide=.64, tall=.74); skin(F, (.92, 1.46, 1.0), (.02, -1.05, .02), (0, 0, 0), "+z", wide=.6, tall=.6)
skin(U, (1.0, 1.52, .8), (.02, -1.04, -.2), (0, 0, 0), wide=.68, tall=.34, off=(0, .42)); skin(U, (1.0, 1.52, .8), (.02, -1.04, -.2), (0, 0, 0), wide=.6, tall=.16, off=(0, -.56), screws=False); skin(U, (.18, 1.2, .8), (.53, -1.0, .02), (0, 0, 0), "+x", wide=.7, tall=.75)
skin(K, (.72, .66, .24), (0, .02, -.42), (-4, 0, 0), wide=.6, tall=.55); skin(K, (.88, 1.52, .66), (0, -1.12, -.16), (2, 0, 0), wide=.3, tall=.7, off=(.25, 0)); skin(K, (.88, 1.52, .66), (0, -1.12, -.16), (2, 0, 0), wide=.3, tall=.7, off=(-.25, 0)); skin(K, (.64, .9, .36), (0, -.82, .38), (-5, 0, 0), "+z", wide=.7, tall=.6, slats=4)
skin(G, (1.0, .3, 1.0), (0, -.14, -.42), (-7, 0, 0), "+y", wide=.5, tall=.45, off=(0, -.04))

# MATERIALS AND OBJECTS
def material(name, col, rough, metal, wear=0, glow=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if glow: b.inputs["Emission Color" if "Emission Color" in b.inputs else "Emission"].default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow
    if wear:
        n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 3.2; n.inputs["Detail"].default_value = 9; r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position = .42; r.color_ramp.elements[1].position = .66; r.color_ramp.elements[0].color = (*[c*.55 for c in col], 1); r.color_ramp.elements[1].color = (*[min(1, c*1.35) for c in col], 1)
        nt.links.new(n.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Base Color"])
    return m
MATS = dict(Armor=material("Armor", (.115, .125, .105), .52, .35, 1), Frame=material("Frame", (.028, .030, .033), .42, .75, 1), Steel=material("Steel", (.42, .43, .44), .24, 1), Rubber=material("Rubber", (.012, .012, .013), .8, 0), Glow=material("Glow", (1, .035, .015), .4, 0, 0, 22))
JOINT = {}
for n, p, at in FRAME: JOINT[n] = (JOINT[p] if p else Vector((0, 0, 0))) + Vector(at)
root = {}; objs = []; info = {}
for (bone, mat), bm in sorted(GEO.items()):
    me = bpy.data.meshes.new(f"{bone}_{mat}"); bm.to_mesh(me); me.materials.append(MATS[mat]); o = bpy.data.objects.new(me.name, me); bpy.context.scene.collection.objects.link(o); objs.append((bone, o))
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]; me.calc_loop_triangles()
    info[me.name] = dict(bone=bone, material=mat, triangles=len(me.loop_triangles), size=[round(hi[0]-lo[0], 3), round(hi[2]-lo[2], 3), round(hi[1]-lo[1], 3)], center=[round((hi[0]+lo[0])/2, 3), round((hi[2]+lo[2])/2, 3), round(-(hi[1]+lo[1])/2, 3)])
print("TRIANGLES", sum(i["triangles"] for i in info.values()), "MESHES", len(info))
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
TINT = dict(Armor=(58, 63, 55), Frame=(34, 36, 38))                  # EON's, as tools/make_models.py has them. Ours are in Figures.luau
OURS = dict(Armor=(170, 174, 178), Frame=(62, 66, 73))
LOOK = dict(Armor=bake.paint((.5, .5, .5), wear=.95, dirt=.75, rough=.52, rust=.35, edge=.03, bump=.8), Frame=bake.paint((.5, .5, .5), wear=.7, dirt=.6, rough=.44, rust=.2, edge=.025, metal=.35), Steel=bake.steel((.40, .40, .41), rough=.28, dirt=.55, edge=.02), Rubber=bake.rubber(edge=.02))
if "quick" not in ARGS:
    # Standing, so that dirt gathers where one piece meets the next. Ours takes its head off for it.
    fine = {}
    for (bone, mat), kinds in FINE.items():
        for kind, bm in kinds.items():
            me = bpy.data.meshes.new("fine"); bm.to_mesh(me); me.materials.append(MATS[kind]); o = bpy.data.objects.new("fine", me); bpy.context.scene.collection.objects.link(o); fine.setdefault(f"{bone}_{mat}", []).append(o); objs.append((bone, o))
    for bone, o in objs: o.matrix_world = Matrix.Translation(B(JOINT[bone] + Vector((0, 7 + (5 if bone == "Ally" else 0), 0))))
    bpy.context.view_layer.update(); objs = [(b, o) for b, o in objs if not o.name.startswith("fine")]
    # Stencils: frames in Blender's axes, thrown onto whatever plate is there.
    front = lambda x, y, z: Matrix(((-1, 0, 0, x), (0, 0, 1, -z), (0, 1, 0, y + 7), (0, 0, 0, 1)))
    right = lambda x, y, z: Matrix(((0, 0, 1, x), (1, 0, 0, -z), (0, 1, 0, y + 7), (0, 0, 0, 1)))
    left = lambda x, y, z: Matrix(((0, 0, -1, x), (-1, 0, 0, -z), (0, 1, 0, y + 7), (0, 0, 0, 1)))
    back = lambda x, y, z: Matrix(((1, 0, 0, x), (0, 0, -1, -z), (0, 1, 0, y + 7), (0, 0, 0, 1)))
    pale, dark = (.50, .49, .44), (.05, .05, .05)
    bake.atlas([o for _, o in objs], LOOK, OUT, "Machine", SIZE, highs=fine, reach=.06, tint=("Armor", "Frame"), decals=[
        ("07", front(.66, 2.5, -.95), .26, (.45, .40, .28)), ("WS-07", right(2.6, 2.52, 0), .15, (.45, .40, .28)), ("WS-07", left(-2.6, 2.52, 0), .15, (.45, .40, .28)),
        ("HYD 210 BAR", back(0, 1.985, 1.3), .08, (.45, .40, .28)), ("NO STEP", back(0, 1.52, 1.3), .10, (.42, .09, .05)), ("07", right(1.3, -1.0, 0), .34, (.45, .40, .28)), ("07", left(-1.3, -1.0, 0), .34, (.45, .40, .28))])
    for _, o in objs: o.matrix_world = Matrix.Identity(4)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for _, o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "machine.glb"), export_format="GLB", use_selection=True, export_yup=True)
    json.dump(dict(convention="Studs, Roblox axes. A mesh goes at boneCFrame * CFrame.new(center). Studio's importer turns a GLB half round about Y.", atlas="Machine", clear=["Armor", "Frame"], frame=[dict(name=n, parent=p, at=a) for n, p, a in FRAME], parts=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
if "norender" in ARGS: sys.exit()

# POSE AND PICTURES
def posed(turns):
    M = {}
    for n, p, at in FRAME:
        x, y, z = turns.get(n, (0, 0, 0)); r = Euler([math.radians(a) for a in (x, y, z)], "XYZ").to_matrix().to_4x4(); M[n] = (M[p] if p else Matrix()) @ Matrix.Translation(at) @ r
    S = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for bone, o in objs: o.matrix_world = S @ M[bone] @ S.inverted()
    bpy.context.view_layer.update(); low = min((o.matrix_world @ v.co).z for b, o in objs for v in o.data.vertices)
    for b, o in objs: o.matrix_world = Matrix.Translation((0, 0, -low)) @ o.matrix_world
WALK = dict(Turret=(4, -14, 0), UpperTorso=(-7, 5, 0), Head=(4, -6, 0), RightUpperArm=(-22, 0, 5), LeftUpperArm=(26, 0, -5), RightLowerArm=(20, 0, 0), LeftLowerArm=(34, 0, 0), RightUpperLeg=(24, 0, 0), RightLowerLeg=(-14, 0, 0), RightFoot=(-10, 0, 0), LeftUpperLeg=(-16, 0, 0), LeftLowerLeg=(-22, 0, 0), LeftFoot=(24, 0, 0))
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = SPP; sc.cycles.use_denoising = True
try: compat.filmic(sc, .4)
except Exception as e: print("filmic", e)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.10, .13, .18, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .7
bpy.ops.mesh.primitive_plane_add(size=200); fl = bpy.context.object; fl.data.materials.append(material("Floor", (.10, .10, .105), .75, 0, 1))
MINE = dict(Armor=material("White", (.74, .76, .78), .42, .1), Glow=material("Blue", (.10, .55, 1), .4, 0, 0, 9), Frame=material("Dark", (.07, .08, .095), .45, .5))
def side(isAlly):
    for b, o in objs:
        o.hide_render = b == ("Head" if isAlly else "Ally"); n = o.name.split("_")[1]
        if n == "Glow" or "quick" in ARGS: o.data.materials[0] = MINE.get(n, MATS[n]) if isAlly else MATS[n]
    if "quick" not in ARGS: bake.show([o for _, o in objs], "Machine", {o.name: (OURS if isAlly else TINT).get(o.name.split("_")[1], (255, 255, 255)) for _, o in objs})
def lamp(at, to, e, size, col=(1, 1, 1)):
    l = bpy.data.lights.new("l", "AREA"); l.energy, l.size, l.color = e, size, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); o.location = at; o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
lamp((7, 11, 12), (0, 0, 4), 2300, 5, (1, .94, .86)); lamp((-10, 5, 7), (0, 0, 4), 900, 6, (.7, .82, 1)); lamp((-4, -10, 11), (0, 0, 5), 2200, 4, (.8, .9, 1)); lamp((6, -8, 6), (0, 0, 5), 900, 3, (1, .5, .4))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 62
def shot(name, at, to, size=(900, 1200)):
    if VIEWS and name not in VIEWS: return
    co.location = at; co.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler(); sc.render.resolution_x, sc.render.resolution_y = size; sc.render.filepath = os.path.join(OUT, "renders", name + ".png"); bpy.ops.render.render(write_still=True)
side(False); posed(WALK); shot("walk", (8, 17, 5.2), (0, 0, 4.15)); posed({}); shot("front", (0, 20, 4.6), (0, 0, 4.2)); shot("back", (-10, -15, 7), (0, 0, 4.2))
cam.lens = 90; posed(WALK); shot("close", (6, 15, 6.6), (.2, 0, 6.3), (1200, 1000)); cam.lens = 62
side(True); posed(WALK); shot("ally", (8, 17, 5.2), (0, 0, 4.15))
