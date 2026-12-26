"""The town's vehicles (Samuel, Dec 26: "replace each town car with a sci-fi or military vehicle", working doors, matching the game):
an interceptor, a scout with a bed, a six-wheeled carrier and a rover with a canopy that lifts.

Each is a solid cut open: the hull less its cabin, its wheel wells, its windows and its doorways. A door is the piece that was cut
out of the doorway, a little smaller, so it fits. Studs, front +Z, left +X, the floor at y 0 (shapes.py turns it round)."""
import sys
from shapes import *
GAP = .035
VENTS = True  # Samuel, Dec 26
# ---------------------------------------------------------------- carving
MATS_ = [bpy.data.materials.new(f"w{i}") for i in range(4)]            # 0 coat, 1 inside, 2 jamb, 3 second coat
def thing(bm, k):
    me = bpy.data.meshes.new("t"); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces: f.material_index = k
    bm.to_mesh(me); bm.free()
    for i in range(4): me.materials.append(bpy.data.materials[f"w{i}"])
    o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o); return o
def hull(pts, k=0):
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=D(1.2), verts=bm.verts, edges=bm.edges); return thing(bm, k)
sym = lambda pts: [(s * x, y, z) for x, y, z in pts for s in (-1, 1)]
def side(P, x0, x1, k=2, grow=0):
    """The outline [(z, y)] through from x0 to x1."""
    if grow:
        c = (sum(p[0] for p in P) / len(P), sum(p[1] for p in P) / len(P)); L = []
        for z, y in P: d = V((z - c[0], y - c[1])); d = d * (1 + grow * 1.3 / max(d.length, .1)); L.append((c[0] + d.x, c[1] + d.y))
        P = L
    bm = bmesh.new(); a = [bm.verts.new((x0, y, z)) for z, y in P]; b = [bm.verts.new((x1, y, z)) for z, y in P]; n = len(P)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
    return thing(bm, k)
def back(P, z0, z1, k=2):
    bm = bmesh.new(); a = [bm.verts.new((x, y, z0)) for x, y in P]; b = [bm.verts.new((x, y, z1)) for x, y in P]; n = len(P)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
    return thing(bm, k)
def well(z, y, r, x0, x1, n=16):
    return side([(z + r * math.cos(2 * PI * i / n), y + r * math.sin(2 * PI * i / n)) for i in range(n)], x0, x1, 1)
def slab(quad, d, k=2):
    q = [V(p) for p in quad]; n = (q[1] - q[0]).cross(q[2] - q[0]).normalized(); return hull([tuple(p + n * a) for p in q for a in (-d, d)], k)
def boo(a, b, how):
    q = a.modifiers.new("b", "BOOLEAN"); q.object = b; q.operation = how; q.solver = "EXACT"
    me = bpy.data.meshes.new_from_object(a.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(a)
    o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o); return o
def copy(o): c = o.copy(); c.data = o.data.copy(); bpy.context.scene.collection.objects.link(c); return c
def less(o, L):
    for c in L: o = boo(o, c, "DIFFERENCE")
    return o
def plus(o, L):
    for c in L: o = boo(o, c, "UNION")
    return o
COAT = ["Night"]
def lay(o, layers=None, soft=16):
    layers = layers or (COAT[0], "Dark", "Rubber", "Plate2")
    me = o.data; bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4]); bm.to_mesh(me); bm.free(); me.calc_normals()
    at_v = defaultdict(list)
    for p in me.polygons:
        for v in p.vertices: at_v[v].append(p)
    for k, layer in enumerate(layers):
        P, N, F = [], [], []
        for p in me.polygons:
            if p.material_index != k or p.area < 1e-7: continue
            f = []
            for v in p.vertices:
                n = sum((q.normal * q.area for q in at_v[v] if q.normal.angle(p.normal, 0) < D(soft)), V()); P.append(me.vertices[v].co.copy()); N.append(n.normalized() if n.length else p.normal); f.append(len(P) - 1)
            F.append(f)
        if F: emit(layer, P, N, F); PROPS[ORDER[-1]]["prims"][-1].planes = None
def flat(a, b, c):
    """x on the plane through three points (x, y, z), for a z and a y."""
    a, b, c = V(a), V(b), V(c); n = (b - a).cross(c - a); return lambda z, y: a.x - (n.y * (y - a.y) + n.z * (z - a.z)) / n.x
def pane(P, x, off=-.09, t=.03): solid("Glass", [(x(z, y) + off + d, y, z) for z, y in P for d in (0, t)], 0)
def screen(quad, inn=.07):
    q = [V(p) for p in quad]; n = (q[1] - q[0]).cross(q[2] - q[0]).normalized(); mid = sum(q, V()) / len(q)
    if n.dot(V((0, 1, 0))) < 0: n = -n
    solid("Glass", [tuple(p - n * a) for p in q for a in (inn, inn + .03)], 0)
def boxed(inn, zs, y, r, x):
    """The cabin keeps clear of the wheel wells: a wall stands between them."""
    return [less(o, [well(z, y, r + .12, *w) for z in zs for w in ((x - .12, 5), (-5, .12 - x))]) for o in inn]
def said(name, o):
    v = [tuple(q.co) for q in o.data.vertices]; print("CUT", name, len(o.data.polygons), [round(min(q[k] for q in v), 2) for k in range(3)], [round(max(q[k] for q in v), 2) for k in range(3)], flush=True) if v else print("CUT", name, "EMPTY", flush=True)
def clean():
    for o in list(bpy.context.scene.collection.objects): bpy.data.objects.remove(o)

# ---------------------------------------------------------------- what they share
def seat(x, y, z, w=1.35):
    box("Dark", (x, y - .16, z), (w * .8, .2, 1.3), .02); box("Pad", (x, y, z), (w, .22, 1.5), .07)
    for q in (-1, 1): box("Pad", (x + q * w * .43, y + .10, z), (.2, .2, 1.4), .06)
    with at(mv(x, y + .1, z - .78), rx(-10)):
        box("Pad", (0, .78, 0), (w * .95, 1.5, .24), .08); box("Dark", (0, .78, -.15), (w * .8, 1.35, .08), .02); box("Pad", (0, 1.72, .02), (w * .5, .34, .2), .06)
        for q in (-1, 1): box("Pad", (q * w * .42, .75, .1), (.18, 1.25, .2), .06); box("Strap", (q * w * .2, .8, .125), (.10, 1.4, .02), 0)
