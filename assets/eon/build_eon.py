"""What EON has out in the country, that people walk up to and work on: its core and the
cradle of it, the stacks, the eye over them, the boxes with a plug in them and all that hangs
on those, the masts, cables and coolers. Uploaded as RogueEon, atlas "Eon".

Run: tools/blender.sh -b -P build_eon.py -- <outdir> [norender | quick] [only=EonCore,EonBox] [spp=48] [size=2048] [views=core]

quick: no bake and no files, plain colours, to look at the shapes.

In Roblox axes, in studs: +X its right, +Y up, the front to -Z, from the place that `place` in
parts.json says. One mesh for each layer. "Body" is on the atlas, whatever it is made of. The
others are plain: the game lights them (Glow and Port in the colour of a plug, Ember red).

swap: a prop that the game puts where one of its parts is, with that part's size and CFrame
(Props.swap), because the client moves or stretches it. Such a one is turned half round in the
file, for Studio's importer turns it back.
"""
import bpy, bmesh, json, math, os, sys
from contextlib import contextmanager
from mathutils import Matrix, Vector, Euler
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.dirname(HERE), os.path.join(os.path.dirname(HERE), "kit")]
import compat, bake
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else HERE
opt = lambda k, d=None: next((a[len(k) + 1:] for a in ARGS if a.startswith(k + "=")), d)
SPP, SIZE, ONLY, VIEWS = int(opt("spp", 48)), int(opt("size", 2048)), opt("only"), opt("views")
QUICK = "quick" in ARGS
bpy.ops.wm.read_factory_settings(use_empty=True)
B = lambda v: Vector((v[0], -v[2], v[1]))          # Roblox to Blender
pi, sin, cos, rad = math.pi, math.sin, math.cos, math.radians

# TOOLS ---------------------------------------------------------------------------------
PROPS, GEO, FINE, STACK = {}, {}, {}, [Matrix.Identity(4)]
NOW = dict(prop="", layer="Body", fine=False)
def prop(name, **info): PROPS[name] = info; NOW.update(prop=name, layer="Body", fine=False)
@contextmanager
def layer(name):
    old = NOW["layer"]; NOW["layer"] = name
    try: yield
    finally: NOW["layer"] = old
@contextmanager
def fine():
    """Only baked onto the Body: no triangles."""
    NOW["fine"] = True
    try: yield
    finally: NOW["fine"] = False
@contextmanager
def at(x=0, y=0, z=0, rx=0, ry=0, rz=0):
    STACK.append(STACK[-1] @ Matrix.Translation((x, y, z)) @ Euler([rad(a) for a in (rx, ry, rz)], "XYZ").to_matrix().to_4x4())
    try: yield
    finally: STACK.pop()
def put(mat, bm, soft=30):
    """One closed solid, in place. soft: an edge that turns less than that is rounded in the light."""
    m = STACK[-1]
    for v in bm.verts: v.co = m @ v.co
    bm.normal_update()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for e in bm.edges: e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(pi) < rad(soft)
    me = bpy.data.meshes.new("t"); bm.to_mesh(me); bm.free()
    into = (FINE if NOW["fine"] else GEO).setdefault((NOW["prop"], NOW["layer"]), {}).setdefault(mat, bmesh.new()); into.from_mesh(me); bpy.data.meshes.remove(me)
def bevel(bm, off, edges=None, seg=1):
    if off: bmesh.ops.bevel(bm, geom=edges or bm.edges[:], offset=off, segments=seg, affect="EDGES", clamp_overlap=True)
def box(mat, size, c=(0, 0, 0), rot=(0, 0, 0), bev=.04, top=(1, 1), push=0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        t = top if v.co.y > 0 else (1, 1); v.co = Vector((v.co.x*size[0]*t[0], v.co.y*size[1], v.co.z*size[2]*t[1] + (push if v.co.y > 0 else 0)))
    bevel(bm, bev)
    with at(*c, *rot): put(mat, bm)
def rod(mat, a, b, r, r2=None, seg=10, bev=0, spin=0):
    a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4() @ Matrix.Rotation(rad(spin), 4, "Z")
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
    if bev: bevel(bm, bev, [e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).z) < 1e-6])
    for v in bm.verts: v.co = q @ v.co + (a + b)/2
    put(mat, bm, 40 if bev else 62)
def lathe(mat, prof, seg=24, axis="y", a0=0, a1=360, spin=0, caps=True):
    """prof: (radius, along) round it. A closed ring if it ends where it began, else shut at the axis or with caps.
    a0, a1: only that much of the way round, in degrees from -Z towards +X."""
    ring = prof[0] == prof[-1]; P = prof[:-1] if ring else prof; whole = a1 - a0 >= 360; n = seg if whole else seg + 1
    bm = bmesh.new(); rows = []
    for r, y in P:
        if r < 1e-5: v = bm.verts.new((0, y, 0)); rows.append([v]*n); continue
        rows.append([bm.verts.new((r*sin(rad(a0 + spin + (a1 - a0)*i/seg)), y, -r*cos(rad(a0 + spin + (a1 - a0)*i/seg)))) for i in range(n)])
    def face(*vs):
        u = [v for i, v in enumerate(vs) if v not in vs[:i]]
        if len(u) > 2: bm.faces.new(u)
    k = len(rows)
    for i in range(k if ring else k - 1):
        for j in range(n if whole else n - 1): face(rows[i][j], rows[i][(j + 1) % n], rows[(i + 1) % k][(j + 1) % n], rows[(i + 1) % k][j])
    if not ring and whole and caps:
        for r in (rows[0], rows[-1]):
            if r[0] is not r[1]: bm.faces.new(r)
    if not whole:
        for j in (0, n - 1): face(*[r[j] for r in rows])
    turn = {"y": Matrix.Identity(4), "z": Matrix.Rotation(-pi/2, 4, "X"), "x": Matrix.Rotation(-pi/2, 4, "Z")}[axis]     # along: +Y, -Z or +X
    for v in bm.verts: v.co = turn @ v.co
    put(mat, bm)
def loft(mat, rows, shut=True, ring=False, bev=0, soft=30):
    """rows of points, each as many: one skin over all of them."""
    bm = bmesh.new(); R = [[bm.verts.new(p) for p in r] for r in rows]; n = len(R[0])
    for a, b in list(zip(R, R[1:])) + ([(R[-1], R[0])] if ring else []):
        for j in range(n): bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    if shut and not ring: bm.faces.new(R[0]); bm.faces.new(R[-1])
    bevel(bm, bev); put(mat, bm, soft)
def prism(mat, poly, z0, z1, bev=.03, axis="z"):
    """A flat outline (x, y) with a thickness. axis y: the outline is (x, z)."""
    f = (lambda p, t: (p[0], p[1], t)) if axis == "z" else (lambda p, t: (p[0], t, p[1])) if axis == "y" else (lambda p, t: (t, p[1], p[0]))
    loft(mat, [[f(p, z0) for p in poly], [f(p, z1) for p in poly]], bev=bev)
def curve(pts, steps=5):
    P = [Vector(p) for p in pts]; line = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i-1, 0)], P[i], P[i+1], P[min(i+2, len(P)-1)]
        for k in range(steps): t = k/steps; line.append(.5*((2*p1) + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3))
    return line + [P[-1]]
def hose(mat, pts, r=.05, seg=6, steps=4, smooth=True):
    """One bent tube."""
    line = curve(pts, steps) if smooth else [Vector(p) for p in pts]; rows = []; up = None
    for i, p in enumerate(line):
        d = (line[min(i+1, len(line)-1)] - line[max(i-1, 0)]).normalized()
        if up is None: up = d.orthogonal().normalized()
        up = (up - d*up.dot(d)).normalized(); side = d.cross(up); rows.append([p + (up*cos(2*pi*j/seg) + side*sin(2*pi*j/seg))*r for j in range(seg)])
    loft(mat, rows, soft=80)
def bolts(mat, spots, way, r=.035, high=.03):
    w = Vector(way)
    for s in spots: s = Vector(s); rod(mat, s - w*.02, s + w*high, r, seg=6)
def octo(w, d, c): return [(-w+c, -d), (w-c, -d), (w, -d+c), (w, d-c), (w-c, d), (-w+c, d), (-w, d-c), (-w, -d+c)]
def both():
    for s in (-1, 1): yield s

# THE CORE ----------------------------------------------------------------------------------
# What they carry home, two arms round it. Thin wafers of computer in a stack, the light between
# them, in a cage of three armoured staves. 2.4 high and 2 wide, as the case it sits in.
prop("EonCore", place="the bottom of the case (Sortie.luau makeCase)", front="a gap between two staves")
lathe("Frame", [(0, 0), (.60, 0), (.74, .05), (.78, .11), (.78, .20), (.70, .25), (.70, .30), (0, .30)], 32)
lathe("Steel", [(.70, .24), (.83, .28), (.86, .33), (.86, .43), (.82, .47), (.62, .50), (.62, .24), (.70, .24)], 36)
lathe("Steel", [(.62, 1.90), (.82, 1.93), (.86, 1.97), (.86, 2.03), (.80, 2.10), (.62, 2.12), (.62, 1.90)], 36)
lathe("Armor", [(.80, 2.06), (.74, 2.15), (.60, 2.20), (.40, 2.215), (.37, 2.18), (0, 2.18)], 32)
lathe("Steel", [(.22, 2.17), (.22, 2.25), (.19, 2.275), (.10, 2.275), (.07, 2.24), (0, 2.24)], 16)
with layer("Glow"):
    lathe("Glow", [(.43, .48), (.43, 1.92)], 18)
    lathe("Glow", [(.355, 2.181), (.355, 2.192), (.25, 2.192), (.25, 2.181), (.355, 2.181)], 20)
