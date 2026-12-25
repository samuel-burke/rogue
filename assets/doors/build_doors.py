"""Working doors: the silver car's butterfly doors, and the army truck's doors, tailgate and wheels.

Run: Blender -b -t 5 -P build_doors.py -- [norender] [quick] [views=car_open_front,truck_half_rear]
Writes doors.glb, parts.json and renders/ beside this file. Reads assets/car/car.blend and changes nothing there.

The shape tools are the same as in assets/props3/build_props3.py: studs, Y up, front towards +Z, all turned half
round on output so that files face -Z. Car shapes are written in the car's own space inside `with at(ry(180))`.
"""
import bpy, bmesh, sys, math, os, json
from collections import defaultdict
from contextlib import contextmanager
from mathutils import Vector as V, Matrix as M

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.dirname(os.path.abspath(__file__))
PI, D = math.pi, math.radians
opt = lambda k: next((a[len(k) + 1:].split(",") for a in ARGS if a.startswith(k + "=")), None)
ONLY, VIEWS, SETS = opt("only"), opt("views"), opt("set") or ["all"]
SET, GROUP = "all", [""]
to_bl = lambda p: V((-p[0], p[2], p[1]))      # the half turn and the axis change in one

# ================================================================ toolkit
PROPS, CUR = {}, [M.Identity(4)]
ORDER = []

class Prim:
    __slots__ = ("line", "group", "layer", "p", "n", "f", "planes", "lo", "hi")

def start(name, **info):
    PROPS[name] = dict(prims=[], info=info, set=SET); ORDER.append(name)

@contextmanager
def group(name):
    """Shapes made in here go to their own meshes, "<Prop>_<name><Layer>", because they move."""
    GROUP.append(name)
    try: yield
    finally: GROUP.pop()

@contextmanager
def at(*ms):
    m = CUR[-1]
    for k in ms: m = m @ k
    CUR.append(m)
    try: yield
    finally: CUR.pop()
mv = lambda x=0, y=0, z=0: M.Translation(V((x, y, z)))
rx = lambda a: M.Rotation(D(a), 4, "X")
ry = lambda a: M.Rotation(D(a), 4, "Y")
rz = lambda a: M.Rotation(D(a), 4, "Z")
MX = M.Diagonal(V((-1, 1, 1, 1)))
def both():
    """Once as written, once mirrored in X."""
    for m in (M.Identity(4), MX):
        with at(m): yield -1 if m is MX else 1

def emit(layer, pts, nrm, faces, extra=()):
    """faces: index lists. extra: faces kept only as bounding planes (open ends)."""
    m = CUR[-1]; r = m.to_3x3()
    q = Prim(); q.layer = GROUP[-1] + layer; q.group = GROUP[-1]; fr = sys._getframe(1)
    while fr.f_code.co_name != "<module>": fr = fr.f_back
    q.line = fr.f_lineno
    q.p = [m @ V(p) for p in pts]; q.n = [(r @ V(n)).normalized() for n in nrm]; q.f = []
    planes, seen = [], defaultdict(int)
    def mark(f):                                       # a solid is closed if each edge has two faces
        k = [tuple(round(c, 4) for c in q.p[i]) for i in f]; k = [a for i, a in enumerate(k) if a != k[i - 1]]
        for i in range(len(k)): seen[frozenset((k[i - 1], k[i]))] += 1
    def normal(f):
        n = V()
        for i in range(len(f)): n += q.p[f[i]].cross(q.p[f[(i + 1) % len(f)]])
        return n
    for f in faces:
        f = [i for k, i in enumerate(f) if (q.p[i] - q.p[f[k - 1]]).length > 1e-6]
        if len(f) < 3: continue
        mark(f); n = normal(f)
        if n.length < 1e-9: continue
        if n.dot(sum((q.n[i] for i in f), V())) < 0: f.reverse(); n = -n
        q.f.append(tuple(f)); planes.append((n.normalized(), q.p[f[0]]))
    mid = sum(q.p, V()) / len(q.p)
    for f in extra:
        mark(f); n = normal(f).normalized()
        if n.dot(q.p[f[0]] - mid) < 0: n = -n
        planes.append((n, q.p[f[0]]))
    convex = all(c == 2 for c in seen.values()) and all((p - o).dot(n) < 4e-4 for n, o in planes for p in q.p)
    convex = convex and all(min((p - o).dot(n) for p in q.p) < -1e-3 for n, o in planes)
    q.planes = planes if convex else None
    q.lo = V([min(p[k] for p in q.p) for k in range(3)]); q.hi = V([max(p[k] for p in q.p) for k in range(3)])
    PROPS[ORDER[-1]]["prims"].append(q)

def area(P): return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(P, P[1:] + P[:1])) / 2
def ccw(P):
    P = [V((p[0], p[1])) for p in P]
    return P if area(P) > 0 else P[::-1]
def cutc(P, c):
    """Cut every corner of the outline by c."""
    P = ccw(P); out = []
    for i, p in enumerate(P):
        out += [p + (P[i - 1] - p).normalized() * c, p + (P[(i + 1) % len(P)] - p).normalized() * c]
    return out