def dash(z, y, w, deep=.7, drive=1.2):
    """Runs across under the screen, its face towards the seats (-z)."""
    xp("Dark", [(z, y - .55), (z + deep, y - .8), (z + deep, y + .08), (z + deep * .5, y + .12), (z + .05, y)], -w, w, .03)
    with at(mv(drive, y - .22, z - .03), rx(-8)):
        box("Dark", (0, .02, .0), (1.25, .46, .1), .03); box("Screen", (0, .02, -.055), (1.1, .34, .02), 0)
        for i in range(5): box("Pixel", (-.42 + i * .21, -.05 + .04 * (i % 3), -.07), (.13, .035 + .02 * (i % 2), .008), 0)
    if not drive: a_ = .95
    else: a_ = 0
    box("Screen", (a_, y - .24, z - .03), (.72, .44, .03), .01); box("Pixel", (a_, y - .16, z - .05), (.5, .03, .008), 0); box("Amberlight", (a_, y - .32, z - .05), (.3, .03, .008), 0)
    for i in range(6): box("Steel", (-drive - .5 + i * .17, y - .2, z - .02), (.07, .12, .06), 0)
    bar("Dark", (drive, y - .4, z + .1), (drive, y - .16, z - .62), .06, 6)
    with at(mv(drive, y - .13, z - .66), rx(-68)):                # a yoke, not a wheel
        tube("Rubber", [(-.42, .28, 0), (-.5, .1, 0), (-.5, -.16, 0), (-.34, -.3, 0), (.34, -.3, 0), (.5, -.16, 0), (.5, .1, 0), (.42, .28, 0)], .06, 6, .08, 2, True); box("Dark", (0, -.08, 0), (.5, .3, .1), .03)
def wheel(name, r, w, road=False):
    start(name, mesh={}, default="Rubber", room=dict(Rubber=1.3), note="A left one about its own hub: its outside towards -X in the game.")
    h = w / 2; q = r / 1.25
    with at(AX):
        lathe("Tyre", [(r * .60, -h * .8), (r * .66, -h * .98), (r * .84, -h), (r * .95, -h * .86), (r * .965, 0), (r * .95, h * .86), (r * .84, h), (r * .66, h * .98), (r * .60, h * .8)], 24, 0)
        lathe("Plate2", [(r * .60, h * .8), (r * .635, h * .93), (r * .58, h * .97), (r * .54, h * .55), (r * .36, h * .40)], 24, 0); lathe("Dark", [(r * .36, h * .40), (r * .30, h * .85), (r * .12, h * .95), (0, h * .95)], 12, 0)
        lathe("Dark", [(0, -h * .7), (r * .58, -h * .7), (r * .60, -h * .8)], 14, 0)
        for i in range(6):
            with at(ry(60 * i)): solid("Plate2", [(a, y, z) for a, z in ((-.13 * q, r * .26), (.13 * q, r * .26), (.10 * q, r * .57), (-.10 * q, r * .57)) for y in (h * .42, h * .78)], .015)
        for i in range(0 if road else 14):
            for s in (-1, 1):
                with at(ry(360 / 14 * (i + (0 if s > 0 else .5))), mv(0, 0, r * .95), rz(s * 20)):
                    solid("Tyre", [(a * q, s * y, z) for a, y, z in ((-.12, h * .02, .05 * r), (.12, h * .02, .05 * r), (.13, h * .95, .035 * r), (-.13, h * .95, .035 * r), (-.15, 0, -.06 * r), (.15, 0, -.06 * r), (.16, h * 1.02, -.07 * r), (-.16, h * 1.02, -.07 * r))], 0)
    if road:
        with at(AX):
            lathe("Tyre", [(r * .95, -h * .8), (r * .99, -h * .62), (r, 0), (r * .99, h * .62), (r * .95, h * .8)], 28, 0)
            lathe("Plate2", [(r * .60, h * .99), (r * .60, h * 1.04), (r * .42, h * 1.10), (r * .40, h * .8)], 28, 0)          # a cover over most of the rim
            with baked():
                for q in (-.45, -.15, .15, .45): lathe("Hole", [(r * .985, h * q - .02), (r * 1.004, h * q - .015), (r * 1.004, h * q + .015), (r * .985, h * q + .02)], 48, 0)
                for i in range(40):
                    with at(ry(9 * i), mv(0, 0, r * .995), rz(24 if i % 2 else -24)): box("Hole", (0, h * (.55 if i % 2 else -.55), 0), (.025, h * .6, .03), 0)
def lines(prop, flank=(), top=(), long=(), bolts_=(), far=4):
    """Baked on: seams down the flanks at each z (from y to y), across the top at each z, along the top at each x; bolts beside them."""
    sk = Skin(prop, [COAT[0]]); own = sk.hit
    def near(p, d, far=6):                                  # only what faces the way it is looked at: nothing through an opening
        h = own(p, d, far); return h if h and h[1].dot(V(d).normalized()) < -.3 and (abs(V(d).x) < .5 or abs(h[0].x) > 1.7) and (abs(V(d).y) < .5 or h[0].y > 2.3) else None
    sk.hit = near
    with baked():
        for z, y0, y1 in flank:
            for s in both():
                ribbon("Hole", sk, [(5, y0, z), (5, y1, z)], (-1, 0, 0), .035, .008, .15, far=far)
                n = max(2, int((y1 - y0) / .4))
                for i in range(n):
                    for q in (-.13, .13): spot("Steel", sk, (5, y0 + (y1 - y0) * (i + .5) / n, z + q), (-1, 0, 0), .035, .02, 6, far=far)
        for z, x in top: ribbon("Hole", sk, [(-x, 9, z), (x, 9, z)], (0, -1, 0), .035, .008, .2, far=8)
        for x, z0, z1 in long:
            for s in both(): ribbon("Hole", sk, [(x, 9, z0), (x, 9, z1)], (0, -1, 0), .03, .008, .2, far=8)
        for x, z in bolts_:
            for s in both(): spot("Steel", sk, (x, 9, z), (0, -1, 0), .04, .02, 6, far=8)
def number(text, x, z, y, tall, s):
    if s > 0: word(text, "r", x, (z, y), tall, (.62, .60, .52))
    else:
        with at(mv(0, 0, 2 * z) @ M.Diagonal(V((1, 1, -1, 1)))): word(text, "r", x, (z, y), tall, (.62, .60, .52))
def lampbar(x, y, z, w, front=True):
    box("Dark", (x, y, z), (w + .12, .26, .12), .03); box("Glow" if front else "Tail", (x, y, z + (.065 if front else -.065)), (w, .10, .03), 0)
def bumper(z, y, w, front=True):
    q = 1 if front else -1
    solid("Dark", [(s * w, y + a, z) for s in (-1, 1) for a in (-.32, .3)] + [(s * w * .82, y + a, z + q * .42) for s in (-1, 1) for a in (-.26, .22)], .04)
    for x in (-w * .55, w * .55): box("Steel", (x, y - .06, z + q * .44), (.14, .34, .12), .02)
    with baked(): bolts("f" if front else "b", z + q * .42, [(x, y + .1) for x in (-w * .35, -w * .2, w * .2, w * .35)], .045, "Steel", .02)
