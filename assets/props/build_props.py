"""Builds the base's hardware props: one mesh per material, plus preview renders.

Run: Blender -b -P build_props.py -- [norender | quick] [only=Drone,FuelCell] [views=front,back]

Written in studs with Y up, X to the viewer's right and the front of the prop
towards +Z, which is how a station's own frame lies in Room.luau. The whole
prop is then turned half round, so that in the files the front faces -Z.
Blender gets (x, -z, y); glTF export with Y up gives the game axes back.

Every shape is a small closed solid with a chamfered edge. Big faces keep their
own flat normal and the chamfer blends between them (what weighted normals do).
Faces that lie wholly inside or against another solid are thrown away.
"""
import bpy, bmesh, sys, math, os, json
from collections import defaultdict
from contextlib import contextmanager
from mathutils import Vector as V, Matrix as M

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.dirname(os.path.abspath(__file__))
PI, D = math.pi, math.radians
opt = lambda k: next((a[len(k) + 1:].split(",") for a in ARGS if a.startswith(k + "=")), None)
ONLY, VIEWS = opt("only"), opt("views")
to_bl = lambda p: V((-p[0], p[2], p[1]))      # the half turn and the axis change in one

# ================================================================ toolkit
PROPS, CUR = {}, [M.Identity(4)]
ORDER = []

class Prim:
    __slots__ = ("line", "layer", "p", "n", "f", "planes", "lo", "hi")

def start(name, **info):
    PROPS[name] = dict(prims=[], info=info); ORDER.append(name)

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
    q = Prim(); q.layer = layer; fr = sys._getframe(1)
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

# ================================================================ 1 station
def screen_shell(w, h, l, r, d, u, front=.05, deep=.16, back=.34, tap=.35):
    """Bezel round a 0.3 deep screen centred here, and an armoured housing behind it."""
    a, b = w / 2 + .01, h / 2 + .01
    ring("Dark", "f", -deep, (-a - l, -b - d, a + r, b + u), (-a, -b, a, b), deep + .15 + front, .022)
    pl("Body", "b", -deep, (-a - l + .03, -b - d + .03, a + r - .03, b + u - .03), back, .05, .75 * (tap + .05), tap)

TURN = math.degrees(.42)
start("StationConsole", dummy=[((0, 5.1, -1.2), (5.1, 3.2, .3), ry(0)), ((-4.3, 5.1, -.6), (3.4, 3.2, .3), ry(TURN)), ((4.3, 5.1, -.6), (3.4, 3.2, .3), ry(-TURN)), ((0, 7.5, -1.2), (6.3, 1.2, .3), ry(0))], place="station base * CFrame.Angles(0, pi, 0)",
      note="Glow is the front edge strip, side pips and indicator lights: colour it with the station's colour. Hide the old Lamp part, keep its light.")
for s in both():
    xp("Dark", [(-1.7, .3), (1.42, .3), (1.6, .5), (1.6, 2.6), (-1.7, 2.6)], 2.72, 5.52, .04)
    for x in (3.1, 5.15):
        for z in (-1.35, 1.1):
            cyl("Metal", "t", (x, .1, z), .1, .22, 6, 0); cyl("Rubber", "t", (x, 0, z), .24, .13, 8, 0, .07)
    # outer armour, two plates split on a slant
    pl("Body", "r", 5.52, [(-1.72, .42), (1.3, .42), (1.56, .7), (1.56, 1.02), (.5, 1.42), (-1.72, 1.42)], .2, .035)
    pl("Body", "r", 5.52, [(-1.72, 1.5), (.52, 1.5), (1.56, 1.1), (1.56, 2.32), (1.36, 2.52), (-1.5, 2.52), (-1.72, 2.3)], .2, .035)
    bolts("r", 5.72, [(-1.56, .58), (1.2, .58), (.42, 1.26), (1.4, 1.34), (-1.42, 2.36)])
    ring("Dark", "r", 5.72, (-1.05, 1.72, -.05, 2.24), (-.97, 1.8, -.13, 2.16), .03, .012); grip("Metal", "r", 5.72, (-.85, 1.98), (-.25, 1.98), .12, .035)
    louvre("Dark", "r", 5.721, (-1.2, .62, .1, 1.18), 5, .045)
    # front: a drawer and a vented door
    pl("Body", "f", 1.6, (2.82, 1.78, 5.42, 2.5), .1, .03, .1); grip("Metal", "f", 1.7, (3.55, 2.16), (4.7, 2.16), .13, .035)
    corners("f", 1.7, (2.82, 1.78, 5.42, 2.5), .13)
    ring("Body", "f", 1.6, (2.82, .56, 5.42, 1.7), (3.1, .8, 4.72, 1.46), .1, .03, .1); louvre("Dark", "f", 1.6, (3.1, .8, 4.72, 1.46), 6, .07)
    latch("f", 1.7, (5.07, 1.13)); corners("f", 1.7, (2.82, .56, 5.42, 1.7), .13)
    pl("Glow", "f", 1.7, (2.93, .95, 2.99, 1.3), .012, .004)
    # back: removable plate with a grille, and cable entries
    ring("Body", "b", -1.7, (2.82, .5, 5.42, 2.5), (3.2, 1.2, 5.0, 2.2), .1, .03, .14); louvre("Dark", "b", -1.7, (3.2, 1.2, 5.0, 2.2), 8, .07)
    corners("b", -1.8, (2.82, .5, 5.42, 2.5), .14)
    for x in (3.4, 3.75, 4.1): gland("b", (x, .8, -1.8), .075)
    # inside of the knee space
    pl("Metal", "l", 2.72, (-1.2, .6, 1.3, 2.3), .03, 0, .12)
    # desktop controls
    ring("Body", "t", 2.97, (2.0, .1, 5.45, 1.62), (2.12, .22, 5.33, 1.5), .07, .02, .1)
    # back bridge with a cheek
    pl("Body", "r", 5.25, [(-1.92, 2.97), (-.95, 2.97), (-1.12, 3.27), (-1.92, 3.27)], .1, .02)
    # masts
    box("Metal", (1.75, 5.45, -1.87), (.24, 4.7, .16), .03); box("Dark", (1.75, 3.36, -1.8), (.5, .28, .4), .04)
    bolts("b", -1.95, [(1.75, 3.9), (1.75, 7.45)], .05)
    # side screen, its arm and housing
    with at(mv(4.3, 5.1, -.6), ry(-math.degrees(.42))):
        screen_shell(3.4, 3.2, .05, .16, .1, .12, .03, back=.3)
        bolts("f", .18, [(1.79, -1.45), (1.79, 0), (1.79, 1.45)], .04)
        vent("b", -.46, (-.95, .1, .95, .95), 6, .08, .05)
        bolts("b", -.46, [(-1.3, 1.2), (1.3, -1.2)])
        pl("Dark", "b", -.46, (-.5, -.95, .5, -.1), .1, .03, .1)
        cyl("Metal", "b", (0, -.52, -.55), .17, .22, 10, .03)
        grip("Metal", "r", 1.87, (0, -.5), (0, .5), .1, .032)
    xp("Metal", [(-1.8, 3.2), (-1.5, 3.2), (-1.27, 4.2), (-1.27, 4.8), (-1.5, 4.8), (-1.62, 4.2)], 4.22, 4.56, .03)
    box("Dark", (4.39, 3.3, -1.62), (.8, .16, .5), .03)
    tube("Rubber", [(3.7, 3.2, -1.72), (3.7, 3.9, -1.85), (3.62, 4.35, -1.5), (3.7, 4.4, -1.1)], .05, 6, .3)
# centre knee panel
box("Dark", (0, 1.5, -1.5), (5.5, 2.2, .3), .03)
for x in (-1.82, 0, 1.82):
    pl("Body", "b", -1.65, (x - .86, .5, x + .86, 2.5), .12, .03, .16); bolts("b", -1.77, [(x - .71, .65), (x + .71, 2.35)])
    pl("Dark", "b", -1.77, [(x - .5, 1.1), (x + .3, 1.1), (x + .5, 1.3), (x + .5, 1.9), (x - .3, 1.9), (x - .5, 1.7)], .025, 0)
for y in (.72, .95): tube("Rubber", [(-2.75, y, -1.22), (2.75, y, -1.22)], .06, 6)
for x in (-1.5, 1.5): box("Metal", (x, .83, -1.2), (.12, .5, .18), .02)
# worktop: slab, front lip in two rails with the light between them
xp("Dark", [(-1.95, 2.6), (1.84, 2.6), (1.9, 2.66), (1.9, 2.92), (-1.95, 2.92)], -5.72, 5.72, .03)
pl("Body", "t", 2.92, (-5.8, -1.97, 5.8, 1.98), .05, .02, .16)
xp("Body", [(1.88, 2.86), (1.99, 2.86), (1.99, 2.93), (1.88, 2.93)], -5.7, 5.7, .015)
xp("Metal", [(1.88, 2.62), (2.0, 2.62), (2.0, 2.72), (1.88, 2.72)], -5.7, 5.7, .02)
for x0, x1 in ((-5.5, -2.1), (-1.9, 1.9), (2.1, 5.5)): pl("Glow", "f", 1.9, (x0, 2.745, x1, 2.84), .055, .01)
for x in (-2, 2): box("Metal", (x, 2.78, 1.95), (.14, .12, .1), .015)
corners("t", 2.97, (-5.8, -1.97, 5.8, 1.98), .2)
# keyboard, wrist rest
xp("Dark", [(.32, 2.97), (1.4, 2.97), (1.4, 3.03), (.32, 3.17)], -1.62, 1.62, .02, )
pl("Rubber", "t", 2.97, (-1.62, 1.44, 1.62, 1.8), .09, .035, .06)
with at(mv(0, 3.1, .86), rx(-90 + math.degrees(math.atan(.14 / 1.08)))):
    for r in range(4): keys("Rubber", [((-5.5 + c) * .232 + (0, .03, .06, .0)[r] - .12, .33 - r * .215) for c in range(11)], .2, .185, .06)
    keys("Accent", [(1.44, .33 - r * .215) for r in range(3)], .22, .185, .06); keys("Metal", [(1.44, -.315)], .22, .185, .06)