for i in range(11):
    y = .575 + .125*i; r = .69 if i % 5 else .73
    lathe("Bronze" if i % 5 == 0 else "Frame", [(.42, y - .026), (r - .012, y - .026), (r, y), (r - .012, y + .026), (.42, y + .026)], 24, caps=False)
for k in range(3):
    with at(ry=-60 - 120*k):
        # a stave: bellied, thick, its long edges cut back
        rows = []
        for y, r, w in ((.36, .84, 26), (.44, .90, 30), (.62, .945, 32), (.95, .965, 32), (1.45, .965, 32), (1.76, .945, 32), (1.94, .90, 30), (2.02, .84, 26)):
            out = [(r*sin(rad(a)), y, -r*cos(rad(a))) for a in (-w + 4, -w*.62, -w*.3, 0, w*.3, w*.62, w - 4)]; q = r - .045; s = r - .135
            rows.append(out + [(q*sin(rad(w)), y, -q*cos(rad(w))), (s*sin(rad(w)), y, -s*cos(rad(w))), (s*sin(rad(w*.35)), y, -s*cos(rad(w*.35))), (s*sin(rad(-w*.35)), y, -s*cos(rad(-w*.35))), (s*sin(rad(-w)), y, -s*cos(rad(-w))), (q*sin(rad(-w)), y, -q*cos(rad(-w)))])
        loft("Armor", rows)
        # on it: a pale plate that goes in and out by itself, and a lock at each end
        plate = []
        for y, w in ((.74, 9), (.82, 13), (1.52, 13), (1.60, 9)): plate.append([(r*sin(rad(a)), y, -r*cos(rad(a))) for r, a in ((.985, -w), (.99, 0), (.985, w), (.93, w + 1), (.93, -w - 1))])
        loft("Ceramic", plate)
        for y in (.565, 1.80):
            with at(0, y, -.93): lathe("Steel", [(.07, 0), (.07, .05), (.05, .065), (.028, .065), (.028, .045), (0, .045)], 12, "z")
        with fine():
            for y in (1.0, 1.17, 1.34): box("Frame", (.26, .05, .05), (0, y, -.985), bev=0)
            for x in both():
                a = rad(x*23.5); box("Frame", (.012, 1.12, .03), (.962*sin(a), 1.19, -.962*cos(a)), (0, -x*23.5, 0), bev=0)
                for y in (.66, 1.72): a = rad(x*22); rod("Steel", (.93*sin(a), y, -.93*cos(a)), (.972*sin(a), y, -.972*cos(a)), .03, seg=6)
    # in the gap: two guards, and the coolant that goes round the wafers
    with at(ry=-120*k):
        for x in both():
            a = rad(x*17); p = lambda r, y: (r*sin(a), y, -r*cos(a))
            rod("Steel", p(.79, .44), p(.79, 1.96), .022, seg=6)
        if k:
            hose("Rubber", [(0, 2.06, -.80), (.02, 1.98, -.93), (.05, 1.7, -.90), (-.04, 1.2, -.86), (.04, .7, -.90), (0, .42, -.93), (0, .36, -.80)], .042, 7, 3)
            for y, w in ((2.0, 1), (.39, -1)): rod("Bronze", (0, y, -.80), (0, y, -.965), .062, seg=10, bev=.012)
with fine():
    for i in range(24):
        a = rad(15*i + 7.5)
        for y in (.38, 2.0): rod("Frame", (.84*sin(a), y, -.84*cos(a)), (.875*sin(a), y, -.875*cos(a)), .02, seg=6)
    for i in range(6): a = rad(60*i); rod("Steel", (.55*sin(a), 2.17, -.55*cos(a)), (.55*sin(a), 2.225, -.55*cos(a)), .034, seg=6)
# what it is lifted by
for x in both():
    box("Frame", (.13, .16, .30), (x*.74, 2.12, 0), bev=.025); rod("Steel", (x*.74, 2.15, -.17), (x*.74, 2.15, .17), .035, seg=8)
hose("Steel", [(-.74, 2.13, 0), (-.72, 2.29, 0), (-.60, 2.355, 0), (-.42, 2.36, 0), (.42, 2.36, 0), (.60, 2.355, 0), (.72, 2.29, 0), (.74, 2.13, 0)], .04, 8, 2)
rod("Rubber", (-.36, 2.36, 0), (.36, 2.36, 0), .068, seg=10, bev=.02)

# ITS CRADLE ---------------------------------------------------------------------------------
# A ring in the ground with four claws. The core stands in the middle of it, on the ground.
prop("EonCradle", place="core (Nest.luau), on the ground")
prism("Frame", octo(1.86, 1.86, .62), 0, .13, .04, "y")
lathe("Armor", [(.96, .12), (.96, .20), (1.02, .26), (1.36, .30), (1.58, .22), (1.62, .12), (.96, .12)], 24)
lathe("Steel", [(.88, .10), (.88, .17), (.91, .20), (.95, .20), (.97, .10), (.88, .10)], 32)
rod("Frame", (0, .13, 0), (0, .145, 0), .84, seg=24)
with layer("Ember"): lathe("Glow", [(.835, .132), (.835, .165), (.80, .165), (.80, .132), (.835, .132)], 32)
for k in range(4):
    with at(ry=45 + 90*k):
        box("Armor", (.52, .34, .62), (0, .29, -1.52), bev=.05, top=(.8, .7)); rod("Steel", (-.24, .46, -1.45), (.24, .46, -1.45), .10, seg=12, bev=.015)
        loft("Armor", [[(-.15, .44, -1.56), (.15, .44, -1.56), (.15, .44, -1.34), (-.15, .44, -1.34)], [(-.15, .95, -1.44), (.15, .95, -1.44), (.13, .95, -1.22), (-.13, .95, -1.22)], [(-.12, 1.24, -1.28), (.12, 1.24, -1.28), (.10, 1.18, -1.08), (-.10, 1.18, -1.08)]], bev=.03)
        box("Rubber", (.19, .26, .07), (0, 1.12, -1.06), (-14, 0, 0), bev=.015)
        rod("Frame", (0, .36, -1.66), (0, .66, -1.60), .055, seg=8); rod("Steel", (0, .62, -1.61), (0, .90, -1.47), .032, seg=6)
for x in (.55, .95):
    hose("Rubber", [(x, .30, -1.1), (x + .05, .36, -1.45), (x + .1, .22, -1.85), (x + .12, .10, -2.15)], .075, 8, 3); rod("Steel", (x + .03, .33, -1.36), (x + .055, .33, -1.50), .10, seg=10)
with fine():
    for i in range(16): a = rad(22.5*i); rod("Steel", (1.2*sin(a), .2, -1.2*cos(a)), (1.2*sin(a), .315, -1.2*cos(a)), .035, seg=6)
    for i in range(12): a = rad(30*i); rod("Bronze", (.45*sin(a), .13, -.45*cos(a)), (.45*sin(a), .175, -.45*cos(a)), .03, seg=6)

# And what is over it until the first plug is out: two of these, back to back. This one is the
# half on +X, and turns about its foot at (1.45, .3).
prop("EonShell", place="core (Nest.luau). The other half is the same one, turned round")
def half(scale, y, shrink=0): return [(x*scale - (shrink if x > .2 else 0), y, z*scale - math.copysign(shrink, z)) for x, z in ((.07/scale, -1.45), (.72, -1.45), (1.45, -.72), (1.45, .72), (.72, 1.45), (.07/scale, 1.45))]
steps = ((1.0, .28), (1.0, .60), (.985, 2.25), (.93, 2.62), (.66, 3.02), (.40, 3.16))
bm = bmesh.new(); O = [[bm.verts.new(p) for p in half(s, y)] for s, y in steps]; I = [[bm.verts.new(p) for p in half(s, y - (.10 if i == len(steps) - 1 else 0), .11)] for i, (s, y) in enumerate(steps)]
for S, flip in ((O, 0), (I, 1)):
    for a, b in zip(S, S[1:]):
        for j in range(5): bm.faces.new((a[j], a[j+1], b[j+1], b[j]))
    bm.faces.new(S[-1])
for j in range(5): bm.faces.new((O[0][j], O[0][j+1], I[0][j+1], I[0][j]))
for a, b, c, d in zip(O, O[1:], I, I[1:]):
    for j in (0, 5): bm.faces.new((a[j], b[j], d[j], c[j]))