def chassis(z0, z1, y, axles, x=1.2, r=.17):
    for s in both(): xp("Dark", [(z0, y - .2), (z1, y - .2), (z1, y + .2), (z0, y + .2)], x - .16, x + .16, 0)
    for z, h, wx in axles:
        with at(mv(0, h, z), AX): lathe("Dark", [(r, -wx), (r, -.7), (.40, -.45), (.40, .45), (r, .7), (r, wx)], 8, 0)
        for s in both(): bar("Steel", (x + .3, h, z + .3), (x + .25, y + .9, z + .5), .10, 7); bar("Dark", (x - .1, y, z + 1.3), (wx - .3, h, z), .08, 5)
def handle(P, x, z, y):
    pl("Dark", "r", x, (z - .34, y - .13, z + .34, y + .13), .02, .01, .04); tube("Steel", [(x, y, z - .24), (x + .10, y, z - .22), (x + .10, y, z + .22), (x, y, z + .24)], .032, 5, .04, 1)
def lining(x, z0, z1, y0, y1):
    """The inside of a door: a padded panel, a rest for the arm, a pull."""
    box("Pad", (x, (y0 + y1) / 2, (z0 + z1) / 2), (.08, y1 - y0, z1 - z0), .03); box("Rubber", (x - .14, y1 - .22, (z0 + z1) / 2), (.26, .14, (z1 - z0) * .7), .04)
    tube("Steel", [(x - .03, y1 - .04, z1 - .7), (x - .15, y1 - .02, z1 - .65), (x - .15, y1 - .02, z1 - .25), (x - .03, y1 - .04, z1 - .2)], .03, 5, .04, 1)
def antenna(x, y, z, h):
    cyl("Dark", "t", (x, y, z), .10, .16, 8, .02); bar("Rubber", (x, y + .1, z), (x, y + h, z - h * .12), .025, 4)
def door(name, s, body, hinge, seat_, dress, note):
    """The piece `body`, drawn for the left; the right one is its mirror."""
    start(name, mesh={}, hinge=hinge, seat=seat_, note=note)
    with at(M.Identity(4) if s > 0 else MX): lay(copy(body)); dress()
turned = lambda x, y, z: [-x, y, -z]

