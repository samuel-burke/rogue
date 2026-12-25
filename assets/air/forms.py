"""Shapes that flow, for build_air.py: skins drawn through sections, turned pieces, swept
pieces, and plates that lie on a skin. All of it in Roblox axes (+X right, +Y up, front -Z),
in studs, from the origin of the thing it belongs to.

    start("AirGun", scale=1.6)        what follows belongs to this one
    with layer("Gun"): ...            and to this mesh of it. "Body" without it
    with high(): ...                  only baked on (bolts, seams), no triangles
    with place((x, y, z), (rx, ry, rz), mirror): ...   everything in there is moved

Each shape is drawn by a function that takes a colour's name first.
"""
import bpy, bmesh, math
from contextlib import contextmanager
from mathutils import Matrix, Vector, Euler
from mathutils.bvhtree import BVHTree

PROPS, ORDER = {}, []
_now = dict(prop=None, layer="Body", high=False, frame=Matrix(), sides=(1,))
V = Vector
R = lambda deg: Euler([math.radians(a) for a in deg], "XYZ").to_matrix()

def start(name, scale=1.6, **info):
    """scale: how much larger it is baked, so that wear and dirt are in proportion to it."""
    PROPS[name] = dict(low={}, high={}, scale=scale, info=info); ORDER.append(name)
    _now.update(prop=name, layer="Body", high=False, frame=Matrix(), sides=(1,))
@contextmanager
def _set(**kw):
    old = {k: _now[k] for k in kw}; _now.update(kw)
    try: yield
    finally: _now.update(old)
def layer(name): return _set(layer=name)
def high(): return _set(high=True)
def both(): return _set(sides=(1, -1))
def place(at=(0, 0, 0), rot=(0, 0, 0)): return _set(frame=_now["frame"] @ (Matrix.Translation(at) @ R(rot).to_4x4()))

def put(mat, bm, shut=None):
    """shut: a closed solid, which hides what is inside it."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bm.verts.ensure_lookup_table()
    if shut is None: shut = all(len(e.link_faces) == 2 for e in bm.edges)
    if shut: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.index_update(); pts = [v.co.copy() for v in bm.verts]; faces = [[v.index for v in f.verts] for f in bm.faces]; bm.free()
    box = PROPS[_now["prop"]]["high" if _now["high"] else "low"].setdefault(_now["layer"], [])
    for s in _now["sides"]:
        P = [_now["frame"] @ p for p in pts]; F = faces
        if s < 0: P = [V((-p.x, p.y, p.z)) for p in P]; F = [f[::-1] for f in faces]
        box.append((mat, P, F, shut))

def _object(bm):
    me = bpy.data.meshes.new("t"); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o); return o
def cut(bm, cutters, how="DIFFERENCE"):
    """bm with these taken out of it."""
    a = _object(bm); tools = []
    for c in cutters:
        b = _object(c); tools.append(b); m = a.modifiers.new("c", "BOOLEAN"); m.operation = how; m.object = b; m.solver = "EXACT"
    got = bmesh.new(); got.from_mesh(a.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
    for o in [a, *tools]: me = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
    bmesh.ops.dissolve_degenerate(got, dist=1e-4, edges=got.edges); return got

# SOLIDS --------------------------------------------------------------------------------
def cube(size, at=(0, 0, 0), rot=(0, 0, 0), bev=0, seg=1, top=(1, 1), low=(1, 1), push=0):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); r = R(rot)
    for v in bm.verts:
        up = v.co.y > 0; t = top if up else low; v.co = V((v.co.x * size[0] * t[0], v.co.y * size[1], v.co.z * size[2] * t[1] + (push if up else 0)))
    if bev: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=seg, affect="EDGES", clamp_overlap=True, profile=.5)
    for v in bm.verts: v.co = r @ v.co + V(at)
    return bm
def box(mat, size, at=(0, 0, 0), rot=(0, 0, 0), bev=0, **kw): put(mat, cube(size, at, rot, bev, **kw))

def turned(line, at=(0, 0, 0), axis=(0, 1, 0), seg=16, ring=False, turn=0):
    """A lathe's work. line: (how far along the axis, radius). ring: hollow, the line closes on itself."""
    q = V((0, 1, 0)).rotation_difference(V(axis).normalized()).to_matrix(); bm = bmesh.new(); rows = []
    for y, r in line:
        if r < 1e-5: rows.append([bm.verts.new(q @ V((0, y, 0)) + V(at))])
        else: rows.append([bm.verts.new(q @ V((math.cos((i + turn) / seg * math.tau) * r, y, math.sin((i + turn) / seg * math.tau) * r)) + V(at)) for i in range(seg)])
    pairs = list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if ring else [])
    for a, b in pairs:
        for i in range(seg):
            j = (i + 1) % seg
            if len(a) == 1 and len(b) == 1: break
            if len(a) == 1: bm.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1: bm.faces.new((a[i], b[0], a[j]))
            else: bm.faces.new((a[i], b[i], b[j], a[j]))
    if not ring:
        for row in (rows[0], rows[-1]):
            if len(row) > 1: bm.faces.new(row)
    return bm