# left controls: dials, toggles, buttons
with at(face("t", 2.97)):
    for i in range(3): knob((-5.0 + i * .52, -1.18, 0), .15, .13)
    keys("Dark", [(-5.05 + i * .27, -.62) for i in range(5)] , .2, .2, .06); keys("Accent", [(-5.05 + i * .27, -.36) for i in range(5)], .2, .2, .06)
    for i in range(4):
        with at(mv(-3.35 + i * .33, -1.15, 0)):
            prism("Metal", ngon(.09, 6), .03, 0); tube("Metal", [(0, 0, .02), (0, .05, .17)], .028, 5, caps=True)
    prism("Dark", cutc(rect(-3.5, -.82, -2.25, -.32), .06), .05, .015)
    for i in range(6):
        with at(mv(-3.33 + i * .18, -.57, .05)): prism("Glow" if i < 4 else "Dark", rect(-.055, -.14, .055, .14), .012, 0)
    # right controls: track ball, guarded switch, jog dial
    with at(mv(2.75, -.95, 0), rx(90)):
        lathe("Metal", [(.44, 0), (.42, .06), (.31, .09), (.28, .03)], 16, .015)
        lathe("Rubber", [(.27, .02), (.24, .12), (.17, .2), (.09, .245), (0, .26)], 14, 0)
    keys("Dark", [(2.5, -.38), (2.75, -.38), (3.0, -.38)], .22, .16, .06)
    with at(mv(3.75, -.85, 0)):
        prism("Dark", ngon(.3, 14), .05, .015); prism("Metal", ngon(.25, 14, .2), .12, .025, .02)
        with at(mv(.12, .1, .12)): prism("Dark", ngon(.055, 6), .02, .008)
    prism("Accent", cutc(rect(4.35, -1.32, 5.15, -.92), .07), .045, .015)
    for x in (4.52, 4.75, 4.98):
        with at(mv(x, -1.12, .045)): prism("Dark", rect(-.07, -.13, .07, .13), .1, .02, .02)
    keys("Dark", [(4.42 + i * .22, -.66) for i in range(4)] + [(4.42 + i * .22, -.42) for i in range(4)], .18, .18, .06)
# bridge
xp("Dark", [(-1.92, 2.97), (-.97, 2.97), (-1.12, 3.24), (-1.92, 3.24)], -5.25, 5.25, .03)
for x0 in (-2.4, .2): pl("Dark", "t", 3.24, (x0, -1.8, x0 + 2.2, -1.25), .03, 0, .06)
# centre screen and sign
with at(mv(0, 5.1, -1.2)):
    screen_shell(5.1, 3.2, .05, .05, .1, .09, .02, back=.38, tap=.3)
    vent("b", -.54, (-1.1, -.2, 1.1, 1.0), 8, .1, .05); corners("b", -.54, (-2.2, -1.35, 2.2, 1.35), .1)
    for x in (-.5, 0, .5): gland("b", (x, -.8, -.54), .07)
    pl("Dark", "b", -.54, (-2.05, -1.2, -1.45, .9), .03, .012, .1)
for x in (-.5, 0, .5): tube("Rubber", [(x, 4.3, -1.8), (x, 4.3, -1.98), (x * .8, 3.5, -1.98), (x * .8, 3.2, -1.75)], .055, 6, .15)
with at(mv(0, 7.5, -1.2)):
    screen_shell(6.3, 1.2, .14, .14, .06, .1, .02, back=.3, tap=.2)
    for s in both(): bolts("f", .17, [(3.23, -.45), (3.23, .45)], .04); box("Metal", (1.75, 0, -.55), (.7, .5, .24), .03)
    vent("b", -.46, (-.8, -.3, .8, .3), 4, .07, .04)

# ================================================================ 2 wall console
start("WallConsole", wall=1, dummy=[((0, 5.6, .85), (4.8, 3, .2), ry(0))], place="wallConsole base * CFrame.new(0, 0, 0.8)", note="The pipes run up into the wall at 12.4 high. Replaces Cabinet, Shelf, Pipe and Vent; Face stays.")
box("Dark", (0, 3.85, .34), (5.16, 7.4, .68), .04)
box("Rubber", (0, .09, .36), (5.1, .18, .7), .03)
ring("Body", "f", .66, (-2.7, 3.95, 2.7, 7.36), (-2.41, 4.09, 2.41, 7.11), .33, .045, .2, .02, .03)
xp("Body", [(0, 7.36), (.78, 7.36), (.98, 7.42), (.98, 7.5), (.8, 7.62), (0, 7.62)], -2.6, 2.6, .03)
bolts("f", .99, [(-2.56, 4.35), (-2.56, 5.6), (-2.56, 6.85), (2.56, 4.35), (2.56, 5.6), (2.56, 6.85)], .05)
pl("Glow", "f", .98, (-.7, 7.435, .7, 7.485), .012, .004)
for s in both():
    pl("Body", "r", 2.58, (.05, .3, .62, 3.8), .12, .03, .12); pl("Body", "r", 2.58, (.05, 3.95, .62, 7.3), .12, .03, .12)
    ring("Dark", "r", 2.7, (.16, 1.6, .52, 2.6), (.23, 1.67, .45, 2.53), .03, .01); grip("Metal", "r", 2.7, (.34, 1.8), (.34, 2.4), .09, .03)
    bolts("r", 2.7, [(.18, .5), (.5, .5), (.18, 3.6), (.5, 3.6), (.18, 4.2), (.5, 4.2), (.18, 7.05), (.5, 7.05)], .045)
    for y in range(4): pl("Dark", "r", 2.7, (.18, 5.0 + y * .36, .5, 5.2 + y * .36), .02, 0, .05)
    # shelf cheeks and brackets
    xp("Body", [(.68, 3.0), (1.3, 3.08), (2.1, 3.32), (2.2, 3.44), (2.2, 3.58), (1.0, 4.0), (.68, 4.0)], 2.3, 2.5, .03)
    bolts("r", 2.5, [(.86, 3.75), (.86, 3.25), (2.02, 3.5), (1.4, 3.45)], .045)
    xp("Metal", [(.66, 2.35), (.8, 2.35), (1.7, 3.12), (1.7, 3.26), (.66, 3.26)], 1.98, 2.12, .025)
    # conduit
    cyl("Metal", "t", (2.05, 7.6, .4), .27, .14, 8, .03); cyl("Dark", "t", (2.05, 7.72, .4), .21, .16, 10, .02)
    tube("Metal", [(2.05, 7.8, .4), (2.05, 12.35, .4), (2.05, 12.35, 0)], .155, 10, .35, 4)
    for y in (9.1, 11.2): box("Dark", (2.05, y, .28), (.5, .2, .56), .03); bolts("f", .56, [(1.88, y), (2.22, y)], .04)
    cyl("Dark", "f", (2.05, 12.35, 0), .3, .07, 10, .02)
cyl("Metal", "t", (0, 7.6, .4), .16, .1, 8, .02); tube("Rubber", [(0, 7.65, .4), (0, 8.3, .4), (1.75, 8.55, .25), (1.75, 9.4, .25), (1.9, 9.6, .3)], .07, 6, .3)
# doors
pl("Body", "f", .68, (-2.5, .32, -.05, 2.95), .11, .035, .16)
ring("Body", "f", .68, (.05, .32, 2.5, 2.95), (.42, 1.5, 2.13, 2.55), .11, .035, .16); louvre("Dark", "f", .68, (.42, 1.5, 2.13, 2.55), 8, .08)
corners("f", .79, (-2.5, .32, -.05, 2.95), .17, r=.05); corners("f", .79, (.05, .32, 2.5, 2.95), .17, r=.05)
pl("Dark", "f", .79, [(-2.15, 1.75), (-1.0, 1.75), (-.7, 2.05), (-.7, 2.6), (-1.85, 2.6), (-2.15, 2.3)], .03, .012)
for i in range(3): pl("Accent", "f", .82, [(-1.93 + i*.36, 1.92), (-1.73 + i*.36, 1.92), (-1.53 + i*.36, 2.42), (-1.73 + i*.36, 2.42)], .015, .005)
latch("f", .79, (-.33, 1.3), .22, .42); latch("f", .79, (.33, .95), .22, .42)
grip("Metal", "f", .79, (-1.9, .95), (-.9, .95), .14, .04)
for i in range(4): pl("Metal", "f", .79, (.8 + i * .32, .62, .98 + i * .32, 1.05), .03, .012)
for x, w in ((-2.5, -1), (2.5, 1)):
    for y in (.75, 2.45): cyl("Metal", "t", (x, y - .17, .76), .06, .34, 8, .015, closed=True)