# ================================================================ the interceptor: low, all wedge, two doors that go up and forward
def interceptor():
    COAT[0] = "Night"; N = "Interceptor"; WZ, WY, WR = 4.15, 1.22, 1.22
    low = sym([(1.7, .95, 6.0), (2.05, 1.25, 6.45), (2.35, 1.85, 6.5), (2.75, 2.55, 5.3), (2.95, 1.2, 3.0), (3.05, 2.35, 2.6), (2.80, 3.0, 2.6), (3.05, 2.5, -4.4), (2.82, 3.35, -4.6), (2.7, 3.35, -6.0), (2.7, 2.6, -6.45), (2.3, 1.2, -6.2), (2.95, 1.1, -3.0)])
    top = sym([(2.52, 2.75, 3.2), (2.46, 3.2, -5.3), (1.92, 4.62, .35), (1.86, 4.68, -2.3)])
    inn = [hull(sym([(2.66, 1.35, 2.7), (2.66, 1.35, -2.9), (2.62, 2.75, 2.7), (2.62, 3.0, -2.9)]), 1), hull(sym([(2.32, 2.6, 3.0), (2.28, 2.9, -3.9), (1.78, 4.48, .28), (1.72, 4.54, -2.2)]), 1)]
    sx = flat((2.52, 2.75, 3.2), (2.46, 3.2, -5.3), (1.89, 4.65, -1.0))
    DO = [(2.45, 1.5), (2.75, 2.85), (.55, 4.36), (-1.0, 4.44), (-1.45, 3.1), (-1.3, 1.5)]
    W1 = [(2.05, 3.12), (.42, 4.2), (-.86, 4.26), (-1.18, 3.2)]; W2 = [(-1.72, 3.25), (-1.35, 4.28), (-2.35, 4.32), (-3.7, 3.5)]
    F = lambda x, t: (x, 2.75 + 1.87 * t, 3.2 - 2.85 * t); R = lambda x, t: (x, 3.2 + 1.48 * t, -5.3 + 3.0 * t)
    WF = [F(-2.15, .14), F(2.15, .14), F(1.76, .93), F(-1.76, .93)]; WB = [R(-1.95, .3), R(1.95, .3), R(1.7, .9), R(-1.7, .9)]
    whole = plus(hull(low), [hull(top)])
    glass = [side(W1, 1.2, 4), side(W1, -4, -1.2), side(W2, 1.2, 4), side(W2, -4, -1.2), slab(WF, .5), slab(WB, .5)]
    wells = [well(z, WY, 1.46, *x) for z in (WZ, -WZ) for x in ((1.75, 4), (-4, -1.75))]
    inn = boxed(inn, (WZ, -WZ), WY, 1.46, 1.75); open_ = less(whole, inn + wells + glass)
    way = side(DO, 1.3, 4); leaf = less(boo(copy(open_), side(DO, 1.3, 4, 2, -GAP), "INTERSECT"), [])
    body = less(open_, [way, side(DO, -4, -1.3)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.52, y=WY, z=[-WZ, WZ]), seats=dict(driver=turned(1.2, 2.0, .3), passenger=turned(-1.2, 2.0, .3)), note="Without doors and wheels.")
    lay(body); screen(WF); screen(WB)
    for s in both(): pane(W2, sx)
    chassis(-5.6, 5.4, 1.0, [(WZ, WY, 2.2), (-WZ, WY, 2.2)], 1.3)
    pl("Rubber", "t", 1.35, (-2.55, -2.8, 2.55, 2.6), .03, 0)
    seat(1.2, 1.85, .1); seat(-1.2, 1.85, .1); dash(2.0, 2.85, 2.3); box("Dark", (0, 1.75, .3), (.7, .75, 3.0), .06); box("Screen", (0, 2.14, .9), (.4, .03, .5), 0)
    box("Dark", (0, 2.2, -2.55), (4.6, 1.7, .5), .06)
    for x in (-1.4, 0, 1.4): box("Plate2", (x, 2.6, -2.27), (1.0, .7, .08), .03)
    # armour: plates that stand off the skin, a splitter, skirts
    solid("Plate2", [(s * x, y, z) for s in (-1, 1) for x, y, z in ((2.2, .72, 6.25), (2.3, .95, 6.75), (2.75, .72, 5.6), (2.75, .95, 5.7))], .03)
    for s in both():
        solid("Plate2", [(x, y, z) for z in (2.35, -2.6) for x, y in ((2.75, .8), (3.12, .95), (3.16, 1.42), (2.9, 1.42))], .04)
        # hood bulges: they rise out of the hood and run back into it at both ends
        solid("Plate2", [(x, y, z) for x in (1.0, 2.2) for y, z in ((2.84, 3.5), (2.50, 5.45), (2.26, 5.78), (2.60, 3.5), (2.10, 5.78))] + [(x, y, z) for x in (1.12, 2.08) for y, z in ((3.0, 3.95), (2.74, 5.15))], .02)
        if VENTS:
            with at(mv(1.6, 2.885, 4.55), rx(12)):
                box("Hole", (0, .0, 0), (.80, .03, 1.02), 0)
                for q in range(5):
                    with at(mv(0, .02, -.42 + q * .21), rx(-24)): box("Plate2", (0, 0, 0), (.82, .035, .16), .01)
        solid("Plate2", [(2.72, 3.25, -3.2), (2.72, 3.25, -6.1), (2.42, 3.95, -5.3), (2.42, 3.95, -6.35), (2.86, 3.2, -3.2), (2.86, 3.2, -6.1), (2.56, 3.95, -5.3), (2.56, 3.95, -6.35)], .03)            # fins
        # the lamps: a deep frame on the nose, two bright bars set back in it
        for y in (1.34, 1.78): box("Dark", (1.55, y, 6.52), (1.30, .07, .26), .02)
        for x in (.93, 2.17): box("Dark", (x, 1.56, 6.52), (.07, .50, .26), .02)
        box("Dark", (1.55, 1.56, 6.46), (1.26, .44, .12), .01)
        box("Glow", (1.55, 1.65, 6.535), (1.12, .12, .03), 0); box("Glow", (1.55, 1.47, 6.535), (1.12, .05, .03), 0)
        for i in range(3): box("Dark", (2.98, 2.0 + i * .2, -2.75), (.12, .08, 1.0), .02)
        cyl("Dark", "b", (1.2, 1.35, -6.35), .26, .3, 10, .03); cyl("Hole", "b", (1.2, 1.35, -6.655), .19, .02, 10, 0)
        box("Dark", (2.62, 3.25, 2.55), (.5, .12, .2), .03); box("Dark", (2.95, 3.32, 2.5), (.42, .3, .24), .05)
    box("Tail", (0, 2.95, -6.34), (4.6, .10, .12), 0); box("Dark", (0, 2.7, -6.42), (4.9, .22, .1), .03)
    solid("Dark", [(s * x, y, z) for s in (-1, 1) for x, y, z in ((2.45, 3.92, -5.4), (2.45, 3.92, -6.35), (2.45, 4.02, -5.5), (2.45, 4.04, -6.4))], .02)                               # wing
    box("Dark", (0, 4.72, -1.0), (2.2, .16, .5), .05); 
    for x in (-.7, .7): box("Alert", (x, 4.80, -1.0), (.6, .10, .34), .02)
    antenna(-1.3, 4.6, -2.1, 2.2)
    def dress():
        pane(W1, sx); handle(DO, 3.03, -.85, 2.55); lining(2.62, -.95, 2.2, 1.65, 2.75)
        solid("Plate2", [(3.0, 1.55, 2.2), (3.0, 1.55, -1.1), (3.10, 1.6, 2.1), (3.10, 1.6, -1.0), (3.05, 2.15, 2.3), (3.05, 2.15, -1.2), (3.13, 2.1, 2.2), (3.13, 2.1, -1.1)], .02)
    for s, n in ((1, "L"), (-1, "R")):
        door(N + "Door" + n, s, leaf, dict(pivot=turned(s * 2.75, 2.9, 2.6), axis=[-.92, -s * .36, 0], degrees=68), turned(s * 1.2, 2.0, .3), dress, "Goes up and forward."); PROPS[ORDER[-1]]["n"] = 1
    lines(N + "Body", [(-2.95, 1.3, 3.2), (-5.6, 1.7, 2.9)], [(4.9, 2.4), (3.3, 2.4), (-5.6, 2.3)], [(2.45, 3.4, 5.6)], [(2.3, 5.0), (2.3, 4.0), (.5, 3.2), (1.5, 3.2)])
    wheel(N + "Wheel", WR, 1.0, True); clean()