bm.faces.new((O[-1][0], O[-1][5], I[-1][5], I[-1][0])); put("Armor", bm)
# a shoulder plate, its seams, and the ribs on the outside
for z in both():
    loft("Frame", [[(1.40, y, z*.62 + d) for d in (-.10, .10)] + [(1.40 + o, y, z*.62 + d) for d in (.07, -.07)] for y, o in ((.42, .13), (1.9, .13), (2.35, .05))], bev=.02)
loft("Armor", [[(1.44, .75, -.42), (1.44, .75, .42), (1.53, .82, .36), (1.53, .82, -.36)], [(1.43, 1.85, -.42), (1.43, 1.85, .42), (1.52, 1.78, .36), (1.52, 1.78, -.36)]])
with layer("Ember"):
    # behind the gap between the two, up one side, over the top and down the other
    line = [(-1.31, .34), (-1.29, 2.25), (-1.21, 2.60), (-.84, 2.96), (-.50, 3.04), (.50, 3.04), (.84, 2.96), (1.21, 2.60), (1.29, 2.25), (1.31, .34)]
    loft("Glow", [[(0, y - .10, z*.93), (.045, y - .10, z*.93), (.045, y - .16, z*.90), (0, y - .16, z*.90)] for z, y in line])
# teeth over the gap: those of the other half come in between
for z, ys in ((1, (.86, 1.46)), (-1, (1.16, 1.76))):
    for y in ys: box("Frame", (.44, .15, .12), (.15, y, z*1.45), bev=.02)
# belts round it
def belt(y0, y1, k):
    o = [(.07, -1.45), (.72, -1.45), (1.45, -.72), (1.45, .72), (.72, 1.45), (.07, 1.45)]; f = lambda x, z, d: ((x*k + (d if x > .2 else 0)), z*k + math.copysign(d, z))
    prism("Frame", [f(x, z, .055) for x, z in o] + [f(x, z, -.05) for x, z in reversed(o)], y0, y1, .022, "y")
belt(.34, .62, 1.0); belt(2.02, 2.20, .986)
with fine():
    for i in range(6): box("Frame", (.05, .06, .5), (1.53, .95 + .14*i, 0), bev=0)
    for z in both():
        for y in (.5, 1.2, 2.0): rod("Steel", (.28, y, z*1.42), (.28, y, z*1.475), .04, seg=6)
        box("Frame", (.42, .02, .05), (.36, 1.62, z*1.445), bev=0); box("Frame", (.42, .02, .05), (.36, 2.3, z*1.42), bev=0)
        with at(1.085, 1.4, z*1.085, 0, -z*45, 0): box("Armor", (.66, 1.5, .06), bev=.02); [rod("Steel", (x*.27, y, -z*0), (x*.27, y, z*.05), .03, seg=6) for x in both() for y in (-.66, .66)]

# THE STACK ------------------------------------------------------------------------------------
# 4 wide, 12 high, 3 deep. In its socket a plug belongs, at 4.2 high, and the sign is over it.
prop("EonStack", place="rack (Nest.luau), on the ground")
box("Frame", (4.0, .62, 3.0), (0, .31, 0), bev=.07); box("Armor", (3.86, 11.0, 2.36), (0, 6.1, .32), bev=.12)
box("Frame", (3.6, .42, 2.7), (0, 11.79, .05), bev=.10)
for x in both():
    # the two pillars, in one piece, with a long flat cut inwards
    poly = [(x*2.0, .2), (x*2.0, -1.28), (x*1.80, -1.50), (x*1.52, -1.50), (x*1.36, -1.30), (x*1.36, .2)]
    prism("Armor", poly, .62, 11.62, .03, "y")
    for y in (2.86, 5.52, 7.42): box("Frame", (.72, .16, .30), (x*1.69, y, -1.40), bev=.03)
    hose("Rubber", [(x*1.20, 2.6, -.85), (x*1.21, 3.0, -1.18), (x*1.24, 4.2, -1.24), (x*1.21, 5.2, -1.18), (x*1.20, 5.7, -.85)], .075, 7, 3)
    for y in (3.35, 5.0): box("Steel", (.23, .10, .24), (x*1.22, y, -1.20), bev=.02)
    with layer("Glow"):
        for i, (y0, y1) in enumerate(((.95, 2.7), (3.05, 5.35), (5.75, 7.25), (7.62, 9.35), (9.5, 11.25))): box("Glow", (.10, y1 - y0, .03), (x*1.66, (y0 + y1)/2, -1.503), bev=0)
def blade(y, deep, h=.29):
    """One tray of it: a dark front, a thin lit line under it, and what it is pulled out by."""
    box("Frame", (2.62, h, .8), (0, y, -1.02 - deep), bev=.022)
    for x in both(): box("Steel", (.16, h*.62, .07), (x*1.12, y, -1.44 - deep), bev=.018)
    with fine():
        for i in range(9): box("Steel", (.13, h*.34, .05), (-.72 + .18*i, y, -1.42 - deep), bev=0)
ys = [1.0 + .37*i for i in range(5)] + [7.72 + .37*i for i in range(10)]
for i, y in enumerate(ys): blade(y, (0, .05, .02, .06, 0, .04, .01)[i % 7])
with layer("Ember"):
    for y0, y1 in ((.82, 2.7), (7.5, 11.3)): box("Glow", (2.6, y1 - y0, .04), (0, (y0 + y1)/2, -1.0), bev=0)
# the socket
with at(0, 4.2, 0): prism("Armor", octo(1.14, 1.27, .42), -1.36, -.8, .05)
with at(0, 4.2, -1.36):
    lathe("Steel", [(1.02, 0), (1.02, .15), (.97, .20), (.88, .20), (.76, .06), (.76, 0)], 28, "z", caps=False)
    for i in range(6): a = rad(60*i + 30); box("Frame", (.20, .24, .16), (.98*sin(a), .98*cos(a), -.10), (0, 0, -60*i - 30), bev=.03)
    with layer("Port"): lathe("Glow", [(.77, .0), (.77, .03), (.52, .055), (.50, .02), (.20, .02), (.17, .07), (0, .07)], 24, "z")
    lathe("Bronze", [(.50, 0), (.50, .06), (.46, .075), (.24, .075), (.20, .05), (.20, 0), (.50, 0)], 20, "z")
box("Frame", (3.1, 1.36, .30), (0, 6.5, -1.52), bev=.05)
with fine():
    for x in both():
        for y in (3.2, 5.2): rod("Steel", (x*.82, y, -1.33), (x*.82, y, -1.40), .05, seg=6)
        for y in (.9, 2.6, 5.7, 7.3, 9.4, 11.4): rod("Steel", (x*1.88, y, -1.36), (x*1.93, y, -1.42), .035, seg=6)
        for i in range(14): box("Frame", (.05, .10, 1.5), (x*1.94, 8.2 + .2*i, .35), bev=0)
        box("Armor", (.06, 3.0, 1.7), (x*1.94, 4.6, .4), bev=.02); [rod("Steel", (x*1.9, y, z), (x*1.985, y, z), .045, seg=6) for y in (3.25, 5.95) for z in (-.3, 1.1)]
    for i in range(9): box("Steel", (3.0, .03, .07), (0, 12.0, -.95 + .24*i), bev=0)

# THE EYE OVER THEM -------------------------------------------------------------------------------
prop("EonEye", place="eyeAt (Nest.luau), the middle of the eye")
lathe("Armor", [(1.18, .78), (1.34, .94), (1.44, .90), (1.46, .55), (1.34, .1), (1.02, -.55), (.62, -1.0), (.40, -1.08), (0, -1.08)], 24, "z")
lathe("Steel", [(1.20, .76), (1.20, .62), (.98, .50), (.90, .34), (.90, .2), (1.30, .2), (1.30, .76), (1.20, .76)], 24, "z")
lathe("Frame", [(.90, .22), (.90, .36), (.84, .42), (.78, .36), (.78, .22), (.90, .22)], 24, "z")
with layer("Glow"): lathe("Glow", [(.80, .26), (.76, .40), (.60, .56), (.36, .66), (0, .70)], 20, "z")
for k in range(3):
    with at(rz=60 + 120*k): box("Frame", (.16, .30, .9), (0, 1.40, .0), bev=.03, top=(.7, .7))
lathe("Armor", [(1.54, .1), (1.66, 1.12), (1.60, 1.14), (1.50, .1), (1.54, .1)], 10, "z", -52, 52, 0)      # a brow against the rain
for x in both(): box("Armor", (.18, 1.5, .52), (x*1.42, -.72, .1), (0, 0, x*-9), bev=.04); rod("Steel", (x*1.30, 0, .1), (x*1.62, 0, .1), .24, seg=14, bev=.03)
box("Frame", (2.7, .30, .74), (0, -1.52, .1), bev=.05); rod("Frame", (0, -1.6, .2), (0, -2.05, .2), .34, .46, seg=14); rod("Steel", (0, -1.72, .2), (0, -1.80, .2), .44, seg=16)
hose("Rubber", [(.3, -.3, 1.05), (.55, -.7, 1.35), (.42, -1.5, 1.05), (.3, -2.0, .6)], .07, 6, 3); hose("Rubber", [(-.2, -.4, 1.05), (-.5, -.9, 1.25), (-.3, -1.6, .95), (-.25, -2.0, .55)], .05, 6, 3)
with fine():
    for i in range(12): a = rad(30*i + 15); rod("Frame", (1.39*sin(a), 1.39*cos(a), -.8), (1.39*sin(a), 1.39*cos(a), -.96), .035, seg=6)