box("Metal", (0, 3.02, .72), (4.9, .1, .12), .02)
# shelf
xp("Dark", [(.68, 3.2), (1.3, 3.2), (2.02, 3.4), (2.08, 3.47), (2.08, 3.54), (.98, 3.93), (.68, 3.93)], -2.3, 2.3, .03)
xp("Rubber", [(2.06, 3.4), (2.17, 3.42), (2.17, 3.54), (2.06, 3.56)], -2.28, 2.28, .03)
with at(mv(0, 3.735, 1.53), rx(-90 + math.degrees(math.atan(.39 / 1.1)))):
    for a, b in ((-2.2, -.85), (-.75, .75), (.85, 2.2)): prism("Body", cutc([(a, -.5), (b, -.5), (b, .5), (a, .5)], .07), .03, .012)
    with at(mv(0, 0, .03)):
        for i in range(2): knob((-1.9 + i * .42, .2, 0), .14, .13)
        keys("Dark", [(-2.0 + i * .24, -.27) for i in range(5)], .19, .2, .06)
        prism("Glow", rect(-1.13, .02, -1.03, .36), .012, .004)
        keys("Rubber", [(-.58 + c * .235, .33 - r * .22) for r in range(3) for c in range(5)], .2, .185, .06)
        keys("Accent", [(.6, .33 - r * .22) for r in range(3)], .2, .185, .06); keys("Metal", [(-.35, -.35), (.36, -.35)], .62, .18, .06)
        # pull handle in a guard
        prism("Dark", cutc(rect(1.0, -.32, 1.65, .32), .08), .04, .015)
        tube("Accent", [(1.12, 0, .02), (1.12, 0, .24), (1.53, 0, .24), (1.53, 0, .02)], .05, 8, .1, 2)
        for i in range(3):
            with at(mv(1.95, .28 - i * .28, 0)): prism("Metal", ngon(.08, 6), .03, 0); tube("Metal", [(0, 0, .02), (0, .04, .15)], .028, 5, caps=True)

# ================================================================ 3 command table
start("CommandTable", dummy=[((0, 6.3, .5), (7, 4, .3), rx(-20))], place="CFrame.new(TablePosition + (0, 0.7, 0)) * CFrame.Angles(0, pi, 0): it stands on the Platform disc",
      note="Glow is the projector rings: keep the holo light on it.")
lathe("Rubber", [(3.46, 0), (3.5, .1), (3.3, .13)], 24, 0)
lathe("Dark", [(3.42, .1), (3.42, .3), (2.7, .46), (2.5, .46)], 24, .04)
with at(face("t", .4), rz(22.5)): prism("Dark", ngon(2.6, 8), 1.75, .03)
lathe("Dark", [(2.3, 2.1), (3.1, 2.14), (4.7, 2.42), (4.86, 2.5), (4.86, 2.78), (3.8, 2.78)], 32, 0)
for i in range(8):
    with at(ry(45 * i)):
        w = 2.6 * math.cos(PI / 8)
        if i % 2 == 0:
            ring("Body", "f", w, (-.72, .56, .72, 2.0), (-.52, .95, .52, 1.8), .1, .025, .1); louvre("Metal", "f", w, (-.52, .95, .52, 1.8), 5, .07)
            bolts("f", w + .1, [(.6, .72)], .05)
        else:
            pl("Body", "f", w, (-.72, .56, .72, 2.0), .1, .025, .1); bolts("f", w + .1, [(-.59, .69), (.59, 1.87)], .05)
            pl("Dark", "f", w + .1, (-.42, 1.35, .42, 1.78), .025, 0, .08); pl("Metal", "f", w + .1, (-.3, .92, .3, 1.04), .05, .015)
    with at(ry(45 * i + 22.5)):
        xp("Body", [(2.4, .4), (3.38, .3), (3.38, .62), (2.98, 1.1), (4.25, 2.24), (4.25, 2.42), (2.4, 2.3)], -.2, .2, .035)
        pl("Metal", "f", 3.38, (-.14, .3, .14, .58), .05, 0, 0, .02)
    # rim sector
    a0, a1 = 45 * i + 1.1 - 22.5, 45 * i + 43.9 - 22.5; n = 4
    P = [(4.95 * math.sin(D(a0 + (a1 - a0) * j / n)), 4.95 * math.cos(D(a0 + (a1 - a0) * j / n))) for j in range(n + 1)]
    P += [(3.98 * math.sin(D(a1 + (a0 - a1) * j / n)), 3.98 * math.cos(D(a1 + (a0 - a1) * j / n))) for j in range(n + 1)]
    pl("Body", "t", 2.76, P, .13, .03)
    with at(ry(45 * i), face("t", 2.89)):
        if i % 2 == 0:
            prism("Dark", cutc(rect(-.85, -4.72, .85, -4.2), .08), .03, 0)
            with at(mv(0, 0, .03)): keys("Rubber", [(-.68 + c * .2, -4.35 - r * .22) for r in range(2) for c in range(3)], .165, .18, .045); keys("Accent", [(.4, -4.35)], .24, .18, .045); knob((.65, -4.5, 0), .1, .08)
        else: prism("Metal", cutc(rect(-.5, -4.66, .5, -4.3), .08), .02, 0)
lathe("Rubber", [(4.84, 2.5), (5.0, 2.55), (5.0, 2.68), (4.84, 2.73)], 32, 0)
lathe("Metal", [(3.95, 2.86), (3.9, 2.93), (3.76, 2.93), (3.72, 2.84)], 32, 0)
lathe("Dark", [(3.74, 2.83), (.6, 2.83)], 32, 0)
for r in (3.5, 1.55): lathe("Glow", [(r + .05, 2.838), (r - .05, 2.838)], 32, 0)
for i in range(12):
    with at(ry(30 * i + 15), face("t", 2.83)):
        prism("Metal", cutc(rect(-.17, -3.2, .17, -2.75), .06), .03, 0)
        with at(mv(0, -2.97, .03)): prism("Glow", rect(-.07, -.12, .07, .12), .012, 0)
# post
lathe("Body", [(1.15, 2.82), (1.15, 2.96), (.72, 3.12), (.72, 3.24), (.3, 3.24)], 16, .035)
box("Metal", (0, 4.3, -.2), (.46, 2.4, .5), .06)
box("Dark", (0, 3.4, -.2), (.7, .36, .72), .05); box("Dark", (0, 4.95, -.2), (.62, .16, .64), .03)
for s in both():
    tube("Rubber", [(.33, 3.2, -.35), (.33, 4.9, -.35), (.4, 5.3, -.25), (.75, 5.75, .1)], .05, 6, .2)
    xp("Metal", [(-.42, 5.2), (.0, 5.2), (.32, 5.46), (.32, 5.86), (-.05, 5.86), (-.42, 5.6)], .24, .36, .025)
box("Metal", (0, 5.35, -.2), (.44, .36, .44), .03)
cyl("Dark", "r", (-.46, 5.66, .1), .13, .92, 12, .025, closed=True)
with at(mv(0, 6.3, .5), rx(-20)):
    ring("Dark", "f", -.17, (-3.68, -2.16, 3.68, 2.16), (-3.51, -2.01, 3.51, 2.01), .36, .03, .16)
    pl("Body", "b", -.17, (-3.62, -2.1, 3.62, 2.1), .26, .05, .3, .4)
    pl("Dark", "b", -.43, (-.9, -1.1, .9, .1), .1, .03, .14); corners("b", -.53, (-.9, -1.1, .9, .1), .14, r=.05)
    for s in both():
        ring("Dark", "b", -.43, (1.2, -.7, 2.8, .9), (1.28, -.62, 2.72, .82), .035, .012); louvre("Dark", "b", -.43, (1.28, -.62, 2.72, .82), 9, .04)
        bolts("b", -.43, [(3.0, -1.4), (3.0, 1.4)], .05)
        grip("Metal", "r", 3.68, (0, -.8), (0, .8), .13, .04)
        pl("Body", "f", .19, [(3.2, -2.14), (3.5, -2.14), (3.66, -1.98), (3.66, -1.2), (3.54, -1.2), (3.54, -2.04), (3.2, -2.04)], .03, 0)
        pl("Body", "f", .19, [(3.2, 2.14), (3.5, 2.14), (3.66, 1.98), (3.66, 1.2), (3.54, 1.2), (3.54, 2.04), (3.2, 2.04)], .03, 0)
    pl("Dark", "b", -.43, (-.8, .5, .8, 1.5), .03, .012, .12)

# ================================================================ 4 drone
start("Drone", views=["front", "back", "low"], look=dict(Body=("Metal", [66, 70, 60]), Glow=("Neon", [255, 40, 25])), body_centre=[0, .82, 0],
      note="Drone_Rotor is the four spinning blurs: 0.6 clear. Drone_Blades is the same rotors standing still: show it only when the drone is down. Put the body part's centre at body_centre.")