# ================================================================ the scout: high, square, a bed behind, the spare on its back
def scout():
    COAT[0] = "Field"; N = "Scout"; WZ, WY, WR = 4.05, 1.55, 1.55
    low = sym([(2.3, 2.1, 6.2), (2.45, 2.6, 6.4), (2.45, 3.5, 6.3), (2.65, 3.95, 2.9), (2.85, 2.0, 3.0), (2.95, 3.2, 3.0), (2.95, 3.2, -5.6), (2.75, 3.95, -5.8), (2.7, 3.95, -6.3), (2.8, 2.4, -6.35), (2.6, 1.95, -6.0), (2.85, 1.95, -3.0)])
    top = sym([(2.65, 3.7, 3.0), (2.65, 3.7, -1.25), (2.32, 6.15, 1.75), (2.32, 6.2, -1.1), (2.2, 6.3, 1.4), (2.2, 6.32, -.8)])
    inn = [hull(sym([(2.6, 2.3, 2.75), (2.6, 2.3, -1.0), (2.5, 3.9, 2.75), (2.5, 3.9, -1.0)]), 1), hull(sym([(2.47, 3.6, 2.8), (2.47, 3.6, -1.05), (2.16, 6.08, 1.62), (2.16, 6.12, -.95)]), 1)]
    bed = hull(sym([(2.5, 3.0, -1.55), (2.5, 3.0, -6.1), (2.5, 5.0, -1.55), (2.5, 5.0, -6.1)]), 1)
    sx = flat((2.65, 3.7, 3.0), (2.65, 3.7, -1.25), (2.32, 6.17, 0))
    DO = [(2.35, 2.45), (2.55, 3.95), (1.55, 5.95), (-.75, 5.98), (-.8, 2.45)]
    W1 = [(2.12, 4.2), (1.36, 5.72), (-.5, 5.74), (-.52, 4.2)]
    F = lambda x, t: (x, 3.7 + 2.45 * t, 3.0 - 1.25 * t)
    WF = [F(-2.3, .17), F(2.3, .17), F(2.08, .9), F(-2.08, .9)]; WB = [(-1.5, 4.5, -1.2), (1.5, 4.5, -1.2), (1.4, 5.6, -1.16), (-1.4, 5.6, -1.16)]
    whole = plus(hull(low), [hull(top)])
    glass = [side(W1, 1.6, 4), side(W1, -4, -1.6), slab(WF, .5), slab(WB, .4)]
    wells = [well(z, WY + .1, 1.9, *x) for z in (WZ, -WZ) for x in ((1.6, 4), (-4, -1.6))]
    inn = boxed(inn, (WZ, -WZ), WY + .1, 1.9, 1.6); bed = boxed([bed], (WZ, -WZ), WY + .1, 1.9, 1.6)[0]; open_ = less(whole, inn + [bed] + wells + glass)
    leaf = boo(copy(open_), side(DO, 1.7, 4, 2, -GAP), "INTERSECT"); body = less(open_, [side(DO, 1.7, 4), side(DO, -4, -1.7)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.55, y=WY, z=[-WZ, WZ]), seats=dict(driver=turned(1.2, 3.1, .35), passenger=turned(-1.2, 3.1, .35)), note="Without doors and wheels.")
    lay(body); screen(WF)
    solid("Glass", [(x, y, z) for x, y in ((-1.5, 4.5), (1.5, 4.5), (1.4, 5.6), (-1.4, 5.6)) for z in (-1.13, -1.10)], 0)
    chassis(-6.0, 6.0, 1.75, [(WZ, WY, 2.2), (-WZ, WY, 2.2)], 1.2, .2)
    pl("Rubber", "t", 2.3, (-2.5, -.9, 2.5, 2.7), .03, 0)
    seat(1.2, 2.95, .1); seat(-1.2, 2.95, .1); dash(1.95, 3.95, 2.35); box("Dark", (0, 2.7, .5), (.7, .7, 2.6), .06)
    bar("Steel", (.1, 3.0, 1.1), (.16, 3.7, 1.0), .035, 5); cyl("Rubber", "t", (.16, 3.7, 1.0), .09, .14, 8, .02)
    bumper(6.3, 2.35, 2.75); bumper(-6.35, 2.3, 2.6, False)
    # the grille, lamps behind a guard
    box("Dark", (0, 3.12, 6.36), (5.0, .46, .16), .04); box("Glow", (0, 3.12, 6.45), (4.5, .07, .03), 0)
    solid("Plate2", [(q * x, y, z) for q in (-1, 1) for x, y, z in ((2.35, 3.36, 6.3), (2.2, 3.36, 6.62), (2.4, 3.6, 6.2), (2.2, 3.62, 6.35))], .03); solid("Plate2", [(q * x, y, z) for q in (-1, 1) for x, y, z in ((2.35, 2.62, 6.36), (2.1, 2.62, 6.6), (2.35, 2.88, 6.36), (2.1, 2.86, 6.66))], .03)
    for s in both():
        box("Glow", (1.95, 3.12, 6.47), (.62, .24, .05), .01)
        solid("Dark", [(1.2 + d, y, z) for d in (0, .16) for y, z in ((2.1, 6.75), (2.1, 6.95), (3.0, 6.95), (3.85, 6.5), (3.85, 6.3), (3.0, 6.72))], .03)
        # wings bolted over the wheels
        for z in (WZ, -WZ):
            A = [(z + 1.98 * math.cos(D(a)), WY + .1 + 1.98 * math.sin(D(a))) for a in (12, 48, 90, 132, 168)]; B = [(z + 2.16 * math.cos(D(a)), WY + .1 + 2.14 * math.sin(D(a))) for a in (168, 132, 90, 48, 12)]
            for i in range(4): xp("Plate2", [A[i], A[i + 1], B[3 - i], B[4 - i]], 2.6, 3.18, .03)
        solid("Dark", [(x, y, z) for z in (1.9, -1.9) for x, y in ((2.7, 1.72), (3.2, 1.72), (3.2, 1.9), (2.7, 1.95))], .03)       # step
        solid("Plate2", [(2.55, y, z) for y in (3.98, 4.3) for z in (-1.6, -6.2)] + [(2.78, y, z) for y in (3.94, 4.26) for z in (-1.6, -6.2)], .03)
        box("Tail", (2.55, 3.4, -6.36), (.22, .7, .06), 0); box("Dark", (3.15, 4.75, 2.35), (.5, .5, .2), .05); bar("Dark", (2.6, 4.4, 2.5), (3.1, 4.6, 2.4), .05, 5)
        tube("Dark", [(2.35, 4.2, -1.75), (2.2, 6.2, -1.75), (2.0, 6.42, -1.75), (0, 6.42, -1.75)], .11, 7, .25, 3); bar("Dark", (2.25, 6.0, -1.75), (2.4, 4.2, -4.4), .09, 6)
        tube("Dark", [(2.05, 6.30, 1.35), (2.05, 6.55, 1.2), (2.05, 6.55, -.7), (2.05, 6.30, -.85)], .06, 5, .1, 2)
        for x in (1.6, .55): box("Dark", (x, 6.62, 1.55), (.9, .34, .26), .05); box("Glow", (x, 6.62, 1.69), (.72, .18, .03), 0)
        solid("Dark", [(2.55, 4.1, 2.9), (2.8, 4.1, 2.9), (2.55, 6.6, 1.6), (2.75, 6.6, 1.6), (2.55, 4.1, 2.65), (2.8, 4.1, 2.65), (2.55, 6.6, 1.38), (2.75, 6.6, 1.38)], .03) if False else None
    for z in (.9, .2, -.5): bar("Dark", (-2.05, 6.55, z), (2.05, 6.55, z), .045, 5)
    box("Plate2", (-.6, 6.85, .2), (2.2, .5, 1.3), .06); box("Strap", (-.6, 6.86, .2), (.14, .53, 1.33), 0); box("Strap", (.1, 6.86, .2), (.14, .53, 1.33), 0)
    # in the bed: two cans, a crate; behind it the spare
    for z in (-1.95, -2.5): box("Plate2", (1.8, 3.85, z), (1.1, 1.6, .42), .07); box("Dark", (1.8, 4.72, z), (.5, .14, .1), .02)
    box("Case", (-1.2, 3.62, -2.7), (2.0, 1.2, 1.8), .05)
    for x in (-1.8, -.6): box("Steel", (x, 3.95, -1.78), (.2, .3, .06), .01)
    with at(mv(0, 3.75, -6.6), rx(-90)): lathe("Tyre", [(.8, -.35), (1.45, -.4), (1.5, 0), (1.45, .4), (.8, .35)], 22, .04); lathe("Plate2", [(0, .1), (.5, .12), (.8, .35)], 14, 0)
    antenna(-2.3, 4.0, -1.9, 4.2)
    with baked():
        for z in range(8): pl("Dark", "t", 3.0, (-2.45, -5.9 + z * .56, 2.45, -5.8 + z * .56), .02, 0)
    def dress():
        pane(W1, sx); handle(DO, 2.93, -.42, 3.45); lining(2.52, -.6, 2.1, 2.6, 3.8)
        solid("Plate2", [(2.86, 2.55, 2.1), (2.86, 2.55, -.6), (3.0, 2.6, 2.0), (3.0, 2.6, -.5), (2.92, 3.12, 2.1), (2.92, 3.12, -.6), (3.05, 3.08, 2.0), (3.05, 3.08, -.5)], .02)
        for y in (2.8, 3.7): box("Dark", (2.95, y, 2.22), (.12, .3, .22), .03)
    for s, n in ((1, "L"), (-1, "R")):
        door(N + "Door" + n, s, leaf, dict(pivot=turned(s * 2.9, 3.2, 2.4), axis=[0, 1, 0], degrees=-66 * s), turned(s * 1.2, 3.1, .35), dress, "Hinged at its front edge.")
    lines(N + "Body", [(-1.4, 2.1, 3.8), (-5.95, 2.2, 3.8)], [(5.6, 2.2), (3.4, 2.4)], [(1.55, 3.5, 6.1)], [(2.2, 5.8), (2.2, 4.8), (2.2, 3.7), (.6, 3.6), (1.2, 3.6)])
    wheel(N + "Wheel", WR, 1.15); clean()