# A BOX WITH A PLUG IN IT -----------------------------------------------------------------------------
# 4.6 wide, 7.2 high, 3.2 deep, from .2 off the ground. The door is another one. Its hinges are on -X.
prop("EonBox", place="frame (PlugBoxes.luau buildStand), on the ground")
W, HI, DE = 2.3, 7.4, 1.6; F = -DE
# one wrapped sheet round the back, its corners rolled
out = [(-W, F + .02), (-W, DE - .22), (-W + .07, DE - .07), (-W + .22, DE), (W - .22, DE), (W - .07, DE - .07), (W, DE - .22), (W, F + .02)]; inn = [(W - .30, F + .02), (W - .30, DE - .42), (-W + .30, DE - .42), (-W + .30, F + .02)]
prism("Shell", out + inn, .2, HI - .1, 0, "y")
for x in both(): box("Frame", (.36, 6.9, .16), (x*(W - .16), 3.8, F + .02), bev=.03)
for y in (.36, 7.12): box("Frame", (3.96, .36, .15), (0, y, F + .02), bev=.03)
box("Frame", (4.1, .2, 2.7), (0, .36, 0), bev=0); box("Frame", (4.7, .30, 3.3), (0, .18, 0), bev=.04)
# the roof falls to the back, with a lip all round
loft("Shell", [[(-2.46, 7.26, -1.78), (2.46, 7.26, -1.78), (2.46, 7.26, 1.76), (-2.46, 7.26, 1.76)], [(-2.46, 7.52, -1.78), (2.46, 7.52, -1.78), (2.46, 7.42, 1.76), (-2.46, 7.42, 1.76)], [(-2.2, 7.60, -1.55), (2.2, 7.60, -1.55), (2.2, 7.48, 1.5), (-2.2, 7.48, 1.5)]], bev=.02)
for x in both():
    for z in (-.95, .15, 1.0): loft("Shell", [[(x*W, y, z - w), (x*W, y, z + w), (x*(W + o), y, z + w*.6), (x*(W + o), y, z - w*.6)] for y, w, o in ((.62, .13, .02), (.78, .13, .085), (4.55, .13, .085), (4.7, .13, .02))])
    # a grille with its own hood
    box("Frame", (.05, 1.3, 1.7), (x*(W + .02), 5.75, -.1), bev=0)
    for i in range(6): box("Shell", (.10, .05, 1.62), (x*(W + .06), 5.25 + .2*i, -.1), (0, 0, x*-38), bev=0)
    box("Shell", (.16, .07, 1.9), (x*(W + .07), 6.44, -.1), bev=.015)
for y in (1.5, 3.8, 6.1): rod("Steel", (-W + .02, y - .24, F - .07), (-W + .02, y + .24, F - .07), .085, seg=10, bev=.015); box("Frame", (.2, .34, .14), (-W + .06, y, F), bev=.02)
# the display over the door
prism("Shell", [(-1.24, 7.5), (-1.62, 7.62), (-1.62, 8.42), (-1.50, 8.60), (-.30, 8.60), (.1, 8.2), (.1, 7.5)], -2.3, 2.3, .03, "x")
box("Frame", (4.26, 1.0, .10), (0, 8.05, -1.60), bev=.02)
for y in (7.56, 8.54): box("Shell", (4.5, .09, .22), (0, y, -1.70), bev=.02)
for x in both(): box("Shell", (.10, 1.0, .22), (x*2.21, 8.05, -1.70), bev=.02)
# the lamp, in its cage
with at(0, 0, .7):
    lathe("Frame", [(.64, 7.42), (.64, 7.68), (.54, 7.80), (0, 7.80)], 18); lathe("Frame", [(0, 8.72), (.40, 8.72), (.46, 8.66), (.46, 8.60), (0, 8.60)], 14)
    for i in range(4): a = rad(90*i + 45); rod("Steel", (.47*sin(a), 7.75, .47*cos(a)), (.45*sin(a), 8.66, .45*cos(a)), .025, seg=5)
    with layer("Lamp"): lathe("Glow", [(.38, 7.80), (.40, 8.0), (.40, 8.45), (.34, 8.60)], 16)
# at the back the cable comes in
for x, r in ((-.5, .16), (0, .20), (.5, .16)): rod("Steel", (x, .62, DE - .05), (x, .62, DE + .10), r + .06, seg=10, bev=.02); hose("Rubber", [(x, .62, DE), (x, .60, DE + .22), (x*.8, .40, DE + .42), (x*.5, .14, DE + .55)], r*.8, 7, 2)
# inside: what the plug sits in, pipes and bars, lit from behind
Z = .78
box("Frame", (3.9, 6.6, .12), (0, 3.8, Z + .34), bev=0)
with layer("Ember"):
    for x in both(): box("Glow", (.07, 5.9, .05), (x*1.62, 3.8, Z + .22), bev=0)
    box("Glow", (1.7, .05, .05), (0, 5.62, Z + .12), bev=0); box("Glow", (1.7, .05, .05), (0, 1.62, Z + .12), bev=0)
with at(0, 3.6, 0):
    prism("Armor", octo(1.22, 1.6, .40), .0, 1.1, .05); lathe("Steel", [(1.0, 0), (1.0, .14), (.94, .20), (.84, .20), (.80, .10), (.80, -.35), (1.0, -.35), (1.0, 0)], 24, "z")
    lathe("Bronze", [(.62, -.02), (.62, .05), (.40, .05), (.40, -.02), (.62, -.02)], 16, "z"); rod("Frame", (0, 0, .12), (0, 0, -.004), .80, seg=20)
for y0 in (6.0, .85):
    for i in range(4): box("Bronze" if i == 1 else "Frame", (2.6, .13, .5), (0, y0 + .22*i, Z), bev=.015)
for x in both():
    hose("Rubber", [(x*1.40, .5, .6), (x*1.38, 1.6, .42), (x*1.42, 2.8, .30), (x*1.20, 3.3, .22)], .075, 6, 3); hose("Rubber", [(x*1.40, 6.9, .6), (x*1.38, 5.9, .42), (x*1.42, 4.6, .30), (x*1.20, 4.0, .22)], .075, 6, 3)
with fine():
    for x in both():
        for y in (.5, 2.4, 4.2, 6.9): rod("Steel", (x*(W - .16), y, F), (x*(W - .16), y, F - .09), .045, seg=6)
    for x in (-1.6, -.55, .55, 1.6): box("Shell", (.62, 5.4, .06), (x, 4.0, DE), bev=.02)

prop("EonDoor", place="the middle of the part Door, which it moves with")
prism("Shell", [(-2.15, -3.45), (2.15, -3.45), (2.15, 3.45), (-2.15, 3.45)], -.14, .15, .03)
# a pressed frame round the edge and one across, so the sheet between them lies deeper
for x in both(): box("Shell", (.34, 6.7, .07), (x*1.93, 0, -.155), bev=.03)
for y, h in ((3.2, .30), (-3.2, .30)): box("Shell", (3.6, h, .07), (0, y, -.155), bev=.03)
# the lock: a plate, a square shaft and two bars that go up and down
box("Frame", (.42, 1.5, .10), (1.62, -.45, -.18), bev=.03); rod("Steel", (1.62, -.25, -.2), (1.62, -.25, -.32), .11, seg=14, bev=.02); loft("Steel", [[(1.56, -.25, -.27), (1.68, -.25, -.27), (1.68, -.25, -.33), (1.56, -.25, -.33)], [(1.57, -.95, -.30), (1.67, -.95, -.30), (1.67, -.95, -.36), (1.57, -.95, -.36)]], bev=.015)
for y0, y1 in ((.32, 3.35), (-1.22, -3.35)): rod("Steel", (1.62, y0, -.215), (1.62, y1, -.215), .035, seg=6)
for y in (1.6, 2.9, -2.0, -3.0): box("Frame", (.17, .10, .10), (1.62, y, -.21), bev=.015)
# its back, that is seen when it swings
for y in (-2.3, 0, 2.3): box("Shell", (3.9, .20, .10), (0, y, .19), bev=.02)
with fine():
    box("Shell", (2.95, 2.0, .04), (-.12, -2.0, -.145), bev=.015); box("Shell", (2.95, 1.55, .04), (-.12, .15, -.145), bev=.015)
    for i in range(5): box("Frame", (1.5, .05, .06), (-.35, -1.55 - .2*i, -.165), bev=0)
    for x in (-1.9, 1.2):
        for y in (-3.2, 3.2): rod("Steel", (x, y, -.18), (x, y, -.22), .04, seg=6)