RC = [(.93, .9), (.93, -.9)]                             # rotor centres; front is +Z here
with at(mv(0, .82, 0)):
    # hull core and armour shells
    solid("Dark", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.24, .2, -.82), (.34, .0, -.95), (.22, -.2, -.8), (.32, .24, .3), (.42, 0, .62), (.28, -.2, .55), (.2, .12, .92), (.2, -.12, .92))], .025)
    solid("Body", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.2, .3, -.7), (.34, .13, -.86), (.27, .33, -.04), (.42, .14, -.04))], .03)
    solid("Body", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.27, .33, .02), (.42, .14, .02), (.25, .3, .42), (.4, .1, .66), (.17, .17, .98), (.24, .1, .98))], .03)
    solid("Metal", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.07, .37, -.5), (.12, .28, -.62), (.07, .39, .1), (.12, .3, .3))], .02)
    for s in both():
        solid("Body", [(.40, .08, -.55), (.47, .04, -.5), (.40, .08, .5), (.47, .04, .42), (.36, -.17, -.45), (.42, -.12, -.42), (.36, -.17, .36), (.42, -.12, .32)], .02)
        louvre("Dark", "r", .47, (-.3, -.05, .22, .03), 1, .03)
        with at(mv(.27, .3, -.4), rz(-24), face("t", 0)):
            for i in range(3): prism("Dark", rect(-.04, -.06 + i * .13, .06, .0 + i * .13), .022, 0)
        bolts("t", .322, [(.2, -.12), (.2, .1)], .03)
        # brow and jaw round the eye
        solid("Body", [(.1, .15, 1.0), (.27, .12, .9), (.1, .1, 1.12), (.25, .06, 1.02), (.1, .2, .86), (.3, .16, .7)], .015)
        solid("Metal", [(.05, -.2, .98), (.22, -.15, .9), (.05, -.13, 1.08), (.2, -.08, 1.0), (.05, -.22, .72), (.25, -.18, .66)], .015)
        with at(mv(.265, -.02, .955), ry(12)): cyl("Dark", "f", (0, 0, -.08), .055, .12, 8, .01); cyl("Glow", "f", (0, 0, .04), .03, .012, 6, 0)
        # arms and ducts
        for x, z in RC:
            q = 1 if z > 0 else -1
            solid("Metal", [(.3, .07, z * .42 - .1), (.3, .07, z * .42 + .1), (.3, -.07, z * .42 - .1), (.3, -.07, z * .42 + .1), (.56, .05, z * .8 - .07), (.56, .05, z * .8 + .07), (.56, -.06, z * .8 - .07), (.56, -.06, z * .8 + .07)], .02)
            solid("Body", [(.36, .12, z * .5 - .12), (.36, .12, z * .5 + .12), (.36, .05, z * .5 - .14), (.36, .05, z * .5 + .14), (.55, .11, z * .8 - .09), (.55, .11, z * .8 + .09), (.55, .05, z * .8 - .1), (.55, .05, z * .8 + .1)], .015)
            with at(mv(x, .02, z)):
                lathe("Dark", [(.505, 0), (.52, -.15), (.555, -.15), (.565, 0), (.545, .15), (.515, .15), (.505, 0)], 24, .012)
                a = math.atan2(1, q)                     # armour on the outward side
                lathe("Body", [(.55, -.12), (.585, -.1), (.585, .1), (.55, .13)], 9, .015, a - 1.15, a + 1.15)
                for da in (-.8, .8):
                    with at(ry(math.degrees(a + da))): bolts("f", .584, [(0, 0)], .022, h=.01)
                with at(ry(math.degrees(a))): pl("Accent", "f", .585, [(-.12, -.035), (.08, -.035), (.12, .035), (-.08, .035)], .01, 0)
                lathe("Metal", [(0, -.13), (.1, -.13), (.13, -.06), (.13, .02), (0, .02)], 12, .015)
                for i in range(3):
                    with at(ry(120 * i + 30 * q)): box("Dark", (0, -.06, .31), (.025, .09, .42), 0)
                lathe("Dark", [(.075, .015), (.075, .1), (.04, .135), (0, .135)], 10, .012)
                for i in range(5):
                    with at(ry(72 * i + 11 * z), mv(0, .07, .27), rz(16)): solid("Blades", [(-.045, .006, -.22), (.045, .006, -.22), (-.045, -.006, -.22), (.045, -.006, -.22), (-.03, .005, .22), (.035, .005, .22), (-.03, -.005, .22), (.035, -.005, .22)], 0)
                for y, q2 in ((.105, "t"), (.1, "d")): lathe("Rotor", [(.498, y), (.08, y)] if q2 == "t" else [(.08, y), (.498, y)], 24, 0)
        # skids
        tube("Metal", [(.3, -.12, .42), (.4, -.36, .5), (.4, -.72, .56)], .032, 6, .1, 2); tube("Metal", [(.3, -.12, -.42), (.4, -.36, -.5), (.4, -.72, -.56)], .032, 6, .1, 2)
        box("Dark", (.4, -.36, 0), (.05, .05, 1.0), .012)
        for z in (.56, -.56): solid("Rubber", [(.4 + a, -.82, z + b) for a in (-.06, .06) for b in (-.12, .12)] + [(.4 + a, -.7, z + b) for a in (-.045, .045) for b in (-.06, .06)], .015)
        # tail fins, whip aerials, emitter rods under the nose
        solid("Body", [(.2, .22, -.55), (.23, .2, -.55), (.2, .22, -.92), (.23, .2, -.92), (.36, .52, -.84), (.375, .51, -.84), (.36, .52, -1.0), (.375, .51, -1.0)], .006)
        tube("Dark", [(.14, .28, -.6), (.17, .62, -.78)], .009, 5)
        with at(mv(.13, -.3, .28)):
            cyl("Dark", "f", (0, 0, -.1), .062, .34, 8, .015); cyl("Metal", "f", (0, 0, .22), .035, .3, 8, .01); cyl("Dark", "f", (0, 0, .46), .05, .08, 8, .012)
    # eye
    with at(mv(0, -.01, .9), rx(90)):
        lathe("Metal", [(.215, 0), (.215, .09), (.19, .14), (.165, .14), (.16, .1)], 20, .015); lathe("Glow", [(.162, .105), (.138, .115)], 20, 0)
        lathe("Dark", [(.14, .1), (.14, .15), (.105, .17), (.095, .12)], 16, .012); lathe("Glow", [(.1, .125), (.085, .16), (.05, .178), (0, .184)], 12, 0)
    # belly pack and gun yoke
    solid("Body", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.24, -.19, -.62), (.2, -.36, -.55), (.24, -.19, .1), (.2, -.36, .02))], .025)
    louvre("Dark", "d", -.36, (-.13, -.48, .13, -.1), 4, .025); grip("Dark", "b", -.6, (-.1, -.28), (.1, -.28), .06, .018)
    solid("Dark", [(x * s, y, z) for s in (1, -1) for x, y, z in ((.12, -.18, .12), (.2, -.26, .16), (.2, -.36, .2), (.12, -.18, .55), (.2, -.26, .46), (.2, -.36, .42))], .02)
    # exhaust
    ring("Metal", "b", -.94, (-.2, -.09, .2, .09), (-.16, -.055, .16, .055), .06, .012); louvre("Dark", "b", -.945, (-.16, -.055, .16, .055), 3, .03)
    pl("Glow", "b", -.72, (-.07, .33, .07, .355), .05, 0)

# ================================================================ 5 extinguisher and bracket
start("Extinguisher", look=dict(Body=("Metal", [112, 32, 26]), Accent=("SmoothPlastic", [176, 160, 122])), can_centre=[0, .95, 0],
      note="Hold it by can_centre. The horn points forward (-Z) at y 1.9.")
lathe("Rubber", [(.3, 0), (.38, 0), (.38, .2), (.33, .24)], 24, .025)
lathe("Body", [(.345, .2), (.345, 1.42), (.32, 1.53), (.24, 1.63), (.13, 1.68), (.13, 1.74)], 24, .0)
for y in (.34, 1.3): lathe("Metal", [(.345, y), (.362, y), (.362, y + .08), (.345, y + .08)], 24, .008)
lathe("Accent", [(.345, 1.02), (.354, 1.02), (.354, 1.14), (.345, 1.14)], 24, .004)
# front plate with slot insets, following the can
lathe("Dark", [(.345, .5), (.362, .5), (.362, .9), (.345, .9)], 7, .006, -.62, .62)
for i in range(3): lathe("Accent", [(.36, .58 + i * .1), (.37, .58 + i * .1), (.37, .63 + i * .1), (.36, .63 + i * .1)], 3, 0, -.42, .1)
with at(ry(24)): pl("Metal", "f", .355, (-.05, .57, .05, .83), .018, .005)
# valve block
lathe("Metal", [(.2, 1.68), (.2, 1.76), (.12, 1.76)], 14, .015)
box("Metal", (0, 1.87, -.01), (.22, .24, .3), .025)
with at(mv(0, 1.9, 0)):
    with at(rx(90)): lathe("Dark", [(.075, .12), (.075, .2), (.055, .22), (.055, .3), (.075, .33), (.125, .56), (.135, .58), (.11, .58), (.06, .36), (0, .36)], 18, .008)
with at(mv(.11, 1.9, .02)): cyl("Dark", "r", (0, 0, 0), .075, .05, 12, .012); cyl("Accent", "r", (.05, 0, 0), .055, .006, 10, 0); cyl("Metal", "r", (.05, 0, 0), .012, .014, 6, 0)
# carry frame and squeeze lever
for s in both():
    tube("Metal", [(.33, .12, -.1), (.43, .32, -.1), (.43, 1.55, -.1), (.17, 2.13, -.1), (0, 2.13, -.1)], .028, 6, .14, 2)
    box("Dark", (.395, .38, -.1), (.08, .12, .1), .015); box("Dark", (.395, 1.34, -.1), (.08, .1, .1), .015)
tube("Rubber", [(-.13, 2.13, -.1), (.13, 2.13, -.1)], .045, 8, caps=True)
xp("Dark", [(-.3, 1.98), (-.36, 1.96), (-.36, 1.92), (.1, 1.96), (.12, 2.0), (.04, 2.03)], -.045, .045, .012)
xp("Metal", [(-.14, 1.94), (.02, 1.94), (.02, 2.12), (-.14, 2.12)], -.075, -.05, .008); xp("Metal", [(-.14, 1.94), (.02, 1.94), (.02, 2.12), (-.14, 2.12)], .05, .075, .008)
tube("Accent", [(.08, 2.0, -.03), (.19, 2.0, -.03), (.24, 1.93, -.03), (.19, 1.87, -.03), (.12, 1.9, -.03)], .014, 5, .05, 1)
# hose from the valve to the pick-up at the foot
gland("l", (-.11, 1.84, -.02), .045, .1)
tube("Rubber", [(-.1, 1.84, -.02), (-.3, 1.84, 0), (-.5, 1.62, .1), (-.46, 1.1, .2), (-.42, .55, .16), (-.3, .46, .12)], .042, 7, .2, 3)
box("Metal", (-.4, .96, .185), (.12, .06, .12), .012)