rect = lambda x0, y0, x1, y1: [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
class Round(list): pass                               # an outline whose corners are shaded smooth
def ngon(r, n, a0=0): return (Round if n > 6 else list)((r * math.cos(a0 + 2 * PI * i / n), r * math.sin(a0 + 2 * PI * i / n)) for i in range(n))
def edges(P, soft=33):
    """Edge normals, mitre vectors (offset inwards by 1) and whether the corner is sharp."""
    n = len(P); en = []
    for i in range(n):
        d = (P[(i + 1) % n] - P[i]).normalized(); en.append(V((d.y, -d.x)))
    mit, sharp = [], []
    for i in range(n):
        a, b = en[i - 1], en[i]; k = 1 + a.dot(b)
        mit.append(-(a + b) / max(k, .15)); sharp.append(a.dot(b) < math.cos(D(soft)))
    return en, mit, sharp

def wall(P, z0, z1, b, tap, lift, soft=33):
    """Side ring and chamfer up to the cap. Returns pts, normals, faces, base ids, cap ids per corner."""
    en, mit, sharp = edges(P, soft); n = len(P); H = max(z1 - z0, 1e-6)
    pts, nrm, faces = [], [], []
    slope = lambda e: V((e.x * H, e.y * H, tap)).normalized()
    def add(p, z, nn): pts.append(V((p.x, p.y, z))); nrm.append(nn); return len(pts) - 1
    lo, hi = [], []                                   # per corner: ids on the edge before and after
    zt = z1 - b
    for ring, z, ins in ((lo, z0, 0), (hi, zt, tap * (zt - z0) / H)):
        for i in range(n):
            c = P[i] + mit[i] * ins
            if sharp[i]:
                k = min(b, (P[i] - P[i - 1]).length * .45, (P[(i + 1) % n] - P[i]).length * .45)
                e0 = (P[i - 1] - P[i]).normalized(); e1 = (P[(i + 1) % n] - P[i]).normalized()
                ring.append((add(c + e0 * k, z, slope(en[i - 1])), add(c + e1 * k, z, slope(en[i]))))
            else:
                a = add(c, z, slope((en[i - 1] + en[i]).normalized())); ring.append((a, a))
    q = [P[i] + mit[i] * (tap + b) for i in range(n)]
    if any((q[(i + 1) % n] - q[i]).dot(P[(i + 1) % n] - P[i]) <= 0 for i in range(n)): print("  CAP FOLDS, line", sys._getframe(2).f_lineno, "cut the corners more or taper less")
    cap = [add(P[i] + mit[i] * (tap + b), z1, V((0, 0, lift))) for i in range(n)]
    for i in range(n):
        j = (i + 1) % n
        faces.append([lo[i][1], lo[j][0], hi[j][0], hi[i][1]])
        if b > 0: faces.append([hi[i][1], hi[j][0], cap[j], cap[i]])
        if sharp[i] and b > 0:
            faces.append([lo[i][0], lo[i][1], hi[i][1], hi[i][0]])
            faces.append([hi[i][0], hi[i][1], cap[i]])
    base = [k for a, c in lo for k in ((a, c) if a != c else (a,))]
    return pts, nrm, faces, base, cap

def prism(layer, P, t, b=.02, tap=0, closed=False, cap=True):
    """Outline raised along local Z from 0 to t. closed: chamfered at the bottom as well."""
    soft = 55 if isinstance(P, Round) else 33; P = ccw(P)
    if not closed:
        p, n, f, base, top = wall(P, 0, t, b, tap, 1, soft)
        emit(layer, p, n, f + ([top] if cap else []), [base] + ([] if cap else [top]))
    else:
        h = t / 2; p, n, f, base, top = wall(P, h, t, b, tap, 1, soft)
        k = len(p); p2 = [V((q.x, q.y, t - q.z)) for q in p]; n2 = [V((q.x, q.y, -q.z)) for q in n]
        f2 = [[i + k for i in g] for g in f] + [[i + k for i in top]]
        if tap == 0:                                   # one tall side instead of two halves
            mid = {i: i for i in base}
            low = {tuple(round(c, 5) for c in p[i][:2]) + tuple(round(c, 3) for c in n[i]): i for i in range(k) if abs(p[i].z - (t - b)) < 1e-6}
            for i in base:
                key = tuple(round(c, 5) for c in p[i][:2]) + tuple(round(c, 3) for c in n[i])
                j = low.get(key)
                if j is not None: p[i] = V(p2[j]); n[i] = V(n[i])
            drop = lambda g: len(g) == 4 and sum((i - k) in mid for i in g) == 2
            f2 = [g for g in f2 if not drop(g)]
        emit(layer, p + p2, n + n2, f + [top] + f2)

# ---- faces of the prop: 2D points are always given in the prop's own axes
FACES = dict(f=((1, 0, 0), (0, 1, 0), (0, 0, 1)), b=((-1, 0, 0), (0, 1, 0), (0, 0, -1)),
             r=((0, 0, -1), (0, 1, 0), (1, 0, 0)), l=((0, 0, 1), (0, 1, 0), (-1, 0, 0)),
             t=((1, 0, 0), (0, 0, -1), (0, 1, 0)), d=((1, 0, 0), (0, 0, 1), (0, -1, 0)))
FLIP = dict(f=(1, 1), b=(-1, 1), r=(-1, 1), l=(1, 1), t=(1, -1), d=(1, 1))
def face(k, plane):
    u, v, w = map(V, FACES[k]); m = M((u, v, w)).transposed().to_4x4()
    s = 1 if k in "frt" else -1
    return mv(*(V(map(abs, FACES[k][2])) * plane)) @ m
def loc(k, P): a, b = FLIP[k]; return [(p[0] * a, p[1] * b) for p in P]
def outline(P): return rect(*P) if len(P) == 4 and not hasattr(P[0], "__len__") else P

def pl(layer, k, plane, P, t, b=.02, cut=0, tap=0, closed=False):
    """A plate on face k. P: a rectangle (a0, b0, a1, b1) or an outline."""
    P = outline(P); P = cutc(P, cut) if cut else P
    with at(face(k, plane)): prism(layer, loc(k, P), t, b, tap, closed)
def box(layer, c, s, b=.03, cut=0):
    x, y, z = c; w, h, d = s
    with at(mv(x, y, z - d / 2)): prism(layer, cutc(rect(-w/2, -h/2, w/2, h/2), cut) if cut else rect(-w/2, -h/2, w/2, h/2), d, b, 0, True)
def xp(layer, prof, x0, x1, b=.03, closed=True):
    """Side profile [(z, y)] run from x0 to x1."""
    with at(face("r", x0)): prism(layer, loc("r", prof), x1 - x0, b, 0, closed)
def cyl(layer, k, c, r, h, n=12, b=.02, tap=0, closed=False, a0=0):
    """Round bar standing on face direction k at point c."""
    with at(mv(*c), face(k, 0)): prism(layer, ngon(r, n, a0), h, b, tap, closed)
def ring(layer, k, plane, outer, inner, t, b=.02, cut=0, depth=0, bi=None):
    """A rectangular frame: outer and inner rectangles, inner wall down to depth."""
    bi = b if bi is None else bi
    o = ccw(loc(k, rect(*outer))); i4 = ccw(loc(k, rect(*inner)))
    s = min(range(4), key=lambda q: (o[q].x + o[q].y)); o = o[s:] + o[:s]
    s = min(range(4), key=lambda q: (i4[q].x + i4[q].y)); i4 = i4[s:] + i4[:s]
    P = cutc(o, cut) if cut else o
    p, n, f, base, cap = wall(P, 0, t, b, 0, 1)
    add = lambda q, z, nn: (p.append(V((q.x, q.y, z))), n.append(V(nn)), len(p) - 1)[2]
    en, mit, _ = edges(i4)
    top = [add(i4[q] - mit[q] * bi, t, (0, 0, 1)) for q in range(4)]
    for q in range(4):
        j = (q + 1) % 4
        if cut:
            f.append([cap[2*q+1], cap[(2*q+2) % 8], top[j], top[q]]); f.append([cap[2*q], cap[2*q+1], top[q]])
        else: f.append([cap[q], cap[j], top[j], top[q]])
        nn = (-en[q].x, -en[q].y, 0)
        a, c = add(i4[q], t - bi, nn), add(i4[j], t - bi, nn); d, e = add(i4[j], depth, nn), add(i4[q], depth, nn)
        f.append([a, c, d, e])
        if bi: f.append([top[q], top[j], c, a])
    with at(face(k, plane)): emit(layer, p, n, f)

def solid(layer, pts, b=.03):
    """Convex hull of the points with every edge chamfered."""
    bm = bmesh.new()
    for p in pts: bm.verts.new(p)
    r = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.dissolve_limit(bm, angle_limit=D(1.5), verts=bm.verts, edges=bm.edges)
    bm.normal_update(); mid = sum((v.co for v in bm.verts), V()) / len(bm.verts)
    P, N, F = [], [], []; at_v = defaultdict(list); at_e = defaultdict(list)
    for fc in bm.faces:
        nn = fc.normal.copy(); vs = [v for v in fc.verts]
        if nn.dot(fc.calc_center_median() - mid) < 0: nn = -nn; vs.reverse()
        ids = []
        for i, v in enumerate(vs):
            e0 = (vs[i-1].co - v.co).normalized(); e1 = (vs[(i+1) % len(vs)].co - v.co).normalized()
            P.append(v.co + (e0 + e1) * b / max(e0.cross(e1).length, .2)); N.append(nn); ids.append(len(P) - 1); at_v[v.index].append((nn, len(P) - 1))
        F.append(ids)
        for i in range(len(vs)):
            j = (i + 1) % len(vs); at_e[frozenset((vs[i].index, vs[j].index))].append((ids[i], ids[j]))
    for (a, c), (d, e) in at_e.values(): F.append([a, c, d, e])
    for vi, L in at_v.items():
        bm.verts.ensure_lookup_table(); ax = (bm.verts[vi].co - mid).normalized(); u = ax.orthogonal().normalized(); w = ax.cross(u)
        c = sum((P[i] for _, i in L), V()) / len(L)
        F.append([i for _, i in sorted(L, key=lambda q: math.atan2((P[q[1]] - c).dot(w), (P[q[1]] - c).dot(u)))])
    bm.free(); emit(layer, P, N, F)

def lathe(layer, prof, n=20, b=.02, a0=0, a1=2 * PI):
    """Profile [(r, y)] turned about local Y; sharp corners get a chamfer b. Outside is to the right going up."""
    pr = [V(q) for q in prof]; out = []
    for i, q in enumerate(pr):
        if 0 < i < len(pr) - 1 and b:
            d0, d1 = pr[i-1] - q, pr[i+1] - q
            if (-d0).angle(d1) > D(33):
                k = min(b, d0.length * .45, d1.length * .45); out += [q + d0.normalized() * k, q + d1.normalized() * k]; continue
        out.append(q)
    seg = [(c - a) for a, c in zip(out, out[1:])]; sn = [V((s.y, -s.x)).normalized() for s in seg]
    full = a1 - a0 > 2 * PI - 1e-6; m = n if full else n + 1
    P, N, F, rows = [], [], [], []
    for i, q in enumerate(out):
        if i == 0: nn = sn[0]
        elif i == len(out) - 1: nn = sn[-1]
        elif sn[i-1].angle(sn[i]) < D(24): nn = (sn[i-1] * seg[i-1].length + sn[i] * seg[i].length).normalized()
        else: nn = sn[i-1] if seg[i-1].length > seg[i].length else sn[i]
        row = []
        for j in range(m):
            a = a0 + (a1 - a0) * j / n; s, c = math.sin(a), math.cos(a)
            if q.x < 1e-6 and row: row.append(row[0]); continue
            P.append(V((q.x * s, q.y, q.x * c))); N.append(V((nn.x * s, nn.y, nn.x * c))); row.append(len(P) - 1)
        rows.append(row)
    for r0, r1 in zip(rows, rows[1:]):
        for j in range(m if full else m - 1):
            k = (j + 1) % m; g = []
            for i in (r0[j], r0[k], r1[k], r1[j]):
                if i not in g: g.append(i)
            F.append(g)
    if not full:                                        # a partial turn: close both ends
        for j, a, sg in ((0, a0, -1), (m - 1, a1, 1)):
            ids = []
            for row in rows: P.append(P[row[j]].copy()); N.append(V((math.cos(a) * sg, 0, -math.sin(a) * sg))); ids.append(len(P) - 1)
            F.append(ids)
    emit(layer, P, N, F, [r for r in (rows[0], rows[-1]) if full and len(set(r)) > 2])

def tube(layer, path, r, n=8, fil=.1, k=2, caps=False):
    """Round bar or hose along the points, corners bent with radius-like length fil."""
    P = [V(p) for p in path]; L = [P[0]]
    for a, q, c in zip(P, P[1:], P[2:]):
        d0, d1 = a - q, c - q; f = min(fil, d0.length * .49, d1.length * .49)
        s, e = q + d0.normalized() * f, q + d1.normalized() * f
        for i in range(k + 1): t = i / k; L.append(s * (1-t)**2 + q * 2*t*(1-t) + e * t*t)
    L.append(P[-1]); L = [q for i, q in enumerate(L) if i == 0 or (q - L[i-1]).length > 1e-5]
    pts, nrm, F, rows = [], [], [], []; u = None
    for i, q in enumerate(L):
        d = (L[min(i+1, len(L)-1)] - L[max(i-1, 0)]).normalized()
        u = d.orthogonal().normalized() if u is None else (u - d * u.dot(d)).normalized(); w = d.cross(u); row = []
        for j in range(n):
            a = 2 * PI * (j + .5) / n; o = u * math.cos(a) + w * math.sin(a); pts.append(q + o * r); nrm.append(o); row.append(len(pts) - 1)
        rows.append(row)
    for a, c in zip(rows, rows[1:]):
        for j in range(n): F.append([a[j], a[(j+1) % n], c[(j+1) % n], c[j]])
    if caps:
        for row, d in ((rows[0], L[0] - L[1]), (rows[-1], L[-1] - L[-2])):
            ids = []
            for i in row: pts.append(pts[i].copy()); nrm.append(d.normalized()); ids.append(len(pts) - 1)
            F.append(ids)
    emit(layer, pts, nrm, F, [] if caps else [rows[0], rows[-1]])

def bolts(k, plane, spots, r=.045, layer="Metal", h=.02):
    """Hex screw heads."""
    for s in spots:
        with at(face(k, plane), mv(*loc(k, [s])[0])): prism(layer, ngon(r * .7, 6), h, 0) if r < .03 else cone(layer, r, h)
def cone(layer, r, h):
    P, N = [], []
    for rr, z, nn in ((r, 0, .8), (r * .66, h, 1.6)):
        for i in range(6): a = PI / 3 * i; P.append((rr * math.cos(a), rr * math.sin(a), z)); N.append((math.cos(a), math.sin(a), nn))
    emit(layer, P, N, [[i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i] for i in range(6)] + [list(range(6, 12))], [list(range(6))])
def corners(k, plane, R, m=.12, **kw):
    a0, b0, a1, b1 = R; bolts(k, plane, [(a0 + m, b0 + m), (a1 - m, b0 + m), (a1 - m, b1 - m), (a0 + m, b1 - m)], **kw)
def louvre(layer, k, plane, R, n, d=.07):
    """Down-turned slats across a rectangle, open behind."""
    (a0, b0), (a1, b1) = loc(k, [(R[0], R[1]), (R[2], R[3])]); a0, a1 = sorted((a0, a1)); b0, b1 = sorted((b0, b1)); p = (b1 - b0) / n
    P, N, F = [], [], []; nn = V((0, d, p * .72)).normalized()
    for i in range(n):
        y = b0 + p * i; o = len(P); lo, hi = y + p * .28, y + p
        P += [(a0, lo, d), (a1, lo, d), (a1, hi, 0), (a0, hi, 0), (a0, lo, d), (a1, lo, d), (a1, lo, 0), (a0, lo, 0)]
        N += [nn] * 4 + [(0, -1, 0)] * 4; F += [[o, o+1, o+2, o+3], [o+4, o+5, o+6, o+7]]
    with at(face(k, plane)): emit(layer, P, N, F)
def vent(k, plane, R, n, m=.09, t=.06, layer="Body", slat="Dark", cut=0, b=.018):
    """A framed grille: raised frame with slats set back in it."""
    a0, b0, a1, b1 = R; I = (a0 + m, b0 + m, a1 - m, b1 - m)
    ring(layer, k, plane, R, I, t, b, cut); louvre(slat, k, plane, I, n, t * .8)
def grip(layer, k, plane, a, b, out=.18, r=.04, foot="Dark", n=6):
    """A bar handle from point a to point b, standing off the face."""
    a, b = loc(k, [a, b]); A, B = V((*a, 0)), V((*b, 0)); o = V((0, 0, out))
    with at(face(k, plane)):
        tube(layer, [A, A + o, B + o, B], r, n, out * .5, 1)
        for q in (A, B):
            with at(mv(*q)): prism(foot, ngon(r * 2, 6), .03, 0)
def latch(k, plane, c, w=.2, h=.34, layer="Accent"):
    """Toggle latch: base, lever and keeper."""
    x, y = c; pl("Dark", k, plane, (x - w/2, y - h/2, x + w/2, y + h/2), .035, .012)
    s = 1 if k in "frbl" else -1
    pl(layer, k, plane + (.035 if k in "frt" else -.035), (x - w*.34, y - h*.38, x + w*.34, y + h*.2), .05, .015)
def keys(layer, spots, w, h, t=.05, tap=.012):
    """Key caps on the local XY plane."""
    for x, y in spots:
        with at(mv(x, y, 0)): prism(layer, rect(-w/2, -h/2, w/2, h/2), t, 0, tap)
def knob(c, r=.09, h=.1, layer="Metal"):
    with at(mv(*c)):
        prism("Dark", ngon(r * 1.35, 8), .02, 0); prism(layer, ngon(r, 8, PI/8), h, .018, .012)
def gland(k, c, r=.07, h=.1):
    cyl("Metal", k, c, r * 1.5, h * .6, 6, 0, .015)


def flange(r, R, t, n=8, b=.03, br=.07, seg=18, layer="Metal"):
    """A bolted pipe flange along local Y, its joint at y = t."""
    lathe(layer, [(r, 0), (R, 0), (R, t), (r, t)], seg, b)
    for i in range(n):
        with at(ry(360 / n * (i + .5))): bolts("d", 0, [(0, (r + R) / 2 + .02)], br, h=.05)
def run(a, b):
    """Frame at point a with local Y pointing at b."""
    a, b = V(a), V(b); return M.Translation(a) @ V((0, 1, 0)).rotation_difference(b - a).to_matrix().to_4x4()
def bar(layer, a, b, r, n=6, caps=False): tube(layer, [a, b], r, n, caps=caps)
def torus(layer, R, r, n=28, m=8):
    """A ring about local Z."""
    P, N, F = [], [], []
    for i in range(n):
        a = 2 * PI * i / n; c, s = math.cos(a), math.sin(a)
        for j in range(m): d = 2 * PI * j / m; q = (math.cos(d) * c, math.cos(d) * s, math.sin(d)); P.append((R * c + r * q[0], R * s + r * q[1], r * q[2])); N.append(q)
    for i in range(n):
        for j in range(m): F.append([i*m+j, i*m+(j+1)%m, (i+1)%n*m+(j+1)%m, (i+1)%n*m+j])
    emit(layer, P, N, F)
AX = rz(-90)                                             # local Y runs along +X

def sheet(layer, line, off):
    """A folded sheet: the polyline swept by off, each fold flat. Its outside is on the right of the line, seen from off."""
    P, N, F = [], [], []; o = V(off)
    for a, c in zip(line, line[1:]):
        a, c = V(a), V(c); n = (c - a).cross(o).normalized(); k = len(P); P += [a, c, c + o, a + o]; N += [n] * 4; F.append([k, k+1, k+2, k+3])
    emit(layer, P, N, F)
def loft(layer, rows):
    """A soft skin through rows of points; outside is where row x next row points."""
    n = len(rows[0]); P = [V(p) for r in rows for p in r]; F = []; N = [V() for _ in P]
    for i in range(len(rows) - 1):
        for j in range(n - 1):
            f = [i*n+j, i*n+j+1, (i+1)*n+j+1, (i+1)*n+j]; F.append(f); m = (P[f[1]] - P[f[0]]).cross(P[f[3]] - P[f[0]])
            for k in f: N[k] = N[k] + m
    emit(layer, P, N, F)
def corr(a, c, pitch, d):
    """Points of a corrugated line along the first axis from a to c, folding to depth d: [(along, depth)]."""
    n = round((c - a) / pitch); p = (c - a) / n; L = [(a, 0)]
    for i in range(n): s = a + i * p; L += [(s + p * .3, 0), (s + p * .45, -d), (s + p * .85, -d), (s + p, 0)]
    return L

# ================================================================ the silver car
CARDIR = os.path.normpath(os.path.join(OUT, "..", "car"))
CARLOOK = dict(Body=("SmoothPlastic", [158, 162, 168]), Trim=("SmoothPlastic", [29, 30, 33]), Glass=("SmoothPlastic", [39, 30, 22]), Interior=("SmoothPlastic", [48, 49, 53]), Seats=("SmoothPlastic", [206, 206, 206]), Metal=("SmoothPlastic", [150, 152, 156]))
bpy.ops.wm.open_mainfile(filepath=os.path.join(CARDIR, "car.blend"))
game = lambda v: V((v.x, v.z, -v.y))
def islands(name):
    """Loose parts of a car mesh, each a list of faces [(point, normal), ...] in the car's space."""
    me = bpy.data.objects[name].data; me.calc_normals_split(); use = defaultdict(list)
    for f in me.polygons:
        for v in f.vertices: use[v].append(f.index)
    left, out = set(range(len(me.polygons))), []
    while left:
        s = min(left); left.discard(s); L = [s]
        for i in L:
            for v in me.polygons[i].vertices:
                for j in use[v]:
                    if j in left: left.discard(j); L.append(j)
        out.append([[(game(me.vertices[me.loops[l].vertex_index].co), game(me.loops[l].normal)) for l in me.polygons[i].loop_indices] for i in L])
    return out
def raw(layer, faces):
    P, N, F = [], [], []
    for f in faces: F.append(list(range(len(P), len(P) + len(f)))); P += [p for p, _ in f]; N += [n for _, n in f]
    emit(layer, P, N, F); PROPS[ORDER[-1]]["prims"][-1].planes = None
def rims(faces):
    """The open edges of a loose part, as closed loops of points."""
    k = lambda p: tuple(round(c, 4) for c in p); n = defaultdict(int); nx = defaultdict(list)
    for f in faces:
        for i in range(len(f)): n[frozenset((k(f[i - 1][0]), k(f[i][0])))] += 1
    for e, c in n.items():
        if c == 1 and len(e) == 2: a, b = e; nx[a].append(b); nx[b].append(a)
    left, out = set(nx), []
    while left:
        L = [min(left)]; left.discard(L[0])
        while True:
            q = [v for v in nx[L[-1]] if v in left]
            if not q: break
            L.append(q[0]); left.discard(q[0])
        out.append([V(p) for p in L])
    return out
def patch(layer, rows, to):
    """Flat faces through rows of points, all turned towards the point or direction `to`."""
    P, N, F = [], [], []
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            q = [V(p) for p in (a[i], a[i + 1], b[i + 1], b[i])]; n = (q[2] - q[0]).cross(q[3] - q[1])
            if n.length < 1e-8: continue
            n.normalize(); d = to(sum(q, V()) / 4) if callable(to) else V(to); n = n if n.dot(d) > 0 else -n
            F.append(list(range(len(P), len(P) + 4))); P += q; N += [n] * 4
    emit(layer, P, N, F); PROPS[ORDER[-1]]["prims"][-1].planes = None
def holed(layer, loops, n, b=0):
    """A flat face with holes: first the outline, then each hole."""
    P = [V(p) for L in loops for p in L]; T = tessellate_polygon([[V(p) for p in L] for L in loops])
    emit(layer, P, [V(n)] * len(P), [list(t) for t in T]); PROPS[ORDER[-1]]["prims"][-1].planes = None
from mathutils.geometry import tessellate_polygon

CP = {n: islands(n) for n in ("Body", "Glass", "Trim", "Interior")}
span = lambda isl, k: (min(p[k] for f in isl for p, _ in f), max(p[k] for f in isl for p, _ in f))
DOOR = {}
for s in (-1, 1):
    side_ = lambda i: (span(i, 0)[0] > 0) if s > 0 else (span(i, 0)[1] < 0)
    near = lambda i, lo, hi: side_(i) and all(abs(a - b) < .06 for a, b in zip(span(i, 2), (lo, hi)))
    DOOR[s] = {}
    for key, name, lo, hi, high in (("skin", "Body", -3.02, 1.22, 1), ("glass", "Glass", -3.01, 1.52, 2), ("skinrim", "Trim", -3.05, 1.25, 1), ("glassrim", "Trim", -3.05, 1.55, 2)):
        hit = [i for i in CP[name] if near(i, lo, hi) and (span(i, 1)[1] > 2.2) == (high == 2)]
        assert len(hit) == 1, (key, s, len(hit)); DOOR[s][key] = hit[0]; CP[name] = [i for i in CP[name] if i is not hit[0]]
walls_ = [i for i in CP["Interior"] if span(i, 2) and abs(span(i, 2)[0] + 4.6) < .01 and abs(span(i, 2)[1] - 2.35) < .01]
assert len(walls_) == 1; CP["Interior"] = [i for i in CP["Interior"] if i is not walls_[0]]

# the cabin wall of build_car.py, as a rule: the line from floor to window at any z
WALL = [(-4.6,3.0,3.15,1.0),(-3.05,3.2,3.40,1.22),(-1.1,3.3,3.38,1.36),(.65,3.3,3.34,1.55),(1.6,3.25,3.22,1.68),(2.35,3.2,3.0,1.78)]; FL = -1.14
def wall_at(z):
    z = min(max(z, -4.6), 2.35); i = next(i for i in range(5) if z <= WALL[i + 1][0]); a, b = WALL[i], WALL[i + 1]; t = (z - a[0]) / (b[0] - a[0])
    b_, c, y = (a[k] + (b[k] - a[k]) * t for k in (1, 2, 3))
    return [(2.75, FL), (b_ - .12, -.5), (b_ - .1, .35), (b_ - .32, .5), (b_ - .3, .75), (c - .08, y - .06), (c + .02, y - .03)]
def on(L, v, k):
    """Point of the line L where coordinate k is v."""
    if v <= L[0][k]: return V(L[0])
    for a, b in zip(L, L[1:]):
        if v <= b[k]: return V(a).lerp(V(b), (v - a[k]) / (b[k] - a[k]))
    return V(L[-1])
HINGE = {}
def car_hinge(s): return dict(pivot=[s * 3.42, 1.37, -3.04], axis=[-.874, s * .483, s * -.054], degrees=70)

start("CarShell", look=CARLOOK, float=1, replaces=dict(CarShell_Body="Body", CarShell_Glass="Glass", CarShell_Trim="Trim", CarShell_Interior="Interior"), note="The car without its doors. LightsFront, LightsRear, InteriorSeats, Nozzles and the wheels stay as they are.")
with at(ry(180)):
    for n in ("Body", "Glass", "Trim", "Interior"): raw(n, [f for i in CP[n] for f in i])
    for s in (-1, 1):
        # J: the opening's own edge, half way across the shut line. Always worked on the right, then put on its side
        fl = lambda p: V((p[0] * s, p[1], p[2]))
        J = [fl(p) for p in max(rims(DOOR[s]["skinrim"]), key=lambda L: sum((a - b).length for a, b in zip(L, L[1:] + L[:1])))]
        def cut(a, b):
            i, j = (min(range(len(J)), key=lambda q: (J[q] - V(c)).length) for c in (a, b)); n = len(J)
            A = [J[(i + k) % n] for k in range((j - i) % n + 1)]; B = [J[(i - k) % n] for k in range((i - j) % n + 1)]
            return A if len(A) < len(B) else B
        FB, RB = (3.727, -.756, -2.862), (3.714, -.557, .601)
        front, rear = cut(FB, (3.45, 1.264, -3.049)), cut(RB, (3.349, 1.687, 1.25))
        J = [fl(p) for p in rims(DOOR[s]["skin"])[0]]; foot = [V((p.x, p.y - .014, p.z)) for p in cut(FB, RB)]; foot[0], foot[-1] = front[0], rear[0]
        ends = []
        for line, zf in ((front, lambda p: -3.05), (rear, lambda p: p.z + .02)):
            ys = sorted({round(p.y, 4) for p in line} | {y for y in (-.5, .35, .5, .75, 1.2) if line[0].y < y < line[-1].y})
            A = [on(line, y, 1) for y in ys]; B = []
            for p in A: z = zf(p); q = on(wall_at(z), p.y, 1); B.append(V((q[0], p.y, z)))
            ends.append(B); to = V((0, 0, 1 if line is front else -1))
            patch("Trim", [[fl(p) for p in A], [fl(p) for p in B]], to)
        # sill: a flat tread at the foot of the opening, a bright scuff plate on it, then down to the floor
        inn = [V((on(wall_at(p.z), p.y, 1)[0], p.y + .0, p.z)) for p in foot]; inn[0] = ends[0][0]; inn[-1] = ends[1][0]
        patch("Trim", [[fl(p) for p in foot], [fl(p) for p in inn]], (0, 1, 0))
        up = V((0, .012, 0)); pick = foot[1:-1], inn[1:-1]
        patch("Metal", [[fl(a.lerp(b, .22) + up) for a, b in zip(*pick)], [fl(a.lerp(b, .72) + up) for a, b in zip(*pick)]], (0, 1, 0))
        patch("Interior", [[fl(p) for p in inn], [fl((2.75, FL, p.z)) for p in inn]], (-s, 0, 0))
        # floor in one piece, walls before and behind the opening
        patch("Interior", [[(0, FL, -4.6), (0, FL, 2.35)], [fl((2.75, FL, -4.6)), fl((2.75, FL, 2.35))]], (0, 1, 0))
        patch("Interior", [[fl((x, y, -4.6)) for x, y in wall_at(-4.6)], [fl((x, y, -3.05)) for x, y in wall_at(-3.05)]], (-s, .4, 0))
        cols = []
        for i in range(7):
            y = wall_at(1.2)[i][1]; z = (on(rear, y, 1).z if y > -.5 else rear[0].z) + .02
            col = [z, 1.6, 2.35]; cols.append([fl((*wall_at(c)[i], c)) for c in col])
        patch("Interior", cols, (-s, .4, 0))

for s, n in ((-1, "L"), (1, "R")):
    start("CarDoor" + n, look=CARLOOK, float=1, hinge=car_hinge(s), seat=[s * 1.35, -1.15, 1.0], note=("Left, the driver's" if s < 0 else "Right") + " butterfly door: up, forward and a little out.")
    with at(ry(180)):
        d = DOOR[s]; raw("Body", d["skin"]); raw("Trim", d["skinrim"] + d["glassrim"]); raw("Glass", d["glass"])
        # the pane's inner face
        big = [f for f in d["glass"] if (f[0][0] - f[2][0]).cross(f[1][0] - f[-1][0]).length > .02]; m = sum((f[0][1] for f in big), V()).normalized()
        raw("Glass", [[(p - k * .06, -k) for p, k in f] for f in big if f[0][1].dot(m) > .8])
        L = rims(d["skin"])[0]; mid = sum(L, V()) / len(L); XI = s * 3.27
        R1 = [V((p.x + (XI - p.x) * .35, p.y, p.z)) .lerp(V((p.x + (XI - p.x) * .35, mid.y, mid.z)), .008) for p in L]
        R2 = [V((XI + s * .05, *(p.lerp(mid, .03))[1:])) for p in L]; R3 = [V((XI, *(p.lerp(mid, .055))[1:])) for p in L]
        out = lambda q: V((0, q.y - mid.y, (q.z - mid.z)))
        for a, b in ((L, R1), (R1, R2), (R2, R3)): patch("Trim", [a + a[:1], b + b[:1]], lambda q: out(q) + (V((-s * .9, 0, 0)) if b is R3 else V()))
        with at(M.Identity(4) if s < 0 else MX):            # drawn once as the left door, its inner face towards +X
            inner = [V((p.x if s < 0 else -p.x, p.y, p.z)) for p in R3]
            # moulded opening for the pocket, sunk into the panel
            pk = [(-2.45, -.56), (-.35, -.46), (-.05, -.12), (-2.35, -.12)]
            holed("Interior", [inner, [(-3.27, y, z) for z, y in pk]], (1, 0, 0))
            pin = [(z * .97 - .03, y * .94 - .02) for z, y in pk]; patch("Trim", [[(-3.27, y, z) for z, y in pk + pk[:1]], [(-3.38, y, z) for z, y in pin + pin[:1]]], lambda q: V((0, -.33 - q.y, -1.3 - q.z)))
            holed("Trim", [[(-3.38, y, z) for z, y in pin]], (1, 0, 0))
            # upholstered field, upper roll and armrest
            pl("Seats", "r", -3.27, [(-2.5, .42), (.55, .52), (.78, .98), (-2.55, .86)], .035, .02)
            pl("Interior", "r", -3.27, [(-2.62, .98), (.86, 1.12), (.95, 1.3), (-2.66, 1.1)], .06, .03)
            solid("Interior", [(-3.29, .3, -1.75), (-3.29, .3, .55), (-3.29, .06, -1.6), (-3.29, .06, .5), (-3.03, .3, -1.6), (-3.03, .34, .45), (-3.06, .16, -1.5), (-3.06, .16, .4)], .035)
            pl("Seats", "t", .3, [(-3.25, -.5), (-3.06, -.5), (-3.06, .42), (-3.25, .42)], .055, .025)
            # pull, release lever, switches, speaker
            tube("Metal", [(-3.27, .5, -1.95), (-3.1, .5, -1.9), (-3.1, .5, -1.25), (-3.27, .5, -1.2)], .035, 6, .06, 2)
            pl("Metal", "r", -3.235, [(-2.4, .6), (-2.02, .62), (-2.06, .74), (-2.4, .72)], .04, .012)
            for i in range(3): box("Trim", (-3.14, .315, -1.42 + i * .2), (.12, .05, .14), .012)
            pl("Trim", "r", -3.27, Round((-2.47 + .3 * math.cos(PI * i / 7), .1 + .3 * math.sin(PI * i / 7)) for i in range(14)), .02, .01)
            for i in range(3): y = -.03 + i * .12; pl("Metal", "r", -3.25, (-2.62, y, -2.32, y + .025), .012, 0)
            # latch on the rear edge, guide pins
            box("Metal", (-3.45, .1, .72), (.16, .3, .07), .015)

# ================================================================ the army truck
OLIVE = ("Metal", [82, 88, 66])
TL = dict(Body=OLIVE, Tail=("Neon", [150, 30, 24]), Glow=("Neon", [255, 236, 200]))
def strip(layer, line, x0, x1, inward=False):
    """The profile [(z, y)] run across X, each fold flat, facing away from (or to) the inside of a line that runs anticlockwise."""
    for a, b in zip(line, line[1:]):
        n = V((0, -(b[0] - a[0]), b[1] - a[1])).normalized(); n = -n if inward else n
        emit(layer, [(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])], [n] * 4, [[0, 1, 2, 3]]); PROPS[ORDER[-1]]["prims"][-1].planes = None