def lathe(mat, line, at=(0, 0, 0), axis=(0, 1, 0), **kw): put(mat, turned(line, at, axis, **kw))
def rod(mat, a, b, r, r2=None, seg=10, bev=0):
    d = (V(b) - V(a)); n = d.length; r2 = r if r2 is None else r2
    lathe(mat, [(0, r - bev), (bev, r), (n - bev, r2), (n, r2 - bev)] if bev else [(0, r), (n, r2)], a, d, seg=seg)
def tube(mat, a, b, r, inner, seg=16, lip=0):
    d = V(b) - V(a); n = d.length
    lathe(mat, [(0, inner), (0, r), (n - lip, r), (n, r - lip), (n, inner)], a, d, seg=seg, ring=True)

def smooth_line(P, steps):
    P = [V(p) for p in P]; out = []
    for i in range(len(P) - 1):
        p0, p1, p2, p3 = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]
        for k in range(steps): t = k / steps; out.append(.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    return out + [P[-1]]
def outline(w, h, e, seg, turn=.5):
    """Between an ellipse (e 2) and a box (e 8)."""
    P = []
    for i in range(seg):
        a = (i + turn) / seg * math.tau; c, s = math.cos(a), math.sin(a)
        P.append((math.copysign(abs(c) ** (2 / e), c) * w, math.copysign(abs(s) ** (2 / e), s) * h))
    return P
def sweep(mat, pts, sizes, seg=8, e=2., steps=3, up=(0, 1, 0), turn=.5, ends=True):
    """A bar along a bent line. sizes: (half as wide, half as high) at each of the points, or one for all."""
    if not isinstance(sizes, list): sizes = [sizes] * len(pts)
    sizes = [s if isinstance(s, tuple) else (s, s) for s in sizes]
    L = smooth_line(pts, steps) if steps > 1 else [V(p) for p in pts]; S = smooth_line([(*s, 0) for s in sizes], steps) if steps > 1 else [V((*s, 0)) for s in sizes]
    bm = bmesh.new(); rows = []; side = None
    for i, p in enumerate(L):
        d = (L[min(i + 1, len(L) - 1)] - L[max(i - 1, 0)]).normalized(); side = side - d * side.dot(d) if side else d.cross(V(up)); side = side.normalized() if side.length > 1e-3 else V((1, 0, 0)); u = side.cross(d).normalized()
        rows.append([bm.verts.new(p + side * x + u * y) for x, y in outline(max(S[i].x, 1e-3), max(S[i].y, 1e-3), e, seg, turn)])
    for a, b in zip(rows, rows[1:]):
        for i in range(seg): bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    if ends: bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1])
    put(mat, bm)