start("ExtinguisherBracket", wall=1, seat=[0, 2.75, -.58], place="stand CFrame * CFrame.new(0, -3.6, 0.65)", views=["front", "side"], look=dict(Accent=("SmoothPlastic", [176, 160, 122])),
      note="seat is where the Extinguisher's origin stands. Replaces Plate and Bracket.")
pl("Body", "f", 0, (-.95, 2.1, .95, 5.45), .07, .025, .16); corners("f", .07, (-.95, 2.1, .95, 5.45), .14, r=.05)
pl("Dark", "f", .07, (-.5, 2.95, .5, 4.95), .035, .012, .1)
for s in both(): 
    for i in range(3): pl("Accent", "f", .07, [(.58, 3.3 + i * .42), (.8, 3.5 + i * .42), (.8, 3.68 + i * .42), (.58, 3.48 + i * .42)], .012, 0)
    xp("Metal", [(.06, 2.3), (.16, 2.3), (.72, 2.6), (.72, 2.7), (.06, 2.7)], .26, .34, .012)
    # sprung clamp arms
    for y in (3.15, 4.1):
        with at(mv(0, y, .58)): lathe("Metal", [(.375, 0), (.41, 0), (.41, .13), (.375, .13)], 8, .008, D(62), D(180)); 
        with at(mv(0, y, .58), ry(62)): box("Rubber", (0, .065, .41), (.09, .18, .1), .02)
for y in (3.15, 4.1): box("Dark", (0, y + .065, .13), (.42, .26, .1), .02)
with at(mv(0, 2.62, .58)):
    lathe("Dark", [(0, 0), (.42, 0), (.47, .04), (.47, .16), (.42, .16), (.42, .1)], 20, .015); lathe("Rubber", [(.43, .1), (0, .1)], 14, 0)
box("Dark", (0, 2.67, .13), (.8, .2, .14), .02)
ring("Dark", "f", .07, (-.36, 5.1, .36, 5.26), (-.3, 5.15, .3, 5.21), .04, .01); pl("Glow", "f", .07, (-.3, 5.15, .3, 5.21), .02, 0)

# ================================================================ 6 fuel cell
start("FuelCell", look=dict(Glow=("Neon", [255, 130, 40]), Accent=("SmoothPlastic", [166, 140, 88])), core_centre=[0, 1.2, 0],
      note="Glow is the core column and the two cap slots: drive its colour as now. Handles at left and right (X).")
def end_cap():
    lathe("Rubber", [(.5, 0), (.66, 0), (.68, .08), (.6, .1)], 20, .02)
    lathe("Dark", [(.62, .06), (.62, .16), (.7, .22), (.7, .3), (.62, .42), (.4, .46), (.3, .46)], 24, .02)
    for i in range(6):
        a0, a1 = 60 * i + 4, 60 * i + 56
        lathe("Body", [(.62, .1), (.74, .16), (.745, .34), (.66, .45), (.56, .45)], 4, .025, D(a0), D(a1))
        for q in (10, 50):
            with at(ry(60 * i + q)): bolts("f", .742, [(0, .25)], .035)
    lathe("Metal", [(.47, .44), (.47, .54), (.43, .57), (.36, .57)], 20, .015)
end_cap()
with at(mv(0, 2.4, 0), M.Diagonal(V((1, -1, 1, 1)))): end_cap()
lathe("Glow", [(.34, .5), (.34, 1.9)], 20, 0)
for y in (.86, 1.2, 1.54): lathe("Metal" if y == 1.2 else "Dark", [(.33, y - .035), (.385, y - .035), (.385, y + .035), (.33, y + .035)], 20, .01)
for i in range(6):
    with at(ry(60 * i + 30)):
        w = i % 3 == 1
        xp("Metal", [(.5, .4), (.62, .4), (.68, .52), (.68, 1.88), (.62, 2.0), (.5, 2.0), (.58, 1.8), (.58, .6)], -.05, .05, .015)
        if not w: pl("Dark", "f", .68, (-.075, .95, .075, 1.45), .03, .01)
lathe("Metal", [(.56, 1.13), (.66, 1.13), (.66, 1.27), (.56, 1.27)], 24, .02)
for q in (90, -90):
    with at(ry(q)):                                       # handle in a bolted yoke
        for y in (.62, 1.78):
            box("Dark", (0, y, .72), (.3, .2, .14), .02); bolts("f", .79, [(-.1, y), (.1, y)], .03)
        tube("Metal", [(0, .62, .76), (0, .62, .98), (0, 1.78, .98), (0, 1.78, .76)], .045, 7, .1, 2); tube("Rubber", [(0, .82, .98), (0, 1.58, .98)], .07, 8, caps=True)
for a in (30, 210):
    with at(ry(a)):
        for x in (-.15, -.02, .11): pl("Accent", "f", .742, [(x - .045, .19), (x + .02, .19), (x + .06, .31), (x - .005, .31)], .012, 0)
# top: filler port, gauge, lifting eye
with at(mv(0, 2.4, 0)):
    lathe("Dark", [(.6, -.06), (.4, -.04), (.2, -.04)], 20, 0)
    lathe("Metal", [(.24, -.06), (.24, -.01), (.17, -.01), (.17, -.03)], 16, .012)
    with at(face("t", -.04)):
        prism("Accent", ngon(.12, 6), .05, .015)
        for i in range(3):
            with at(rz(120 * i + 30)): prism("Glow", rect(.33, -.06, .39, .06), .012, 0)

# ================================================================ 7 blast shutter
start("BlastShutter", look=dict(Body=("DiamondPlate or Metal", [84, 88, 82]), Accent=("Metal", [150, 112, 40])), place="shut * CFrame.new(0, -5, 0)",
      note="Same 12 by 10 as the Shutter part, about 0.8 deep. Keep the old part unseen for collisions, or a Box collision on the Body mesh.")
box("Dark", (0, 5, -.12), (11.3, 9.7, .08), 0)
H = 1.03
for i in range(9):
    y = .5 + H * i
    if i == 4: continue
    xp("Body", [(-.1, y + .02), (.06, y + .02), (.24, y + .24), (.24, y + .74), (.06, y + .97), (-.1, y + .97)], -5.5, 5.5, .03, closed=False)
    for x0 in (-5.2, -1.72, 1.98):
        pl("Dark", "f", .24, (x0, y + .34, x0 + 3.2, y + .64), .02, .01, .08)
        for k in range(2): pl("Metal", "f", .26, (x0 + .16 + k * 2.6, y + .4, x0 + .44 + k * 2.6, y + .58), .03, 0)
for i in range(8):
    y = .5 + H * (i + 1)
    cyl("Metal", "r", (-5.5, y, .02), .05, 11.0, 6, 0)
# lock bar across the middle
y = .5 + H * 4
xp("Body", [(-.1, y + .02), (.12, y + .02), (.3, y + .12), (.3, y + .86), (.12, y + .97), (-.1, y + .97)], -5.5, 5.5, .035, closed=False)
for s in both():
    ring("Dark", "f", .3, (1.0, y + .24, 4.7, y + .74), (1.06, y + .3, 4.64, y + .68), .05, .015)
    cyl("Metal", "r", (.9, y + .49, .33), .09, 4.7, 8, .02)
    for x in (1.5, 2.85, 4.2): box("Dark", (x, y + .49, .33), (.24, .36, .14), .025)
    for k in range(4): pl("Accent", "f", .3, [(4.84 + k * .15 - .06, y + .2), (4.9 + k * .15 - .06, y + .2), (4.98 + k * .15 - .06, y + .78), (4.92 + k * .15 - .06, y + .78)], .012, 0)
with at(mv(0, y + .49, .3)):
    prism("Dark", cutc(rect(-.85, -.42, .85, .42), .14), .05, .02)
    with at(mv(0, 0, .05)): prism("Metal", ngon(.36, 16), .06, .02); prism("Dark", ngon(.17, 6), .1, .02)
    for i in range(4):
        with at(rz(45 + 90 * i), mv(.27, 0, .105)): prism("Dark", rect(-.05, -.04, .05, .04), .02, 0)
    for s in both():
        with at(mv(.62, 0, .05)): prism("Glow", rect(-.06, -.22, .06, .22), .012, 0)
# side channels with bolted keepers
for s in both():
    xp("Dark", [(-.32, .0), (.34, .0), (.34, 10), (-.32, 10)], 5.5, 5.98, .04)
    for k in range(5):
        yy = .5 + H * 2 * k + .06
        box("Metal", (5.72, yy + .43, .35), (.4, .6, .1), .025); bolts("f", .4, [(5.72, yy + .23), (5.72, yy + .63)], .055)
# foot: seal, hazard blocks; head: lintel bar
xp("Metal", [(-.24, .12), (.3, .12), (.38, .2), (.38, .4), (.24, .5), (-.24, .5)], -5.5, 5.5, .03)
xp("Rubber", [(-.18, 0), (.24, 0), (.3, .13), (-.24, .13)], -5.5, 5.5, .02)
for k in range(12):
    x = -5.3 + k * .92; pl("Accent", "f", .38, [(x, .215), (x + .4, .215), (x + .56, .385), (x + .16, .385)], .012, 0)
xp("Metal", [(-.24, 9.76), (.26, 9.76), (.26, 10), (-.24, 10)], -5.5, 5.5, .03)
# back stiffeners
for x0, x1 in ((-5.4, -3.98), (-3.42, -.28), (.28, 3.42), (3.98, 5.4)):
    for y0, y1 in ((.6, 2.18), (2.62, 4.78), (5.22, 7.38), (7.82, 9.68)): pl("Body", "b", -.16, (x0, y0, x1, y1), .05, .03)