CAB = [(3.3, 2.5), (8.7, 2.5), (8.85, 4.75), (8.35, 7.0), (8.0, 7.3), (3.6, 7.3), (3.3, 7.0)]
INN = [(3.5, 3.38), (8.5, 3.38), (8.645, 4.75), (8.172, 6.88), (7.93, 7.1), (3.68, 7.1), (3.5, 6.92)]
ARCH = [(7.62, 2.5), (7.35, 2.85), (6.75, 3.2), (4.65, 3.2), (3.95, 2.85), (3.75, 2.5)]
OPEN = [(4.5, 4.0), (5.15, 3.4), (6.3, 3.4), (8.12, 4.0), (8.12, 6.95), (4.5, 6.95)]
ox = lambda L, k: [(z + (k if z < 5 else -k if z > 8 else 0), y + (k if y < 5 else -k)) for z, y in L]
XO, XI = 3.5, 3.28
start("TruckBody", look=TL, replaces=["ArmyTruck"], game="src/server/Truck.luau", note="The truck without doors, tailgate, wheels or canvas ends. Glow is the headlamps, Tail the rear lamps.", floorTop=3.32, cabFloorTop=3.38)
for s in both():
    box("Dark", (1.25, 2.2, -.6), (.4, .75, 16.2), .03)