# THE PLUG ------------------------------------------------------------------------------------------
prop("EonPlug", place="PlugWays.PLUG in the box, the middle of it")
lathe("Frame", [(0, -.68), (.60, -.68), (.72, -.62), (.72, -.44), (.56, -.40), (.56, .30), (.66, .34), (.76, .42), (.76, .55), (.68, .64), (.44, .66), (.40, .58), (0, .58)], 24, "z")
for z in (-.28, -.16, -.04, .08, .20): lathe("Steel", [(.55, z - .03), (.73, z - .03), (.75, z), (.73, z + .03), (.55, z + .03)], 22, "z", caps=False)
with layer("Glow"):
    lathe("Glow", [(.575, -.36), (.575, .28)], 20, "z"); lathe("Glow", [(.64, .652), (.64, .675), (.50, .675), (.50, .652), (.64, .652)], 24, "z")
for x in both(): loft("Armor", [[(x*(.40 + a), b, -.56) for a, b in ((-.09, -.12), (.09, -.12), (.09, .12), (-.09, .12))], [(x*(.62 + a), b, -.86) for a, b in ((-.08, -.10), (.08, -.10), (.08, .10), (-.08, .10))], [(x*(.70 + a), b, -1.0) for a, b in ((-.08, -.09), (.08, -.09), (.08, .09), (-.08, .09))]], bev=.025)
rod("Rubber", (-.60, 0, -.92), (.60, 0, -.92), .095, seg=12, bev=.02)
for x in both(): rod("Steel", (x*.60, 0, -.92), (x*.86, 0, -.92), .075, seg=10, bev=.02)
with fine():
    for i in range(8): a = rad(45*i + 22); rod("Steel", (.70*sin(a), .70*cos(a), -.5), (.70*sin(a), .70*cos(a), -.60), .032, seg=6)

# WHAT HANGS ON A BOX --------------------------------------------------------------------------------------
# Its two arms. The client bends them, so every piece takes the place and size of a part.
def boom(name, w, h, long, thick):
    """Along Z, from +Z to -Z. Its outline narrows, and it is hollowed on both sides."""
    prop(name, swap=True, place="a part of that length along Z (buildArm)")
    L_ = long/2; side = lambda x: [(x, -h*.36, L_), (x, h*.36, L_), (x, h*.5, L_*.62), (x, h*.42, -L_*.5), (x, h*.30, -L_), (x, -h*.30, -L_), (x, -h*.44, -L_*.4), (x, -h*.5, L_*.5)]
    loft("Yellow", [side(-w*.5), side(w*.5)], bev=thick)
    with fine():
        for x in both(): box("Frame", (.05, h*.38, long*.42), (x*w*.5, 0, .02), bev=.02); [rod("Steel", (x*w*.48, y, z), (x*w*.56, y, z), .05, seg=6) for y in (-h*.26, h*.26) for z in (-long*.30, long*.36)]
        box("Frame", (w*.5, .05, long*.5), (0, h*.46, 0), bev=.01)
    hose("Rubber", [(w*.3, h*.34, L_*.9), (w*.34, h*.55, L_*.5), (w*.3, h*.5, -L_*.3), (w*.3, h*.28, -L_*.9)], .05, 5, 3)
boom("EonUpper", .85, 1.06, 4.6, .06); boom("EonFore", .62, .775, 4.6, .045)
def joint(name, long, r, teeth):
    prop(name, swap=True, place="a part with its axle along X (buildArm)")
    lathe("Frame", [(0, -long*.5), (r*.62, -long*.5), (r*.70, -long*.46), (r*.70, -long*.40), (r*.94, -long*.38), (r, -long*.33), (r, long*.33), (r*.94, long*.38), (r*.70, long*.40), (r*.70, long*.46), (r*.62, long*.5), (0, long*.5)], 20, "x")
    lathe("Steel", [(r*1.0, -long*.06), (r*1.04, -long*.05), (r*1.04, long*.05), (r*1.0, long*.06), (r*.9, 0), (r*1.0, -long*.06)], 20, "x")
    with fine():
        for x in both(): [rod("Steel", (x*long*.36, r*.84*sin(rad(360*i/teeth)), r*.84*cos(rad(360*i/teeth))), (x*long*.42, r*.84*sin(rad(360*i/teeth)), r*.84*cos(rad(360*i/teeth))), .045, seg=6) for i in range(teeth)]
joint("EonElbow", 1.3, .575, 8); joint("EonWrist", .9, .45, 6); joint("EonLowHub", 1.7, .75, 10); joint("EonHighHub", 1.9, .70, 10)
prop("EonClaw", swap=True, place="a finger, its tip to -Z (buildArm)")
loft("Steel", [[(-.14, -.10, .75), (.14, -.10, .75), (.14, .14, .75), (-.14, .14, .75)], [(-.13, -.02, .25), (.13, -.02, .25), (.13, .17, .25), (-.13, .17, .25)], [(-.10, -.02, -.35), (.10, -.02, -.35), (.10, .12, -.35), (-.10, .12, -.35)], [(-.04, -.17, -.75), (.04, -.17, -.75), (.04, -.10, -.75), (-.04, -.10, -.75)]], bev=.02)
rod("Frame", (-.14, .03, .62), (.14, .03, .62), .10, seg=10)
prop("EonArm", place="the foot of the low arm, on the ground")
lathe("Frame", [(0, 0), (1.30, 0), (1.30, .12), (1.22, .22), (.95, .26), (.82, .40), (.78, .62), (.70, 1.5), (0, 1.5)], 20)
lathe("Steel", [(.80, .86), (.86, .90), (.86, 1.04), (.80, 1.08), (.70, .97), (.80, .86)], 20)
hose("Rubber", [(.62, 1.3, .35), (.95, 1.05, .55), (1.1, .5, .7), (1.15, .12, .9)], .08, 6, 3)
with fine():
    for i in range(10): a = rad(36*i); rod("Steel", (1.1*sin(a), .15, 1.1*cos(a)), (1.1*sin(a), .28, 1.1*cos(a)), .06, seg=6)

# One of the bolts that light up. The round head is a part's, for it turns to light.
prop("EonBolt", place="gear.at, the middle of the head")
with at(0, 0, .02): lathe("Frame", [(.56, .04), (.62, .02), (.74, -.10), (.74, -.20), (.56, -.20), (.56, .04)], 20, "z")
with fine():
    for i in range(6): a = rad(60*i); rod("Steel", (.66*sin(a), .66*cos(a), .1), (.66*sin(a), .66*cos(a), .01), .04, seg=6)
prop("EonBoltHead", swap=True, place="a round part with its axle along X, the front to +X")
lathe("Steel_", [(0, -.25), (.50, -.25), (.525, -.20), (.525, .02), (.44, .06), (.44, .20), (.39, .25), (.20, .25), (.18, .14), (0, .14)], 18, "x")

prop("EonLens", swap=True, place="the eye on the box (buildEye), the front to +X")
lathe("Glow", [(0, -.35), (.95, -.35), (.95, -.05), (.90, .02), (.86, .02), (.82, .12), (.60, .26), (.32, .33), (0, .35)], 24, "x")

prop("EonPost", place="gear.at (buildCablePost), on the ground")
prism("Frame", octo(.95, .80, .2), 0, .18, .03, "y")
loft("Armor", [[(x*k, y, z*k2) for x, z in octo(.66, .52, .16)] for y, k, k2 in ((.18, 1, 1), (.5, 1, 1), (2.75, .96, .96), (3.0, .80, .80), (3.1, .60, .6))])
box("Frame", (1.24, .52, .08), (0, 2.7, -.51), bev=.025); box("Frame", (1.12, .08, .20), (0, 2.96, -.56), (18, 0, 0), bev=.02)
rod("Steel", (0, .5, .46), (0, .5, .62), .24, seg=12, bev=.02)
for x in both(): box("Frame", (.05, 1.5, .5), (x*.655, 1.5, 0), bev=.015)
with fine():
    for x in both(): [box("Steel", (.05, .05, .42), (x*.68, .95 + .16*i, 0), bev=0) for i in range(8)]; [rod("Steel", (x*.5, y, -.48), (x*.5, y, -.55), .035, seg=6) for y in (.42, 2.3)]

prop("EonSwitch", place="gear.at (buildSwitch), on the ground")
prism("Frame", octo(.85, .85, .25), 0, .18, .03, "y")
loft("Armor", [[(x*k, y, z*k) for x, z in octo(.42, .42, .13)] for y, k in ((.18, 1.25), (.42, 1.0), (2.3, .94), (2.5, 1.0), (2.72, 1.0), (2.8, .8))])
lathe("Steel", [(.57, 2.78), (.66, 2.80), (.68, 2.86), (.68, 2.98), (.62, 3.02), (.57, 2.98), (.57, 2.78)], 20)
for x in both(): hose("Steel", [(x*.62, 2.84, 0), (x*.80, 3.1, 0), (x*.70, 3.44, 0), (x*.4, 3.52, 0)], .04, 6, 3)
hose("Rubber", [(.0, .7, .40), (.05, .55, .62), (.1, .16, .78)], .08, 6, 3)
with fine():
    for z in both(): [box("Frame", (.36, .04, .05), (0, .7 + .13*i, z*.41), bev=0) for i in range(6)]; box("Armor", (.5, .8, .05), (0, 1.9, z*.40), bev=.02)