for x in (-3.7, 0, 3.7):
    xp("Metal", [(-.16, .5), (-.34, .6), (-.34, 9.65), (-.16, 9.75)], x - .18, x + .18, .03)
    bolts("b", -.34, [(x, 1.4), (x, 3.6), (x, 6.2), (x, 8.6)], .06)
for yy in (2.4, 5.0, 7.6): 
    for x in (-1.85, 1.85): box("Metal", (x, yy, -.22), (3.34, .3, .14), .025)
    for s in both(): box("Metal", (4.7, yy, -.22), (1.64, .3, .14), .025)

# ================================================================ 8 the rest
start("Chair", place="chair frame in Decor.luau", note="Turn it as the chair is now: its front is -Z.")
for i in range(5):
    with at(ry(72 * i + 36)):
        xp("Metal", [(.08, .26), (.95, .16), (1.02, .16), (1.02, .24), (.12, .42), (.08, .42)], -.075, .075, .02)
        with at(mv(0, .1, .95)): cyl("Rubber", "r", (-.09, 0, 0), .1, .18, 10, .025, closed=True)
lathe("Metal", [(.17, .24), (.17, .46), (.11, .5), (.11, 1.0), (.075, 1.02), (.075, 1.5)], 12, .015)
box("Dark", (0, 1.52, 0), (.75, .14, .8), .03); tube("Metal", [(.36, 1.5, .1), (.72, 1.48, .1)], .025, 6, caps=True); box("Rubber", (.76, 1.48, .1), (.16, .05, .09), .015)
xp("Dark", [(-.86, 1.58), (.86, 1.58), (.94, 1.64), (.94, 1.7), (-.86, 1.7)], -.9, .9, .03)
for s in both():                                          # seat pads: two side bolsters and a middle
    with at(mv(.68, 1.7, 0), face("t", 0)): prism("Rubber", cutc(rect(-.24, -.92, .24, .84), .08), .2, .06, .02)
with at(mv(0, 1.7, 0), face("t", 0)):
    prism("Rubber", cutc(rect(-.42, -.94, .42, -.12), .06), .15, .05, .02); prism("Rubber", cutc(rect(-.42, -.08, .42, .84), .06), .15, .05, .02)
xp("Metal", [(-.45, 1.5), (-.95, 1.52), (-1.06, 1.62), (-1.16, 2.6), (-1.06, 2.62), (-.94, 1.7), (-.86, 1.6), (-.45, 1.58)], -.14, .14, .02)
with at(mv(0, 1.98, -.88), rx(-9)):
    pl("Dark", "b", -.02, [(-.72, 0), (.72, 0), (.86, .3), (.86, 1.5), (.6, 2.0), (-.6, 2.0), (-.86, 1.5), (-.86, .3)], .13, .04, 0, 0, True)
    pl("Body", "b", -.15, [(-.42, .3), (.42, .3), (.52, .5), (.52, 1.4), (.36, 1.68), (-.36, 1.68), (-.52, 1.4), (-.52, .5)], .05, .02); louvre("Dark", "b", -.202, (-.3, .95, .3, 1.35), 4, .035); bolts("b", -.2, [(-.36, .46), (.36, .46)], .035)
    for y0, y1, w in ((.06, .58, .4), (.62, 1.14, .4), (1.18, 1.52, .4)): pl("Rubber", "f", -.02, (-w, y0, w, y1), .16, .05, .06, .02)
    for s in both(): pl("Rubber", "f", -.02, [(.44, .1), (.68, .1), (.82, .34), (.82, 1.44), (.7, 1.52), (.44, 1.52)], .22, .06, 0, .02)
    pl("Rubber", "f", -.02, [(-.5, 1.58), (.5, 1.58), (.56, 1.66), (.46, 1.98), (-.46, 1.98), (-.56, 1.66)], .2, .05, 0, .02)
for s in both():
    xp("Metal", [(-.5, 1.55), (-.2, 1.55), (-.12, 2.3), (-.3, 2.3)], .98, 1.07, .015); box("Metal", (.94, 1.58, -.35), (.2, .08, .3), .015)
    with at(mv(1.03, 2.3, 0), face("t", 0)): prism("Rubber", cutc(rect(-.14, -.62, .14, .5), .05), .1, .03)

def crate(name, w, h, d, lids, paint):
    start(name, look=dict(Body=("Metal", paint), Accent=("SmoothPlastic", [158, 138, 100])))
    a, c = w / 2, d / 2
    box("Dark", (0, h / 2, 0), (w - .16, h - .14, d - .16), 0)
    split = h * .68
    for y0, y1 in ((.1, split - .02), (split + .02, h - .06)):
        for k, pp, q in (("f", c - .08, a), ("b", -c + .08, a), ("r", a - .08, c), ("l", -a + .08, c)):
            n = max(1, round(q * 2 / 1.35)); L = q - .1; u = 2 * L / n
            for i in range(n): pl("Body", k, pp, (-L + u * i + .025, y0, -L + u * (i + 1) - .025, y1), .05, .03, 0, .015)
    pl("Body", "t", h - .07, (-a + .12, -c + .12, a - .12, c - .12), .05, .03, .12)
    for s in both():                                      # corner guards, feet and stacking lugs
        for q in (1, -1):
            with at(mv(a - .11, 0, q * (c - .11))):
                with at(face("t", .06)): prism("Dark", rect(-.11, -.11, .11, .11), h - .1, .035)
                with at(face("t", h - .04)): prism("Metal", rect(-.1, -.1, .1, .1), .06, .03)
                with at(face("t", 0)): prism("Rubber", rect(-.13, -.13, .13, .13), .1, 0, .015)
    for i in range(lids):
        x = 0 if lids == 1 else -w * .3 + w * .6 * i
        latch("f", c - .03, (x, split - .02), .2, .34)
        box("Metal", (x, split, -c + .02), (.34, .1, .1), .02)
    for q in (90, -90):
        with at(ry(q)):
            pl("Dark", "f", a - .035, (-.42, split - .52, .42, split - .12), .03, .01, .06); grip("Metal", "f", a - .005, (-.28, split - .32), (.28, split - .32), .07, .035)
    pl("Dark", "f", c - .035, [(-a + .3, .22), (-a + .9, .22), (-a + 1.02, .34), (-a + 1.02, split - .2), (-a + .42, split - .2), (-a + .3, split - .32)] if lids > 1 else rect(-a + .22, .24, -a + .52, split - .16), .02, .008)
    if lids > 1:
        for i in range(2): pl("Accent", "f", c - .015, [(-a + .42 + i * .26, .42), (-a + .54 + i * .26, .42), (-a + .68 + i * .26, .9), (-a + .56 + i * .26, .9)], .012, 0)
        for x in (-.95, .95): pl("Dark", "t", h - .02, (x - .12, -c + .2, x + .12, c - .2), .035, .012)
crate("SupplyCrateLarge", 4, 2.1, 2.4, 2, [70, 74, 58])
crate("SupplyCrateSmall", 2, 1.2, 2.4, 1, [128, 114, 86])

start("WeaponLocker", wall=1, note="Closed double doors. Place its back on the wall.")
box("Dark", (0, 3.65, .8), (4.8, 7.1, 1.6), .04); box("Rubber", (0, .08, .8), (4.7, .16, 1.5), 0)
xp("Body", [(0, 7.12), (1.72, 7.12), (1.82, 7.2), (1.82, 7.28), (1.7, 7.36), (0, 7.36)], -2.48, 2.48, .03)
xp("Metal", [(0, .14), (1.78, .14), (1.84, .2), (1.84, .4), (0, .4)], -2.46, 2.46, .03)
for s in both():
    pl("Body", "r", 2.4, (.08, .46, 1.56, 3.6), .08, .03, .14); pl("Body", "r", 2.4, (.08, 3.7, 1.56, 7.06), .08, .03, .14)
    pl("Dark", "r", 2.48, (.4, 4.4, 1.24, 6.4), .02, .008, .12)
    pl("Body", "f", 1.6, [(.04, .46), (2.4, .46), (2.4, 7.06), (.04, 7.06)], .1, .035)
    pl("Dark", "f", 1.7, [(.42, 3.95), (1.9, 3.95), (2.1, 4.15), (2.1, 6.3), (1.8, 6.6), (.42, 6.6)], .025, .01)
    ring("Body", "f", 1.7, (.6, 5.5, 1.92, 6.42), (.68, 5.58, 1.84, 6.34), .05, .014); louvre("Dark", "f", 1.726, (.68, 5.58, 1.84, 6.34), 5, .04)
    pl("Body", "f", 1.725, (.6, 4.15, 1.92, 5.35), .04, .02, .1)
    pl("Body", "f", 1.7, (.42, .72, 2.1, 3.3), .05, .03, .16); corners("f", 1.75, (.42, .72, 2.1, 3.3), .16, r=.05)
    for y in (1.2, 3.7, 6.2): cyl("Metal", "t", (2.42, y - .22, 1.66), .07, .44, 8, .015, closed=True)
    for y in (1.0, 6.5): box("Metal", (.24, y, 1.73), (.4, .2, .1), .025)
    for i in range(3): pl("Accent", "f", 1.75, [(.7 + i * .3, 2.6), (.86 + i * .3, 2.6), (1.06 + i * .3, 3.02), (.9 + i * .3, 3.02)], .012, 0)
# lock: plate over the gap, wheel handle, keypad
pl("Dark", "f", 1.7, (-.36, 2.95, .36, 4.35), .08, .025, .1)
with at(mv(0, 3.3, 1.78)):
    prism("Metal", ngon(.24, 14), .06, .015)
    with at(rz(35)): prism("Accent", cutc(rect(-.07, -.32, .07, .32), .03), .14, .03)