for z in (5.7, -3.5, -6.9):
    bar("Dark", (-2.75, 1.5, z), (2.75, 1.5, z), .26, 8); cyl("Dark", "f", (0, 1.5, z - .45), .6, .9, 10, .1)
    for s in both(): box("Dark", (1.25, 1.75, z), (.5, .22, 1.9), 0)
# hollow cab: outer skin with bevelled edges, inner lining, jambs between the two
b = .09
SO = [(3.3 + b, 2.5)] + ARCH[::-1] + [(8.7 - b, 2.5), (8.85 - b, 4.75), (8.35 - b, 7.0 - b * .6), (8.0 - b * .5, 7.3 - b), (3.6 + b * .5, 7.3 - b), (3.3 + b, 7.0 - b * .5)]
for s in both():
    holed("Body", [[(XO, y, z) for z, y in SO], [(XO, y, z) for z, y in OPEN]], (1, 0, 0))
    e0 = [(8.7 - b, 2.5), (8.85 - b, 4.75), (8.35 - b, 7.0 - b * .6), (8.0 - b * .5, 7.3 - b), (3.6 + b * .5, 7.3 - b), (3.3 + b, 7.0 - b * .5), (3.3 + b, 2.5)]; e1 = CAB[1:] + CAB[:1]
    for (a, c), (d, e) in zip(zip(e0, e0[1:]), zip(e1, e1[1:])):
        n = V((0, -(c[0] - a[0]), c[1] - a[1])).normalized(); emit("Body", [(XO, a[1], a[0]), (XO, c[1], c[0]), (XO - b, e[1], e[0]), (XO - b, d[1], d[0])], [(n + V((1, 0, 0))).normalized()] * 4, [[0, 1, 2, 3]]); PROPS["TruckBody"]["prims"][-1].planes = None
    holed("Dark", [[(XI, y, z) for z, y in INN], [(XI, y, z) for z, y in OPEN]], (-1, 0, 0))
    mz, my = 6.3, 5.4
    patch("Rubber", [[(XO, y, z) for z, y in OPEN + OPEN[:1]], [(XI, y, z) for z, y in OPEN + OPEN[:1]]], lambda q: V((0, my - q.y, mz - q.z)))
    # wheel well over the steered wheel
    strip("Dark", ARCH, 1.95, XO, True)
    holed("Dark", [[(1.95, y, z) for z, y in ARCH]], (1, 0, 0))
    # wing, step, mirrors, headlamps
    xp("Dark", [(3.6, 2.5), (3.8, 2.9), (4.55, 3.35), (6.85, 3.35), (7.6, 2.9), (7.8, 2.2), (7.6, 2.2), (7.35, 2.75), (6.75, 3.15), (4.65, 3.15), (3.95, 2.75), (3.8, 2.5)], 2.95, 3.8, .02)
    box("Dark", (3.45, 1.75, 8.15), (.6, .12, .8), .02); bar("Dark", (3.45, 1.7, 8.1), (3.4, 2.6, 8.1), .05, 4)
    tube("Dark", [(3.45, 6.5, 8.3), (3.95, 6.6, 8.6), (3.95, 5.4, 8.65), (3.45, 5.2, 8.5)], .04, 5, .1, 1); box("Dark", (3.72, 6.0, 8.74), (.42, 1.0, .1), .03); pl("Glass", "b", 8.69, (3.55, 5.55, 3.89, 6.45), .008, 0)
    for y in (4.45, 6.35): cyl("Dark", "t", (3.56, y, 8.2), .055, .3, 6, 0)        # hinge barrels on the pillar
    box("Dark", (2.75, 3.35, 8.8), (1.1, .8, .24), .04, .08); cyl("Metal", "f", (2.75, 3.35, 8.92), .32, .06, 14, .02); cyl("Glow", "f", (2.75, 3.35, 8.98), .26, .02, 12, 0); box("Accent", (3.2, 2.85, 8.86), (.3, .16, .1), .02)