prop("EonBattery", place="its part (buildBattery), 2.2 by 1.6 by 1.2. The gauge is on that one's front")
prism("Ceramic", [(-.98, -.72), (-.86, -.80), (.86, -.80), (.98, -.72), (.98, .34), (.86, .46), (-.86, .46), (-.98, .34)], -.50, .56, .03)
for x in both(): box("Frame", (.24, 1.34, 1.18), (x*.98, -.13, 0), bev=.05); box("Frame", (.30, .22, .5), (x*.72, .55, 0), bev=.03)
hose("Steel", [(-.72, .55, 0), (-.70, .70, 0), (-.55, .74, 0), (.55, .74, 0), (.70, .70, 0), (.72, .55, 0)], .055, 7, 2); rod("Rubber", (-.4, .74, 0), (.4, .74, 0), .08, seg=9)
for x in (-.3, .3): rod("Bronze", (x, .44, .3), (x, .60, .3), .11, seg=12, bev=.02)
with fine():
    for i in range(7): box("Frame", (1.5, .04, .06), (0, -.62 + .15*i, .56), bev=0)
    [rod("Steel", (x*.98, y, -.58), (x*.98, y, -.62), .04, seg=6) for x in both() for y in (-.66, .40)]

prop("EonPlate", swap=True, place="a Plate (CROSSFIRE), 4.5 by 2 by .35")
prism("Armor", [(-2.25, -.86), (-2.1, -1.0), (2.1, -1.0), (2.25, -.86), (2.25, .86), (2.1, 1.0), (-2.1, 1.0), (-2.25, .86)], -.09, .175, .035)
for x in (-1.75, 0, 1.75): loft("Frame", [[(x - .17, y, -.05), (x + .17, y, -.05), (x + .11, y, -.05 - o), (x - .11, y, -.05 - o)] for y, o in ((-.9, .02), (-.78, .125), (.78, .125), (.9, .02))])
with fine():
    for x in (-.875, .875): box("Armor", (1.2, 1.4, .05), (x, 0, -.09), bev=.02); [box("Frame", (.8, .06, .05), (x, -.3 + .2*i, -.115), bev=0) for i in range(4)]
    [rod("Steel", (x, y, -.06), (x, y, -.13), .06, seg=6) for x in (-2.08, 2.08, -1.42, 1.42) for y in (-.8, .8)]

prop("EonFuse", place="the fuse (buildFuse), the middle of the part that is lit")
prism("Frame", octo(1.0, 1.4, .22), .12, .74, .04)
for x in both(): box("Armor", (.24, 2.5, .62), (x*.80, 0, -.06), bev=.05)
for y in both(): box("Armor", (1.5, .26, .62), (0, y*1.14, -.06), bev=.05); rod("Steel", (0, y*1.02, -.02), (0, y*.86, -.02), .30, seg=12, bev=.03)
for x in (-.3, .3): rod("Steel", (x, -1.05, -.36), (x, 1.05, -.36), .035, seg=6)
hose("Rubber", [(.0, -1.3, .4), (.0, -1.75, .42), (-.5, -2.1, .5), (-1.1, -2.2, .7)], .09, 6, 3)

# THE MAST --------------------------------------------------------------------------------------------------
prop("EonMast", place="the foot of it (HideSites.luau buildMast)")
def leg(i, y): k = .86 - .36*y/21; return Vector(((-1, 1, 1, -1)[i]*k, y, (-1, -1, 1, 1)[i]*k))
for i in range(4): rod("Galv", leg(i, .3), leg(i, 21), .10, .075, seg=6); box("Galv", (.42, .10, .42), (leg(i, .5).x, .52, leg(i, .5).z), bev=.02); rod("Steel", leg(i, .4), leg(i, .75), .15, seg=8)
levels = [.7, 3.3, 5.9, 8.5, 11.1, 13.7, 16.2, 18.6, 20.8]
for n, (a, b) in enumerate(zip(levels, levels[1:])):
    for i in range(4):
        j = (i + 1) % 4; rod("Galv", leg(i, b), leg(j, b), .05, seg=4); p, q = (i, j) if (n + i) % 2 else (j, i); rod("Galv", leg(p, a), leg(q, b), .05, seg=4)
box("Frame", (1.0, 1.7, .5), (0, 2.6, -.98), bev=.05); box("Frame", (.7, .8, .4), (0, 9.4, -.72), bev=.04)
hose("Rubber", [(.3, 3.4, -.9), (.45, 4.5, -.62), (.42, 9, -.55), (.36, 14, -.46), (.3, 17.9, -.4)], .07, 6, 3); hose("Rubber", [(.1, 3.4, -.9), (.22, 4.6, -.64), (.2, 9, -.60), (.18, 14, -.48), (.12, 17.9, -.4)], .05, 5, 3)
for x in (-.4, .4): rod("Galv", (x, 20.6, 0), (x*1.1, 23.6 if x < 0 else 22.6, 0), .045, .015, seg=5)
with at(0, 18.6, -.98, 12, 0, 0):
    lathe("Pale", [(0, .02), (.6, .05), (1.3, .20), (1.95, .46), (2.5, .80), (2.54, .78), (2.0, .39), (1.35, .12), (.62, -.04), (0, -.07)], 28, "z")
    lathe("Frame", [(0, -.60), (.42, -.60), (.52, -.48), (.52, .0), (0, .0)], 14, "z")
    for i in range(6):
        with at(rz=60*i): loft("Pale", [[(-.03, .4, .06), (.03, .4, .06), (.03, .4, .26), (-.03, .4, .26)], [(-.03, 1.5, -.16), (.03, 1.5, -.16), (.03, 1.5, .02), (-.03, 1.5, .02)], [(-.02, 2.4, -.72), (.02, 2.4, -.72), (.02, 2.4, -.66), (-.02, 2.4, -.66)]])
for i in range(3): a = rad(120*i); rod("Steel", (1.9*sin(a), 18.6 + 1.9*cos(a), -1.42 - .2*cos(a)), (.5*sin(a), 18.8 + .5*cos(a), -2.6), .04, seg=5)
# the head of it is what is shot at: a lamp in a cage
with at(0, 18.8, -1.9):
    for i in range(3):
        with at(rz=60*i): lathe("Steel", [(1.04, -.03), (1.08, -.03), (1.08, .03), (1.04, .03), (1.04, -.03)], 16, "x")
    lathe("Frame", [(0, -1.16), (.42, -1.16), (.55, -1.0), (.55, -.82), (0, -.82)], 14, "z")
    lathe("Frame", [(0, .84), (.36, .90), (.36, 1.06), (.2, 1.2), (0, 1.2)], 12, "z")
prop("EonMastHead", swap=True, place="a ball")
with layer("Glow"): lathe("Glow", [(0, -1), (.38, -.92), (.72, -.69), (.93, -.36), (1.0, 0), (.93, .36), (.72, .69), (.38, .92), (0, 1)], 16)

# CABLES AND COOLING -----------------------------------------------------------------------------------------
# Four studs of it along Z. As many as fit are laid one after another (Props.run).
prop("EonCable", place="the middle of a piece, along Z")
def tw(k, r, n=8): return [(r*cos(2*pi*(i/n + k/3)), r*sin(2*pi*(i/n + k/3)) + .01, 2 - 4*i/n) for i in range(n + 1)]
for k in range(3): hose("Rubber", tw(k, .115), .105, 5, 1, False)
for z in (-1.0, 1.0): rod("Frame", (0, .01, -z - .13), (0, .01, -z + .13), .25, seg=8, bev=.03)
with layer("Glow"): hose("Glow", tw(.5, .165, 8), .045, 5, 1, False)

prop("EonCooler", place="on the back of a stack: its own back is at z 0, it reaches to +Z")
box("Frame", (3.5, 5.2, .5), (0, 0, .25), bev=.05)
for x in both(): box("Armor", (.34, 5.3, 1.24), (x*1.66, 0, .62), bev=.05)
for y in both(): box("Armor", (3.1, .26, 1.18), (0, y*2.55, .60), bev=.05)
box("Armor", (3.1, .22, 1.18), (0, 0, .64), bev=.03)
for y in (-1.27, 1.27):
    with at(0, y, 0):
        lathe("Armor", [(1.13, -1.24), (1.19, -1.24), (1.24, -1.18), (1.24, -.7), (1.13, -.7), (1.13, -1.24)], 24, "z"); rod("Steel", (0, 0, .6), (0, 0, 1.12), .24, .20, seg=12, bev=.03)
        for i in range(7):
            with at(rz=360/7*i): loft("Frame", [[(-.06, .2, .82), (.12, .2, .98), (.13, .2, .95), (-.05, .2, .79)], [(-.30, 1.08, .80), (.22, 1.08, 1.0), (.23, 1.08, .97), (-.29, 1.08, .77)]])
        for r in (.45, .75, 1.02): lathe("Steel", [(r - .02, -1.19), (r, -1.22), (r + .02, -1.19), (r - .02, -1.19)], 14, "z")
        for i in range(3): a = rad(60*i + 10); rod("Steel", (1.16*sin(a), 1.16*cos(a), 1.20), (-1.16*sin(a), -1.16*cos(a), 1.20), .022, seg=4)
        with layer("Ember"): lathe("Glow", [(1.10, -.52), (.30, -.52), (.30, -.50), (1.10, -.50), (1.10, -.52)], 20, "z")