with at(mv(0, 3.95, 1.78)):
    keys("Rubber", [(x * .13, -.1 + y * .13) for x in (-1, 0, 1) for y in (-1, 0, 1)], .11, .11, .03); prism("Glow", rect(-.18, .2, .18, .26), .012, 0)

start("ServerRack", look=dict(Body=("Metal", [68, 72, 76]), Glow=("Neon", [255, 60, 40])), note="Same 4 by 12 by 3 as a Rack part. Glow is the row lights: it replaces the RackLight strips.")
box("Dark", (0, 6, -.1), (3.8, 11.6, 2.8), 0)
for s in both():
    for z in (1.36, -1.36): box("Body", (1.86, 6.05, z), (.27, 11.6, .26), .04)
    pl("Body", "r", 1.9, (-1.2, .5, 1.2, 5.9), .08, .03, .14); pl("Body", "r", 1.9, (-1.2, 6.1, 1.2, 11.6), .08, .03, .14)
    louvre("Dark", "r", 1.981, (-.8, 8.6, .8, 10.8), 8, .05)
    for z in (-1.1, 1.1): cyl("Rubber", "t", (1.6, 0, z), .2, .22, 8, 0, .04)
box("Body", (0, .4, 0), (3.5, .4, 2.9), .03); box("Body", (0, 11.72, 0), (3.98, .5, 3.0), .06)
for i in range(6): pl("Dark", "f", 1.5, (-1.5 + i * .52, 11.62, -1.1 + i * .52, 11.86), .012, 0)
def unit(y, h, kind):
    F = 1.3
    if kind == "blade":
        for i in range(6):
            x = -1.68 + i * .565; pl("Dark" if i % 2 else "Body", "f", F, (x, y, x + .53, y + h), .1, .02)
            tube("Metal", [(x + .16, y + .14, F + .1), (x + .16, y + .14, F + .17), (x + .38, y + .14, F + .17), (x + .38, y + .14, F + .1)], .02, 4, .04, 1)
            pl("Glow", "f", F + .1, (x + .2, y + h - .2, x + .34, y + h - .14), .012, 0)
        louvre("Dark", "f", F + .1, (-1.6, y + .32, 1.6, y + h - .32), max(3, int(h / .14)), .025)
    elif kind == "vent":
        ring("Body", "f", F, (-1.7, y, 1.7, y + h), (-1.35, y + .14, .5, y + h - .14), .1, .02); louvre("Dark", "f", F, (-1.35, y + .14, .5, y + h - .14), 5, .06)
        for i in range(2): pl("Glow", "f", F + .1, (.75, y + .3 + i * .25, 1.05, y + .36 + i * .25), .012, 0)
        with at(mv(1.35, y + h / 2, F + .1)): knob((0, 0, 0), .11, .08)
        bolts("f", F + .1, [(-1.55, y + h / 2)], .05)
    else:
        pl("Dark", "f", F, (-1.7, y, 1.7, y + h), .08, .02)
        for i in range(5):
            x = -1.5 + i * .62; ring("Metal", "f", F + .08, (x, y + .12, x + .5, y + h - .12), (x + .05, y + .17, x + .45, y + h - .17), .02, 0)
            pl("Glow", "f", F + .08, (x + .1, y + h * .5 - .03, x + .22, y + h * .5 + .03), .012, 0)
y = .68
for h, k in ((1.15, "vent"), (2.1, "blade"), (.62, "patch"), (2.1, "blade"), (.62, "patch"), (1.15, "vent"), (2.1, "blade"), (.62, "patch")):
    unit(y, h, k); y += h + .05
grip("Metal", "f", 1.5, (-1.86, 5.4), (-1.86, 6.6), .12, .04)
for x in (-1.2, -.7, .7, 1.2): cyl("Rubber", "t", (x, 11.9, -.8), .13, .1, 8, 0)

start("WallLight", wall=1, place="any wall, about 7 to 9 up: the origin is at the middle of its own foot", look=dict(Glow=("Neon", [255, 214, 160])), note="Bulkhead light, 1 wide and 2.4 high.")
pl("Dark", "f", 0, (-.5, 0, .5, 2.4), .12, .04, .12)
ring("Body", "f", .12, (-.44, .16, .44, 2.24), (-.24, .42, .24, 1.98), .3, .05, .12, .02); pl("Glow", "f", .12, (-.24, .42, .24, 1.98), .16, .05)
for y in (.75, 1.2, 1.65): tube("Metal", [(-.33, y, .4), (-.33, y, .52), (.33, y, .52), (.33, y, .4)], .03, 6, .08, 1)
tube("Metal", [(0, .3, .4), (0, .3, .55), (0, 2.1, .55), (0, 2.1, .4)], .03, 6, .08, 1)
corners("f", .42, (-.44, .16, .44, 2.24), .12, r=.045)
cyl("Metal", "t", (0, 2.36, .16), .1, .14, 6, 0); tube("Rubber", [(0, 2.45, .16), (0, 2.75, .16), (0, 2.75, 0)], .05, 6, .12)

start("CableTray", views=["front"], place="run along Z, 6 long, origin at the bottom of the tray", note="Lay end to end every 6 studs. Hangers go up 1.2 from the tray.")
for s in both():
    xp("Metal", [(-3, 0), (3, 0), (3, .42), (-3, .42)], 1.02, 1.08, .012); xp("Metal", [(-3, .4), (3, .4), (3, .45), (-3, .45)], .9, 1.08, .01)
    for z in (-2.4, -1.2, 0, 1.2, 2.4): pl("Dark", "r", 1.08, (z - .4, .14, z + .4, .28), .01, 0)
    for z in (-1.5, 1.5): box("Dark", (1.14, .72, z), (.1, 1.44, .22), .02); bolts("r", 1.19, [(z, .2)], .05)
for i in range(8): box("Metal", (0, .05, -2.62 + i * .75), (2.06, .07, .22), .012)
for z in (-1.5, 1.5): box("Dark", (0, 1.37, z), (2.2, .1, .18), .02)
for x, r0, dz in ((-.68, .2, .03), (-.24, .17, -.03), (.12, .14, .02), (.72, .23, 0)):
    tube("Rubber", [(x, .09 + r0, -3), (x + dz, .09 + r0, -1.1), (x - dz, .09 + r0, 1.1), (x, .09 + r0, 3)], r0, 9, .4, 1)
tube("Accent", [(.42, .17, -3), (.4, .17, 0), (.42, .17, 3)], .08, 7, .4, 1)
for z in (-1.9, .75): xp("Dark", [(z - .06, .1), (z + .06, .1), (z + .06, .5), (z - .06, .5)], -.92, .34, .02)

start("WallPanel", wall=1, look=dict(Body=("Metal", [72, 77, 80])), note="10 wide and 14 high: stands side by side at 10 stud steps, joints line up.")
box("Dark", (0, 7, .12), (10, 14, .24), 0)
for s in both():
    pl("Body", "f", .24, [(.06, 2.0), (4.2, 2.0), (4.72, 2.52), (4.72, 7.6), (.06, 7.6)], .16, .05)
    pl("Body", "f", .24, [(.06, 7.75), (4.72, 7.75), (4.72, 11.9), (4.2, 12.4), (.06, 12.4)], .16, .05)
    bolts("f", .4, [(.35, 2.3), (4.0, 2.3), (4.42, 7.3), (.35, 7.3), (.35, 8.05), (4.42, 8.05), (4.0, 12.1), (.35, 12.1)], .08)
    xp("Metal", [(0, .0), (.5, .0), (.5, 14), (0, 14)], 4.8, 5.0, .03)
    pl("Dark", "f", .4, [(.8, 8.6), (3.4, 8.6), (3.9, 9.1), (3.9, 11.6), (.8, 11.6)], .02, .01)
    pl("Body", "f", .42, [(1.0, 8.8), (3.3, 8.8), (3.7, 9.2), (3.7, 11.4), (1.0, 11.4)], .05, .03)
    xp("Body", [(.24, .5), (.46, .5), (.58, .62), (.58, 1.5), (.46, 1.72), (.24, 1.72)], .06, 4.72, .04)
    louvre("Dark", "f", .582, (.7, .75, 4.1, 1.4), 5, .04)
    tube("Metal", [(.0, 13.35, .5), (4.8, 13.35, .5)], .15, 10); tube("Rubber", [(.0, 12.92, .42), (4.8, 12.92, .42)], .09, 8)
    box("Dark", (2.4, 13.16, .42), (.36, .9, .4), .04)
    for i in range(3): pl("Accent", "f", .4, [(2.7 + i * .5, 2.5), (2.95 + i * .5, 2.5), (3.3 + i * .5, 3.1), (3.05 + i * .5, 3.1)], .012, 0)
    pl("Metal", "f", .4, (.9, 5.2, 3.9, 5.5), .04, .015)
xp("Metal", [(.24, .0), (.6, .0), (.66, .08), (.66, .32), (.6, .4), (.24, .4)], -4.8, 4.8, .03)

start("CeilingLight", views=["under"], place="CFrame.new(x, RoomSize.Y - 0.9, z): 0.9 deep, its top against the ceiling", look=dict(Body=("Metal", [72, 77, 80]), Glow=("Neon", [215, 235, 255])),
      note="Frame for the 10 by 6 Panel; the origin is at its lowest point. Glow is the lens: keep the old Panel unseen as the light source, or put its SurfaceLight on Glow.")