strip("Body", CAB[1:3], -XO + b, XO - b); strip("Body", CAB[3:] + CAB[:1], -XO + b, XO - b)
RAKE = mv(0, 4.75, 8.85), rx(-math.degrees(math.atan(.5 / 2.25))); FULL = math.hypot(.5, 2.25)
WS = rect(-3.06, .32, 3.06, 1.94)
with at(*RAKE):
    e = XO - b; holed("Body", [[(-e, 0, 0), (e, 0, 0), (e, FULL, 0), (-e, FULL, 0)], [(x, y, 0) for x, y in WS]], (0, 0, 1))
    ring("Rubber", "f", 0, (-3.2, .2, 3.2, 2.06), (-3.06, .32, 3.06, 1.94), .035, .012, .1, -.2)
    box("Rubber", (0, 1.13, -.06), (.14, 1.64, .2), .015)
    for a, c in ((-3.05, -.07), (.07, 3.05)): box("Glass", ((a + c) / 2, 1.13, -.07), (c - a, 1.62, .03), 0)
    for x in (-1.6, 1.6): bar("Dark", (x, .15, .06), (x + .9, 1.1, .05), .03, 3)
    y0, y1 = .0445, 2.226; holed("Dark", [[(-XI, y0, -.2), (XI, y0, -.2), (XI, y1, -.2), (-XI, y1, -.2)], [(x, y, -.2) for x, y in WS]], (0, 0, -1))
strip("Dark", [INN[0], INN[1], INN[2]], -XI, XI, True); strip("Dark", INN[3:] + INN[:1], -XI, XI, True)
for z0, z1, x in ((3.3, 3.75, 3.5), (7.62, 8.7, 3.5), (3.75, 7.62, 1.95)): strip("Dark", [(z0, 2.5), (z1, 2.5)], -x, x)
pl("Dark", "f", 8.74, (-1.9, 2.95, 1.9, 4.35), .1, .02, .12)
for i in range(6): box("Body", (0, 3.1 + i * .22, 8.86), (3.5, .1, .08), 0)
box("Dark", (0, 2.1, 8.72), (7.2, .75, .5), .06, .12); bolts("f", 8.97, [(-3.2, 2.1), (3.2, 2.1)], .1)
for x in (-1.5, 1.5): box("Metal", (x, 1.75, 8.93), (.22, .5, .12), .03)
with at(mv(1.6, 7.3, 5.6)): lathe("Dark", [(1.0, 0), (1.0, .14), (.85, .24), (0, .3)], 14, .02)
for x in (-2.2, -.7): box("Dark", (x, 7.36, 7.3), (.5, .16, .24), .03)
bar("Dark", (-2.6, 2.6, 2.95), (-2.6, 7.55, 2.95), .2, 8, True)
for s in both(): box("Body", (2.75, 2.0, .6), (1.3, 1.3, 2.6), .12, .15); [box("Metal", (2.75, 2.0, z), (1.36, 1.36, .12), 0) for z in (-.2, 1.4)]
# bed: sides closed on the inside too
ZB = -8.82
box("Dark", (0, 2.85, (2.95 + ZB) / 2), (7.0, .5, 2.95 - ZB), .03); box("Body", (0, 3.2, (3.0 + ZB) / 2), (7.4, .24, 3.0 - ZB), .03)
for x in (-2.7, -1.35, 0, 1.35, 2.7): box("Metal", (x, 3.33, -3.0), (.1, .04, 11.4), 0)
for s in both():
    pl("Body", "r", 3.55, (ZB, 3.3, 2.95, 4.55), .15, .03, 0, 0, True)
    for i in range(5): z = -8.7 + i * 2.85; box("Dark", (3.72, 3.88, z), (.12, 1.22, .16), 0)
    for y in (3.62, 3.92, 4.22): pl("Dark", "r", 3.7, (-8.5, y - .03, 2.5, y + .03), .02, 0)
    box("Dark", (3.2, 2.3, -8.7), (.9, .5, .2), 0); box("Tail", (3.0, 2.3, -8.82), (.26, .26, .06), 0); box("Accent", (3.4, 2.3, -8.82), (.26, .26, .06), 0)
    box("Rubber", (3.2, 1.55, -8.65), (1.1, 1.3, .06), 0)
    cyl("Metal", "r", (3.7, 4.3, -8.74), .07, .1, 6, .01)
    for x in (1.1, 3.1): cyl("Dark", "r", (x, 3.24, -8.85), .07, .3, 6, 0)            # tailgate hinge