for x, r in ((-1.2, .10), (-.9, .10), (1.05, .13)): hose("Steel", [(x, 2.6, .5), (x, 2.95, .55), (x*1.05, 3.05, .2), (x*1.05, 3.05, -.1)], r, 8, 3); rod("Bronze", (x, 2.62, .5), (x, 2.80, .52), r + .05, seg=10, bev=.015)
with fine():
    for i in range(20): box("Steel", (3.0, .03, .06), (0, -2.4 + .25*i, .5), bev=0)
    for x in both(): [rod("Steel", (x*1.66, y, 1.2), (x*1.66, y, 1.28), .05, seg=6) for y in (-2.4, -.8, .8, 2.4)]

# MESHES -------------------------------------------------------------------------------------------------------------
def material(name, col, rough, metal, glow=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if glow: compat.plug(b, "Emission").default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow
    return m
RED = (1, .028, .012)
MATS = dict(Armor=material("Armor", (.045, .052, .060), .42, .3), Frame=material("Frame", (.016, .018, .021), .42, .4), Shell=material("Shell", (.075, .085, .065), .5, .1), Steel=material("Steel", (.42, .43, .44), .25, 1), Bronze=material("Bronze", (.36, .19, .09), .3, 1), Rubber=material("Rubber", (.013, .013, .014), .6, 0),
            Ceramic=material("Ceramic", (.42, .42, .39), .4, 0), Yellow=material("Yellow", (.30, .165, .03), .5, 0), Galv=material("Galv", (.30, .31, .32), .5, .8), Pale=material("Pale", (.36, .37, .37), .5, 0), Steel_=material("Steel_", (.12, .13, .15), .35, 1), Glow=material("Glow", RED, .4, 0, 14))
wet, paint = bake.wet, bake.paint
LOOK = dict(Armor=wet(paint((.042, .050, .058), wear=.30, dirt=.45, rough=.44, metal=.25, rust=.12, edge=.03, bump=.6), .9), Frame=wet(paint((.015, .017, .020), wear=.26, dirt=.4, rough=.42, metal=.3, rust=.1, edge=.022, bump=.5), .7),
            Shell=wet(paint((.085, .095, .070), wear=.42, dirt=.65, rough=.56, rust=.45, edge=.035), .7), Steel=wet(bake.steel((.42, .43, .44), rough=.26, dirt=.5, rust=.08, edge=.02), .6), Bronze=wet(bake.steel((.38, .20, .095), rough=.3, dirt=.55, rust=0, edge=.02), .5), Rubber=wet(bake.rubber((.016, .016, .018), rough=.6, edge=.02), .6),
            Ceramic=paint((.40, .40, .37), wear=.16, dirt=.55, rough=.42, under=(.07, .07, .07), rust=0, edge=.018, bump=.4), Yellow=wet(paint((.30, .165, .03), wear=.55, dirt=.7, rough=.52, rust=.4, edge=.04), .5), Galv=bake.steel((.30, .31, .32), rough=.52, dirt=.6, rust=.3, edge=.03), Pale=wet(paint((.36, .37, .37), wear=.35, dirt=.6, rough=.5, rust=.5, edge=.04), .6))
turnround = Matrix.Rotation(pi, 4, "Z"); sc = bpy.context.scene; objs, fines, info = [], {}, {}
def mesh(name, by, raw):
    bm = bmesh.new(); names = sorted(by)
    for i, m in enumerate(names):
        me = bpy.data.meshes.new("t"); by[m].to_mesh(me); k = len(bm.faces); bm.from_mesh(me); bpy.data.meshes.remove(me); bm.faces.ensure_lookup_table()
        for f in bm.faces[k:]: f.material_index = i
    for v in bm.verts: v.co = B(v.co)
    if raw: bm.transform(turnround)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in names: me.materials.append(MATS[m])
    for p in me.polygons: p.use_smooth = True
    compat.auto_smooth(me); me.calc_loop_triangles(); o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); return o
for (p, l), by in sorted(GEO.items(), key=lambda x: (list(PROPS).index(x[0][0]), x[0][1])):
    if ONLY and p not in ONLY.split(","): continue
    raw = bool(PROPS[p].get("swap")); o = mesh(f"{p}_{l}", by, raw); me = o.data; objs.append(o)
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
    isPlain = not any(m in LOOK for m in by)
    c = info.setdefault(p, dict(place=PROPS[p]["place"], triangles=0, meshes={})); n = len(me.loop_triangles); c["triangles"] += n
    if raw: c["swap"] = True
    c["meshes"][o.name] = dict(triangles=n, size=[round(hi[0]-lo[0], 4), round(hi[2]-lo[2], 4), round(hi[1]-lo[1], 4)], center=[round((hi[0]+lo[0])/2, 4), round((hi[2]+lo[2])/2, 4), round(-(hi[1]+lo[1])/2, 4)],
        material="Neon" if "Glow" in by else "Metal" if isPlain else "SmoothPlastic", color=[255, 40, 25] if "Glow" in by else [96, 102, 110] if isPlain else [255, 255, 255], **(dict(plain=True) if isPlain else {}))
    if (p, l) in FINE and not QUICK: fines[o.name] = [mesh(o.name + "_fine", FINE[p, l], raw)]
for p, c in info.items(): print(f"  {p:12s}{c['triangles']:6d}", {n.split('_')[1]: (m['triangles'], m['size']) for n, m in c["meshes"].items()})
print("TRIANGLES", sum(c["triangles"] for c in info.values()), "MESHES", len(objs), flush=True)

if not QUICK:
    # Each stands by itself, on the ground, for the dirt in the corners.
    spots = {}
    for i, o in enumerate(objs):
        p = o.name.split("_"); key = p[0]; spots.setdefault(key, len(spots)*40.)
        o.location.x = spots[key]
        for h in fines.get(o.name, []): h.location.x = spots[key]
    bpy.context.view_layer.update()
    X = lambda k: spots.get(k, -900)
    front = lambda k, x, y, z: Matrix(((-1, 0, 0, X(k) + x), (0, 0, 1, -z), (0, 1, 0, y), (0, 0, 0, 1)))
    side = lambda k, x, y, z: Matrix(((0, 0, 1, X(k) + x), (1, 0, 0, -z), (0, 1, 0, y), (0, 0, 0, 1)))
    left = lambda k, x, y, z: Matrix(((0, 0, -1, X(k) + x), (-1, 0, 0, -z), (0, 1, 0, y), (0, 0, 0, 1)))
    def stave(k, y): a = rad(60 + 120*k); R3 = Matrix(((-cos(a), 0, sin(a)), (sin(a)*-1, 0, cos(a)), (0, 1, 0))); return Matrix.Translation((X("EonCore") + .99*sin(a), .99*cos(a), y)) @ R3.to_4x4()
    pale = (.42, .40, .34); words = [("NO STEP", front("EonDoor", -.1, -.75, -.2), .16, pale), ("DANGER  480 V", front("EonDoor", -.3, .62, -.2), .24, (.45, .07, .035)), ("CORE  1", side("EonShell", 1.6, 2.02, 0), .15, pale), ("COOLANT", side("EonStack", 2.05, 6.6, .4), .22, pale), ("COOLANT", left("EonStack", -2.05, 6.6, .4), .22, pale), ("CELL 48 V", front("EonBattery", 0, -.68, -.55), .11, (.05, .05, .05)), ("DO NOT CLIMB", front("EonMast", 0, 2.75, -1.24), .13, pale)]
    words += [("EON", stave(0, 1.70), .10, pale), ("EON", stave(2, 1.70), .10, pale)]
    words = [w for w in words if w[1].translation.x > -500]
    os.makedirs(OUT, exist_ok=True)
    bake.atlas(objs, LOOK, OUT, "Eon", SIZE, highs=fines, reach=.10, angle=60, decals=words, weight=dict(EonCore_Body=2.3, EonPlug_Body=1.6, EonCradle_Body=1.35, EonShell_Body=1.25, EonDoor_Body=1.3, EonBattery_Body=1.2, EonMast_Body=.75, EonCooler_Body=.8, EonArm_Body=.8))
    for o in objs:
        o.location.x = 0; me = o.data; first = me.materials[0]
        if "plain" not in info[o.name.split("_")[0]]["meshes"][o.name]:           # one material, or the importer cuts it up
            for q in me.polygons: q.material_index = 0
            while len(me.materials) > 1: me.materials.pop(index=len(me.materials) - 1)
    bpy.context.view_layer.update()
    if not ONLY:
        json.dump(dict(convention="Studs, Roblox axes, front -Z. A mesh goes at the prop's CFrame * CFrame.new(center). swap: it takes the CFrame and size of a part instead (Props.swap). Studio's importer turns a GLB half round about Y.", atlas="Eon", totalTriangles=sum(c["triangles"] for c in info.values()), props=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs: o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "eon.glb"), export_format="GLB", use_selection=True, export_yup=True)
