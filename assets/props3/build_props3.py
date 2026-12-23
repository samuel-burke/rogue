"""Builds the third prop set (power plant, roof, silo missiles, yard, land): one mesh per material, plus preview renders.

Run: Blender -b -P build_props3.py -- [norender | quick]
Writes props3.glb and parts.json.
The shape tools are the same as in assets/props/build_props.py.

Options: [only=Drone,FuelCell] [views=front,back]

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
# ================================================================ power plant
PP = "src/server/PowerPlant.luau "
RUSTY, PALE = dict(Body=("Metal", [96, 92, 80])), ("Metal", [176, 178, 174])

start("Turbine", look=RUSTY, game=PP + "buildHall", replaces=["Turbine", "Band", "Saddle"], place="CFrame.new(314, 0, z)",
      note="Steam end on the viewer's left, generator on the right. The flange on top is at the middle (0, 7.9, 0), 1.2 bore: the Riser part drops straight into it.")
for s in (1, -1): xp("Dark", [(s * 2.5, 0), (s * 3.3, 0), (s * 3.3, .14), (s * 3.0, .18), (s * 3.0, .72), (s * 3.3, .76), (s * 3.3, .9), (s * 2.5, .9)], -8, 8, .02)
for x in (-7.6, -4.6, -.2, 2.2, 5.0, 7.6): box("Dark", (x, .45, 0), (.6, .7, 5.2), 0)
pl("Metal", "t", .82, (-7.9, -2.5, 7.9, 2.5), .06, 0)
with at(mv(0, 4.1, 0), AX):
    lathe("Body", [(.0, -7.0), (1.5, -6.95), (1.9, -6.6), (1.9, -4.9), (2.3, -4.5), (3.0, -3.7), (3.3, -3.0), (3.3, .2), (3.0, .75), (1.4, 1.1), (1.4, 1.2)], 24, .0)
    for x, r in ((-6.3, 1.9), (-5.2, 1.9), (-2.95, 3.3), (-.1, 3.3)): lathe("Dark", [(r - .02, x - .16), (r + .16, x - .13), (r + .16, x + .13), (r - .02, x + .16)], 24, 0)
    lathe("Dark", [(0, -7.7), (.75, -7.7), (.95, -7.5), (.95, -6.95)], 16, .04)
    lathe("Metal", [(.42, 1.1), (.42, 3.2)], 12, 0)
    for a in (1.75, 2.15): lathe("Metal", [(.42, a), (.95, a), (.95, a + .3), (.42, a + .3)], 14, 0)
    lathe("Dark", [(1.3, 3.05), (2.7, 3.15), (2.95, 3.4), (2.95, 3.75), (2.75, 3.75)], 24, 0); lathe("Body", [(2.75, 3.7), (2.75, 6.75)], 24, 0)
    lathe("Dark", [(2.75, 6.7), (2.95, 6.7), (2.95, 7.1), (2.6, 7.35), (1.0, 7.4), (1.0, 7.85), (.8, 8.0), (0, 8.0)], 24, 0)
for i in range(16):                                       # generator ribs
    a = 22.5 * i + 11.25
    if 150 < a < 210: continue
    with at(mv(0, 4.1, 0), rx(-a)): box("Body", (5.22, 2.8, 0), (2.8, .3, .1), 0)
for s in (1, -1):                                         # split flange of the casing with its bolts
    for x0, x1, z0, z1 in ((-3.35, .35, 3.1, 3.62), (-6.85, -4.7, 1.8, 2.25)):
        box("Dark", ((x0 + x1) / 2, 4.1, s * (z0 + z1) / 2), (x1 - x0, .44, z1 - z0), .03)
        n = round((x1 - x0) / .5)
        for i in range(n): x = x0 + (x1 - x0) * (i + .5) / n; cyl("Metal", "t", (x, 4.3, s * (z1 - .2)), .1, .16, 6, 0)
    for x, h, w in ((-6.0, 2.5, 1.3), (-2.95, 1.6, 2.2), (-.1, 1.6, 2.2), (3.9, 1.8, 1.9), (6.4, 1.8, 1.9)): solid("Dark", [(x + a, y, s * z) for a in (-.35, .35) for y, z in ((.86, w - .9), (.86, w + .75), (1.1, w + .75), (h + .4, w + .2), (h + .4, w - .9))], 0)
# coupling guard: mesh hood
for x in (1.35, 2.05, 2.8): tube("Accent", [(x, .9, 1.25), (x, 4.7, 1.25), (x, 5.35, .6), (x, 5.35, -.6), (x, 4.7, -1.25), (x, .9, -1.25)], .06, 5, .3, 1)
for y, z in ((1.8, 1.25), (2.6, 1.25), (3.4, 1.25), (4.2, 1.25), (5.1, .95), (5.35, .3), (5.35, -.3), (5.1, -.95), (4.2, -1.25), (3.4, -1.25), (2.6, -1.25), (1.8, -1.25)): bar("Accent", (1.35, y, z), (2.8, y, z), .035, 4)
# steam: the main inlet on top, two feed lines over the high pressure end, an extraction stub in front
lathe("Body", [(.78, 7.1), (.66, 7.4), (.66, 7.7)], 16, 0); lathe("Body", [(1.1, 6.6), (.95, 7.12), (.6, 7.12)], 16, 0)
with at(mv(0, 7.66, 0)): flange(.6, 1.05, .24, 8, 0, .08, 16)
for s in (1, -1):
    tube("Metal", [(-5.75, 5.7, s * .8), (-5.75, 6.9, s * .8), (-1.5, 6.9, s * .8), (-1.5, 6.5, s * .8)] if s < 0 else [(-5.75, 5.7, .8), (-5.75, 6.6, .8), (-2.2, 7.3, .8), (-2.2, 6.9, .8)], .26, 8, .5, 1)
with at(mv(-1.5, 2.6, 2.7), rx(90)): lathe("Body", [(.6, -.4), (.6, .55)], 14, 0)
with at(mv(-1.5, 2.6, 3.15), rx(90)): flange(.5, .9, .22, 6, 0, .08, 14)
cyl("Dark", "f", (-1.5, 2.6, 3.36), .52, .02, 14, 0)
# control box and lines
box("Dark", (5.2, 7.02, 0), (2.4, .4, 1.6), .05); box("Body", (5.2, 7.45, 0), (2.7, .6, 1.9), .06, .12); vent("t", 7.75, (4.3, -.6, 6.1, .6), 6, .06, .06)
box("Body", (.65, 2.2, 3.3), (1.3, 1.7, .5), .05, .1); box("Metal", (.65, 1.1, 3.25), (.2, .7, .2), 0); pl("Dark", "f", 3.55, (.12, 1.55, 1.18, 2.9), .03, .01, .08); pl("Glow", "f", 3.58, (.25, 2.65, 1.05, 2.74), .015, 0)
for x in (.35, .65, .95): cyl("Metal", "f", (x, 2.15, 3.58), .1, .06, 8, .01)
tube("Rubber", [(1.1, 1.5, 3.2), (1.1, 1.05, 3.2), (4.6, 1.05, 3.1), (4.6, 1.9, 2.4)], .09, 6, .25, 1)
for i in range(5): pl("Accent", "f", 3.02, [(-7.4 + i * .5, .28), (-7.15 + i * .5, .28), (-6.95 + i * .5, .62), (-7.2 + i * .5, .62)], .012, 0)

start("CoolingStack", look=dict(Body=("Concrete", [128, 126, 118]), Glow=("Neon", [255, 60, 45])), views=["front", "side"], game=PP + "buildHall", replaces=["Stack", "Beacon"], place="CFrame.new(348, 0, z)", note="Glow is the beacon in the middle of the mouth, at y 38.6: give it the PointLight. Ladder and platform on the front.")
def shell(y): return 3.35 + .0024 * (y - 27) ** 2 if y < 27 else 3.35 + .006 * (y - 27) ** 2
lathe("Dark", [(5.0, 0), (5.0, .6), (4.7, .8), (4.2, .8)], 28, .05); lathe("Dark", [(3.9, .6), (3.9, 3.1)], 20, 0)
for i in range(14):                                       # raking legs under the shell
    for s in (1, -1):
        a, c = D(360 / 14 * i), D(360 / 14 * (i + s * .5)); bar("Body", (4.7 * math.sin(a), .7, 4.7 * math.cos(a)), (4.5 * math.sin(c), 3.1, 4.5 * math.cos(c)), .2, 4)
ys = [2.9, 6, 10, 14.5, 19, 23.5, 28, 32.5, 37.4]
lathe("Body", [(4.3, 2.9)] + [(shell(y), y) for y in ys] + [(shell(37.4) - .35, 37.4), (shell(33) - .35, 33)], 28, .04)
lathe("Dark", [(3.4, 33.2), (0, 33.2)], 20, 0)
for y in (3.1, 9.5, 16, 22.5, 29, 36.7): r = shell(y); lathe("Metal", [(r - .06, y - .22), (r + .12, y - .2), (r + .12, y + .2), (r - .06, y + .22)], 28, 0)
box("Dark", (0, 37.45, 0), (7.6, .3, .4), .03); box("Dark", (0, 37.44, 0), (.4, .3, 7.6), .03)
lathe("Dark", [(.55, 37.6), (.55, 37.9), (.45, 38.0)], 12, .02); lathe("Glow", [(.5, 37.98), (.5, 38.9), (.34, 39.15), (0, 39.25)], 12, 0)
for s in both():                                          # ladder follows the shell
    for a, c in zip([1.0, 6, 12, 18, 24, 30], [6, 12, 18, 24, 30, 37.4]): bar("Metal", (.5, a, shell(max(a, 3)) + .45), (.5, c, shell(c) + .45), .07, 4)
    for y in (4, 12, 18, 24, 30, 36): bar("Metal", (.5, y, shell(y) - .1), (.5, y, shell(y) + .45), .05, 4)
for i in range(36):
    y = 1.6 + i; z = shell(max(y, 3)) + .45; bar("Metal", (-.5, y, z), (.5, y, z), .045, 3)
Z = shell(18)                                             # rest platform halfway
box("Dark", (1.9, 17.9, Z + .7), (2.4, .16, 1.8), .02)
for x in (.8, 3.0): bar("Metal", (x, 17.8, Z + 1.5), (x, 16.3, Z - .4), .07, 4); bar("Metal", (x, 17.9, Z + 1.55), (x, 19.6, Z + 1.55), .06, 4)
for y in (18.8, 19.6): tube("Metal", [(.8, y, Z + 1.55), (3.0, y, Z + 1.55), (3.0, y, Z - .7)], .06, 4, .05, 1)

start("GaugeStand", dummy=[((0, 6, 0), (6, 4, .5), ry(0))], look=dict(Body=("Metal", [72, 77, 80])), game=PP + "buildHeatGauge", replaces=["Post", "Lamp"], place="CFrame.new(322, 0, 0) * CFrame.Angles(0, pi/2, 0): the old base turned half round", note="Screen part stays where it is, 6 by 4 by 0.5 about (0, 6, 0). Glow is the strip lamp on the brow.")
pl("Dark", "t", 0, (-1.6, -1.1, 1.6, 1.1), .2, .04, .3); corners("t", .2, (-1.6, -1.1, 1.6, 1.1), .32, r=.11)
solid("Body", [(x, y, z) for x, y in ((-.95, .2), (.95, .2), (.62, 1.0), (-.62, 1.0)) for z in (-.65, .65)], .05); box("Body", (0, 2.3, -.05), (1.1, 3.2, .9), .06, .12)
pl("Dark", "f", .4, (-.35, 1.2, .35, 3.4), .03, .015, .08); tube("Rubber", [(.75, 4.0, -.3), (.75, 1.6, -.3), (.75, .3, -.3)], .09, 6)
ring("Body", "f", -.25, (-3.5, 3.45, 3.5, 8.5), (-3.01, 3.99, 3.01, 8.01), .75, .06, .35, 0, .05); bolts("f", .5, [(s * 3.26, y) for s in (1, -1) for y in (4.4, 6, 7.6)], .08)
box("Dark", (0, 5.975, -.6), (7.04, 5.09, .75), .06, .33); vent("b", -.975, (-1.8, 5.0, 1.8, 7.0), 6, .08, .06)
solid("Dark", [(x, y, z) for x in (-3.3, 3.3) for y, z in ((8.4, -.6), (8.4, .3), (8.62, .95), (8.75, .95), (8.75, -.6))], .03); box("Glow", (0, 8.52, .62), (5.8, .14, .3), .02)
for s in both(): box("Dark", (3.55, 6, .1), (.2, 2.2, .5), .03); grip("Metal", "r", 3.65, (.1, 5.4), (.1, 6.6), .2, .06)
for i, l in enumerate(("Accent", "Metal", "Metal")): cyl(l, "f", (-2.5 + i * .4, 3.7, .5), .12, .08, 10, .02)

start("ScreenFrame", dummy=[((0, 5.6, 0), (9, 6, .4), ry(0))], look=dict(Body=("Metal", [72, 77, 80]), Glow=("Neon", [255, 60, 40])), game="src/server/Room.luau buildServerRoom", replaces=[], place="CoreScreen.CFrame * CFrame.new(0, -5.6, 0), with this front on the screen's readable side", note="Screen part stays, 9 by 6 by 0.4 about (0, 5.6, 0).")
ring("Body", "f", -.25, (-4.95, 2.1, 4.95, 9.05), (-4.51, 2.59, 4.51, 8.61), .7, .06, .4, 0, .05); bolts("f", .45, [(s * 4.73, y) for s in (1, -1) for y in (3.0, 4.7, 6.5, 8.2)], .08)
box("Dark", (0, 5.575, -.6), (9.94, 6.99, .72), .06, .38); vent("b", -.96, (-2.3, 6.0, -.2, 7.8), 6, .08, .06); vent("b", -.96, (.2, 6.0, 2.3, 7.8), 6, .08, .06)
for s in both():
    solid("Body", [(x, y, z) for x in (2.6, 3.3) for y, z in ((.3, -1.15), (.3, .35), (.7, .45), (2.6, -.1), (7.4, -.9), (7.4, -1.3), (2.6, -1.3))], .05)
    solid("Dark", [(x, y, z) for x in (2.35, 3.55) for y, z in ((0, -1.9), (0, 1.5), (.18, 1.5), (.38, 1.1), (.38, -1.5), (.18, -1.9))], .04); bolts("t", .37, [(2.55, -1.2), (3.35, -1.2), (2.55, .8), (3.35, .8)], .08)
    pl("Dark", "f", .45, (2.7, 2.2, 4.4, 2.48), .02, 0, .05); pl("Glow", "f", .47, (3.0, 2.31, 4.1, 2.37), .012, 0)
box("Dark", (0, 1.2, -.45), (5.4, .5, .5), .05); box("Body", (0, 1.25, -.35), (1.8, 1.1, .8), .05, .1); vent("f", .05, (-.6, .95, .6, 1.55), 4, .06, .05)
for x in (-.5, 0, .5): tube("Rubber", [(x, 1.6, -.6), (x, 2.4, -.75), (x, 2.8, -.75)], .1, 6, .2, 1); tube("Rubber", [(x, .8, -.6), (x, .1, -.7), (x * 1.6, .1, -2.0)], .1, 6, .3, 2)

# ================================================================ silo
start("Missile", look=dict(Body=("Metal", [186, 188, 184]), Nose=("Metal", [112, 28, 24])), game="src/server/SystemsDecor.luau buildSilos", replaces=["Missile", "MissileTip"], place="station base * CFrame.new(side * x, 0, -5) for x in 7.2, 11", note="Body 1.5 across, fins 2.1, cradle 2.2 square. Nose is its own layer.")
pl("Dark", "t", 0, (-1.1, -1.1, 1.1, 1.1), .24, .04, .3); corners("t", .24, (-1.1, -1.1, 1.1, 1.1), .22, r=.08)
lathe("Dark", [(.8, .2), (.62, .62), (.4, .62)], 18, .02); lathe("Metal", [(.36, .45), (.5, .95), (.5, 1.1)], 16, 0)
lathe("Body", [(.45, 1.05), (.7, 1.05), (.75, 1.2), (.75, 5.0), (.75, 6.55), (.6, 7.0), (.6, 7.45)], 20, .02)
lathe("Nose", [(.6, 7.42), (.58, 7.75), (.47, 8.25), (.27, 8.72), (.1, 8.94), (0, 9.0)], 20, 0)
for y in (1.45, 3.9, 6.4): lathe("Dark", [(.745, y - .05), (.77, y - .04), (.77, y + .04), (.745, y + .05)], 20, 0)
lathe("Metal", [(.6, 7.36), (.63, 7.38), (.63, 7.46), (.6, 7.48)], 20, 0)
for i in range(4):
    with at(ry(90 * i + 45)):
        solid("Body", [(a, y, z) for a in (-.035, .035) for y, z in ((1.15, .7), (1.15, 1.05), (1.6, 1.05), (2.5, .7))], .01); solid("Body", [(a, y, z) for a in (-.025, .025) for y, z in ((5.5, .72), (5.5, .95), (5.7, .95), (6.1, .72))], 0)
    with at(ry(90 * i)):
        pl("Dark", "f", .74, (-.16, 4.4, .16, 4.9), .02, 0) if i % 2 == 0 else None
        solid("Dark", [(a, y, z) for a in (-.12, .12) for y, z in ((.22, .75), (.22, 1.05), (3.0, 1.05), (3.0, .9))], .03); box("Rubber", (0, 2.7, .85), (.34, .4, .2), .02); bar("Dark", (0, .7, 1.0), (0, .7, .55), .06, 4)
for y in (1.9, 2.85): tube("Metal", [(.98 * math.sin(D(a)), y, .98 * math.cos(D(a))) for a in range(0, 361, 30)], .045, 4, 0, 1)
tube("Rubber", [(.8, .3, .8), (.75, 1.0, .75), (.5, 1.35, .5)], .06, 5, .2, 1)

# ================================================================ roof
start("UplinkCabinet", dummy=[((0, 5, 0), (6, 5, .4), ry(0))], look=dict(Body=("Metal", [104, 108, 104]), LampA=("Neon", [110, 205, 150]), LampB=("Neon", [110, 205, 150]), LampC=("Neon", [232, 160, 60]), Glow=("Neon", [255, 190, 120])), game="src/server/RoofDecor.luau dressUplink", replaces=["UplinkPlinth", "UplinkCabinet", "UplinkHood", "UplinkLamp", "PanelPost"],
      place="CFrame.new(panel.X, top, panel.Z) * CFrame.Angles(0, pi, 0): the screen reads from +Z", note="PanelScreen stays, 6 by 5 by 0.4 about (0, 5, 0). Glow is the strip under the hood: the hood's light goes there.")
box("Dark", (0, .12, -.25), (7.2, .24, 2.1), .04); solid("Body", [(x, y, z) for x in (-3.5, 3.5) for y, z in ((.24, -1.2), (.24, .5), (1.9, .62), (2.2, .4), (2.2, -1.2))], .06)
ring("Body", "f", -.2, (-3.45, 2.1, 3.45, 7.75), (-3.01, 2.49, 3.01, 7.51), .6, .05, .2, 0, .04); box("Dark", (0, 4.925, -.65), (6.94, 5.69, 1.0), .05, .18); bolts("f", .4, [(s * 3.23, y) for s in (1, -1) for y in (3.0, 5.0, 7.0)], .07)
solid("Dark", [(x, y, z) for x in (-3.6, 3.6) for y, z in ((7.68, -1.2), (7.68, .9), (7.78, 1.0), (7.86, 1.0), (8.0, -1.2))], .03); box("Glow", (0, 7.65, .7), (5.0, .1, .16), .015)
for i, n in enumerate("ABC"):
    x = (i - 1) * 1.8
    with at(mv(x, 1.45, .588), rx(-4.1)):
        prism("Dark", rect(-.42, -.36, .42, .36), .05, .02)
        with group("Lamp" + n): cyl("", "f", (0, 0, .05), .22, .1, 12, .03)
        ring("Metal", "f", .05, (-.31, -.29, .31, .29), (-.24, -.24, .24, .24), .05, .01, .05, 0)
for s in both():
    louvre("Dark", "r", 3.401, (-1.0, 3.2, -.3, 6.8), 9, .05); tube("Metal", [(3.2, .5, .75), (3.2, .5, 1.05), (3.2, 2.0, 1.05), (3.2, 2.0, .55)], .06, 6, .12, 1)
vent("b", -1.15, (-2.4, 4.0, 2.4, 6.6), 7, .08, .06); bar("Metal", (2.9, 7.9, -.8), (2.9, 8.0, -.8), .1, 6, True)
tube("Rubber", [(-2.6, 1.0, -1.1), (-2.6, 1.0, -1.5), (-2.6, .1, -1.6), (-2.6, .1, -2.4)], .12, 6, .2, 1); tube("Rubber", [(-2.2, 1.0, -1.1), (-2.2, 1.0, -1.5), (-2.2, .1, -1.6), (-2.2, .1, -2.4)], .12, 6, .2, 1)

start("RoofVent", look=dict(Body=("Metal", [128, 130, 124])), game="src/server/RoofDecor.luau Vent", replaces=["Vent", "VentGrille"], place="CFrame.new(spot.X, top, spot.Y) * CFrame.Angles(0, pi, 0)", moving=dict(Fan=dict(pivot=(-.95, 1.65, 1.75), axis=(0, 0, 1), motion="spins about Z behind the grille")))
for s in (1, -1): box("Dark", (0, .13, s * 1.5), (5, .26, .4), .03)
box("Dark", (0, 1.6, -.15), (4.7, 2.7, 3.3), .05); FX, FY = -.95, 1.65
for s in both(): pl("Body", "r", 2.35, (-1.75, .35, 1.5, 2.85), .12, .04, .12); louvre("Dark", "r", 2.471, (-1.3, .8, 1.0, 2.3), 6, .05)
pl("Body", "b", -1.8, (-2.4, .35, 2.4, 2.85), .12, .04, .12); pl("Body", "f", 1.5, (.55, .35, 2.45, 2.85), .4, .05, .12); corners("f", 1.9, (.55, .35, 2.45, 2.85), .17, r=.06); vent("f", 1.9, (.85, 1.5, 2.15, 2.5), 5, .06, .06); latch("f", 1.9, (1.5, .9), .3, .3)
ring("Body", "f", 1.5, (-2.45, .35, .5, 2.85), (-2.15, .5, .25, 2.75), .4, .05, .12, 0)
with at(mv(FX, FY, 1.5), rx(90)): lathe("Metal", [(1.1, .1), (1.1, .5), (1.2, .5), (1.24, .42), (1.24, .1)], 24, .015)
with group("Fan"), at(mv(FX, FY, 1.75)):
    cyl("Dark", "f", (0, 0, -.12), .26, .26, 12, .04)
    for i in range(6):
        with at(rz(60 * i), mv(0, .62, 0), ry(32)): box("Metal", (0, 0, 0), (.5, .82, .04), 0)
for r in (.4, .75): tube("Dark", [(FX + r * math.cos(D(a)), FY + r * math.sin(D(a)), 1.98) for a in range(0, 361, 30)], .025, 4, 0, 1)
for a in (0, 45, 90, 135): c, s = 1.15 * math.cos(D(a)), 1.15 * math.sin(D(a)); bar("Dark", (FX - c, FY - s, 1.99), (FX + c, FY + s, 1.99), .03, 4)
box("Body", (0, 2.94, -.15), (5.0, .12, 3.9), .03); bolts("t", 3.0, [(s * 2.3, z) for s in (1, -1) for z in (-1.8, 1.5)], .07)
tube("Metal", [(1.9, .6, -1.8), (1.9, .6, -2.05), (1.9, .05, -2.05)], .1, 6, .1, 1)

# ================================================================ yard and land
OUTS = "src/server/Outside.luau "
OLIVE = ("Metal", [82, 88, 66])
start("ArmyTruck", look=dict(Body=OLIVE, Tail=("Neon", [150, 30, 24]), Glow=("Neon", [255, 236, 200])), views=["front", "back", "side"], game=OUTS + "truck", replaces=["TruckFrame", "TruckCab", "TruckGlass", "TruckLoad", "TruckWheels"], place="CFrame.new(x, 0, z), turned pi when nose is 1", note="18.0 long, six wheels. Glow is the headlamps, Tail the rear lamps: make either plain to park it dark. Canvas can take the truck's colour.")
for s in both():
    box("Dark", (1.25, 2.2, -.6), (.4, .75, 16.2), .03)
def wheel(x, z, s):
    with at(mv(x, 1.5, z), AX if s > 0 else rz(90)):
        lathe("Rubber", [(.85, -.5), (1.3, -.55), (1.5, -.38), (1.5, .38), (1.3, .55), (.85, .5)], 20, 0)
        lathe("Body", [(.88, .48), (.8, .5), (.72, .28), (.4, .22), (.34, .5), (.0, .54)], 14, 0); lathe("Dark", [(.0, -.4), (.88, -.4)][::-1], 12, 0)
        for i in range(12):
            with at(ry(30 * i)): box("Rubber", (0, 0, 1.49), (.3, .98, .1), 0)
        for i in range(6):
            with at(ry(60 * i)): cyl("Metal", "t", (0, .24, .56), .06, .08, 5, 0)
for z in (5.7, -3.5, -6.9):
    for s in (1, -1): wheel(s * 3.2, z, s)
    bar("Dark", (-2.8, 1.5, z), (2.8, 1.5, z), .28, 8); cyl("Dark", "f", (0, 1.5, z - .45), .6, .9, 10, .1)
# cab
CAB = [(3.3, 2.5), (8.7, 2.5), (8.85, 4.75), (8.35, 7.0), (8.0, 7.3), (3.6, 7.3), (3.3, 7.0)]
def cab_at(y): return 8.85 - (y - 4.75) * .5 / 2.25
xp("Body", CAB, -3.5, 3.5, .1)
for s in both():
    pl("Body", "r", 3.5, [(4.5, 4.0), (5.2, 3.35), (6.2, 3.35), (8.2, 4.0), (8.35, 4.7), (7.95, 6.95), (4.5, 6.95)], .08, .03)
    pl("Rubber", "r", 3.58, [(4.75, 5.05), (8.05, 5.05), (7.72, 6.75), (4.75, 6.75)], .02, 0); pl("Glass", "r", 3.6, [(4.88, 5.18), (7.9, 5.18), (7.6, 6.62), (4.88, 6.62)], .015, 0)
    box("Metal", (3.62, 4.6, 4.95), (.08, .1, .4), .01)
    # wing over the front wheel, step
    xp("Dark", [(3.6, 2.5), (3.8, 2.9), (4.55, 3.35), (6.85, 3.35), (7.6, 2.9), (7.8, 2.2), (7.6, 2.2), (7.35, 2.75), (6.75, 3.15), (4.65, 3.15), (3.95, 2.75), (3.8, 2.5)], 2.55, 3.8, .02)
    box("Dark", (3.45, 1.75, 8.15), (.6, .12, .8), .02); bar("Dark", (3.45, 1.7, 8.1), (3.4, 2.6, 8.1), .05, 4)
    tube("Dark", [(3.5, 6.5, 8.15), (3.95, 6.6, 8.6), (3.95, 5.4, 8.65), (3.5, 5.2, 8.5)], .04, 5, .1, 1); box("Dark", (3.62, 6.0, 8.72), (.36, 1.0, .12), .03)
    # headlamps in the bumper line
    box("Dark", (2.75, 3.35, 8.8), (1.1, .8, .24), .04, .08); cyl("Metal", "f", (2.75, 3.35, 8.92), .32, .06, 14, .02); cyl("Glow", "f", (2.75, 3.35, 8.98), .26, .02, 12, 0); box("Accent", (3.2, 2.85, 8.86), (.3, .16, .1), .02)
with at(mv(0, 4.75, 8.85), rx(-math.degrees(math.atan(.5 / 2.25)))):   # windscreen lies on the raked front
    prism("Rubber", cutc(rect(-3.2, .2, 3.2, 2.05), .15), .03, 0)
    for a, c in ((-3.05, -.08), (.08, 3.05)): prism("Glass", cutc(rect(a, .32, c, 1.93), .1), .045, 0)
    for x in (-1.6, 1.6): bar("Dark", (x, .15, .08), (x + .9, 1.1, .08), .03, 3)
pl("Dark", "f", 8.74, (-1.9, 2.95, 1.9, 4.35), .1, .02, .12)
for i in range(6): box("Body", (0, 3.1 + i * .22, 8.86), (3.5, .1, .08), 0)
box("Dark", (0, 2.1, 8.72), (7.2, .75, .5), .06, .12); bolts("f", 8.97, [(-3.2, 2.1), (3.2, 2.1)], .1)
for x in (-1.5, 1.5): box("Metal", (x, 1.75, 8.93), (.22, .5, .12), .03)
with at(mv(1.6, 7.3, 5.6)): lathe("Dark", [(1.0, 0), (1.0, .14), (.85, .24), (0, .3)], 14, .02)
for x in (-2.2, -.7): box("Dark", (x, 7.36, 7.3), (.5, .16, .24), .03)
# between cab and bed: tank, exhaust, spare
bar("Dark", (-2.6, 2.6, 2.95), (-2.6, 7.55, 2.95), .2, 8, True)
for s in both(): box("Body", (2.75, 2.0, .6), (1.3, 1.3, 2.6), .12, .15); [box("Metal", (2.75, 2.0, z), (1.36, 1.36, .12), 0) for z in (-.2, 1.4)]
# bed
box("Dark", (0, 2.85, -3.0), (7.0, .5, 11.9), .03); box("Body", (0, 3.2, -3.0), (7.4, .24, 12.0), .03)
for s in both():
    pl("Body", "r", 3.55, (-8.95, 3.3, 2.95, 4.55), .15, .03, 0)
    for i in range(5): z = -8.7 + i * 2.85; box("Dark", (3.72, 3.9, z), (.12, 1.3, .16), 0)
    for y in (3.62, 3.92, 4.22): pl("Dark", "r", 3.7, (-8.5, y - .03, 2.5, y + .03), .02, 0)
    box("Dark", (3.2, 2.3, -8.75), (.9, .5, .2), .03); box("Tail", (3.0, 2.3, -8.87), (.26, .26, .06), .01); box("Accent", (3.4, 2.3, -8.87), (.26, .26, .06), .01)
    box("Rubber", (3.2, 1.55, -8.65), (1.1, 1.3, .06), 0)
pl("Body", "b", -8.85, (-3.6, 3.3, 3.6, 4.55), .15, .03, 0); [box("Dark", (x, 3.9, -9.0), (.16, 1.2, .1), 0) for x in (-2.4, 0, 2.4)]
pl("Body", "f", 2.85, (-3.6, 3.3, 3.6, 4.9), .12, .03, 0); box("Dark", (0, 2.0, -8.8), (4.6, .35, .35), .04); box("Metal", (0, 2.0, -9.0 + .06), (.4, .4, .3), .04)
# canvas over five hoops: taut on the hoops, slack between
def arch(z, k):
    L = [(3.58, 4.45), (3.58 - .1 * k, 5.4), (3.55 - .08 * k, 6.5), (3.3 - .06 * k, 7.2 - .06 * k), (2.6, 7.55 - .1 * k), (1.2, 7.68 - .14 * k), (0, 7.7 - .15 * k)]
    L = L + [(-x, y) for x, y in L[-2::-1]]; return [(x, y, z) for x, y in L]
zs = [2.9 - i * .985 for i in range(13)]
loft("Canvas", [arch(z, [0, .8, 1][min(i % 3, 3 - i % 3)] if i % 3 else 0) for i, z in enumerate(zs)][::-1])
for z, q in ((2.9, 1), (-8.92, -1)):
    a = arch(z, 0); c = [(x, y) for x, y, _ in a]; emit("Canvas", [(x, y, z) for x, y in c], [(0, 0, q)] * len(c), [list(range(len(c)))])
for x in (-1.2, 1.2): box("Canvas", (x, 5.9, -8.95), (.14, 2.9, .06), 0)
for x in (-2.4, 0, 2.4): box("Dark", (x, 4.75, -8.96), (.1, .5, .06), 0)
for i in range(9):
    for s in (1, -1): z = 2.4 - i * 1.35; bar("Accent", (s * 3.6, 4.75, z), (s * 3.74, 4.3, z), .025, 3)

start("Container", look=dict(Body=("Metal", [112, 62, 44])), views=["front", "back"], game=OUTS + "buildYard", replaces=["Container", "ContainerDoors"], place="CFrame.new(x, 0, z), turned so -Z faces the old ContainerDoors", note="Body takes the old box's colour (rust, olive or steel).")
X, H, ZL = 4.5, 9.0, 11.0
for s in both():
    pts = corr(-10.6, 10.6, 1.06, .16); sheet("Body", [(X - .06 + d, .6, z) for z, d in pts][::-1], (0, 7.9, 0))
    for y, h in ((.35, .7), (8.75, .5)): box("Body", (X - .16, y, 0), (.32, h, 21.4), .03)
    for z in (-10.75, 10.75): box("Body", (X - .25, 4.5, z), (.5, 8.6, .5), .04)
    for y in (.22, 8.78):
        for z in (-10.74, 10.74): box("Dark", (X - .28, y, z), (.58, .44, .54), .03); pl("Rubber", "r", X + .01, (z - .12, y - .1, z + .12, y + .1), .01, 0)
    pl("Dark", "r", X - .02, (-3.4, .12, -1.8, .55), .03, 0); pl("Dark", "r", X - .02, (1.8, .12, 3.4, .55), .03, 0)
    for z in (-9.6, 9.6): pl("Dark", "r", X - .07, (z - .3, 7.3, z + .3, 7.9), .05, .015)
sheet("Body", [(-4.3, 8.86 + d * .6, z) for z, d in corr(-10.6, 10.6, 1.33, .14)], (8.6, 0, 0))
for z in (-10.8, 10.8): box("Body", (0, 8.72, z), (8.2, .5, .36), .03); box("Body", (0, .3, z), (8.2, .6, .36), .03)
sheet("Body", [(-x, .55, -10.9 - d) for x, d in corr(-4.05, 4.05, 1.01, .16)], (0, 8.0, 0))
for s in both():                                          # doors
    pl("Body", "f", 10.7, (.04, .6, 4.05, 8.48), .12, .03)
    for y0, y1 in ((.85, 2.5), (2.75, 4.4), (4.65, 6.3), (6.55, 8.25)): pl("Body", "f", 10.82, (.3, y0, 3.8, y1), .06, .05, .06)
    for x in (.75, 2.75):
        bar("Metal", (x, .45, 10.98), (x, 8.65, 10.98), .07, 6)
        for y in (.7, 2.6, 4.5, 6.4, 8.35): box("Dark", (x, y, 10.93), (.3, .2, .16), 0)
        box("Metal", (x + .42, 3.55, 11.02), (.95, .13, .06), 0); box("Dark", (x + .85, 3.55, 10.97), (.18, .4, .14), .02)
    for y in (1.5, 3.4, 5.6, 7.6): box("Dark", (4.08, y, 10.9), (.3, .5, .16), 0)
box("Rubber", (0, 4.5, 10.8), (.1, 7.9, .1), 0)

start("Bollard", look=dict(Body=("Metal", [72, 77, 80]), Glow=("Neon", [255, 170, 70])))
lathe("Dark", [(.4, 0), (.4, .16), (.34, .22)], 16, .02); lathe("Body", [(.32, .2), (.32, 2.32)], 16, 0); lathe("Glow", [(.28, 2.32), (.28, 2.56)], 16, 0)
lathe("Dark", [(.33, 2.28), (.33, 2.33), (.2, 2.33)], 16, 0); lathe("Dark", [(.2, 2.55), (.34, 2.55), (.34, 2.8), (.26, 2.96), (0, 3.0)], 16, .02)
for i in range(4):
    with at(ry(90 * i + 45)): box("Dark", (0, 2.44, .29), (.05, .26, .05), 0); bolts("t", .2, [(0, .36)], .035, h=.04)
for y in (.9, 1.15): lathe("Accent", [(.322, y), (.33, y + .01), (.33, y + .13), (.322, y + .14)], 16, 0)

start("TrafficCone", look=dict(Body=("SmoothPlastic", [196, 84, 34]), Accent=("SmoothPlastic", [214, 212, 204])), game=OUTS + "Cone", replaces=["Cone"], place="CFrame.new(spot.X, spot.Y - 1.1, spot.Z)")
pl("Rubber", "t", 0, (-.6, -.6, .6, .6), .12, .03, .16)
r = lambda y: .46 - (y - .12) * .175
lathe("Body", [(.5, .12), (.46, .18), (r(2.12), 2.12), (.06, 2.2), (.05, 2.0)], 18, .015)
for a, c in ((.85, 1.15), (1.4, 1.65)): lathe("Accent", [(r(a), a), (r(a) + .012, a + .01), (r(c) + .012, c - .01), (r(c), c)], 18, 0)

start("Pylon", look=dict(Metal=("Metal", [112, 116, 116]), Ceramic=("SmoothPlastic", [98, 60, 42]), Glow=("Neon", [255, 60, 45])), views=["front"], game="src/server/World.luau buildPylons", replaces=["PylonLeg", "PylonArm", "PylonBrace", "PylonLamp"], place="CFrame.new(x, 12, -94) * CFrame.Angles(0, pi/2, 0): arms along Z, top at 46",
      note="Feet 8 square; the arms reach 7 each side because the game's wires hang there.", wires=[[-7, 31.5, 0], [7, 31.5, 0]])
def hw(y): return 4 - y * 2.9 / 26 if y < 26 else 1.1 - (y - 26) * .35 / 8
LV = [0, 7, 12.5, 17, 20.5, 23.4, 26, 28.4, 30.6, 33.6]
for a in (1, -1):
    for c in (1, -1):
        for y0, y1 in ((0, 26), (26, 33.8)): bar("Metal", (a * hw(y0), y0, c * hw(y0)), (a * hw(y1), y1, c * hw(y1)), .17 if y0 == 0 else .13, 4)
        box("Concrete", (a * 4, .1, c * 4), (1.1, .5, 1.1), 0)
for k, (y0, y1) in enumerate(zip(LV, LV[1:])):
    for i in range(4):
        with at(ry(90 * i)):
            a, c = hw(y0), hw(y1); w = .07
            bar("Metal", (-a, y0, a), (c, y1, c), w, 3); bar("Metal", (a, y0, a), (-c, y1, c), w, 3); bar("Metal", (-c, y1, c), (c, y1, c), w, 3)
for s in both():
    for z in (1, -1):
        bar("Metal", (.8, 32.6, z * .8), (7.2, 32.7, 0), .1, 4); bar("Metal", (.78, 33.7, z * .78), (7.2, 32.75, 0), .08, 4)
        for t0, t1 in ((.0, .3), (.3, .58), (.58, .8)):
            p = lambda t, up: (.8 + 6.4 * t, (33.7 - .95 * t) if up else 32.6 + .1 * t, z * .8 * (1 - t)); bar("Metal", p(t0, True), p(t1, False), .05, 3); bar("Metal", p(t1, False), p(t1, True), .05, 3)
    with at(mv(7, 0, 0)): lathe("Ceramic", [(.06, 31.5), (.3, 31.6), (.08, 31.8), (.3, 31.9), (.08, 32.1), (.3, 32.2), (.06, 32.5)], 8, 0)
lathe("Glow", [(.22, 33.7), (.22, 34.2), (0, 34.35)], 8, 0); box("Dark", (0, 33.68, 0), (1.7, .1, 1.7), 0)
# ================================================================ build
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
LOOK = dict(Body=("Metal", [74, 78, 66]), Dark=("Metal", [38, 40, 43]), Metal=("Metal", [118, 120, 120]), Accent=("SmoothPlastic", [158, 138, 100]),
            Rubber=("SmoothPlastic", [22, 23, 24]), Glow=("Neon", [255, 170, 70]), Concrete=("Concrete", [126, 123, 114]), Canvas=("Fabric", [92, 90, 66]), Glass=("Glass", [44, 58, 64]), Water=("Glass", [28, 120, 124]))
SHINE = dict(Body=(.3, .52), Dark=(.35, .5), Metal=(.85, .38), Accent=(.1, .55), Rubber=(0, .75), Glow=(0, .4), Concrete=(0, .9), Canvas=(0, .95), Glass=(.3, .1), Water=(0, .1))
CLEAR = dict(Water=.15)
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
        if layer in CLEAR: meshes[name]["transparency"] = CLEAR[layer]
        if bad: print("  FLIPPED", name, bad, [tuple(round(c, 2) for c in f.center) + (round(f.area, 4),) for f in me.polygons if f.area > 1e-6 and f.normal.dot(sum((to_bl(N[i]) for i in f.vertices), V())) < 0][:4])
    lo = [min(m["center"][k] - m["size"][k] / 2 for m in meshes.values()) for k in range(3)]; hi = [max(m["center"][k] + m["size"][k] / 2 for m in meshes.values()) for k in range(3)]
    t = sum(m["triangles"] for m in meshes.values()); total += t; ex = {k: v for k, v in PROPS[prop]["info"].items() if k not in ("look", "wall", "dummy", "float", "views", "moving")}
    turn = lambda p: [round(-p[0], 4) + 0, round(p[1], 4), round(-p[2], 4) + 0]
    if "moving" in PROPS[prop]["info"]: ex["moving"] = {g: dict(meshes=[k for k in meshes if k.split("_")[1].startswith(g)] or list(meshes), pivot=turn(d["pivot"]), axis=turn(d["axis"]), motion=d["motion"]) for g, d in PROPS[prop]["info"]["moving"].items()}
    info[prop] = dict(file="props3.glb", triangles=t, size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **ex, meshes=meshes)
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
    json.dump(dict(convention="Same as assets/props/parts.json. Studs, Roblox axes: +X right, +Y up, the front faces -Z. Origin on the floor under the middle, or for wall props the middle of the back at the prop's own foot, unless 'note' says otherwise. A mesh goes at propCFrame * CFrame.new(center). Each GLB holds every mesh about its own prop's origin, so the props overlap there. Studio's importer turns a GLB half round about Y: turn each part back with [[-1,0,0],[0,1,0],[0,0,-1]]. 'place' says where a prop goes in terms of the current game code. 'moving' lists the pieces that move: turn or slide those meshes about 'pivot' along 'axis', both from the prop's origin.",
                   totalTriangles=sum(v["triangles"] for v in allp.values()), props=allp), open(path, "w"), indent=1)
    for key, fn in (("all", "props3.glb"),):
        if key not in SETS: continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in scene.objects:
            if o.type == "MESH" and PROPS[o.name.split("_")[0]]["set"] == key: o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, fn), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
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
scene.render.engine = "CYCLES"; scene.cycles.samples = 24 if quick else 64; scene.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = True
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .55
R = scene.render; RX, RY = (1050, 900) if quick else (1050, 900); R.resolution_x, R.resolution_y = RX, RY
ANG = dict(front=(24, 14), back=(205, 22), flat=(0, 4), top=(12, 48), side=(80, 10), low=(-32, -4), close=(35, 25), under=(28, -38))
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
if "clean" in ARGS:
    for f in os.listdir(os.path.join(OUT, "renders")):
        if f.split("_")[0] in info: os.remove(os.path.join(OUT, "renders", f))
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
        floor.hide_render = vn == "under" or "float" in ex
        if pos.y < .15 and vn != "under" and "float" not in ex: pos.y = .15
        cam.location = to_bl(pos); cam.rotation_euler = (to_bl(tgt) - to_bl(pos)).to_track_quat("-Z", "Y").to_euler()
        for o, (a, e, sz, pw) in zip(lamps, ((az - .8, .9, 1.6, 75), (az + 1.1, .5, 1.2, 28), (az + 2.8, .8, 1.2, 60))):
            q = tgt + V((math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e))) * rad * 3.2
            o.location = to_bl(q); o.rotation_euler = (to_bl(tgt) - to_bl(q)).to_track_quat("-Z", "Y").to_euler(); o.data.size = sz * rad; o.data.energy = pw * rad * rad * ex.get("lit", 1)
        R.filepath = os.path.join(OUT, "renders", f"{prop}_{vn}.png"); bpy.ops.render.render(write_still=True)
    for o in tmp: bpy.data.objects.remove(o)

if not ONLY and not VIEWS:                               # contact sheet, in the order of parts.json
    import numpy as np
    T, cols = [], 4
    for prop in info:
        vs = PROPS[prop]["info"].get("views", ["front"]); im = bpy.data.images.load(os.path.join(OUT, "renders", f"{prop}_{vs[0]}.png"))
        p = np.empty(RX * RY * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(RY, RX, 4); p = p[RY % 3:, :RX // 3 * 3]; T.append(p.reshape(RY // 3, 3, RX // 3, 3, 4).mean((1, 3)))
    while len(T) % cols: T.append(np.full_like(T[0], .3)); T[-1][..., 3] = 1
    A = np.concatenate([np.concatenate(T[i:i + cols], 1) for i in range(0, len(T), cols)][::-1], 0)
    im = bpy.data.images.new("sheet", A.shape[1], A.shape[0]); im.pixels.foreach_set(A.ravel()); im.filepath_raw = os.path.join(OUT, "renders", "sheet.png"); im.file_format = "PNG"; im.save()