pl("Body", "f", 2.85, (-3.6, 3.3, 3.6, 4.9), .12, .03, 0, 0, True); box("Dark", (0, 2.0, -8.75), (4.6, .35, .3), .04); box("Metal", (0, 2.0, -8.94), (.4, .4, .3), .04)
# canvas over five hoops, open at both ends, with an inside of its own
def arch(z, k, i=0):
    L = [(3.58, 4.45), (3.58 - .1 * k, 5.4), (3.55 - .08 * k, 6.5), (3.3 - .06 * k, 7.2 - .06 * k), (2.6, 7.55 - .1 * k), (1.2, 7.68 - .14 * k), (0, 7.7 - .15 * k)]
    L = [(x * (1 - i / 3.4), y - i * min(1, max(0, (y - 5.5) / 1.7))) for x, y in L]
    L = L + [(-x, y) for x, y in L[-2::-1]]; return [(x, y, z) for x, y in L]
zs = [2.9 - i * .985 for i in range(13)]; ks = [[0, .8, 1][min(i % 3, 3 - i % 3)] if i % 3 else 0 for i in range(13)]
loft("Canvas", [arch(z, k) for z, k in zip(zs, ks)][::-1]); loft("Canvas", [arch(z, k, .05) for z, k in zip(zs, ks)])
for z, q in ((zs[0], 1), (zs[-1], -1)): patch("Canvas", [arch(z, 0), arch(z, 0, .05)], (0, 0, q))
for i in range(0, 13, 3): tube("Metal", [(x, y, zs[i] - (.12 if i < 12 else -.1)) for x, y, _ in arch(0, 0, .11)], .055, 3, 1e-7, 1)
tube("Canvas", [(x, y, -8.72) for x, y, _ in arch(0, 0, .26)][2:11], .15, 7, 1e-7, 1, True)       # rear flap, rolled up and tied
for x in (-2.0, -.7, .7, 2.0): box("Accent", (x, 7.43 if abs(x) < 1 else 7.35, -8.72), (.1, .36, .36), 0)
for i in range(9):
    for s in (1, -1): z = 2.4 - i * 1.35; bar("Accent", (s * 3.6, 4.75, z), (s * 3.74, 4.3, z), .025, 3)

# ---- cab doors, shut in the opening. Driver's side is left, +X here and -X in the game.
for s, n in ((1, "L"), (-1, "R")):
    start("TruckDoor" + n, look=TL, game="src/server/Truck.luau", hinge=dict(pivot=[-s * 3.55, 4.9, -8.2], axis=[0, 1, 0], degrees=-65 * s), seat=[-s * 1.6, 3.6, -5.1], note=("Left, the driver's" if s > 0 else "Right") + " cab door, hinged at its front edge.")
    with at(M.Identity(4) if s > 0 else MX):
        D0 = ox(OPEN, .03); D1 = ox(OPEN, .06); W = [(4.85, 5.2), (7.72, 5.2), (7.72, 6.68), (4.85, 6.68)]; W2 = [(z + (.05 if z < 6 else -.05), y + (.05 if y < 6 else -.05)) for z, y in W]
        XF, XB = 3.59, 3.31; at_x = lambda L, x: [(x, y, z) for z, y in L]; loop = lambda L: L + L[:1]; mz, my = 6.3, 5.3
        away = lambda q: V((0, q.y - my, q.z - mz)); into = lambda q: V((0, 5.94 - q.y, 6.28 - q.z))
        holed("Body", [at_x(D1, XF), at_x(W, XF)], (1, 0, 0)); patch("Body", [loop(at_x(D1, XF)), loop(at_x(D0, XF - .03))], lambda q: away(q).normalized() + V((1, 0, 0)))
        patch("Body", [loop(at_x(D0, XF - .03)), loop(at_x(D0, XB))], away)
        holed("Dark", [at_x(D0, XB), at_x(W, XB)], (-1, 0, 0))
        patch("Rubber", [loop(at_x(W, XF)), loop(at_x(W2, XF - .05)), loop(at_x(W2, XB + .05)), loop(at_x(W, XB))], into)
        box("Glass", (3.45, 5.94, 6.285), (.03, 1.42, 2.8), 0)
        for z in (5.6, 6.9): xp("Body", [(z - .12, 4.12), (z + .12, 4.12), (z + .08, 4.95), (z - .08, 4.95)], XF, XF + .025, .012, False)   # pressed ribs
        # outside: handle in a dished plate, lock, hinge leaves
        pl("Dark", "r", XF, (4.68, 4.45, 5.28, 4.75), .02, .01, .05); tube("Metal", [(XF, 4.6, 4.78), (XF + .12, 4.6, 4.8), (XF + .12, 4.6, 5.16), (XF, 4.6, 5.18)], .035, 6, .05, 1)
        for y in (4.45, 6.35): box("Dark", (XF + .015, y + .15, 7.94), (.05, .24, .3), 0); 
        # inside: padded panel, armrest, pull, release, window winder, pocket, latch
        pl("Canvas", "l", XB, [(4.72, 4.18), (5.3, 3.72), (6.35, 3.72), (7.86, 4.2), (7.86, 4.95), (4.72, 4.95)], .05, .025)
        solid("Rubber", [(3.28, 4.62, 5.0), (3.28, 4.62, 6.5), (3.28, 4.38, 5.05), (3.28, 4.38, 6.4), (3.04, 4.62, 5.05), (3.04, 4.62, 6.4), (3.07, 4.46, 5.1), (3.07, 4.46, 6.3)], .03)
        tube("Metal", [(3.27, 4.78, 5.3), (3.12, 4.8, 5.35), (3.12, 4.8, 6.0), (3.27, 4.78, 6.05)], .035, 6, .05, 1)
        pl("Metal", "l", 3.26, (4.85, 4.7, 5.15, 4.84), .05, .015); cyl("Dark", "l", (3.26, 4.6, 7.1), .1, .05, 8, .01); bar("Metal", (3.2, 4.6, 7.1), (3.18, 4.35, 7.28), .03, 5); cyl("Dark", "l", (3.19, 4.35, 7.28), .05, .12, 6, .01)
        box("Dark", (3.24, 4.02, 6.7), (.1, .36, 1.3), 0); box("Metal", (3.42, 4.55, 4.51), (.12, .3, .05), 0)

start("TruckTailgate", look=TL, game="src/server/Truck.luau", hinge=dict(pivot=[0, 3.3, 8.85], axis=[1, 0, 0], degrees=95), note="Hinged along its foot, folds down and out.")
pl("Body", "b", -8.85, (-3.66, 3.33, 3.66, 4.55), .13, .03, 0, 0, True)
for x in (-3.35, -1.8, 0, 1.8, 3.35): box("Dark", (x, 3.93, -9.01), (.16, 1.16, .08), 0)
for y in (3.62, 4.25): pl("Dark", "b", -8.98, (-3.2, y - .03, 3.2, y + .03), .02, 0)
for y in (3.55, 3.94, 4.33): pl("Metal", "f", -8.85, (-3.3, y - .05, 3.3, y + .05), .025, 0)
for s in both(): box("Metal", (3.55, 4.38, -9.02), (.2, .16, .1), 0); cyl("Metal", "b", (3.55, 4.2, -9.0), .05, .08, 6, 0)
tube("Metal", [(-.45, 4.4, -8.98), (-.45, 4.4, -9.12), (.45, 4.4, -9.12), (.45, 4.4, -8.98)], .035, 6, .05, 1)
box("Dark", (0, 3.45, -9.03), (1.3, .1, .1), 0)

for n, z in (("F", 5.7), ("M", -3.5), ("R", -6.9)):
    for s, m in ((1, "L"), (-1, "R")):
        start(f"TruckWheel{n}{m}", look=TL, game="src/server/Truck.luau", hub=dict(center=[-s * 3.2, 1.5, -z], axle=[1, 0, 0], radius=1.5, steers=n == "F"), float=1)
        with at(mv(s * 3.2, 1.5, z), AX if s > 0 else rz(90)):
            lathe("Rubber", [(.85, -.5), (1.3, -.55), (1.5, -.38), (1.5, .38), (1.3, .55), (.85, .5)], 20, 0)
            lathe("Body", [(.88, .48), (.8, .5), (.72, .28), (.4, .22), (.34, .5), (.0, .54)], 14, 0); lathe("Dark", [(.0, -.4), (.95, -.4)], 14, 0)
            for i in range(12):
                with at(ry(30 * i)): box("Rubber", (0, 0, 1.49), (.3, .98, .1), 0)
            for i in range(6):
                with at(ry(60 * i)): cyl("Metal", "t", (0, .24, .56), .06, .08, 5, 0)

# ---- inside of the cab
start("TruckCab", look={**TL, "Canvas": ("Fabric", [78, 74, 58])}, float=1, game="src/server/Truck.luau", seats=dict(driver=[-1.6, 3.6, -5.1], passenger=[1.6, 3.6, -5.1]), note="Seats, dash, steering wheel and engine cover. Cushion tops at y 3.8.")
pl("Rubber", "t", 3.38, (-3.2, 3.6, 3.2, 8.35), .02, 0)
for x in (-1.6, 1.6):
    box("Dark", (x, 3.52, 5.05), (1.3, .26, 1.5), 0); box("Canvas", (x, 3.71, 5.05), (1.75, .2, 1.9), .07)
    with at(mv(x, 3.8, 4.22), rx(-7)):
        box("Canvas", (0, 1.05, 0), (1.65, 2.0, .28), .08); box("Dark", (0, 1.05, -.17), (1.45, 1.8, .06), 0)
        for q in (-.4, .4): bar("Metal", (q, 1.95, -.03), (q, 2.35, -.03), .035, 5)
        box("Canvas", (0, 2.45, 0), (1.0, .5, .24), .07)
        for q in (-.62, .62): box("Accent", (q, 1.05, .146), (.1, 1.9, .014), 0)