if "norender" in ARGS: sys.exit()

# PICTURES --------------------------------------------------------------------------------------------------------------
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
S = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))); shown = []; TONES = {}
for o in objs: o.hide_render = True
def tone(c):
    if c not in TONES: TONES[c] = material("tone", c, .4, 0, 14)
    return TONES[c]
def stand(name, x=0, y=0, z=0, ry=0, rx=0, rz=0, only=None, glow=None, size=None, but=()):
    m = Matrix.Translation((x, y, z)) @ Euler([rad(a) for a in (rx, ry, rz)], "XYZ").to_matrix().to_4x4()
    for o in objs:
        p, l = o.name.split("_")
        if p != name or (only and l not in only) or l in but: continue
        raw = bool(PROPS[p].get("swap")); c = o.copy(); sc.collection.objects.link(c); c.hide_render = False; shown.append(c)
        k = Matrix.Diagonal([a/b for a, b in zip(size, info[p]["meshes"][o.name]["size"])] + [1]) if size else Matrix.Identity(4)
        c.matrix_world = S @ m @ k @ (Matrix.Rotation(pi, 4, "Y") if raw else Matrix.Identity(4)) @ S.inverted()
        if glow and l in ("Glow", "Port", "Lamp"): c.data = c.data.copy(); c.data.materials[0] = tone(glow)
def clear():
    for c in shown: bpy.data.objects.remove(c)
    shown.clear()
sc.render.engine = "CYCLES"; bake._gpu(sc); sc.cycles.samples = SPP; sc.cycles.use_denoising = True; compat.filmic(sc, .3)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.10, .13, .18, 1); bg.inputs[1].default_value = .8
bpy.ops.mesh.primitive_plane_add(size=300); fl = bpy.context.object; fl.data.materials.append(material("Floor", (.05, .052, .054), .45, 0))
def lamp(where, to, e, size, col=(1, 1, 1)):
    l = bpy.data.lights.new("l", "AREA"); l.energy, l.size, l.color = e, size, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); o.location = B(where); o.rotation_euler = (B(to) - B(where)).to_track_quat("-Z", "Y").to_euler(); lamps.append(o)
lamps = []
def light(k):
    """k: how large the thing is, in studs."""
    for o in lamps: bpy.data.objects.remove(o)
    lamps.clear(); e = k*k*13
    lamp((k*.9, k*1.5, -k*1.6), (0, k*.4, 0), e*1.5, k*.6, (1, .95, .88)); lamp((-k*1.7, k*.7, -k*.5), (0, k*.4, 0), e*.7, k*.8, (.7, .82, 1)); lamp((k*.5, k*1.4, k*1.7), (0, k*.5, 0), e*1.4, k*.5, (.8, .9, 1))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
def shot(name, where, to, size=(900, 900), lens=60):
    cam.lens = lens; co.location = B(where); co.rotation_euler = (B(to) - B(where)).to_track_quat("-Z", "Y").to_euler(); sc.render.resolution_x, sc.render.resolution_y = size; sc.render.filepath = os.path.join(OUT, "renders", name + ".png"); bpy.ops.render.render(write_still=True); clear()
want = lambda n: (not VIEWS or n in VIEWS.split(",")) 
CYAN, AMB, VIO = (.05, .6, 1), (1, .35, .03), (.5, .15, 1)
if want("core"): light(3); stand("EonCore"); shot("core", (2.0, 3.4, -5.6), (0, 1.2, 0), (1000, 1000), 72)
if want("cradle"):
    light(5); stand("EonCore", -2.2); stand("EonCradle", -2.2)
    for s, r in ((0, 0), (180, 0)): stand("EonShell", 2.4, ry=s)
    # open: each half leans on its foot
    for s in (0, 180):
        q = Matrix.Translation((-2.2, 0, 0)) @ Matrix.Rotation(rad(s), 4, "Y") @ Matrix.Translation((1.7, .3, 0)) @ Matrix.Rotation(rad(-18), 4, "Z") @ Matrix.Translation((-1.45, -.3, 0)); n = len(shown); stand("EonShell")
        for c in shown[n:]: c.matrix_world = S @ q @ S.inverted()
    shot("cradle", (3.0, 4.6, -10), (.1, 1.5, 0), (1300, 900), 55)
if want("stack"):
    light(14)
    for x, g in ((-4.1, CYAN), (0, AMB), (4.1, VIO)): stand("EonStack", x, glow=g)
    stand("EonEye", 0, 14, -.4); stand("EonCooler", -4.1, 8.6, 1.5); [stand("EonShell", 8.5 - 17, 0, -1.5, ry=s) for s in (0, 180)]
    for x in (-4.1, 0, 4.1): [stand("EonCable", x, .3, -4 - 4*i, only=None, glow=RED) for i in range(1)]
    shot("stack", (7, 7, -26), (-1.2, 7, 0), (1200, 1200), 48)
if want("back"): light(14); [stand("EonStack", x, glow=AMB) or stand("EonCooler", x, 8.6, 1.5) for x in (0, 4.1)]; shot("back", (-7, 9, 17), (2, 7.5, 0), (900, 1100), 50)
if want("box"):
    light(8); [stand("EonBox", x, glow=AMB) for x in (-3.4, 3.4)]; stand("EonDoor", 3.4, 3.8, -1.65); stand("EonPlug", -3.4, 3.6, -1.1, glow=AMB)
    n = len(shown); stand("EonDoor"); q = Matrix.Translation((-3.4, 3.8, -1.65)) @ Matrix.Translation((-2.15, 0, 0)) @ Matrix.Rotation(rad(-112), 4, "Y") @ Matrix.Translation((2.15, 0, 0))
    for c in shown[n:]: c.matrix_world = S @ q @ S.inverted()
    shot("box", (3.5, 6.2, -20), (-.6, 4.2, 0), (1300, 1000), 52)
if want("plug"): light(2.5); stand("EonPlug", 0, 1.0, 0, glow=AMB); stand("EonBattery", 2.6, .8, .4); shot("plug", (1.6, 2.6, -5.5), (1.0, 1.0, 0), (1100, 800), 60)
if want("arm"):
    light(9); stand("EonBox", glow=AMB); stand("EonDoor", 0, 3.8, -1.65); stand("EonArm", 4.8, 0, -1); stand("EonLowHub", 4.8, 1.5, -1)
    def limb(l, a, b, w, h):
        a, b = Vector(a), Vector(b); d = b - a; m = (a + b)/2; z = -d.normalized(); x = Vector((0, 1, 0)).cross(z).normalized(); y = z.cross(x); n = len(shown); stand(l)
        T = Matrix((x, y, z)).transposed().to_4x4(); k = Matrix.Diagonal([s/t for s, t in zip((w, h, d.length), info[l]["meshes"][l + "_Body"]["size"])] + [1])
        for c in shown[n:]: c.matrix_world = S @ Matrix.Translation(m) @ T @ k @ Matrix.Rotation(pi, 4, "Y") @ S.inverted()
        return Matrix.Translation(b) @ T
    limb("EonUpper", (4.8, 1.5, -1), (4.5, .9, -6), .85, 1.06); e = limb("EonFore", (4.5, .9, -6), (0, .9, -8.5), .62, .775)
    stand("EonElbow", 4.5, .9, -6, ry=60); stand("EonWrist", 0, .9, -8.5, ry=60)
    for i in range(3):
        n = len(shown); stand("EonClaw"); q = e @ Matrix.Rotation(rad(120*i), 4, "Z") @ Matrix.Translation((0, .3, -.3)) @ Matrix.Rotation(rad(24), 4, "X") @ Matrix.Translation((0, 0, -.75))
        for c in shown[n:]: c.matrix_world = S @ q @ Matrix.Rotation(pi, 4, "Y") @ S.inverted()
    stand("EonHighHub", 0, 8.6, -.6)
    for x, y in ((-1.3, 5.7), (1.3, 5.7), (0, 3.7)): stand("EonBolt", x, y, -1.8); stand("EonBoltHead", x, y, -1.8, ry=90)
    shot("arm", (10, 7, -19), (1.2, 3, -3), (1300, 900), 50)
if want("gear"):
    light(6); stand("EonPost", -5.2); stand("EonSwitch", -2.8); stand("EonBoltHead", -2.8, 3.0, 0, rz=90); stand("EonBattery", -.2, .8, 0); stand("EonFuse", 2.6, 2.2, 0); stand("EonPlate", 5.6, 1.1, 0)
    [stand("EonCable", -4 + 4*i, .26, -2.6, ry=90, only=["Body"] if i < 1 else None, glow=CYAN) for i in range(4)]
    shot("gear", (1.5, 4.6, -15), (.6, 1.3, 0), (1500, 800), 52)
if want("mast"): light(20); stand("EonMast"); stand("EonMastHead", 0, 18.8, -1.9); shot("mast", (9, 7, -34), (0, 11.5, 0), (700, 1300), 50)
if want("masthead"): light(8); stand("EonMast", 0, -15); stand("EonMastHead", 0, 3.8, -1.9); shot("masthead", (7, 5, -14), (0, 3.4, 0), (900, 900), 60)
