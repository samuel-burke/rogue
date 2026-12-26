"""The town's vehicles (Samuel, Dec 26: "replace each town car with a sci-fi or military vehicle", working doors, matching the game):
an interceptor, a scout with a bed and a six-wheeled carrier.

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
    bmesh.ops.dissolve_limit(bm, angle_limit=D(.6), verts=bm.verts, edges=bm.edges); return thing(bm, k)
def planes_of(pts):
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts); bm.normal_update(); c = sum((V(p) for p in pts), V()) / len(pts); L = []
    for f in bm.faces:
        if f.calc_area() < 1e-7: continue
        n = f.normal.copy(); d = n.dot(f.verts[0].co)
        if n.dot(c) > d: n, d = -n, -d
        if not any(n.dot(m) > .9999 and abs(d - e) < 1e-3 for m, e in L): L.append((n, d))
    bm.free(); return c, L
def ball(n):
    b = bmesh.new(); bmesh.ops.create_icosphere(b, subdivisions=n, radius=1); L = [v.co.copy() for v in b.verts]; b.free(); return L
BALLS = {n: ball(n) for n in (1, 2, 3)}
def soft(pts, e, inset=0, k=0, fine=3):
    """The hull of the points with every edge rolled over an ellipsoid of radii e; its flat faces stay where they were."""
    c, L = planes_of(pts); D_ = []
    for n, d in L:
        q = d - n.dot(c); h = math.sqrt(sum((e[i] * n[i]) ** 2 for i in range(3))); D_.append((n, max(q - h, .12 * q) - inset * 0))
    bm = bmesh.new()
    for n, q in D_: bm.verts.new(n / q)
    bmesh.ops.convex_hull(bm, input=bm.verts); bm.normal_update(); P = []
    for f in bm.faces:
        m = f.normal.copy(); q = m.dot(f.verts[0].co)
        if abs(q) < 1e-6: continue
        v = m / q
        if not any((v - w).length < 2e-3 for w in P): P.append(v)
    bm.free(); g = [max(a - inset, .02) for a in e]
    return hull([tuple(c + v + V((b.x * g[0], b.y * g[1], b.z * g[2]))) for v in P for b in BALLS[fine]], k)
def rolled(inn, shells):
    return [boo(i, soft(p, e, .15, 1), "INTERSECT") for i, (p, e) in zip(inn, shells)]
def curved(pts, e, cuts, inn=.07):
    """Glass that follows the shell it sits in."""
    for c in cuts:
        lay(less(boo(soft(pts, e, inn), c, "INTERSECT"), [soft(pts, e, inn + .05)]), ("Glass",) * 4, 30)
def curved2(*a):
    curved(*a)
    with at(MX): curved(*a)
def bev(o, w, seg=2, ang=40):
    q = o.modifiers.new("v", "BEVEL"); q.width = w; q.segments = seg; q.limit_method = "ANGLE"; q.angle_limit = D(ang); q.use_clamp_overlap = True
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o)
    o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o); return o
def put(layer, o, smooth=35): lay(o, (layer,) * 4, smooth)
def lump(layer, pts, e, fine=None): put(layer, soft(pts, e, fine=fine or (1 if max(e) < .13 else 2)), 50)
def egg(layer, c, size, e=None):
    """A box with rolled edges: middle, whole size."""
    h = [a / 2 for a in size]; e = e or [a * .7 for a in h]
    lump(layer, [(c[0] + x * h[0], c[1] + y * h[1], c[2] + z * h[2]) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], e)
def inlay(layer, pts, e, c, proud=.015, deep=.05):
    """A piece of the skin itself, a little proud of it: lamps, strips, skirts that follow the body."""
    put(layer, less(boo(soft(pts, e, -proud), c, "INTERSECT"), [soft(pts, e, deep)]))
def flare(z, y, r, x0, x1, a0=8, a1=172, t=.16, n=16, layer="Plate2"):
    A = [(z + (r + t * .1) * math.cos(D(a0 + (a1 - a0) * i / n)), y + (r + t * .1) * math.sin(D(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]
    B = [(z + (r + t) * math.cos(D(a0 + (a1 - a0) * i / n)), y + (r + t) * math.sin(D(a0 + (a1 - a0) * i / n))) for i in range(n, -1, -1)]
    put(layer, bev(side(A + B, x0, x1), t * .42, 2, 50), 40)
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
def twin(o):
    """The half on the left (x over 0) and its mirror: both sides are the same to the last point."""
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-4, plane_co=(0, 0, 0), plane_no=(1, 0, 0), clear_inner=True)
    d = bmesh.ops.duplicate(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:]); G = d["geom"]
    for v in G:
        if isinstance(v, bmesh.types.BMVert): v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=[f for f in G if isinstance(f, bmesh.types.BMFace)])
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if abs(v.co.x) < 1e-3], dist=2e-3); bm.to_mesh(o.data); bm.free(); return o
def plus(o, L):
    for c in L: o = boo(o, c, "UNION")
    return o
COAT = ["Night"]
def lay(o, layers=None, smooth=24):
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
                n = sum((q.normal * q.area for q in at_v[v] if q.normal.angle(p.normal, 0) < D(smooth)), V()); P.append(me.vertices[v].co.copy()); N.append(n.normalized() if n.length else p.normal); f.append(len(P) - 1)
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
        lathe("Tyre", [(r * .60, -h * .8), (r * .66, -h * .98), (r * .84, -h), (r * .95, -h * .86), (r * .965, 0), (r * .95, h * .86), (r * .84, h), (r * .66, h * .98), (r * .60, h * .8)], 36, 0)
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
            [lump("Steel", [(a * q_ + b, y, z) for a, z in ((-.055, r * .2), (.055, r * .2), (.045, r * .58), (-.045, r * .58)) for y in (h * .70, h * (1.0 if z < r * .4 else .88))], (.02, .03, .03)) if False else None for q_ in ()]
            for i in range(5):
                for d in (-13, 13):
                    with at(ry(72 * i + d)): solid("Steel", [(a, y, z) for a, z in ((-.07, r * .16), (.07, r * .16), (.055, r * .60), (-.055, r * .60)) for y in (h * .62, h * (1.02 if z < r * .4 else .90))], .02)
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
    lump("Dark", [(s * a, y + b, z + q * c) for s in (-1, 1) for a, c in ((w, -.35), (w * .96, .1), (w * .6, .42)) for b in (-.3, .28)], (.22, .2, .22))
    for x in (-w * .5, w * .5): tube("Steel", [(x, y - .1, z + q * .36), (x, y - .1, z + q * .6), (x, y + .14, z + q * .6), (x, y + .14, z + q * .36)], .05, 6, .06, 2)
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
    WF = [F(-2.14, .16), F(2.14, .16), F(1.70, .92), F(-1.70, .92)]; WB = [R(-1.95, .3), R(1.95, .3), R(1.7, .9), R(-1.7, .9)]
    EL, ET = (.62, .62, 1.5), (.38, .42, .85); inn = rolled(inn, ((low, EL), (top, ET)))
    whole = plus(soft(low, EL), [soft(top, ET)])
    glass = [side(W1, 1.2, 4), side(W1, -4, -1.2), side(W2, 1.2, 4), side(W2, -4, -1.2), slab(WF, .5), slab(WB, .5)]
    wells = [well(z, WY, 1.46, *x, 28) for z in (WZ, -WZ) for x in ((1.75, 4), (-4, -1.75))]
    inn = boxed(inn, (WZ, -WZ), WY, 1.46, 1.75); open_ = less(whole, inn + wells + glass)
    way = side(DO, 1.3, 4); leaf = less(boo(copy(open_), side(DO, 1.3, 4, 2, -GAP), "INTERSECT"), [])
    body = less(open_, [way, side(DO, -4, -1.3)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.52, y=WY, z=[-WZ, WZ]), seats=dict(driver=turned(1.2, 2.0, .3), passenger=turned(-1.2, 2.0, .3)), note="Without doors and wheels.")
    lay(twin(body)); curved(top, ET, [slab(WF, .5), slab(WB, .5)]); curved2(top, ET, [side(W2, 1.2, 4)])
    chassis(-5.0, 5.2, 1.05, [(WZ, WY, 2.2), (-WZ, WY, 2.2)], 1.3)
    pl("Rubber", "t", 1.35, (-2.55, -2.8, 2.55, 2.6), .03, 0)
    seat(1.2, 1.85, .1); seat(-1.2, 1.85, .1); dash(2.0, 2.85, 2.3); box("Dark", (0, 1.75, .3), (.7, .75, 3.0), .06); box("Screen", (0, 2.14, .9), (.4, .03, .5), 0)
    box("Dark", (0, 2.2, -2.55), (4.6, 1.7, .5), .06)
    for x in (-1.4, 0, 1.4): box("Plate2", (x, 2.6, -2.27), (1.0, .7, .08), .03)
    Z = lambda P, a, b: back([(-x, y) for x, y in P], a, b)
    put("Dark", less(boo(soft(low, EL, -.20), back([(-3.5, 1.0), (3.5, 1.0), (3.5, 1.13), (-3.5, 1.13)], 4.6, 8), "INTERSECT"), [soft(low, EL, .3)]))
    inlay("Hole", low, EL, back([(-1.75, 1.22), (1.75, 1.22), (1.55, 1.52), (-1.55, 1.52)], 5, 8), .008)
    for x in (-.9, 0, .9): egg("Dark", (x, 1.37, 6.42), (.09, .32, .22), (.03, .05, .06))
    LA, LB = [(.98, 1.66), (3, 1.80), (3, 2.16), (.98, 1.98)], [(1.06, 1.73), (3, 1.87), (3, 2.05), (1.06, 1.88)]
    for f in (lambda P: P, None):
        g = (lambda P: P) if f else (lambda P: [(-x, y) for x, y in P])
        inlay("Dark", low, EL, back(g(LA), 5.72, 8), .010); inlay("Glow", low, EL, back(g(LB), 5.80, 8), .022)
        inlay("Dark", low, EL, side([(-2.6, .9), (2.35, .9), (2.35, 1.34), (-2.6, 1.34)], *((1.5, 5) if f else (-5, -1.5))), .10, .12)
        inlay("Hole", low, EL, side([(-2.55, 2.0), (-1.95, 2.0), (-2.2, 2.75), (-2.62, 2.75)], *((1.5, 5) if f else (-5, -1.5))), .006)
    inlay("Dark", low, EL, back([(-2.62, 2.62), (2.62, 2.62), (2.66, 3.02), (-2.66, 3.02)], -8, -5), .010); inlay("Tail", low, EL, back([(-2.55, 2.80), (2.55, 2.80), (2.56, 2.92), (-2.56, 2.92)], -8, -5), .022)
    lump(COAT[0], sym([(2.45, 3.1, -5.0), (2.5, 3.1, -6.2), (2.42, 3.66, -6.42), (2.36, 3.3, -5.4)]), (.3, .08, .35))
    for s in both():
        lump(COAT[0], [(x, y, z) for x in (1.02, 2.18) for y, z in ((2.70, 3.35), (2.36, 5.4), (2.10, 5.5))] + [(x, y, z) for x in (1.1, 2.1) for y, z in ((2.98, 3.9), (2.76, 4.9))], (.2, .12, .45))
        with at(mv(1.6, 2.90, 4.38), rx(12)):
            put("Hole", bev(slab([(-.40, 0, -.5), (.40, 0, -.5), (.34, 0, .5), (-.34, 0, .5)], .02), .008, 1))
            for q in range(5):
                with at(mv(0, .03, -.40 + q * .20), rx(-24)): egg("Plate2", (0, 0, 0), (.80 - q * .02, .035, .15), (.05, .015, .04))
        cyl("Dark", "b", (1.2, 1.45, -6.2), .27, .3, 18, .03); cyl("Hole", "b", (1.2, 1.45, -6.505), .20, .02, 18, 0)
        egg("Dark", (2.98, 3.34, 2.15), (.5, .30, .30), (.2, .14, .14)); bar("Dark", (2.40, 3.02, 2.2), (2.86, 3.28, 2.18), .05, 7)
    egg("Dark", (0, 4.68, -1.0), (2.2, .16, .5), (.2, .07, .2))
    for x in (-.7, .7): egg("Alert", (x, 4.77, -1.0), (.66, .12, .34), (.1, .05, .12))
    antenna(-1.3, 4.6, -2.1, 2.2)
    def dress():
        curved(top, ET, [side(W1, 1.2, 4)]); handle(DO, 3.03, -.85, 2.55); lining(2.62, -.95, 2.2, 1.65, 2.75)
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
    EL, ET = (.42, .5, .9), (.5, .5, .6); inn = rolled(inn, ((low, EL), (top, ET)))
    whole = plus(soft(low, EL), [soft(top, ET)])
    glass = [side(W1, 1.6, 4), side(W1, -4, -1.6), slab(WF, .5), slab(WB, .4)]
    wells = [well(z, WY + .1, 1.9, *x, 28) for z in (WZ, -WZ) for x in ((1.6, 4), (-4, -1.6))]
    inn = boxed(inn, (WZ, -WZ), WY + .1, 1.9, 1.6); bed = boxed([bed], (WZ, -WZ), WY + .1, 1.9, 1.6)[0]; open_ = less(whole, inn + [bed] + wells + glass)
    leaf = boo(copy(open_), side(DO, 1.7, 4, 2, -GAP), "INTERSECT"); body = less(open_, [side(DO, 1.7, 4), side(DO, -4, -1.7)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.55, y=WY, z=[-WZ, WZ]), seats=dict(driver=turned(1.2, 3.1, .35), passenger=turned(-1.2, 3.1, .35)), note="Without doors and wheels.")
    lay(twin(body)); curved(top, ET, [slab(WF, .5)])
    solid("Glass", [(x, y, z) for x, y in ((-1.5, 4.5), (1.5, 4.5), (1.4, 5.6), (-1.4, 5.6)) for z in (-1.13, -1.10)], 0)
    chassis(-6.0, 6.0, 1.75, [(WZ, WY, 2.2), (-WZ, WY, 2.2)], 1.2, .2)
    pl("Rubber", "t", 2.3, (-2.5, -.9, 2.5, 2.7), .03, 0)
    seat(1.2, 2.95, .1); seat(-1.2, 2.95, .1); dash(1.95, 3.95, 2.35); box("Dark", (0, 2.7, .5), (.7, .7, 2.6), .06)
    bar("Steel", (.1, 3.0, 1.1), (.16, 3.7, 1.0), .035, 5); cyl("Rubber", "t", (.16, 3.7, 1.0), .09, .14, 8, .02)
    bumper(6.3, 2.35, 2.75); bumper(-6.35, 2.3, 2.6, False)
    inlay("Dark", low, EL, back([(-2.6, 2.72), (2.6, 2.72), (2.6, 3.42), (-2.6, 3.42)], 5, 8), .02)
    for i in range(3): egg("Plate2", (0, 2.86 + i * .2, 6.40), (2.5, .08, .16), (.1, .035, .05))
    for s in both():
        cyl("Dark", "f", (1.88, 3.07, 6.22), .40, .24, 22, .05); cyl("Glow", "f", (1.88, 3.07, 6.46), .28, .03, 22, .01)
        tube("Dark", [(1.05, 2.1, 6.7), (1.05, 3.1, 6.95), (1.05, 3.75, 6.72), (.9, 3.86, 6.68), (0, 3.86, 6.68)], .10, 8, .22, 3); bar("Dark", (1.05, 3.05, 6.93), (0, 3.05, 6.93), .07, 7)
        for z in (WZ, -WZ): flare(z, WY + .1, 1.92, 2.45, 3.22, 6, 174, .2)
        tube("Dark", [(2.6, 2.1, 1.75), (3.12, 1.85, 1.6), (3.12, 1.85, -1.6), (2.6, 2.1, -1.75)], .13, 8, .25, 3)
        egg("Plate2", (2.62, 4.02, -3.9), (.34, .22, 4.7), (.14, .09, .3))
        cyl("Tail", "b", (2.32, 3.45, -6.24), .17, .08, 16, .02); cyl("Amber", "b", (2.32, 3.02, -6.24), .13, .07, 16, .02); egg("Dark", (3.15, 4.75, 2.35), (.46, .56, .24), (.16, .18, .1)); bar("Dark", (2.6, 4.4, 2.5), (3.1, 4.6, 2.4), .05, 5)
        tube("Dark", [(2.35, 4.2, -1.75), (2.2, 6.2, -1.75), (2.0, 6.42, -1.75), (0, 6.42, -1.75)], .11, 7, .25, 3); bar("Dark", (2.25, 6.0, -1.75), (2.4, 4.2, -4.4), .09, 6)
        tube("Dark", [(2.05, 6.30, 1.35), (2.05, 6.55, 1.2), (2.05, 6.55, -.7), (2.05, 6.30, -.85)], .06, 5, .1, 2)
        for x in (1.62, .62): cyl("Dark", "f", (x, 6.66, 1.38), .27, .26, 18, .06); cyl("Glow", "f", (x, 6.66, 1.64), .20, .03, 18, .01)
        solid("Dark", [(2.55, 4.1, 2.9), (2.8, 4.1, 2.9), (2.55, 6.6, 1.6), (2.75, 6.6, 1.6), (2.55, 4.1, 2.65), (2.8, 4.1, 2.65), (2.55, 6.6, 1.38), (2.75, 6.6, 1.38)], .03) if False else None
    for z in (.9, .2, -.5): bar("Dark", (-2.05, 6.55, z), (2.05, 6.55, z), .045, 5)
    lump("Pad", [(x, 6.86 + .27 * math.sin(D(a)), .2 + .5 * math.cos(D(a))) for x in (-1.6, 1.1) for a in range(0, 360, 45)], (.2, .1, .1))
    for x in (-1.0, .5): lump("Strap", [(x + d, 6.86 + .30 * math.sin(D(a)), .2 + .53 * math.cos(D(a))) for d in (-.07, .07) for a in range(0, 360, 45)], (.02, .1, .1))
    # in the bed: two cans, a crate; behind it the spare
    for z in (-1.95, -2.5): egg("Plate2", (1.8, 3.85, z), (1.1, 1.6, .44), (.18, .18, .16)); box("Dark", (1.8, 4.72, z), (.5, .14, .1), .02)
    box("Case", (-1.2, 3.62, -2.7), (2.0, 1.2, 1.8), .05)
    for x in (-1.8, -.6): box("Steel", (x, 3.95, -1.78), (.2, .3, .06), .01)
    with at(mv(0, 3.75, -6.6), rx(-90)): lathe("Tyre", [(.8, -.35), (1.45, -.4), (1.5, 0), (1.45, .4), (.8, .35)], 22, .04); lathe("Plate2", [(0, .1), (.5, .12), (.8, .35)], 14, 0)
    antenna(-2.3, 4.0, -1.9, 4.2)
    with baked():
        for z in range(8): pl("Dark", "t", 3.0, (-2.45, -5.9 + z * .56, 2.45, -5.8 + z * .56), .02, 0)
    def dress():
        curved(top, ET, [side(W1, 1.6, 4)]); handle(DO, 2.93, -.42, 3.45); lining(2.52, -.6, 2.1, 2.6, 3.8)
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
    wells = [well(z, WY + .1, 1.72, *x, 28) for z in AXL for x in ((1.75, 4), (-4, -1.75))]
    inn = boxed(inn, AXL, WY + .1, 1.72, 1.75); EL = (.58, .61, .93); inn = rolled(inn, ((low, EL),)); open_ = soft(low, EL)
    for k, L in (("cabin", inn), ("wells", wells), ("glass", glass)): open_ = less(open_, L); said(k, open_)
    leaf = boo(copy(open_), side(DO, 1.4, 4.5, 2, -GAP), "INTERSECT")
    mid = V((1.1, 4.0)); small = [tuple(V(p) + (mid - V(p)).normalized() * .045) for p in RD]
    said("leaf", leaf); rear = boo(copy(open_), back(small, -7.5, -5.9), "INTERSECT")
    body = less(open_, [side(DO, 1.4, 4.5), side(DO, -4.5, -1.4), back([(-.03, 2.35), (2.0, 2.35), (2.35, 3.6), (1.85, 5.7), (-.03, 5.7)], -7.5, -5.9), back([(.03, 2.35), (-2.0, 2.35), (-2.35, 3.6), (-1.85, 5.7), (.03, 5.7)], -7.5, -5.9)])
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.6, y=WY, z=[-z for z in AXL]), seats=dict(driver=turned(1.15, 3.05, 2.1), passenger=turned(-1.15, 3.05, 2.1)), note="Without doors and wheels. Two at the back, benches along the sides.")
    lay(twin(body)); curved(low, EL, [slab(q, .6) for q in WF] + [side(q, a, b) for q in SL for a, b in ((1.4, 4.5), (-4.5, -1.4))], .1)
    chassis(-6.0, 5.8, 1.55, [(z, WY, 2.2) for z in AXL], 1.2, .2)
    pl("Rubber", "t", 2.1, (-2.2, -6.1, 2.2, 4.0), .03, 0)
    seat(1.15, 2.95, 1.9); seat(-1.15, 2.95, 1.9); dash(3.7, 3.95, 2.3, .8, 1.15); box("Dark", (0, 2.6, 2.4), (.6, .9, 2.6), .06)
    box("Dark", (0, 6.02, 2.0), (1.2, .14, 1.2), .03); box("Glow", (0, 5.94, 2.0), (.5, .03, .2), 0)
    for q in (1, -1):
        G = lambda P: [(q * x, y) for x, y in P]
        inlay("Dark", low, EL, back(G([(1.05, 2.72), (2.7, 2.72), (2.75, 3.3), (1.15, 3.3)]), 4, 8), .012); inlay("Glow", low, EL, back(G([(1.22, 2.98), (2.6, 2.98), (2.62, 3.16), (1.27, 3.16)]), 4, 8), .024); inlay("Amber", low, EL, back(G([(1.9, 2.80), (2.6, 2.80), (2.6, 2.90), (1.9, 2.90)]), 4, 8), .024)
    s_ = 1
    for s in both():
        box("Pad", (1.85, 2.95, -2.8), (.85, .2, 5.4), .06); box("Dark", (2.0, 2.5, -2.8), (.55, .75, 5.4), .03)
        for z in (-.6, -2.4, -4.2): box("Pad", (2.3, 4.0, z - .55), (.14, 1.1, 1.3), .05); box("Strap", (2.2, 4.0, z - .3), (.02, 1.1, .1), 0); box("Strap", (2.2, 4.0, z - .8), (.02, 1.1, .1), 0)
        tube("Steel", [(1.3, 6.1, .2), (1.3, 5.85, 0), (1.3, 5.85, -5.4), (1.3, 6.1, -5.6)], .04, 5, .1, 1)
        egg("Plate2", (3.06, 3.52, -2.75), (.20, .26, 6.3), (.08, .11, .4))
        for z in AXL: flare(z, WY + .1, 1.72, 2.4, 3.2, 14, 166, .18)
        for z0, z1 in ((2.35, .45),): lump("Plate2", [(x, y, z) for z in (z0, z1) for x, y in ((2.5, 1.5), (2.7, 1.5), (3.0, 2.3), (2.85, 2.4))], (.08, .1, .2))
        g = (lambda P: P) if s_ > 0 else (lambda P: [(-x, y) for x, y in P])
        box("Tail", (2.45, 3.4, -6.40), (.2, .8, .06), .03)
        for i in range(3):                                                                                                    # smoke tubes at the brow
            with at(mv(1.35 + i * .3, 6.45, 2.0), ry(18), rx(55)): lathe("Dark", [(0, 0), (.12, 0), (.12, .5), (.085, .5), (.085, .1)], 8, 0)
        box("Dark", (1.65, 6.4, 1.95), (1.0, .14, .3), .02); bar("Dark", (2.75, 4.4, 3.5), (3.2, 4.7, 3.7), .05, 5); egg("Dark", (3.3, 4.8, 3.7), (.42, .66, .24), (.15, .2, .1))
        for y in (2.75, 4.0, 5.3): cyl("Dark", "t", (2.34 if y < 5 else 1.98, y, -6.46), .07, .34, 7, 0)
    bumper(6.2, 2.05, 2.5); bumper(-6.4, 1.85, 2.3, False); inlay("Hole", low, EL, back([(-.95, 2.7), (.95, 2.7), (.95, 3.3), (-.95, 3.3)], 4, 8), .010)
    for i in range(4): egg("Plate2", (0, 2.78 + i * .15, 6.40 - i * .012), (1.8, .07, .14), (.1, .03, .05))
    # roof: hatch, a sensor head on a short post, a box
    with at(mv(-.5, 6.38, .4)): lathe("Plate2", [(.95, 0), (.95, .12), (.8, .24), (0, .28)], 14, .02); tube("Steel", [(-.3, .26, .3), (-.3, .38, .3), (.3, .38, .3), (.3, .26, .3)], .035, 5, .05, 1)
    cyl("Dark", "t", (.9, 6.55, -2.6), .34, .4, 10, .03); lump("Plate2", [(.9 + x, y, -2.6 + z) for x in (-.55, .55) for y, z in ((6.75, .65), (6.75, -.6), (7.35, .4), (7.35, -.55))], (.22, .2, .25)); box("Dark", (.9, 7.02, -2.03), (.7, .22, .1), .02); box("Alert", (.75, 7.02, -1.97), (.16, .12, .02), 0)
    egg("Plate2", (-.8, 6.6, -4.4), (1.9, .46, 1.8), (.2, .14, .2)); louvre("Dark", "t", 6.83, (-1.6, -5.1, 0, -3.7), 6, .05)
    antenna(-1.8, 6.4, -5.8, 3.6); antenna(1.8, 6.4, -5.8, 2.4)
    def dress():
        curved(low, EL, [side(W1, 1.4, 4.5)], .1); handle(DO, 3.08, 1.12, 3.5); lining(2.68, 1.0, 3.2, 2.75, 3.75)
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

# ================================================================ the warden: an armoured crew car, four doors, four seats
def warden():
    COAT[0] = "Bronze"; N = "Warden"; WZ, WY, WR = 4.15, 1.5, 1.5
    low = sym([(1.9, 1.45, 6.2), (2.35, 2.2, 6.65), (2.45, 3.1, 6.5), (2.6, 3.75, 3.2), (2.9, 1.7, 3.0), (3.05, 3.0, 2.9), (3.05, 3.1, -4.8), (2.9, 1.6, -3.0), (2.8, 4.0, -5.0), (2.65, 3.95, -6.1), (2.65, 2.4, -6.5), (2.2, 1.6, -6.2)])
    top = sym([(2.62, 3.55, 3.6), (2.18, 5.62, .95), (2.22, 5.82, -.7), (2.16, 5.7, -4.1), (2.62, 3.85, -6.05)])
    EL, ET = (.5, .55, 1.15), (.36, .42, .75)
    inn = rolled([hull(sym([(2.75, 1.9, 2.9), (2.75, 1.9, -5.7), (2.72, 3.7, 2.9), (2.72, 3.7, -5.7)]), 1), hull(sym([(2.45, 3.4, 3.4), (2.02, 5.48, .85), (2.05, 5.66, -.7), (2.0, 5.54, -4.05), (2.45, 3.7, -5.8)]), 1)], ((low, EL), (top, ET)))
    DO = [(2.35, 2.0), (2.92, 3.65), (.80, 5.32), (-.66, 5.44), (-.7, 2.0)]; DR = [(-.74, 2.0), (-.70, 5.44), (-2.5, 5.36), (-2.95, 3.9), (-2.6, 3.1), (-2.1, 2.0)]
    W1 = [(2.18, 3.98), (.77, 5.08), (-.44, 5.12), (-.46, 3.98)]; W2 = [(-.98, 3.98), (-.96, 5.16), (-2.36, 5.10), (-2.68, 3.98)]; W3 = [(-3.2, 4.12), (-2.95, 5.02), (-3.9, 4.92), (-4.6, 4.2)]
    F = lambda x, t: (x, 3.55 + 2.07 * t, 3.6 - 2.65 * t); R = lambda x, t: (x, 3.85 + 1.85 * t, -6.05 + 1.95 * t)
    WF = [F(-2.24, .17), F(2.24, .17), F(1.92, .90), F(-1.92, .90)]; WB = [R(-2.1, .25), R(2.1, .25), R(1.85, .85), R(-1.85, .85)]
    both_ = lambda P, a=1.5: [side(P, a, 4), side(P, -4, -a)]
    glass = both_(W1) + both_(W2) + both_(W3) + [slab(WF, .5), slab(WB, .5)]; wells = [well(z, WY + .08, 1.80, *x, 28) for z in (WZ, -WZ) for x in ((1.7, 4), (-4, -1.7))]
    open_ = less(plus(soft(low, EL), [soft(top, ET)]), boxed(inn, (WZ, -WZ), WY + .08, 1.80, 1.7) + wells + glass)
    leaf = boo(copy(open_), side(DO, 1.6, 4, 2, -GAP), "INTERSECT"); rear = boo(copy(open_), side(DR, 1.6, 4, 2, -GAP), "INTERSECT"); body = less(open_, both_(DO, 1.6) + both_(DR, 1.6))
    start(N + "Body", mesh={}, wheels=dict(of=N + "Wheel", x=2.6, y=WY, z=[-WZ, WZ]), seats=dict(driver=turned(1.2, 2.6, .6), passenger=turned(-1.2, 2.6, .6), rearLeft=turned(1.2, 2.7, -2.3), rearRight=turned(-1.2, 2.7, -2.3)), note="Without doors and wheels.")
    lay(twin(body)); curved(top, ET, [slab(WF, .5), slab(WB, .5)]); curved2(top, ET, [side(W3, 1.5, 4)])
    chassis(-5.2, 5.4, 1.5, [(WZ, WY, 2.2), (-WZ, WY, 2.2)], 1.2, .2); pl("Rubber", "t", 1.92, (-2.6, -3.4, 2.6, 2.8), .03, 0)
    for x in (1.2, -1.2): seat(x, 2.45, .35); seat(x, 2.55, -2.45)
    dash(2.35, 3.45, 2.4); box("Dark", (0, 2.3, .2), (.7, .8, 3.6), .08); box("Dark", (0, 2.7, -4.6), (4.6, 1.5, 1.9), .08)
    # the front: a deep dark face, two thin lamps in it, a bar low down
    for q in (1, -1):
        G = lambda P: [(q * x, y) for x, y in P]; S = (1.5, 5) if q > 0 else (-5, -1.5)
        inlay("Dark", low, EL, back(G([(-.01, 2.42), (3, 2.42), (3, 3.12), (-.01, 3.06)]), 5.98, 8), .012)
        inlay("Glow", low, EL, back(G([(1.15, 2.84), (3, 2.88), (3, 3.03), (1.15, 2.98)]), 6.02, 8), .026); inlay("Amber", low, EL, back(G([(2.0, 2.56), (3, 2.56), (3, 2.66), (2.0, 2.66)]), 6.02, 8), .026)
        inlay("Dark", low, EL, back(G([(-.01, 3.42), (3, 3.42), (3, 3.78), (-.01, 3.78)]), -8, -6.0), .012); inlay("Tail", low, EL, back(G([(-.01, 3.55), (3, 3.55), (3, 3.67), (-.01, 3.67)]), -8, -6.04), .026)
        inlay("Dark", low, EL, side([(-2.2, 1.3), (2.2, 1.3), (2.2, 1.92), (-2.2, 1.92)], *S), .06, .12)
        for z in (WZ, -WZ):
            with at(M.Identity(4) if q > 0 else MX): flare(z, WY + .08, 1.80, 2.5, 3.26, 10, 170, .17)
    for i in range(3): egg("Plate2", (0, 2.52 + i * .17, 6.56), (1.9, .08, .14), (.1, .035, .05))
    bumper(6.45, 1.85, 2.45); bumper(-6.3, 1.9, 2.5, False)
    # a scoop on the hood, a rack and a thin lamp over the windscreen
    lump(COAT[0], [(x, y, z) for x in (-.85, .85) for y, z in ((3.55, 5.0), (3.75, 3.4), (3.95, 3.9), (3.72, 5.0))], (.3, .12, .4)); inlay_ = None
    egg("Hole", (0, 3.77, 5.02), (1.3, .12, .12), (.1, .05, .05))
    for s in both():
        tube("Dark", [(1.85, 5.62, .3), (1.85, 5.98, .05), (1.85, 5.98, -3.7), (1.85, 5.55, -4.1)], .08, 7, .2, 3)
        tube("Dark", [(2.7, 1.8, 1.95), (3.22, 1.55, 1.8), (3.22, 1.55, -1.8), (2.7, 1.8, -1.95)], .12, 8, .22, 3)
        egg("Dark", (3.12, 4.05, 2.35), (.46, .42, .30), (.17, .17, .13)); bar("Dark", (2.6, 3.75, 2.4), (3.02, 3.98, 2.38), .055, 7)
        cyl("Steel", "b", (1.75, 1.45, -6.1), .17, .4, 14, .02); cyl("Hole", "b", (1.75, 1.45, -6.505), .12, .02, 14, 0)
    for z in (-.6, -1.6, -2.6, -3.5): bar("Dark", (-1.85, 5.98, z), (1.85, 5.98, z), .055, 6)
    egg("Dark", (0, 5.86, .62), (3.0, .24, .34), (.16, .1, .12)); egg("Glow", (0, 5.86, .79), (2.7, .10, .06), (.08, .04, .02))
    egg("Case", (0, 6.28, -2.5), (2.6, .46, 1.5), (.14, .12, .14))
    antenna(1.7, 5.75, -4.0, 3.4)
    def front(): curved(top, ET, [side(W1, 1.5, 4)]); handle(DO, 3.04, -.36, 3.25); lining(2.66, -.5, 2.1, 2.2, 3.5)
    def aft(): curved(top, ET, [side(W2, 1.5, 4)]); handle(DR, 3.04, -2.2, 3.25); lining(2.66, -2.1, -.95, 2.2, 3.5)
    for s, n in ((1, "L"), (-1, "R")):
        door(N + "Door" + n, s, leaf, dict(pivot=turned(s * 2.95, 3, 2.35), axis=[0, 1, 0], degrees=-64 * s), turned(s * 1.2, 2.6, .6), front, "Hinged at its front edge.")
        door(N + "Rear" + n, s, rear, dict(pivot=turned(s * 2.95, 3, -.74), axis=[0, 1, 0], degrees=-64 * s), turned(s * 1.2, 2.7, -2.3), aft, "Hinged at its front edge.")
    lines(N + "Body", [(-6.0, 2.3, 3.3)], [(5.6, 1.7), (3.8, 1.7)], [(1.7, 3.8, 5.6)], [(2.1, 5.4), (2.1, 4.2)])
    wheel(N + "Wheel", WR, 1.15); clean()

ONLY = next((a[5:].split(",") for a in sys.argv if a.startswith("only=")), None)
for f in (interceptor, scout, carrier, warden):
    if not ONLY or f.__name__ in ONLY: f()