box("Dark", (0, 3.75, 6.0), (1.0, .74, 3.6), .08, .1); box("Rubber", (0, 4.14, 5.4), (.8, .06, 1.6), .02)
bar("Metal", (.28, 4.1, 6.7), (.34, 4.95, 6.5), .035, 6); lathe_at = (.34, 4.95, 6.5)
with at(mv(*lathe_at)): lathe("Rubber", [(0, -.06), (.08, -.02), (.08, .05), (0, .1)], 8, .01)
bar("Metal", (-.28, 4.1, 6.6), (-.28, 4.6, 6.45), .03, 5); box("Accent", (-.28, 4.65, 6.44), (.09, .16, .09), .02)
xp("Dark", [(7.55, 4.62), (7.75, 4.35), (8.45, 4.35), (8.5, 4.95), (8.3, 5.08), (7.75, 5.05), (7.55, 4.92)], -3.2, 3.2, .04)
with at(mv(1.6, 5.02, 7.78), rx(-24)):                        # instruments in front of the driver
    box("Dark", (0, .1, .1), (1.7, .5, .3), .04, .06)
    for x, r in ((-.42, .19), (.12, .19), (.56, .12)): cyl("Metal", "b", (x, .1, -.05), r + .025, .03, 10, 0); cyl("Glass", "b", (x, .1, -.08), r, .008, 10, 0)
with at(mv(-.05, 4.72, 7.55)):                              # radio and switches
    box("Body", (0, .02, -.03), (1.0, .34, .14), .02)
    for x in (-.33, .33): cyl("Dark", "b", (x, .02, -.1), .08, .07, 8, .01)
    box("Dark", (0, .02, -.11), (.36, .18, .02), 0)
for i in range(5): box("Accent" if i == 4 else "Metal", (-1.0 - i * .22, 4.76, 7.53), (.08, .14, .07), 0)
tube("Metal", [(-2.9, 5.0, 7.62), (-2.9, 5.22, 7.5), (-1.4, 5.22, 7.5), (-1.4, 5.0, 7.62)], .04, 6, .08, 1)      # grab rail
bar("Dark", (1.6, 4.5, 7.75), (1.6, 5.02, 7.05), .07, 7)
with at(mv(1.6, 5.05, 7.0), rx(-52)):
    torus("Rubber", .62, .055, 18, 5); cyl("Dark", "b", (0, 0, .06), .15, .12, 10, .02)
    for a in (90, 210, 330): c, q = math.cos(D(a)), math.sin(D(a)); bar("Metal", (.1 * c, .1 * q, 0), (.6 * c, .6 * q, 0), .03, 4)
for x in (1.25, 1.7, 2.05): box("Rubber", (x, 3.62, 8.0), (.2, .3, .08), 0); bar("Dark", (x, 3.62, 8.02), (x, 4.4, 8.3), .025, 4)
box("Dark", (0, 6.98, 7.0), (1.6, .16, .7), .03); box("Glow", (0, 6.89, 7.0), (.7, .03, .24), 0)
for s in both(): box("Canvas", (1.6, 6.66, 7.86), (1.5, .4, .05), 0)

start("TruckBenches", look=TL, float=1, game="src/server/Truck.luau", seats=[[s * 2.5, 3.6, z] for z in (4.6, 1.8, -1) for s in (-1, 1)], note="Two slatted benches facing each other, slat tops at y 3.8.")
for s in both():
    for i in range(4): box("Wood", (2.02 + i * .34, 3.74, -1.8), (.29, .11, 8.6), 0)
    for y in (4.75, 5.12): box("Wood", (3.32, y, -1.8), (.08, .28, 8.6), 0)
    for z in (-5.7, -3.1, -.5, 2.1):
        box("Dark", (2.53, 3.65, z), (1.3, .07, .14), 0); bar("Dark", (2.1, 3.65, z), (2.1, 3.32, z), .05, 5); bar("Dark", (2.95, 3.65, z), (2.95, 3.32, z), .05, 5)
        box("Dark", (3.4, 4.6, z), (.06, 1.3, .12), 0)
        box("Accent", (3.26, 4.4, z + 1.2), (.03, .5, .12), 0)
# ================================================================ build
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
LOOK = dict(Body=("Metal", [74, 78, 66]), Dark=("Metal", [38, 40, 43]), Metal=("Metal", [118, 120, 120]), Accent=("SmoothPlastic", [158, 138, 100]),
            Rubber=("SmoothPlastic", [22, 23, 24]), Glow=("Neon", [255, 170, 70]), Concrete=("Concrete", [126, 123, 114]), Canvas=("Fabric", [92, 90, 66]), Glass=("Glass", [44, 58, 64]), Water=("Glass", [28, 120, 124]), Wood=("Wood", [94, 78, 56]))
SHINE = dict(Body=(.3, .52), Dark=(.35, .5), Metal=(.85, .38), Accent=(.1, .55), Rubber=(0, .75), Glow=(0, .4), Concrete=(0, .9), Canvas=(0, .95), Glass=(.3, .1), Seats=(0,.7), Wood=(0,.8), Interior=(0,.75), Trim=(.1,.5), Water=(0, .1))
CLEAR = dict(Glass=.45)
def buried(q, f, others):
    """True if one other solid covers the whole face."""
    n = (q.p[f[1]] - q.p[f[0]]).cross(q.p[f[2]] - q.p[f[1]])
    if n.length < 1e-10: n = q.n[f[0]].copy()
    n.normalize(); pts = [q.p[i] + n * .0015 for i in f]
    for o in others:
        if o is not q and o.planes and all((p - a).dot(m) < 2e-4 for m, a in o.planes for p in pts): return True
    return False
def fights(prims):
    """Same-plane, same-way faces of different layers that overlap."""
    by = defaultdict(list)
    for q in prims:
        for f in q.f:
            n = V()
            for i in range(len(f)): n += q.p[f[i]].cross(q.p[f[(i + 1) % len(f)]])
            if n.length < .004: continue
            n.normalize(); by[tuple(round(c, 2) for c in n)].append((q, [q.p[i] for i in f], n))
    hits = []
    for L in by.values():
        for i, (q, a, n) in enumerate(L):
            for o, b, _ in L[i + 1:]:
                if o.layer == q.layer or abs((b[0] - a[0]).dot(n)) > .003: continue
                sep = False
                for P, Q in ((a, b), (b, a)):
                    for k in range(len(P)):
                        e = (P[(k + 1) % len(P)] - P[k])
                        if e.length < 1e-5: continue
                        m = e.cross(n).normalized(); lim = max((p - P[k]).dot(m) for p in P)
                        if min((p - P[k]).dot(m) for p in Q) > lim - .004: sep = True; break
                    if sep: break
                if not sep: hits.append((q.layer, o.layer, tuple(round(c, 2) for c in sum(b, V()) / len(b))))
    return hits