# ================================================================ the carrier: one tall faceted box on six wheels, cab doors and two at the back
def carrier():
    COAT[0] = "Ash"; N = "Carrier"; AXL, WY, WR = (4.35, -1.55, -4.75), 1.4, 1.4
    low = sym([(1.9, 1.7, 5.9), (2.5, 2.6, 6.45), (2.6, 3.4, 6.3), (2.2, 5.9, 3.3), (2.05, 6.35, 2.7), (3.1, 3.5, 3.6), (3.1, 3.5, -6.0), (2.45, 1.5, 3.5), (2.45, 1.5, -5.7), (2.2, 6.35, -5.9), (2.2, 6.4, -2), (3.0, 3.6, -6.4), (2.5, 2.0, -6.4), (2.2, 6.0, -6.35)])
    inn = [hull(sym([(2.75, 3.5, 4.9), (2.75, 3.5, -6.15), (2.3, 2.1, 3.9), (2.3, 2.1, -6.2), (1.98, 5.8, 3.05), (1.95, 6.15, 2.5), (1.98, 6.18, -6.1)]), 1)]
    sx = flat((3.1, 3.5, 3.6), (3.1, 3.5, -6.0), (2.2, 6.37, -2))
    DO = [(3.5, 2.55), (3.55, 3.6), (2.75, 5.75), (.85, 5.85), (.75, 2.55)]
    W1 = [(3.12, 4.2), (2.62, 5.4), (1.3, 5.45), (1.28, 4.2)]; SL = [[(z, 4.75), (z - .1, 5.25), (z - 1.1, 5.25), (z - 1.1, 4.75)] for z in (-.6, -2.4, -4.2)]
    F = lambda x, t: (x, 3.4 + 2.5 * t, 6.3 - 3.0 * t)
    WF = [[F(s * .16, .36), F(s * 2.15, .36), F(s * 1.95, .86), F(s * .16, .86)] for s in (-1, 1)]
    RD = [(.02, 2.35), (2.0, 2.35), (2.35, 3.6), (1.85, 5.7), (.02, 5.7)]
    glass = [side(W1, 1.4, 4.5), side(W1, -4.5, -1.4)] + [side(q, a, b) for q in SL for a, b in ((1.4, 4.5), (-4.5, -1.4))] + [slab(q, .6) for q in WF]
    RW = [(.5, 4.6), (1.5, 4.6), (1.4, 5.2), (.5, 5.2)]
    glass += [back([(s * x, y) for x, y in RW], -7.5, -5.5) for s in (-1, 1)]
    wells = [well(z, WY + .1, 1.72, *x) for z in AXL for x in ((1.75, 4), (-4, -1.75))]
    inn = boxed(inn, AXL, WY + .1, 1.72, 1.75); open_ = hull(low)
    for k, L in (("cabin", inn), ("wells", wells), ("glass", glass)): open_ = less(open_, L); said(k, open_)
    leaf = boo(copy(open_), side(DO, 1.4, 4.5, 2, -GAP), "INTERSECT")
    mid = V((1.1, 4.0)); small = [tuple(V(p) + (mid - V(p)).normalized() * .045) for p in RD]
    said("leaf", leaf); rear = boo(copy(open_), back(small, -7.5, -5.9), "INTERSECT")
    body = less(open_, [side(DO, 1.4, 4.5), side(DO, -4.5, -1.4), back([(-.03, 2.35), (2.0, 2.35), (2.35, 3.6), (1.85, 5.7), (-.03, 5.7)], -7.5, -5.9), back([(.03, 2.35), (-2.0, 2.35), (-2.35, 3.6), (-1.85, 5.7), (.03, 5.7)], -7.5, -5.9)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.6, y=WY, z=[-z for z in AXL]), seats=dict(driver=turned(1.15, 3.05, 2.1), passenger=turned(-1.15, 3.05, 2.1)), note="Without doors and wheels. Two at the back, benches along the sides.")
    lay(body); [screen(q, .1) for q in WF]
    for s in both(): [pane(q, sx, -.14) for q in SL]
    chassis(-6.0, 5.8, 1.55, [(z, WY, 2.2) for z in AXL], 1.2, .2)
    pl("Rubber", "t", 2.1, (-2.2, -6.1, 2.2, 4.0), .03, 0)
    seat(1.15, 2.95, 1.9); seat(-1.15, 2.95, 1.9); dash(3.7, 3.95, 2.3, .8, 1.15); box("Dark", (0, 2.6, 2.4), (.6, .9, 2.6), .06)
    box("Dark", (0, 6.02, 2.0), (1.2, .14, 1.2), .03); box("Glow", (0, 5.94, 2.0), (.5, .03, .2), 0)
    for s in both():
        box("Pad", (1.85, 2.95, -2.8), (.85, .2, 5.4), .06); box("Dark", (2.0, 2.5, -2.8), (.55, .75, 5.4), .03)
        for z in (-.6, -2.4, -4.2): box("Pad", (2.3, 4.0, z - .55), (.14, 1.1, 1.3), .05); box("Strap", (2.2, 4.0, z - .3), (.02, 1.1, .1), 0); box("Strap", (2.2, 4.0, z - .8), (.02, 1.1, .1), 0)
        tube("Steel", [(1.3, 6.1, .2), (1.3, 5.85, 0), (1.3, 5.85, -5.4), (1.3, 6.1, -5.6)], .04, 5, .1, 1)
        # armour outside: plates over the flank, skirts between the wheels, wedge wings
        for z0, z1 in ((.55, -1.75), (-1.95, -3.9), (-4.1, -6.1)):
            solid("Plate2", [(sx(z, y) + d, y, z) for z in (z0, z1) for y in (3.72, 4.5) for d in (.01, .13)], .03)
        for z0, z1 in ((2.45, .35), (-2.95, -3.35)): solid("Plate2", [(x, y, z) for z in (z0, z1) for x, y in ((2.5, 1.45), (2.72, 1.45), (3.05, 2.35), (2.85, 2.4))], .02)
        for z in AXL: solid("Dark", [(x, y, z + q) for x, y, q in ((2.6, 3.1, 1.2), (3.22, 3.05, 1.1), (2.6, 3.1, -1.2), (3.22, 3.05, -1.1), (2.6, 3.32, 1.0), (3.12, 3.32, .9), (2.6, 3.32, -1.0), (3.12, 3.32, -.9))], .03)
        box("Dark", (1.85, 2.95, 6.42), (.95, .6, .22), .05); box("Glow", (1.85, 3.02, 6.54), (.7, .13, .03), 0); box("Amber", (1.85, 2.80, 6.54), (.5, .07, .03), 0)
        box("Tail", (2.5, 3.4, -6.47), (.2, .8, .04), 0); box("Dark", (2.5, 3.4, -6.42), (.32, .95, .08), .02)
        for i in range(3):                                                                                                    # smoke tubes at the brow
            with at(mv(1.35 + i * .3, 6.45, 2.0), ry(18), rx(55)): lathe("Dark", [(0, 0), (.12, 0), (.12, .5), (.085, .5), (.085, .1)], 8, 0)
        box("Dark", (1.65, 6.4, 1.95), (1.0, .14, .3), .02); bar("Dark", (2.75, 4.4, 3.5), (3.2, 4.7, 3.7), .05, 5); box("Dark", (3.3, 4.8, 3.7), (.44, .6, .16), .05)
        for y in (2.75, 4.0, 5.3): cyl("Dark", "t", (2.34 if y < 5 else 1.98, y, -6.46), .07, .34, 7, 0)
    bumper(6.2, 2.05, 2.5); bumper(-6.4, 1.85, 2.3, False); box("Dark", (0, 2.95, 6.44), (1.9, .5, .12), .03)
    for i in range(3): box("Plate2", (0, 2.8 + i * .15, 6.51), (1.7, .06, .06), 0)
    # roof: hatch, a sensor head on a short post, a box
    with at(mv(-.5, 6.38, .4)): lathe("Plate2", [(.95, 0), (.95, .12), (.8, .24), (0, .28)], 14, .02); tube("Steel", [(-.3, .26, .3), (-.3, .38, .3), (.3, .38, .3), (.3, .26, .3)], .035, 5, .05, 1)
    cyl("Dark", "t", (.9, 6.55, -2.6), .34, .4, 10, .03); solid("Plate2", [(.9 + x, y, -2.6 + z) for x in (-.5, .5) for y, z in ((6.8, .6), (6.8, -.5), (7.3, .4), (7.3, -.5))], .05); box("Dark", (.9, 7.02, -2.03), (.7, .22, .1), .02); box("Alert", (.75, 7.02, -1.97), (.16, .12, .02), 0)
    box("Plate2", (-.8, 6.6, -4.4), (1.9, .45, 1.8), .06); louvre("Dark", "t", 6.83, (-1.6, -5.1, 0, -3.7), 6, .05)
    antenna(-1.8, 6.4, -5.8, 3.6); antenna(1.8, 6.4, -5.8, 2.4)
    def dress():
        pane(W1, sx, -.14); handle(DO, 3.08, 1.12, 3.5); lining(2.68, 1.0, 3.2, 2.75, 3.75)
        solid("Plate2", [(sx(z, y) + d, y, z) for z in (3.2, 1.0) for y in (3.72, 4.05) for d in (.01, .12)], .02)
        for y in (2.9, 3.4): box("Dark", (3.02, y, 3.4), (.14, .3, .2), .03)
    for s, n in ((1, "L"), (-1, "R")):
        door(N + "Door" + n, s, leaf, dict(pivot=turned(s * 3.05, 3.4, 3.55), axis=[0, 1, 0], degrees=-66 * s), turned(s * 1.15, 3.05, 2.1), dress, "Cab door, hinged at its front edge.")
    def dress2():
        solid("Glass", [(x, y, -6.22 + d) for x, y in RW for d in (0, .03)], 0); solid("Plate2", [(x, y, -6.36 - d) for x, y in ((.25, 2.75), (1.75, 2.75), (2.0, 3.6), (1.8, 4.3), (.25, 4.3)) for d in (0, .12)], .03)
        tube("Steel", [(.3, 4.4, -6.3), (.3, 4.4, -6.58), (.3, 3.1, -6.58), (.3, 3.1, -6.3)], .04, 5, .05, 1); box("Dark", (.34, 3.7, -6.52), (.3, .3, .1), .03); box("Pad", (1.1, 3.5, -6.1), (1.3, 1.4, .06), .02)
    for s, n in ((1, "L"), (-1, "R")):
        door(N + "Rear" + n, s, rear, dict(pivot=turned(s * 2.36, 4, -6.42), axis=[0, 1, 0], degrees=-108 * s), None, dress2, "Back door, hinged at its outer edge.")
    lines(N + "Body", [(.62, 1.7, 6.1), (-1.85, 1.7, 6.1), (-4.0, 1.7, 6.1)], [(4.4, 2.0), (5.9, 2.3), (1.5, 1.9), (-3.1, 1.9)], [(1.9, -5.8, 1.2)], [(2.0, 5.7), (2.0, 4.6), (1.0, 5.7), (1.7, 1.3), (1.7, -.4), (1.7, -3.3), (1.7, -5.5)])
    wheel(N + "Wheel", WR, 1.05); clean()