def hose(mat, pts, r, seg=6, steps=4): sweep(mat, pts, r, seg, 2., steps)

def slab(points, thick, axis="x", bev=0, seg=1, at=0.):
    """A plate cut to an outline, `thick` along the axis. x: points are (z, y). y: (x, z). z: (x, y)."""
    where = dict(x=lambda a, b, t: V((t, b, a)), y=lambda a, b, t: V((a, t, b)), z=lambda a, b, t: V((a, b, t)))[axis]
    bm = bmesh.new(); A = [bm.verts.new(where(a, b, at + thick / 2)) for a, b in points]; Bk = [bm.verts.new(where(a, b, at - thick / 2)) for a, b in points]; n = len(points)
    bm.faces.new(A); bm.faces.new(Bk[::-1])
    for i in range(n): bm.faces.new((A[i], Bk[i], Bk[(i + 1) % n], A[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bev:
        rim = [e for e in bm.edges if e.verts[0] in A and e.verts[1] in A or e.verts[0] in Bk and e.verts[1] in Bk]
        bmesh.ops.bevel(bm, geom=rim, offset=bev, segments=seg, affect="EDGES", clamp_overlap=True)
    return bm
def plate(mat, points, thick, axis="x", **kw): put(mat, slab(points, thick, axis, **kw))
def rounded(points, r, n=3):
    """The outline with its corners cut round. r: one for all, or one for each."""
    out = []; m = len(points)
    for i, p in enumerate(points):
        p = V((*p, 0)); a = V((*points[i - 1], 0)); b = V((*points[(i + 1) % m], 0)); q = r[i] if isinstance(r, (list, tuple)) else r
        q = min(q, (a - p).length * .48, (b - p).length * .48)
        if q < 1e-4: out.append((p.x, p.y)); continue
        s, e = p + (a - p).normalized() * q, p + (b - p).normalized() * q
        for k in range(n + 1): t = k / n; w = s * (1 - t) ** 2 + p * 2 * t * (1 - t) + e * t * t; out.append((w.x, w.y))
    return out

# SKINS ---------------------------------------------------------------------------------
class Skin:
    """A body drawn through sections along z: (z, middle y, half as wide, up, down, e)."""
    def __init__(s, keys, x=0.): s.K = keys; s.x = x
    def at(s, z):
        K = s.K; z = max(K[0][0], min(K[-1][0], z)); i = next((i for i in range(len(K) - 1) if z <= K[i + 1][0]), len(K) - 2)
        t = (z - K[i][0]) / (K[i + 1][0] - K[i][0]); g = lambda k: K[max(0, min(len(K) - 1, k))]; out = []
        for c in range(1, 6):
            p1, p2 = K[i][c], K[i + 1][c]; h = K[i + 1][0] - K[i][0]
            m1 = (p2 - g(i - 1)[c]) / max(1e-6, K[i + 1][0] - g(i - 1)[0]) * h; m2 = (g(i + 2)[c] - p1) / max(1e-6, g(i + 2)[0] - K[i][0]) * h
            if (p2 - p1) * m1 <= 0: m1 = 0
            if (p2 - p1) * m2 <= 0: m2 = 0
            out.append((2 * t ** 3 - 3 * t * t + 1) * p1 + (t ** 3 - 2 * t * t + t) * m1 + (3 * t * t - 2 * t ** 3) * p2 + (t ** 3 - t * t) * m2)
        return out
    def on(s, z, deg, off=0.):
        """deg: 0 its right side, 90 the top."""
        cy, w, hu, hd, e = s.at(z); a = math.radians(deg); c, n = math.cos(a), math.sin(a)
        def p(a):
            c, n = math.cos(a), math.sin(a); return V((math.copysign(abs(c) ** (2 / e), c) * w, math.copysign(abs(n) ** (2 / e), n) * (hu if n >= 0 else hd), 0))
        q = p(a); t = (p(a + .02) - p(a - .02)); nor = V((t.y, -t.x, 0)); nor = nor.normalized() if nor.length > 1e-9 else V((c, n, 0))
        return V((s.x + q.x, cy + q.y, z)) + nor * off
    def zs(s, z0, z1, n): return [z0 + (z1 - z0) * i / n for i in range(n + 1)]
def body(mat, k, n=10, seg=16, off=0., z0=None, z1=None):
    z0 = k.K[0][0] if z0 is None else z0; z1 = k.K[-1][0] if z1 is None else z1
    bm = bmesh.new(); rows = [[bm.verts.new(k.on(z, (i + .5) / seg * 360, off)) for i in range(seg)] for z in k.zs(z0, z1, n)]
    for a, b in zip(rows, rows[1:]):
        for i in range(seg): bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1]); put(mat, bm)
def shell(mat, k, z0, z1, a0, a1, off=.03, thick=.05, n=6, m=6, skew=0., bev=.35):
    """A plate that lies on a skin. The rim is turned down to it, the hidden side is left out."""
    bm = bmesh.new(); G = []
    for i in range(m + 1):
        u = i / m; a = a0 + (a1 - a0) * u; lean = skew * (2 * u - 1)
        G.append([bm.verts.new(k.on(z0 + (z1 - z0) * j / n + lean * (1 - 2 * j / n if skew else 0), a, off)) for j in range(n + 1)])
    for i in range(m):
        for j in range(n): bm.faces.new((G[i][j], G[i + 1][j], G[i + 1][j + 1], G[i][j + 1]))
    rim = [(i, 0) for i in range(m + 1)] + [(m, j) for j in range(1, n + 1)] + [(i, n) for i in range(m - 1, -1, -1)] + [(0, j) for j in range(n - 1, 0, -1)]
    low = []
    for i, j in rim:
        a = a0 + (a1 - a0) * i / m; low.append(bm.verts.new(k.on(z0 + (z1 - z0) * j / n + (skew * (2 * i / m - 1) * (1 - 2 * j / n) if skew else 0), a, off - thick)))
    for q in range(len(rim)):
        (i, j), (c, d) = rim[q], rim[(q + 1) % len(rim)]; bm.faces.new((G[i][j], G[c][d], low[(q + 1) % len(rim)], low[q]))
    # Outwards is away from the middle.
    bm.normal_update(); mid = V((k.x, k.at((z0 + z1) / 2)[0], (z0 + z1) / 2)); f = bm.faces[:][m // 2 * n + n // 2] if len(bm.faces) > m // 2 * n + n // 2 else bm.faces[:][0]
    if f.normal.dot(f.calc_center_median() - mid) < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
    put(mat, bm, shut=False)
def hatch(k, z0, z1, a0, a1, mat="Armor", off=.0, gap=.012, **kw):
    """A lid in a skin: the dark gap round it, and the lid. Baked, and finer than the skin, so that no part of it sinks in."""
    kw.update(n=14, m=14)
    r = max(k.at((z0 + z1) / 2)[1], .1); d = math.degrees(gap / r)
    with high(): shell("Gap", k, z0 - gap, z1 + gap, a0 - d, a1 + d, off + .010, .02, **kw); shell(mat, k, z0, z1, a0, a1, off + .018, .02, **kw)
def seam(k, z, off=0., wide=.014, a0=0., a1=360., m=24):
    with high(): shell("Gap", k, z - wide / 2, z + wide / 2, a0, a1, off + .004, .01, n=1, m=m)
def bolts(spots, way, r=.02, mat="Steel", tall=.012):
    with high():
        for s in spots: rod(mat, V(s) - V(way).normalized() * tall, V(s) + V(way).normalized() * tall, r, r * .8, seg=6)
def wing(mat, secs, n=5, cutters=()):
    """secs: (x, y, front z, back z, half as thick)."""
    bm = bmesh.new(); rows = []
    shape = [(0, 0), (.06, .55), (.25, 1), (.55, .82), (1, .06)]
    for x, y, z0, z1, t in secs: rows.append([bm.verts.new((x, y + h * t, z0 + (z1 - z0) * c)) for c, h in shape + [(c, -h * .8) for c, h in shape[:0:-1]]])
    q = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(q): bm.faces.new((a[i], a[(i + 1) % q], b[(i + 1) % q], b[i]))
    bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1])
    put(mat, cut(bm, list(cutters)) if cutters else bm)