def mat(name, prop):
    L = {**LOOK, **PROPS[prop]["info"].get("look", {})}; kind = name if name in SHINE else next((k for k in SHINE if name.endswith(k)), "Accent"); look = L.get(name) or next((v for k, v in L.items() if k not in SHINE and name.startswith(k) and not any(name.endswith(e) for e in SHINE)), L[kind]); me, ro = SHINE[kind]
    m = bpy.data.materials.new(prop + name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    c = [(v / 255) ** 2.2 for v in look[1]]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = me; b.inputs["Roughness"].default_value = ro
    if look[0] == "Neon": b.inputs["Emission"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 3
    if name in CLEAR: b.inputs["Alpha"].default_value = 1 - CLEAR[name]
    return m, look
info, total = {}, 0
for prop in ORDER:
    if (ONLY and prop not in ONLY) or PROPS[prop]["set"] not in SETS: continue
    prims = PROPS[prop]["prims"]; layers = defaultdict(list); still = prims
    for q in prims: layers[q.layer].append(q)
    meshes, cut = {}, 0
    for layer, L in layers.items():
        P, N, F = [], [], []
        for q in L:
            near = [o for o in still if o is not q and o.group == q.group and all(o.lo[k] <= q.hi[k] + .01 and o.hi[k] >= q.lo[k] - .01 for k in range(3))]
            keep = [f for f in q.f if not buried(q, f, near)]; cut += len(q.f) - len(keep)
            if "wall" in PROPS[prop]["info"] and not q.group: keep = [f for f in keep if not all(q.p[i].z < .001 for i in f)]
            if "float" not in PROPS[prop]["info"] and not q.group: keep = [f for f in keep if not all(q.p[i].y < .001 for i in f)]
            ids = {}
            for f in keep:
                g = []
                for i in f:
                    key = (tuple(round(c, 4) for c in q.p[i]), tuple(round(c, 3) for c in q.n[i]))
                    if key not in ids: ids[key] = len(P); P.append(q.p[i]); N.append(q.n[i])
                    if ids[key] not in g: g.append(ids[key])
                if len(g) > 2: F.append(g)
        name = f"{prop}_{layer}"; me = bpy.data.meshes.new(name); me.from_pydata([to_bl(p) for p in P], [], F); me.update()
        bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY"); bm.to_mesh(me); bm.free()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.use_auto_smooth = True; me.auto_smooth_angle = PI
        me.normals_split_custom_set_from_vertices([to_bl(n) for n in N])
        bad = sum(1 for f in me.polygons if f.area > 1e-6 and f.normal.dot(sum((to_bl(N[i]) for i in f.vertices), V())) < 0)
        m, look = mat(layer, prop); me.materials.append(m)
        o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
        tris = sum(len(f.vertices) - 2 for f in me.polygons)
        G = [V((-p.x, p.y, -p.z)) for p in P]; lo = [min(p[k] for p in G) for k in range(3)]; hi = [max(p[k] for p in G) for k in range(3)]
        meshes[name] = dict(triangles=tris, size=[round(b - a, 4) for a, b in zip(lo, hi)], center=[round((a + b) / 2, 4) for a, b in zip(lo, hi)], material=look[0], color=look[1])
        if layer in CLEAR: meshes[name]["transparency"] = .3 if prop.startswith("Car") else CLEAR[layer]
        if bad: print("  FLIPPED", name, bad, [tuple(round(c, 2) for c in f.center) + (round(f.area, 4),) for f in me.polygons if f.area > 1e-6 and f.normal.dot(sum((to_bl(N[i]) for i in f.vertices), V())) < 0][:4])
    lo = [min(m["center"][k] - m["size"][k] / 2 for m in meshes.values()) for k in range(3)]; hi = [max(m["center"][k] + m["size"][k] / 2 for m in meshes.values()) for k in range(3)]
    t = sum(m["triangles"] for m in meshes.values()); total += t; ex = {k: v for k, v in PROPS[prop]["info"].items() if k not in ("look", "wall", "dummy", "float", "views", "moving")}
    turn = lambda p: [round(-p[0], 4) + 0, round(p[1], 4), round(-p[2], 4) + 0]
    if "moving" in PROPS[prop]["info"]: ex["moving"] = {g: dict(meshes=[k for k in meshes if k.split("_")[1].startswith(g)] or list(meshes), pivot=turn(d["pivot"]), axis=turn(d["axis"]), motion=d["motion"]) for g, d in PROPS[prop]["info"]["moving"].items()}
    info[prop] = dict(file="doors.glb", triangles=t, size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **ex, meshes=meshes)
    print(f"{prop:20s} {t:6d} tris  size {info[prop]['size']}  hidden faces cut {cut}  " + " ".join(f"{k.split('_')[1]}:{m['triangles']}" for k, m in meshes.items()))
    fg = fights(prims)
    if "prof" in ARGS and t > 100:
        src = open(__file__).read().split("\n"); by = defaultdict(int)
        for q in prims: by[q.line] += sum(len(f) - 2 for f in q.f)
        for ln, c in sorted(by.items(), key=lambda z: -z[1])[:34]: print(f"     {c:5d}  {src[ln - 1].strip()[:110]}")
    if fg: print("  COPLANAR", len(fg), fg[:8])
print("TOTAL", total)
if not ONLY:
    path = os.path.join(OUT, "parts.json"); old = json.load(open(path))["props"] if os.path.exists(path) else {}
    allp = {**{k: v for k, v in old.items() if k in ORDER}, **info}; allp = {k: allp[k] for k in ORDER if k in allp}
    json.dump(dict(convention="As assets/props3/parts.json: studs, Roblox axes, front -Z, a mesh goes at vehicleCFrame * CFrame.new(center). Car props are in the space of the car's chassis centre (as Car.luau), truck props in the space of the floor under the truck's middle (as Truck.luau): every part is already where it sits when shut. hinge: turn by CFrame.new(pivot) * CFrame.fromAxisAngle(axis, rad(degrees * t)) * CFrame.new(-pivot).",
                   totalTriangles=sum(v["triangles"] for v in allp.values()), props=allp), open(path, "w"), indent=1)
    for key, fn in (("all", "doors.glb"),):
        if key not in SETS: continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in scene.objects:
            if o.type == "MESH" and PROPS[o.name.split("_")[0]]["set"] == key: o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fn), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
# the checks below need the meshes; pictures come after them


# ================================================================ checks: swing each door and look for things it goes through
from mathutils.bvhtree import BVHTree
SWING = {k: v["info"]["hinge"] for k, v in PROPS.items() if "hinge" in v["info"]}
to_game = lambda v: V((v.x, v.z, -v.y))
def turn_at(h, t):
    p = V(h["pivot"]); return M.Translation(p) @ M.Rotation(D(h["degrees"] * t), 4, V(h["axis"]).normalized()) @ M.Translation(-p)
def tree(objs, m=None):
    P, F = [], []
    for o in objs:
        k = len(P); P += [(m @ to_game(v.co) if m else to_game(v.co)) for v in o.data.vertices]; F += [[i + k for i in f.vertices] for f in o.data.polygons]
    return BVHTree.FromPolygons(P, F), P, F
with bpy.data.libraries.load(os.path.join(CARDIR, "car.blend")) as (src, dst): dst.objects = [n for n in src.objects if n not in ("Body", "Trim", "Glass", "Interior", "ShellCage")]
REST = [o for o in dst.objects if o and o.type == "MESH"]
for o in REST: scene.collection.objects.link(o); print("  car.blend", o.name, tuple(round(c, 2) for c in to_game(o.location)))
bpy.context.view_layer.update()
own = lambda p: [o for o in scene.objects if o.type == "MESH" and o.name.split("_")[0] == p and o not in REST]
if "norender" in ARGS or "check" in ARGS:
    for n, h in SWING.items():
        car = n.startswith("Car"); st = [o for o in scene.objects if o.type == "MESH" and o not in REST and o.name.startswith("Car") == car and o.name.split("_")[0] != n]
        S, SP, SF = tree(st); res = []
        for t in (0, .03, .06, .1, .2, .3, .4, .5, .6, .7, .8, .9, 1):
            B, BP, BF = tree(own(n), turn_at(h, t)); hit = B.overlap(S); res.append(len(hit))
            if hit and t > .02: q = sum((sum((BP[i] for i in BF[a]), V()) / len(BF[a]) for a, _ in hit), V()) / len(hit); res[-1] = (len(hit), tuple(round(c, 1) for c in q))
        print("SWING", n, res)
if "norender" in ARGS: sys.exit()

# ================================================================ pictures
quick = "quick" in ARGS; scene.render.engine = "CYCLES"; scene.cycles.samples = 24 if quick else 48; scene.cycles.use_denoising = True
scene.render.threads_mode = "FIXED"; scene.render.threads = max(2, (os.cpu_count() or 8) // 2)
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = dv.type == "METAL"
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .5
R = scene.render; R.resolution_x, R.resolution_y = 1200, 760
for mm in bpy.data.materials:                            # the game draws no back faces, so neither does this
    if not mm.use_nodes: continue
    nt = mm.node_tree; o = nt.nodes.get("Material Output"); b = nt.nodes.get("Principled BSDF")
    if not o or not b: continue
    if "Glass" in mm.name or "glass" in mm.name: b.inputs["Alpha"].default_value = .55; b.inputs["Roughness"].default_value = .05
    ge, tr, mi = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(ge.outputs["Backfacing"], mi.inputs[0]); nt.links.new(b.outputs[0], mi.inputs[1]); nt.links.new(tr.outputs[0], mi.inputs[2]); nt.links.new(mi.outputs[0], o.inputs[0])
def flat(name, c, ro=.7):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs[0].default_value = (*c, 1); b.inputs["Roughness"].default_value = ro; return m
back = lambda p: V((p[0], -p[2], p[1]))
bpy.ops.mesh.primitive_plane_add(size=4000); ground = bpy.context.object; ground.data.materials.append(flat("Floor", (.16, .16, .165)))
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.6, .64, .7, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .6
def lamp(p, tgt, size, e):
    l = bpy.data.lights.new("L", "AREA"); o = bpy.data.objects.new("L", l); scene.collection.objects.link(o); l.size = size; l.energy = e; o.location = back(p); o.rotation_euler = (back(tgt) - back(p)).to_track_quat("-Z", "Y").to_euler()
for p, e in (((-22, 22, -16), 5200), ((22, 14, -14), 2600), ((-14, 16, 24), 3600), ((16, 20, 20), 2400)): lamp(p, (0, 1, 0), 12, e)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam
people = []
def cube(c, s, m):
    bpy.ops.mesh.primitive_cube_add(size=1, location=back(c)); o = bpy.context.object; o.scale = (s[0], s[2], s[1]); o.data.materials.append(m); people.append(o)
if "people" in ARGS:
    pm = flat("Person", (.75, .42, .12))
    for i, q in enumerate(PROPS["TruckCab"]["info"]["seats"].values()): x, y, z = q; cube((x, y + 1.45, z), (2, 2, 1), pm); cube((x, y + 3.0, z), (1.2, 1.1, 1.2), pm); [cube((x + k, y + .7, z - 1), (1, 1, 2), pm) for k in (-.5, .5)]
    for x, y, z in PROPS["TruckBenches"]["info"]["seats"]: s = 1 if x > 0 else -1; cube((x, y + 1.45, z), (1, 2, 2), pm); cube((x, y + 3.0, z), (1.2, 1.1, 1.2), pm); [cube((x - s, y + .7, z + k), (2, 1, 1), pm) for k in (-.5, .5)]
SHOTS = dict(car=dict(front=((-15.5, 6, -17), (-.4, .9, -.6), 48), rear=((-17, 5.5, 13), (-.4, .9, 0), 48), in_=((-9.5, 3.6, 2.6), (-2.6, .5, -1.0), 42), up=((-8.5, 1.2, 3.4), (-4, 3.0, -2.2), 40), back=((9, 5.5, 5), (-2.6, .8, -.8), 52), jamb=((-7.5, 2.4, -3.8), (-3.2, .2, -.3), 34)),
             truck=dict(front=((-20, 9, -21), (0, 3.4, -.4), 46), rear=((-17, 8.5, 25), (0, 3.4, 1), 48), in_=((-9.5, 6.8, -2.6), (-1.6, 5, -6.6), 40), bed=((-1.6, 7.3, 21), (0, 5, 4), 60), door=((-3.4, 6.4, -1.2), (-4.6, 4.9, -7), 30), wind=((3, 7.4, -16), (0, 5.2, -7), 55), low=((-11, 2.2, -13), (-2.6, 3.2, -6.6), 45)))
for v in SHOTS:
    for pose, t in (("shut", 0), ("half", .5), ("open", 1)):
        for vn, (p, tgt, lens) in SHOTS[v].items():
            key = f"{v}_{pose}_{vn.strip('_')}"
            if VIEWS and key not in VIEWS: continue
            if not VIEWS and vn not in ("front", "rear", "in_", "bed", "jamb") : continue
            for o in scene.objects:
                if o.type != "MESH" or o is ground: continue
                o.hide_render = ((v == "truck") if o in REST else (v == "car") if o in people else not o.name.lower().startswith(v))
            for n, h in SWING.items():
                m = turn_at(h, t); C = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
                for o in own(n): o.matrix_world = C @ m @ C.inverted()
            if "steer" in ARGS:
                for n in ("TruckWheelFL", "TruckWheelFR"):
                    q = V(PROPS[n]["info"]["hub"]["center"])
                    for o in own(n): o.matrix_world = C @ M.Translation(q) @ M.Rotation(D(-28), 4, "Y") @ M.Translation(-q) @ C.inverted()
            ground.location.z = -1.6 if v == "car" else 0
            cam.location = back(p); cam.data.lens = lens; cam.rotation_euler = (back(tgt) - back(p)).to_track_quat("-Z", "Y").to_euler()
            R.filepath = os.path.join(OUT, "renders", key + ".png") if "test" not in ARGS else os.path.join(os.environ["TESTDIR"], key + ".png"); bpy.ops.render.render(write_still=True)