for s in both():
    xp("Body", [(-3, .24), (-2.86, .04), (2.86, .04), (3, .24), (3, .8), (-3, .8)], 4.72, 5.0, .04)
    for q in (1, -1): bolts("d", .04, [(4.86, q * 2.3), (4.86, 0)] if q > 0 else [(4.86, q * 2.3)], .06)
    for z in (-1.6, 1.6): box("Metal", (3.6, .85, z), (.5, .1, .5), 0)
for z0, z1 in ((2.72, 3.0), (-3.0, -2.72)): xp("Body", [(z0, .1), (z1, .1), (z1, .8), (z0, .8)], -4.72, 4.72, .04)
box("Dark", (0, .7, 0), (9.44, .2, 5.44), 0)
for x in (-3.14, 0, 3.14):
    ring("Dark", "d", .6, (x - 1.5, -2.6, x + 1.5, 2.6), (x - 1.32, -2.42, x + 1.32, 2.42), .3, .03, .1); pl("Glow", "d", .6, (x - 1.32, -2.42, x + 1.32, 2.42), .16, 0)
    for z in (-1.4, 0, 1.4): box("Metal", (x, .3, z), (2.64, .1, .05), 0)
for x in (-1.57, 1.57): xp("Metal", [(-2.72, .12), (2.72, .12), (2.72, .5), (-2.72, .5)], x - .06, x + .06, .02)
cyl("Dark", "t", (4.0, .7, 0), .3, .2, 10, .02)
# ================================================================ build
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
LOOK = dict(Body=("Metal", [74, 78, 66]), Dark=("Metal", [38, 40, 43]), Metal=("Metal", [118, 120, 120]), Accent=("SmoothPlastic", [158, 138, 100]),
            Rubber=("SmoothPlastic", [22, 23, 24]), Glow=("Neon", [255, 170, 70]), Rotor=("SmoothPlastic", [120, 124, 130]), Blades=("Metal", [60, 62, 66]))
SHINE = dict(Body=(.3, .52), Dark=(.35, .5), Metal=(.85, .38), Accent=(.1, .55), Rubber=(0, .75), Glow=(0, .4), Rotor=(.1, .5), Blades=(.5, .45))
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
    look = {**LOOK, **PROPS[prop]["info"].get("look", {})}[name]; me, ro = SHINE[name]
    m = bpy.data.materials.new(prop + name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    c = [(v / 255) ** 2.2 for v in look[1]]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = me; b.inputs["Roughness"].default_value = ro
    if name == "Glow": b.inputs["Emission"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 3
    if name == "Rotor": b.inputs["Alpha"].default_value = .3
    return m, look
MOVING = ("Rotor", "Blades")
info, total = {}, 0
for prop in ORDER:
    if ONLY and prop not in ONLY: continue
    prims = PROPS[prop]["prims"]; layers = defaultdict(list); still = [q for q in prims if q.layer not in MOVING]
    for q in prims: layers[q.layer].append(q)
    meshes, cut = {}, 0
    for layer, L in layers.items():
        P, N, F = [], [], []
        for q in L:
            near = [o for o in still if o is not q and all(o.lo[k] <= q.hi[k] + .01 and o.hi[k] >= q.lo[k] - .01 for k in range(3))]
            keep = [f for f in q.f if not buried(q, f, near)]; cut += len(q.f) - len(keep)
            if "wall" in PROPS[prop]["info"]: keep = [f for f in keep if not all(q.p[i].z < .001 for i in f)]
            keep = [f for f in keep if not (prop != "Drone" and all(q.p[i].y < .001 for i in f))]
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
        if layer == "Rotor": meshes[name]["transparency"] = .6
        if bad: print("  FLIPPED", name, bad, [tuple(round(c, 2) for c in f.center) + (round(f.area, 4),) for f in me.polygons if f.area > 1e-6 and f.normal.dot(sum((to_bl(N[i]) for i in f.vertices), V())) < 0][:4])
    lo = [min(m["center"][k] - m["size"][k] / 2 for m in meshes.values()) for k in range(3)]; hi = [max(m["center"][k] + m["size"][k] / 2 for m in meshes.values()) for k in range(3)]
    t = sum(m["triangles"] for m in meshes.values()); total += t; ex = {k: v for k, v in PROPS[prop]["info"].items() if k not in ("look", "wall", "dummy")}
    info[prop] = dict(triangles=t, size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **ex, meshes=meshes)
    print(f"{prop:20s} {t:6d} tris  size {info[prop]['size']}  hidden faces cut {cut}  " + " ".join(f"{k.split('_')[1]}:{m['triangles']}" for k, m in meshes.items()))
    fg = fights(prims)
    if "prof" in ARGS and t > 100:
        src = open(__file__).read().split("\n"); by = defaultdict(int)
        for q in prims: by[q.line] += sum(len(f) - 2 for f in q.f)
        for ln, c in sorted(by.items(), key=lambda z: -z[1])[:34]: print(f"     {c:5d}  {src[ln - 1].strip()[:110]}")
    if fg: print("  COPLANAR", len(fg), fg[:8])
print("TOTAL", total)
if not ONLY:
    json.dump(dict(convention="Studs, Roblox axes: +X right, +Y up, the front faces -Z. Each prop's origin is on the floor under its middle; for wall props it is the middle of the back, at floor height. A mesh goes at propCFrame * CFrame.new(center). props.glb holds every mesh about its own prop's origin, so the props overlap there. Studio's importer turns a GLB half round about Y: turn each part back with [[-1,0,0],[0,1,0],[0,0,-1]] as tools/make_models.py does. 'place' says where the prop goes in terms of the current game code.",
                   totalTriangles=total, props=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "props.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
if "norender" in ARGS: sys.exit()

# ================================================================ pictures
quick = "quick" in ARGS
def plain(name, c, ro=.7, me=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = ro; b.inputs["Metallic"].default_value = me; return m
bpy.ops.mesh.primitive_plane_add(size=6000); floor = bpy.context.object; floor.data.materials.append(plain("Floor", (.2, .2, .2)))
SCR = plain("Screen", (.005, .012, .02), .12)
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.6, .62, .65, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .55
lamps = []
for i in range(3):
    l = bpy.data.lights.new("L", "AREA"); o = bpy.data.objects.new("L", l); scene.collection.objects.link(o); lamps.append(o)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam; cam.data.lens = 70
scene.render.engine = "CYCLES"; scene.cycles.samples = 24 if quick else 96; scene.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = True
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .55
R = scene.render; RX, RY = (900, 760) if quick else (1200, 1000); R.resolution_x, R.resolution_y = RX, RY
ANG = dict(front=(24, 14), back=(205, 22), flat=(0, 4), top=(12, 48), side=(80, 10), low=(-32, -4), close=(35, 25), under=(28, -38))
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
if "clean" in ARGS:
    for f in os.listdir(os.path.join(OUT, "renders")): os.remove(os.path.join(OUT, "renders", f))
for prop in info:
    mine = [o for o in scene.objects if o.type == "MESH" and o is not floor]
    for o in mine: o.hide_render = not o.name.startswith(prop + "_")
    ex = PROPS[prop]["info"]; tmp = []
    for c, s, a in ex.get("dummy", []):              # stand-ins for the game's own screens
        bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.name = "dummy"; tmp.append(o); o.data.materials.append(SCR)
        TB = M(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        o.matrix_world = TB @ mv(*c) @ a @ M.Diagonal(V((*s, 1))) 
    d = info[prop]; mid = V([-(d["low"][0] + d["high"][0]) / 2, (d["low"][1] + d["high"][1]) / 2, -(d["low"][2] + d["high"][2]) / 2]); rad = V(d["size"]).length / 2
    views = VIEWS or ex.get("views", ["front", "back"])
    for vn in views:
        az, el = map(D, ANG[vn]); dr = V((math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)))
        tgt = V(mid); dist = rad * 4.75 * (.42 if vn == "close" else 1); pos = tgt + dr * dist
        floor.hide_render = vn == "under"
        if pos.y < .15 and vn != "under": pos.y = .15
        cam.location = to_bl(pos); cam.rotation_euler = (to_bl(tgt) - to_bl(pos)).to_track_quat("-Z", "Y").to_euler()
        for o, (a, e, sz, pw) in zip(lamps, ((az - .8, .9, 1.6, 75), (az + 1.1, .5, 1.2, 28), (az + 2.8, .8, 1.2, 60))):
            q = tgt + V((math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e))) * rad * 3.2
            o.location = to_bl(q); o.rotation_euler = (to_bl(tgt) - to_bl(q)).to_track_quat("-Z", "Y").to_euler(); o.data.size = sz * rad; o.data.energy = pw * rad * rad * ex.get("lit", 1)
        R.filepath = os.path.join(OUT, "renders", f"{prop}_{vn}.png"); bpy.ops.render.render(write_still=True)
    for o in tmp: bpy.data.objects.remove(o)

if not ONLY and not VIEWS:                               # contact sheet, in the order of parts.json
    import numpy as np
    T, cols = [], 6
    for prop in info:
        vs = PROPS[prop]["info"].get("views", ["front"]); im = bpy.data.images.load(os.path.join(OUT, "renders", f"{prop}_{vs[0]}.png"))
        p = np.empty(RX * RY * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(RY, RX, 4); T.append((p[::2, ::2] + p[1::2, ::2] + p[::2, 1::2] + p[1::2, 1::2]) / 4)
    while len(T) % cols: T.append(np.full_like(T[0], .3)); T[-1][..., 3] = 1
    A = np.concatenate([np.concatenate(T[i:i + cols], 1) for i in range(0, len(T), cols)][::-1], 0)
    im = bpy.data.images.new("sheet", A.shape[1], A.shape[0]); im.pixels.foreach_set(A.ravel()); im.filepath_raw = os.path.join(OUT, "renders", "sheet.png"); im.file_format = "PNG"; im.save()