# TOGETHER ------------------------------------------------------------------------------
def _buried(prims):
    """What is wholly inside another solid is never seen: no triangles for it, and no room in the picture."""
    solid = []
    for n, (mat, P, F, shut) in enumerate(prims):
        if shut: solid.append((n, BVHTree.FromPolygons(P, F), V([min(p[i] for p in P) for i in range(3)]), V([max(p[i] for p in P) for i in range(3)])))
    ways = [V((.31, .77, .55)).normalized(), V((-.62, .21, -.75)).normalized(), V((.12, -.93, .33)).normalized()]
    def inside(p, tree):
        votes = 0
        for w in ways:
            hits, at = 0, p.copy()
            for _ in range(40):
                h = tree.ray_cast(at, w)
                if h[0] is None: break
                hits += 1; at = h[0] + w * 1e-4
            votes += hits % 2
        return votes >= 2
    out = []; gone = 0
    for n, (mat, P, F, shut) in enumerate(prims):
        keep = F
        for m, tree, lo, hi in solid:
            if m == n or any(min(p[i] for p in P) > hi[i] or max(p[i] for p in P) < lo[i] for i in range(3)): continue
            known = {}
            def hid(i):
                if i not in known: p = P[i]; known[i] = all(lo[k] < p[k] < hi[k] for k in range(3)) and inside(p, tree)
                return known[i]
            keep = [f for f in keep if not (all(hid(i) for i in f) and inside(sum((P[i] for i in f), V()) / len(f), tree))]
        gone += len(F) - len(keep); out.append((mat, P, keep, shut))
    return _covered(out), gone