# ================================================================ the rover: six small wheels, a pod between them, the canopy lifts whole
def rover():
    COAT[0] = "Dust"; N = "Rover"; AXL, WY, WR = (4.2, .1, -4.0), 1.12, 1.12
    pod = sym([(1.0, 1.35, 5.3), (1.35, 1.9, 5.9), (1.7, 2.6, 5.0), (2.0, 2.0, 2.6), (2.1, 2.9, 2.6), (2.1, 2.95, -2.4), (2.0, 1.9, -2.2), (1.4, 1.3, -2.0), (1.5, 1.3, 2.4), (1.6, 2.2, -5.6), (1.5, 3.0, -5.7), (1.4, 3.6, -2.7), (1.3, 3.5, -5.0)])
    top = sym([(1.68, 2.62, 4.75), (2.02, 2.92, 2.5), (2.02, 2.96, -1.9), (1.15, 4.35, 2.2), (1.2, 4.75, .6), (1.2, 4.75, -1.0), (1.4, 3.9, -2.4), (1.5, 3.0, -2.5)])
    inp = hull(sym([(1.75, 1.55, 3.0), (1.75, 1.55, -1.7), (1.85, 3.2, 2.6), (1.85, 3.2, -1.7), (1.4, 2.7, 4.3)]), 1)
    int_ = hull(sym([(1.5, 2.5, 4.5), (1.84, 2.75, 2.5), (1.84, 2.75, -1.75), (1.02, 4.2, 2.1), (1.06, 4.6, .55), (1.06, 4.6, -.95), (1.25, 3.8, -2.2), (1.3, 2.8, -2.2)]), 1)
    CUT = [(5.4, 2.70), (2.5, 2.98), (-1.95, 3.02), (-2.15, 5.5), (5.4, 5.5)]
    sx = flat((2.02, 2.92, 2.5), (2.02, 2.96, -1.9), (1.18, 4.6, .6))
    W = [(2.25, 3.2), (1.72, 4.1), (.62, 4.5), (-.86, 4.5), (-1.55, 3.95), (-1.6, 3.22)]
    Fq = [(-1.45, 2.93, 4.33), (1.45, 2.93, 4.33), (1.05, 4.16, 2.48), (-1.05, 4.16, 2.48)]; Tq = [(-.95, 4.43, 1.88), (.95, 4.43, 1.88), (1.0, 4.68, .85), (-1.0, 4.68, .85)]
    whole = plus(hull(pod), [hull(top)]); glass = [side(W, .6, 4), side(W, -4, -.6), slab(Fq, .35), slab(Tq, .35)]
    open_ = less(whole, [inp, int_]); lid = less(boo(copy(open_), side(CUT, -4, 4, 2, 0), "INTERSECT"), glass); body = less(open_, [side(CUT, -4, 4)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.55, y=WY, z=[-z for z in AXL]), seats=dict(driver=turned(0, 2.2, 1.0), passenger=turned(0, 2.4, -1.0)), note="Without canopy and wheels. Two seats, one behind the other.")
    lay(body); pl("Rubber", "t", 1.55, (-1.6, -1.6, 1.6, 2.9), .03, 0)
    seat(0, 2.05, .75, 1.5); seat(0, 2.25, -1.0, 1.4); dash(2.6, 2.95, 1.7, .7, 0)
    # the frame that carries the wheels: a beam each side, arms, wings
    for s in both():
        xp("Dark", [(-5.0, 1.55), (5.0, 1.55), (5.3, 1.8), (5.0, 2.05), (-5.0, 2.05), (-5.3, 1.8)], 1.95, 2.25, .04)
        for z in AXL:
            bar("Dark", (1.4, 1.75, z), (2.1, WY, z), .17, 8); bar("Steel", (2.0, 1.3, z + .5), (1.9, 2.5, z + .2), .09, 7); bar("Dark", (2.2, 1.8, z), (2.5, WY, z), .14, 7)
            A = [(z + 1.36 * math.cos(D(a)), WY + 1.36 * math.sin(D(a))) for a in (28, 60, 90, 120, 152)]; B = [(z + 1.5 * math.cos(D(a)), WY + 1.5 * math.sin(D(a))) for a in (152, 120, 90, 60, 28)]
            for i in range(4): xp("Plate2", [A[i], A[i + 1], B[3 - i], B[4 - i]], 2.08, 3.05, .03)
        solid("Plate2", [(x, y, z) for z in (2.55, 1.7) for x, y in ((2.1, 2.1), (2.9, 1.9), (2.9, 2.1), (2.1, 2.55))], .03); solid("Plate2", [(x, y, z) for z in (-1.4, -2.55) for x, y in ((2.1, 2.1), (2.9, 1.9), (2.9, 2.1), (2.1, 2.55))], .03)
        box("Dark", (1.0, 2.0, 5.72), (.55, .4, .3), .05); box("Glow", (1.0, 2.02, 5.88), (.4, .16, .03), 0); box("Tail", (1.15, 2.6, -5.68), (.5, .12, .08), 0)
        cyl("Plate2", "b", (1.05, 3.55, -3.2), .52, 2.2, 12, .05); cyl("Dark", "b", (1.05, 3.55, -5.4), .38, .12, 12, .02); cyl("Warm", "b", (1.05, 3.55, -5.525), .24, .02, 12, 0)      # two cells
    tube("Dark", [(-1.0, 1.55, 5.7), (-1.0, 1.35, 6.3), (1.0, 1.35, 6.3), (1.0, 1.55, 5.7)], .10, 6, .2, 2)
    solid("Dark", [(x, y, z) for x in (-.5, .5) for y, z in ((3.4, -2.9), (3.4, -5.3), (3.95, -3.1), (3.8, -5.2))], .05); louvre("Dark", "b", -5.68, (-.8, 1.7, .8, 2.4), 5, .06)
    antenna(-.35, 3.9, -4.9, 3.4)
    with at(mv(.0, 2.52, 5.35), rx(18)): cyl("Dark", "t", (0, 0, 0), .24, .24, 10, .03); box("Dark", (0, .3, 0), (.5, .34, .4), .06); box("Alert", (0, .3, .21), (.3, .09, .02), 0)
    lines(N + "Body", [(-2.3, 1.6, 2.9), (2.75, 1.7, 2.7)], [(5.1, 1.4), (-2.8, 1.3)], [(.7, -5.4, -3.0)], [(1.2, 5.3), (1.2, 4.9), (.9, -3.1)])
    start(N + "Canopy", mesh={}, hinge=dict(pivot=turned(0, 3.4, -2.35), axis=[1, 0, 0], degrees=58), note="The whole glass house, hinged behind the seats: it is the door for both.")
    lay(lid); screen(Fq); screen(Tq)
    for s in both():
        pane(W, sx); tube("Steel", [(1.80, 3.1, 1.9), (1.98, 3.12, 1.85), (1.98, 3.12, 1.35), (1.80, 3.1, 1.3)], .035, 5, .04, 1) if False else None
        box("Dark", (1.98, 3.08, 1.5), (.14, .14, .6), .03)
    tube("Dark", [(0, 4.72, -.9), (0, 4.95, -.9), (0, 4.95, -1.5)], .08, 6, .08, 2); box("Alert", (0, 4.95, -1.55), (.24, .16, .12), .03)
    wheel(N + "Wheel", WR, .9); clean()

for f in (interceptor, scout, carrier, rover):
    if not globals().get("ONLY") or f.__name__ in globals()["ONLY"]: f()