def _covered(prims):
    """Nor is the part of a skin that lies under its plates: their rims go down into it."""
    lids = [BVHTree.FromPolygons(P, F) for mat, P, F, shut in prims if not shut]; out = []
    for mat, P, F, shut in prims:
        keep = []
        for f in F if shut else []:
            mid = sum((P[i] for i in f), V()) / len(f); n = V()
            for a, b in zip(f, (*f[1:], f[0])): n += P[a].cross(P[b])
            if n.length < 1e-9: continue
            n.normalize(); spots = [mid, *(P[i].lerp(mid, .04) for i in f), *(((P[a] + P[b]) / 2).lerp(mid, .04) for a, b in zip(f, (*f[1:], f[0])))]
            if not all(any((h := t.ray_cast(p - n * .004, n, .10))[0] is not None for t in lids) for p in spots): keep.append(f)
        out.append((mat, P, keep if shut else F, shut))
    return out
def make(name, prims, mats, tidy=True):
    """One object out of a layer's shapes, in Blender's axes."""
    if tidy: prims, gone = _buried(prims)
    P, F, M = [], [], []; slots = []
    for mat, p, f, _ in prims:
        if mat not in slots: slots.append(mat)
        used = sorted({i for face in f for i in face}); back = {i: len(P) + k for k, i in enumerate(used)}
        P += [V((p[i].x, -p[i].z, p[i].y)) for i in used]; F += [[back[i] for i in face] for face in f]; M += [slots.index(mat)] * len(f)
    me = bpy.data.meshes.new(name); me.from_pydata(P, [], F); me.update()
    for s in slots: me.materials.append(mats[s])
    for q, m in zip(me.polygons, M): q.material_index = m; q.use_smooth = True
    me.use_auto_smooth = True; me.auto_smooth_angle = math.radians(42)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o
