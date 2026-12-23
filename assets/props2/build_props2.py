"""Builds the second prop set (water room, machinery, yard): one mesh per material, plus preview renders.

Run: Blender -b -P build_props2.py -- [set=water | set=machines] [norender | quick]
set=water writes props2_water.glb, set=machines writes props2.glb (machinery and yard); no set writes both.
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
ONLY, VIEWS, SETS = opt("only"), opt("views"), opt("set") or ["water", "machines"]
SET, GROUP = "water", [""]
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
# ================================================================ group 1: the water room
SET = "water"
STEELBLUE = dict(Body=("Metal", [62, 84, 86]), Glow=("Neon", [60, 205, 200]))
RED = ("Metal", [146, 38, 28])

start("PumpUnit", look=STEELBLUE, note="Motor on the viewer's left. The discharge flange faces up at the top, the suction flange faces the right. The Shaft group is the fan behind the left grille and the coupling under the guard.",
      joints=dict(discharge=dict(at=[-1.9, 6, -.95], out=[0, 1, 0], bore=1.3), suction=dict(at=[-4.5, 2.6, 0], out=[-1, 0, 0], bore=1.5)),
      moving=dict(Shaft=dict(pivot=(0, 2.6, 0), axis=(1, 0, 0), motion="spins about X; try 600 degrees a second")))
Y = 2.6
for s in (1, -1):                                         # skid: two channels, cross beams, drip tray
    pr = [(s * 1.62, 0), (s * 2.3, 0), (s * 2.3, .12), (s * 1.86, .14), (s * 1.86, .42), (s * 2.3, .44), (s * 2.3, .56), (s * 1.62, .56)]
    xp("Dark", pr, -4.3, 4.1, .02)
    for x in (-3.9, -.1, 3.7):
        box("Dark", (x, .28, s * 2.05), (.12, .32, .4), 0); box("Metal", (x + .3, .05, s * 2.4), (.5, .1, .3), 0); bolts("t", .1, [(x + .3, s * 2.42)], .08)
for x in (-3.2, .3, 3.2): box("Dark", (x, .36, 0), (.5, .4, 3.3), 0)
pl("Metal", "t", .5, (-4.2, -1.62, 4.0, 1.62), .05, .015)
with at(mv(0, Y, 0), AX):                                 # everything on the shaft line; local Y is X
    lathe("Body", [(1.3, -3.85), (1.42, -3.75), (1.42, -1.05), (1.25, -.95)], 24, .03)
    for x in (-3.72, -1.28): lathe("Dark", [(1.4, x), (1.56, x), (1.56, x + .22), (1.4, x + .22)], 20, .03)
    lathe("Dark", [(1.3, -.98), (.95, -.8), (.45, -.72), (.45, -.6), (.2, -.6)], 16, .02)
    lathe("Dark", [(1.3, -3.85), (0, -3.85)][::-1], 24, 0)
    lathe("Dark", [(1.36, -3.9), (1.36, -4.42), (1.48, -4.42), (1.58, -4.3), (1.58, -3.72), (1.3, -3.72)], 20, .02)
    for r in (.55, 1.0): lathe("Metal", [(r - .03, -4.44), (r + .03, -4.44), (r + .03, -4.38), (r - .03, -4.38)], 14, 0)
    for i in range(4):
        with at(ry(45 * i)): box("Metal", (0, -4.4, 0), (.07, .05, 2.76), 0)
    lathe("Metal", [(0, -4.46), (.24, -4.46), (.24, -4.38)], 12, .01)
    # bearing housing and the casing of the pump
    lathe("Dark", [(.2, .62), (.55, .62), (.62, .7), (.62, 1.0), (.95, 1.15), (.95, 1.3)], 14, .025)
    lathe("Body", [(.9, 1.2), (1.5, 1.24), (1.82, 1.5), (1.9, 1.75), (1.9, 2.15), (1.82, 2.4), (1.5, 2.62)], 24, .0)
    lathe("Metal", [(1.5, 2.6), (1.66, 2.6), (1.66, 2.78), (1.2, 2.78)], 24, .025)
    lathe("Body", [(1.3, 2.76), (1.1, 2.95), (.82, 3.35), (.78, 4.22)], 24, .02)
    with at(mv(0, 4.18, 0)): flange(.78, 1.18, .32, 8, .03, .08, 16)
    for i in range(10):
        with at(ry(36 * i + 15)): bolts("t", 2.78, [(0, 1.42)], .08, h=.05)
    with group("Shaft"):
        lathe("Metal", [(.17, -.7), (.17, .68)], 12, 0)
        for a, c in ((-.34, -.04), (.04, .34)): lathe("Metal", [(.17, a), (.62, a), (.62, c), (.17, c)], 14, .03)
        for i in range(6):
            with at(ry(60 * i)): cyl("Metal", "t", (0, -.42, .44), .07, .84, 5, 0)
        for q in (0, 180):
            with at(ry(q)): pl("Accent", "f", .612, (-.12, -.3, .12, -.08), .02, 0)
        lathe("Metal", [(.0, -4.34), (.2, -4.32), (.26, -4.2), (.26, -3.95), (.0, -3.95)], 12, .01)
        for i in range(7):
            with at(ry(360 / 7 * i), mv(0, -4.13, .7), rz(38)): box("Metal", (0, 0, 0), (.34, .035, .98), 0)
        with at(mv(0, -4.13, 0), ry(20)): box("Accent", (0, .02, .3), (.08, .3, .1), 0)
for i in range(24):                                       # cooling ribs, clear of the feet and the junction box
    a = 15 * i
    if a in (0, 15, 345, 180, 165, 195): continue
    with at(mv(0, Y, 0), rx(-a)): box("Body", (-2.38, 1.5, 0), (2.05, .3, .07), 0)
for x in (-3.3, -1.45):                                   # motor feet and lifting eyes
    for s in (1, -1): solid("Dark", [(x + a, y, s * z) for a in (-.22, .22) for y, z in ((.55, .7), (.55, 1.55), (.75, 1.55), (1.75, 1.3), (1.75, .7))], .03); bolts("t", .75, [(x, s * 1.45)], .09, h=.06)
for s in (1, -1): solid("Dark", [(1.95 + a, y, s * z) for a in (-.35, .35) for y, z in ((.55, .5), (.55, 1.6), (.72, 1.6), (1.6, 1.35), (1.6, .5))], .03); bolts("t", .72, [(1.95, s * 1.5)], .09, h=.06)
box("Dark", (.88, 1.35, 0), (.4, 1.7, .8), .04)
box("Dark", (-2.4, 4.2, 0), (1.5, .4, 1.1), .05); box("Body", (-2.4, 4.55, 0), (1.7, .5, 1.3), .05, .12); corners("t", 4.8, (-3.25, -.65, -1.55, .65), .16, r=.06)
for x in (-2.8, -2.4): gland("b", (x, 4.5, -.65), .1, .14)
tube("Rubber", [(-2.8, 4.5, -.75), (-2.8, 4.5, -1.2), (-2.8, .8, -1.95), (-2.8, .6, -1.8)], .09, 6, .4, 1); tube("Rubber", [(-2.4, 4.5, -.75), (-2.4, 4.5, -1.1), (-2.4, .8, -1.85), (-2.4, .6, -1.7)], .09, 6, .4, 1)
for x in (-.62, 0, .58):                                  # coupling guard: hoops and bars
    tube("Accent", [(x, .55, .95), (x, Y + .35, .95), (x, Y + .95, .45), (x, Y + .95, -.45), (x, Y + .35, -.95), (x, .55, -.95)], .05, 4, .3, 1)
for y, z in ((1.6, .95), (2.3, .95), (2.95, .95), (3.42, .58), (3.55, 0), (3.42, -.58), (2.95, -.95), (2.3, -.95), (1.6, -.95)): bar("Accent", (-.66, y, z), (.62, y, z), .035, 5)
# discharge neck: leaves the casing at a tangent on the front side
solid("Body", [(1.9 + a, y, z) for a in (-.5, .5) for y, z in ((2.7, .5), (2.7, 1.72), (4.3, .4), (4.3, 1.55))], .12)
with at(mv(1.9, 4.2, .95)): lathe("Body", [(.72, 0), (.68, .3), (.66, 1.5)], 18, 0)
with at(mv(1.9, 5.7, .95)): flange(.66, 1.06, .3, 8, .03, .08, 16)
# small bore: bypass line with a valve, gauge, oil pot
tube("Metal", [(3.55, 3.3, 0), (3.55, 4.75, 0), (3.55, 4.75, .95), (2.5, 4.75, .95)], .1, 7, .3, 2)
box("Metal", (3.55, 4.0, 0), (.36, .4, .36), .05); cyl("Metal", "f", (3.55, 4.0, .1), .06, .35, 6, 0)
with at(mv(3.55, 4.0, .5)): torus("Accent", .24, .04, 10, 4); box("Accent", (0, 0, 0), (.46, .06, .05), 0)
cyl("Metal", "t", (1.9, 4.45, 1.5), .05, .3, 6, 0)
with at(mv(1.9, 4.95, 1.62)): cyl("Dark", "f", (0, 0, 0), .3, .16, 12, .03); cyl("Accent", "f", (0, 0, .16), .24, .01, 10, 0); box("Dark", (.05, .06, .18), (.04, .28, .02), 0)
# local control box on a post
box("Metal", (-.1, 1.2, 1.95), (.16, 1.4, .16), .02); box("Body", (-.1, 2.15, 2.0), (1.2, .95, .36), .05, .08)
pl("Dark", "f", 2.18, (-.6, 1.8, .4, 2.52), .03, .01, .06); pl("Glow", "f", 2.21, (-.5, 2.36, .3, 2.44), .012, 0)
for x, l in ((-.42, "Accent"), (-.1, "Dark"), (.22, "Metal")): cyl(l, "f", (x, 2.05, 2.2), .1, .08, 8, .02)

start("WaterTank", look=STEELBLUE, note="Glass is the sight tube. Water stands on 'water_foot': set its height as a share of 9.8 and keep the foot still. Ladder on the right, hatch on the left, flanges low at the back and on top.",
      water_foot=[0, 3.3, -3.1], water_height=9.8, moving=dict(Water=dict(pivot=(0, 3.3, 3.1), axis=(0, 1, 0), motion="scale Size.Y from the foot, 0 to 9.8")),
      joints=dict(top=dict(at=[0, 16, 0], out=[0, 1, 0], bore=1.3), back=dict(at=[0, 1.7, 4.5], out=[0, 0, 1], bore=1.3)))
R = 4.1; ga = 22
lathe("Metal", [(4.5, 0), (4.5, .16), (4.1, .16)], 32, .03)
lathe("Dark", [(3.75, .14), (3.75, 1.5)], 32, 0)
for i in range(12):
    with at(ry(30 * i + 15)):
        solid("Dark", [(a, y, z) for a in (-.1, .1) for y, z in ((.16, 3.7), (.16, 4.4), (.4, 4.4), (1.5, 4.05), (1.5, 3.7))], .02); bolts("t", .16, [(-.35, 4.3), (.35, 4.3)], .09, h=.06)
lathe("Body", [(3.6, 1.35), (R - .15, 1.5), (R, 1.75), (R, 2.9)], 32, 0)
lathe("Body", [(R, 2.9), (R, 13.3)], 30, 0, D(ga), D(360 - ga))
lathe("Body", [(R, 13.3), (R, 13.9), (R - .12, 14.35), (3.3, 14.95), (2.2, 15.35), (.9, 15.5)], 32, 0)
for y in (2.8, 13.2): lathe("Metal", [(R, y), (R + .09, y + .03), (R + .09, y + .17), (R, y + .2)], 32, 0)
for y in (5.2, 8.1, 11.0): lathe("Metal", [(R, y), (R + .09, y + .03), (R + .09, y + .17), (R, y + .2)], 30, 0, D(ga + 4), D(360 - ga - 4))
# sight window: a frame let into the shell, dark behind, tube, bars and level marks
ring("Body", "f", 3.62, (-1.95, 2.45, 1.95, 13.75), (-1.5, 2.95, 1.5, 13.25), .78, .07, .35, -1.75, .05)
bolts("f", 4.4, [(s * 1.73, 3.4 + i * 2.35) for s in (1, -1) for i in range(5)] + [(-.7, 2.7), (.7, 2.7), (-.7, 13.5), (.7, 13.5)], .09, h=.05)
pl("Dark", "f", 1.88, (-1.5, 2.95, 1.5, 13.25), .02, 0)
with at(mv(0, 0, 3.1)):
    for y0, y1 in ((2.94, 3.3), (13.1, 13.26)): lathe("Metal", [(0, y0), (1.12, y0), (1.12, y1), (0, y1)], 20, .03) if y0 < 5 else lathe("Metal", [(0, y0), (1.12, y0), (1.12, y1)], 20, .03)
    with group("Water"): lathe("", [(0, 3.3), (.92, 3.3), (.92, 13.1), (0, 13.1)], 20, 0)
    lathe("Glass", [(1.0, 3.28), (1.0, 13.12)], 24, 0)
for s in both():
    bar("Metal", (1.22, 2.95, 4.0), (1.22, 13.25, 4.0), .06, 6)
for i in range(9): box("Metal", (0, 4.2 + i * 1.0, 4.03), (2.96, .05, .05), 0)
for i in range(18): pl("Accent", "f", 4.4, (1.52, 3.72 + i * .5, 1.66 if i % 2 else 1.6, 3.77 + i * .5), .012, 0)
pl("Glow", "f", 4.4, (-1.0, 13.38, 1.0, 13.44), .02, 0)
# top: neck flange, relief valve, rail stubs
with at(mv(0, 15.4, 0)): lathe("Metal", [(.72, 0), (.66, .1), (.66, .35)], 18, 0)
with at(mv(0, 15.7, 0)): flange(.66, 1.06, .3, 8, .03, .08, 16)
with at(mv(2.0, 15.3, 1.0)): lathe("Dark", [(.3, 0), (.3, .12), (.16, .16), (.16, .4), (.24, .44), (.24, .6), (.0, .66)], 10, .02)
# back inlet
with at():
    with at(mv(0, 1.7, -3.5), rx(-90)): lathe("Metal", [(.66, 0), (.66, .75)], 18, 0)
    with at(mv(0, 1.7, -4.2), rx(-90)): flange(.66, 1.06, .3, 8, .03, .08, 16)
# hatch on the left
with at(ry(-90), mv(0, 4.4, R - .1), rx(90)):
    lathe("Metal", [(1.0, -.1), (1.0, .2), (1.18, .22), (1.18, .36), (1.05, .4)], 24, .02); lathe("Body", [(1.05, .38), (.95, .5), (0, .56)], 24, .01)
    for i in range(10):
        with at(ry(36 * i)): bolts("t", .37, [(0, 1.11)], .07, h=.06)
with at(ry(-90)): grip("Metal", "f", R + .44, (-.35, 4.4), (.35, 4.4), .22, .05); box("Metal", (1.25, 4.4, R + .2), (.4, .5, .3), .04)
# ladder on the right, with a safety cage of three hoops
with at(ry(90)):
    for s in both():
        tube("Metal", [(.55, .02, R + .75), (.55, 15.2, R + .75), (.55, 15.7, R + .3), (.55, 15.7, 2.9)], .06, 6, .4, 2)
        for y in (2.2, 6.6, 11.1, 13.85): bar("Metal", (.55, y, R), (.55, y, R + .75), .05, 5)
    for i in range(14): bar("Metal", (-.55, .9 + i, R + .75), (.55, .9 + i, R + .75), .04, 5)
    # nameless plate and gauge line
with at(ry(38)):
    box("Dark", (0, 4.2, R + .1), (1.3, 1.7, .5), .05, .1); pl("Glow", "f", R + .35, (-.4, 4.7, .4, 4.78), .015, 0)
    corners("f", R + .35, (-.65, 3.35, .65, 5.05), .13, r=.05); grip("Metal", "f", R + .35, (-.3, 3.8), (.3, 3.8), .12, .035)
    tube("Metal", [(0, 5.0, R + .15), (0, 13.0, R + .15), (0, 13.0, R - .1)], .06, 6, .2, 1)

start("ValveWheel", float=1, look=dict(Wheel=RED, **STEELBLUE), views=["front", "side"], note="Origin: middle of the back of the flange, on the pipe or wall. The hub is 1.5 in front of it.",
      moving=dict(Wheel=dict(pivot=(0, 0, 1.5), axis=(0, 0, 1), motion="turns about Z")))
with at(rx(90)):
    lathe("Metal", [(0, 0), (.95, 0), (.95, .16), (.6, .18)], 20, .03)
    lathe("Body", [(.62, .14), (.55, .3), (.4, .5), (.4, .62)], 18, 0); lathe("Dark", [(.55, .6), (.55, .74), (.3, .78), (.22, 1.05), (.22, 1.2)], 14, .02)
    lathe("Metal", [(.1, 1.1), (.1, 1.74), (0, 1.76)], 10, .01)
    for i in range(8):
        with at(ry(45 * i + 22.5)): bolts("t", .16, [(0, .78)], .075, h=.06)
    for i in range(4):
        with at(ry(90 * i + 45)): bolts("t", .74, [(0, .42)], .05, h=.05)
for s in both(): box("Dark", (.26, 0, .98), (.12, .24, .5), .02)
with group("Wheel"), at(mv(0, 0, 1.5)):
    torus("", 1.36, .13, 32, 8)
    with at(rx(90)): lathe("", [(.12, -.16), (.3, -.16), (.3, .12), (.22, .16), (.12, .16)], 14, .02)
    for i in range(5):
        with at(rz(72 * i)): solid("", [(-.1, .26, -.1), (.1, .26, -.1), (-.1, .26, .06), (.1, .26, .06), (-.06, 1.28, -.05), (.06, 1.28, -.05), (-.06, 1.28, .05), (.06, 1.28, .05)], .02)
        with at(rz(72 * i + 36), mv(0, 1.36, 0)): box("", (0, .1, 0), (.3, .12, .2), .03)

PIPES = "Pipe origin is the middle of the bore, not the floor: "
start("PipeStraight", float=1, views=["front"], look=STEELBLUE, note=PIPES + "runs along X, joints at x = -4 and 4. Bore 1.3, outside 1.6, flanges 2.3.")
with at(AX):
    lathe("Body", [(.8, -3.8), (.8, 3.8)], 18, 0)
    for s in (0, 180):
        with at(rx(s), mv(0, 3.76, 0)): flange(.8, 1.15, .24, 8, .03, .08, 18); lathe("Metal", [(.8, -.16), (.88, -.04), (.88, .02)], 18, 0); lathe("Dark", [(.8, .24), (.66, .24), (.66, -.6)], 18, 0)
    for y in (-1.3, 1.3): lathe("Dark", [(.8, y - .06), (.84, y - .04), (.84, y + .04), (.8, y + .06)], 18, 0)
    lathe("Accent", [(.803, -.35), (.815, -.34), (.815, .1), (.803, .11)], 18, 0); lathe("Accent", [(.803, .2), (.815, .21), (.815, .33), (.803, .34)], 18, 0)
start("PipeElbow", float=1, views=["front"], look=STEELBLUE, note=PIPES + "it is where the two lines cross. Joints at 2 studs along the viewer's right (-X) and up (+Y), as seen from the front.")
tube("Body", [(1.82, 0, 0), (0, 0, 0), (0, 1.82, 0)], .8, 18, 1.55, 8)
for m in (AX, M.Identity(4)):
    with at(m, mv(0, 1.76, 0)): flange(.8, 1.15, .24, 8, .03, .08, 18); lathe("Metal", [(.8, -.16), (.88, -.04), (.88, .02)], 18, 0); lathe("Dark", [(.8, .24), (.66, .24), (.66, -.6)], 18, 0)
start("PipeTee", float=1, views=["front"], look=STEELBLUE, note=PIPES + "joints 2 studs along -X, +X and +Y.")
with at(AX): lathe("Body", [(.8, -1.8), (.8, 1.8)], 18, 0)
lathe("Body", [(.8, 0), (.8, 1.8)], 18, 0)
for m in (AX, rz(90), M.Identity(4)):
    with at(m, mv(0, 1.76, 0)): flange(.8, 1.15, .24, 8, .03, .08, 18); lathe("Metal", [(.8, -.16), (.88, -.04), (.88, .02)], 18, 0); lathe("Dark", [(.8, .24), (.66, .24), (.66, -.6)], 18, 0)
for s in both():                                          # weld saddle
    solid("Body", [(.7, .5, z) for z in (-.35, .35)] + [(1.15, .7, z) for z in (-.3, .3)] + [(.7, 1.15, z) for z in (-.3, .3)], .08)

N3 = [(-2.1, 1.55, .5), (0, 1.55, .5), (2.1, 1.55, .5)]
start("GaugePanel", wall=1, float=1, look=dict(Needle=RED, **STEELBLUE), views=["front"], note="6.6 wide, 3 high; origin at the middle of its back at its own foot. Dial faces are flat discs 1.5 across, 0.02 in front of the plate: 'dials' gives their middles, set screens there. Needles stand at 12 o'clock.",
      dials=[[-x, y, -.42] for x, y, _ in N3], dial_size=1.5,
      moving={f"Needle{k}": dict(pivot=p, axis=(0, 0, 1), motion="swings about Z, 130 degrees each way") for k, p in zip("ABC", N3)})
box("Dark", (0, 1.5, .12), (6.3, 2.7, .24), .03, .15); pl("Body", "f", .22, (-3.3, 0, 3.3, 3.0), .16, .05, .28); corners("f", .38, (-3.3, 0, 3.3, 3.0), .22, r=.07)
for k, (x, y, z) in zip("ABC", N3):
    with at(mv(x, y, .36), rx(90)):
        lathe("Metal", [(.96, 0), (.96, .2), (.88, .26), (.78, .26), (.75, .06)], 28, .015); lathe("Dark", [(.76, .06), (0, .06)], 24, 0)
    for i in range(11):
        with at(mv(x, y, .42), rz(130 - 26 * i)): pl("Accent", "f", 0, (-.018, .56, .018, .71) if i % 5 == 0 else (-.012, .62, .012, .71), .008, 0)
    with group("Needle" + k), at(mv(x, y, z)): prism("", [(-.05, -.18), (.05, -.18), (.018, .62), (-.018, .62)], .025, 0); prism("", ngon(.1, 10), .05, .012)
    pl("Dark", "f", .38, (x - .5, .2, x + .5, .42), .02, 0, .04); pl("Glow", "f", .4, (x - .4, .28, x - .1, .34), .012, 0); cyl("Metal", "f", (x + .28, .31, .4), .07, .06, 8, .01)
    cyl("Metal", "t", (x, 3.0, .2), .13, .16, 6, 0); tube("Metal", [(x, 3.1, .2), (x, 3.5, .2), (x, 3.5, 0)], .06, 6, .15, 1)

def grating(x0, x1, z0, z1, y, h, nx, nz):
    """Bearing bars along X and cross rods."""
    for i in range(nz): z = z0 + (z1 - z0) * (i + .5) / nz; pl("Metal", "t", y - h, (x0, z - .025, x1, z + .025), h, 0)
    for i in range(nx): x = x0 + (x1 - x0) * (i + .5) / nx; pl("Dark", "t", y - h * .6, (x - .02, z0, x + .02, z1), h * .55, 0)
start("Catwalk", look=STEELBLUE, note="8 long (X), 4 wide, deck top at y = 4: butt sections end to end. The Legs group is separate, so a section can be hung or its legs left out.")
for s in (1, -1):
    xp("Body", [(s * 1.8, 3.4), (s * 2, 3.4), (s * 2, 3.46), (s * 1.88, 3.5), (s * 1.88, 3.86), (s * 2, 3.9), (s * 2, 4.3), (s * 1.94, 4.3), (s * 1.94, 4.0), (s * 1.8, 4.0)], -4, 4, .008)
    pl("Metal", "f" if s > 0 else "b", s * 1.88, (-.5, 3.55, .5, 3.82), .03, 0); bolts("f" if s > 0 else "b", s * 1.91, [(-.35, 3.68), (.35, 3.68)], .06)
    for x in (-3.86, 3.86): bolts("f" if s > 0 else "b", s * 1.88, [(x, 3.6), (x, 3.78)], .06)
for x in (-3.94, -2, 0, 2, 3.94): box("Dark", (x, 3.62, 0), (.12, .36, 3.6), 0)
grating(-4, 4, -1.8, 1.8, 4.0, .16, 16, 18)
for s in (1, -1): pl("Accent", "t", 4.0, (-4, s * 1.72 - .06, 4, s * 1.72 + .06), .012, 0)
with group("Legs"):
    for x in (-3.2, 3.2):
        for s in (1, -1):
            box("Metal", (x, 1.72, s * 1.7), (.26, 3.36, .26), .03); box("Dark", (x, .05, s * 1.7), (.7, .1, .6), .02); bolts("t", .1, [(x - .24, s * 1.7), (x + .24, s * 1.7)], .07)
            bar("Metal", (x - math.copysign(.1, x), 2.3, s * 1.7), (x - math.copysign(1.3, x), 3.45, s * 1.7), .07, 6)
        bar("Metal", (x, .7, -1.65), (x, 3.0, 1.65), .06, 6); bar("Metal", (x, .7, 1.65), (x, 3.0, -1.65), .06, 6); box("Metal", (x, .6, 0), (.16, .16, 3.2), .02)

start("Railing", note="8 long (X), 3.5 high, standing on its own feet: on the Catwalk put it at z = 1.9 and y = 4.")
for x in (-3.8, -1.27, 1.27, 3.8):
    bar("Metal", (x, 0, 0), (x, 3.42, 0), .08, 8); box("Dark", (x, .04, 0), (.34, .08, .34), .015); bolts("t", .08, [(x - .1, .1), (x + .1, -.1)], .04)
tube("Accent", [(-4, 3.42, 0), (4, 3.42, 0)], .1, 10, caps=True); bar("Metal", (-4, 2.4, 0), (4, 2.4, 0), .06, 8, True); bar("Metal", (-4, 1.4, 0), (4, 1.4, 0), .06, 8, True)
box("Dark", (0, .32, 0), (8, .42, .05), 0)

start("FloorGrate", views=["top"], note="4 by 4, 0.18 high: lay it on the floor or over a black pit. Tiles in both directions.")
ring("Dark", "t", 0, (-2, -2, 2, 2), (-1.82, -1.82, 1.82, 1.82), .18, .03, .1)
grating(-1.82, 1.82, -1.82, 1.82, .15, .12, 9, 18)
for x in (-1.0, 1.0): box("Dark", (x, .07, 0), (.14, .1, 3.64), 0)
for x in (-1.91, 1.91): bolts("t", .18, [(x, -1.6), (x, 1.6)], .05)
for s in (1, -1): pl("Metal", "t", .14, (-.3, s * 1.45 - .12, .3, s * 1.45 + .12), .02, .005)

start("Sluice", look=STEELBLUE, note="Water comes from behind (+Z). Clear opening 6.4 wide by 5.6 high. The gate shows shut.",
      moving=dict(Gate=dict(pivot=(0, .25, 0), axis=(0, 1, 0), motion="slides up 0 to 5.2 along Y; its two screws rise with it")))
for s in both():                                          # side guides: front and back plates with a slot for the gate
    box("Body", (3.6, 3.5, .62), (.8, 7.0, .4), .05); box("Dark", (3.6, 3.5, -.52), (.8, 7.0, .4), .04); box("Dark", (3.86, 3.45, .05), (.28, 6.9, .8), 0)
    for i in range(5): pl("Metal", "f", .82, (3.3, .55 + i * 1.35, 3.9, .95 + i * 1.35), .04, .015); bolts("f", .86, [(3.45, .75 + i * 1.35), (3.75, .75 + i * 1.35)], .07)
    box("Metal", (3.15, 3.3, .4), (.12, 6.0, .1), .02)
    for i in range(4): pl("Accent", "f", .82, [(3.3, 1.15 + i * 1.35), (3.45, 1.15 + i * 1.35), (3.75, 1.65 + i * 1.35), (3.6, 1.65 + i * 1.35)], .012, 0)
    box("Dark", (3.6, .1, .1), (1.0, .2, 1.9), .03); bolts("t", .2, [(3.9, .95), (3.3, .95)], .08)
box("Metal", (0, .11, .05), (6.5, .22, 1.2), .03)
box("Body", (0, 6.45, .72), (6.5, 1.0, .34), .05); box("Dark", (0, 6.45, -.52), (6.5, 1.0, .34), .04)
for s in both():                                          # screw jacks on the head beam
    box("Dark", (1.9, 6.6, .22), (.9, .6, .7), .06); cyl("Metal", "t", (1.9, 6.88, .12), .24, .12, 10, .03)
    cyl("Metal", "r", (.5, 6.6, .95), .08, 1.4, 8, 0); box("Metal", (1.9, 6.6, .95), (.5, .5, .24), .04)
box("Body", (0, 6.6, 1.05), (.95, .75, .42), .05, .1); cyl("Body", "f", (0, 6.6, 1.24), .3, .5, 14, .04); cyl("Dark", "f", (0, 6.6, 1.72), .32, .1, 14, .02)
bolts("f", 1.26, [(-.38, 6.32), (.38, 6.32), (.38, 6.88), (-.38, 6.88)], .05); pl("Glow", "f", .89, (-2.6, 6.12, -1.4, 6.18), .015, 0); pl("Glow", "f", .89, (1.4, 6.12, 2.6, 6.18), .015, 0)
for x in (-2.75, 2.75): vent("f", .89, (x - .32, 6.4, x + .32, 6.8), 3, .06, .04)
with group("Gate"):
    box("Dark", (0, 3.1, 0), (6.9, 5.6, .16), .02)
    for y in (.8, 1.9, 3.0, 4.1, 5.2): xp("Body", [(.06, y - .3), (.32, y - .16), (.32, y + .16), (.06, y + .3)], -3.02, 3.02, .025)
    for x in (-2.0, 0, 2.0): xp("Body", [(.05, .35), (.26, .45), (.26, 5.6), (.05, 5.75)], x - .12, x + .12, .02)
    for x in (-3.06, 3.06): box("Metal", (x, 3.1, .12), (.14, 5.5, .12), .02)
    box("Rubber", (0, .29, .02), (6.6, .1, .24), .02)
    for y in (.8, 3.0, 5.2): bolts("f", .32, [(-2.6, y), (-1.0, y), (1.0, y), (2.6, y)], .07)
    for x in (-1.9, 1.9):
        box("Metal", (x, 5.72, .12), (.5, .44, .34), .04); cyl("Metal", "t", (x, 5.8, .12), .11, 1.2, 8, 0)

    for y in (.33, 5.87): box("Metal", (0, y + .08 if y < 1 else y - .08, .1), (6.0, .12, .14), .02)

# ================================================================ group 2: machinery
SET = "machines"
COPPER, CERAMIC = ("Metal", [160, 98, 58]), ("SmoothPlastic", [98, 60, 42])
WALLSTEEL = dict(Body=("Metal", [72, 77, 80]))

start("PowerColumn", look=dict(Core=("Neon", [255, 160, 50]), Copper=COPPER, Ceramic=CERAMIC, **WALLSTEEL),
      game="src/server/SystemsDecor.luau buildPower", replaces=["ColumnFoot", "Core", "Insulator", "ColumnCap"], place="station base * CFrame.new(x, 0, -4.2) for x in -6.5, -2, 2.5",
      note="One column; the bus bars rest in its two saddles. Core is the glowing middle: keep the name, Index and SystemLight on it.")
lathe("Dark", [(1.2, 0), (1.2, .3), (1.02, .42), (1.02, 1.05), (.9, 1.2), (.5, 1.2)], 20, .03)
for i in range(4):
    with at(ry(90 * i + 45)): solid("Body", [(a, y, z) for a in (-.16, .16) for y, z in ((.2, .7), (.2, 1.19), (.45, 1.19), (1.05, 1.08), (1.05, .7))], .025); bolts("f", 1.1, [(0, .8)], .06, h=.04)
    with at(ry(90 * i)): pl("Body", "f", .98, (-.42, .5, .42, .98), .07, .02, .08); louvre("Dark", "f", 1.05, (-.3, .58, .3, .9), 3, .03)
with group("Core"): lathe("", [(.42, 1.2), (.42, 12.4)], 16, 0)
for k, y in enumerate((1.25, 3.4, 5.6, 7.8, 10.0)):       # ribbed insulators
    lathe("Ceramic", [(.5, y), (1.18, y + .1), (1.2, y + .2), (.62, y + .36), (.95, y + .46), (.96, y + .54), (.5, y + .72)], 20, 0)
lathe("Ceramic", [(.5, 11.7), (1.05, 11.8), (1.05, 11.92), (.5, 12.1)], 20, 0)
for i in range(3):                                        # tie rods in a cage round the light
    with at(ry(120 * i + 60)): bar("Metal", (0, 1.1, .8), (0, 12.2, .8), .055, 6); [box("Dark", (0, y, .8), (.18, .24, .18), .02) for y in (2.7, 7.1, 11.3)]
for y in (2.7, 7.1, 11.3): lathe("Metal", [(.72, y - .07), (.8, y - .07), (.8, y + .07), (.72, y + .07)], 20, .015)
lathe("Copper", [(.5, 12.05), (.82, 12.1), (.82, 12.45), (.6, 12.55), (.4, 12.55)], 16, .03)
for s in (1, -1): box("Copper", (0, 12.68, s * .5), (.7, .3, .62), .04); bolts("t", 12.83, [(-.26, s * .5), (.26, s * .5)], .05)

start("PowerBus", float=1, views=["front"], look=dict(Copper=COPPER, Ceramic=CERAMIC), game="src/server/SystemsDecor.luau buildPower", replaces=["Bus"],
      place="station base * CFrame.new(-2, 12.8, -4.2); origin is the middle of the pair", note="Two flat copper bars, 11 long. Set the name Bus on the Copper mesh for the client's arcs. The slanting bar to the transformer stays a rod, or use PowerTransformer's own lead.")
for s in (1, -1):
    for d in (-.09, .09): box("Copper", (0, .05, s * .5 + d), (11, .5, .1), .015)
    for x in (-5.2, -2.25, 2.25, 5.2): box("Metal", (x, .05, s * .5), (.2, .34, .42), .02)
for x in (-4.5, 0, 4.5):
    for s in (1, -1): box("Dark", (x, .1, s * .5), (.42, .62, .42), .03); bolts("t", .41, [(x, s * .5)], .08, h=.06)
for x in (-2.25, 2.25): box("Ceramic", (x, .05, 0), (.3, .4, .66), .04)

start("PowerTransformer", look=dict(Copper=COPPER, Ceramic=CERAMIC, Body=("Metal", [92, 88, 78])), game="src/server/SystemsDecor.luau buildPower", replaces=["TransformerFoot", "Transformer", "TransformerLid", "Fin", "Bushing", "BushingCap"],
      place="station base * CFrame.new(-10.9, 0, -1.2)")
for z in (-1.4, 1.4): xp("Dark", [(z - .3, 0), (z + .3, 0), (z + .3, .12), (z + .12, .16), (z + .12, .4), (z + .3, .44), (z + .3, .55), (z - .3, .55)], -2.5, 2.5, .02)
box("Body", (0, 3.4, 0), (4.0, 5.7, 2.7), .08, .2); box("Dark", (0, 6.45, 0), (4.5, .4, 3.2), .05, .15); box("Body", (0, 6.75, 0), (4.1, .24, 2.8), .04, .1)
corners("t", 6.65, (-2.25, -1.6, 2.25, 1.6), .16, r=.08)
for s in (1, -1):                                         # radiator banks front and back
    k = "f" if s > 0 else "b"
    for i in range(9): x = -1.72 + i * .43; box("Body", (x, 3.2, s * 1.68), (.09, 4.3, .8), .015)
    for y in (1.35, 5.05): box("Dark", (0, y, s * 1.55), (3.8, .3, .32), .05)
    for x in (-1.9, 1.9): tube("Metal", [(x, 1.35, s * 1.6), (x, 1.35, s * 2.2), (x, 5.05, s * 2.2), (x, 5.05, s * 1.6)], .06, 6, .15, 1)
for s in both():
    pl("Body", "r", 2.0, (-.95, 1.2, .95, 5.4), .1, .03, .15); corners("r", 2.1, (-.95, 1.2, .95, 5.4), .16, r=.06); vent("r", 2.1, (-.6, 3.6, .6, 4.9), 7, .1, .05); grip("Metal", "r", 2.1, (-.35, 2.2), (.35, 2.2), .16, .05)
    with at(mv(1.1, 6.85, 0)):
        lathe("Metal", [(.5, 0), (.5, .1), (.3, .14)], 14, .02)
        for y in (.12, .54, .96): lathe("Ceramic", [(.22, y), (.46, y + .08), (.47, y + .15), (.24, y + .3), (.24, y + .44)], 14, 0)
        lathe("Copper", [(.24, 1.36), (.28, 1.46), (.28, 1.78), (.1, 1.84), (.1, 2.2), (0, 2.22)], 12, .02)
pl("Glow", "r", 2.15, (-.5, 5.02, .5, 5.1), .012, 0); pl("Glow", "l", -2.15, (-.5, 5.02, .5, 5.1), .012, 0)
cyl("Metal", "f", (0, 5.8, 1.32), .3, .12, 14, .02); cyl("Accent", "f", (0, 5.8, 1.42), .22, .03, 12, 0)

def blast_jaw(name, s, teeth):
    """The half on the viewer's right for s = 1. Origin on the floor under the slab's middle."""
    start(name, look=dict(Body=("Metal", [104, 108, 106]), Accent=("Metal", [150, 112, 40]), Warn=("Neon", [72, 24, 22]), Beacon=("Neon", [72, 24, 22])),
          game="src/server/SystemsDecor.luau buildJaw", replaces=["Slab", "DecorSlope", "JawStripe", "Tooth", "WarnLamp", "BeaconFoot", "Beacon"], place=f"side {s}: jaw frame 'at' * CFrame.new(0, -2.8, 0) * CFrame.Angles(0, pi, 0)",
          note="The whole prop slides along X. WarnA, WarnB, WarnC and Beacon are separate so the client can light them in turn; rename them WarnLamp and Beacon.",
          moving=dict(Jaw=dict(pivot=(0, 2.8, 0), axis=(s, 0, 0), motion="slides -3.1 to 1.4 studs away from the desk")))
    with at(MX if s < 0 else M.Identity(4), mv(0, .3, 0)):
        top = lambda x: 5.0 + (x + 2.35) * 2.6 / 4.7
        pr = lambda x0, x1, y0, d=0: [(x0, y0), (x1, y0), (x1, top(x1) - d), (x0, top(x0) - d)]
        with at(face("f", -.7)): prism("Dark", pr(-2.3, 2.3, .02, .08), 1.4, .04, 0, True)
        # armour plates, front and back, with gaps
        for k, pp in (("f", .7), ("b", -.7)):
            pl("Body", k, pp, pr(-1.32, .72, 1.18, .12), .14, .05); pl("Body", k, pp, pr(.8, 2.24, 1.18, .12), .14, .05)
            pl("Metal", k, pp, (-2.24, .1, 2.24, 1.1), .1, .03)
        xp("Metal", [(-.78, .0), (.78, .0), (.78, .14), (-.78, .14)], -2.35, 2.35, .03)
        for i in range(7): x = -2.1 + i * .62; pl("Accent", "f", .8, [(x, .28), (x + .3, .28), (x + .5, .92), (x + .2, .92)], .015, 0)
        # inner edge: a heavy meeting face with a seal and teeth
        pl("Metal", "f", .7, pr(-2.32, -1.4, 1.18, .1), .18, .05); pl("Rubber", "l", -2.3, (-.5, .3, .5, 4.7), .06, .02)
        for y in teeth: h = min(y + 3.1, 4.85) - y - 1.9; c = y + 1.9 + h / 2; box("Metal", (-2.55, c, 0), (.7, h, 1.25), .08); pl("Dark", "l", -2.9, (-.35, c - h * .29, .35, c + h * .29), .03, .015)
        for y in (1.6, 2.8, 4.0): cyl("Dark", "f", (-1.86, y, .88), .2, .1, 12, .025); cyl("Metal", "f", (-1.86, y, .98), .1, .05, 6, 0)
        # top cap follows the slope
        L = math.hypot(4.7, 2.6)
        with at(mv(0, 6.3, 0), rz(math.degrees(math.atan(2.6 / 4.7)))): box("Metal", (0, -.06, 0), (L - .06, .16, 1.7), .04); [pl("Dark", "t", .02, (x - .5, -.5, x + .5, .5), .03, .01, .1) for x in (-1.6, 0, 1.6)]
        # lamp housings
        pl("Dark", "f", .84, (-1.05, 2.65, 2.05, 3.55), .06, .02, .1)
        for i, n in enumerate("ABC"):
            x = -.5 + i * 1.1; ring("Metal", "f", .9, (x - .42, 2.7, x + .42, 3.5), (x - .3, 2.82, x + .3, 3.38), .08, .02, .08)
            with group("Warn" + n): pl("", "f", .9, (x - .3, 2.82, x + .3, 3.38), .04, 0)
        corners("f", .84, (-1.28, 1.24, .68, 5.4), .14, r=.06); bolts("f", .84, [(2.05, 1.4), (.98, 1.4), (2.05, 6.9), (.98, 6.2)], .06)
        for y in (3.9, 4.5): pl("Dark", "f", .84, [(-1.0, y), (.4, y), (.4, y + .3), (-1.0, y + .3)], .02, 0)
        pl("Dark", "f", .84, [(1.05, 4.0), (1.95, 4.0), (1.95, 6.2), (1.05, 5.7)], .02, 0); pl("Metal", "f", .84, (1.2, 1.75, 1.85, 2.4), .05, .02, .08)
        # beacon in its cage
        with at(mv(1.55, 7.02, 0)):
            box("Dark", (0, .28, 0), (.9, .56, .9), .05)
            with group("Beacon"): lathe("", [(.3, .56), (.3, 1.05), (.2, 1.2), (0, 1.24)], 12, 0)
            for i in range(4):
                with at(ry(90 * i + 45)): tube("Metal", [(0, .5, .42), (0, 1.3, .42), (0, 1.38, 0)], .035, 4, .12, 1)
        # ram socket on the outer end
        cyl("Dark", "r", (2.28, 2.5, 0), .55, .14, 14, .03); cyl("Metal", "r", (2.4, 2.5, 0), .4, .06, 14, .02)
blast_jaw("BlastJawRight", 1, (-.4, 2.2)); blast_jaw("BlastJawLeft", -1, (-1.7, .9))
start("JawRam", look=dict(Body=("Metal", [104, 108, 106])), game="src/server/SystemsDecor.luau buildSilos", replaces=["RamPost", "Ram"], note="Post on the floor, ram along -X from it (as seen from the front it runs left; turn it half round for the other side). Turn so the Rod points at the jaw's outer end.",
      place="station base * CFrame.new(side * 15.7, 0, -0.03), turned about Y so the Rod runs into the slab", moving=dict(Rod=dict(pivot=(-.9, 2.8, 0), axis=(-1, 0, 0), motion="slides with the jaw, -3.1 to 1.4 studs")))
solid("Body", [(x, y, z) for z in (-.7, .7) for x, y in ((-.6, .2), (.75, .2), (.75, 1.4), (.45, 3.4), (-.6, 3.4))], .06); box("Dark", (.05, .1, 0), (1.9, .2, 1.9), .03); corners("t", .2, (-.88, -.93, .98, .93), .13, r=.08)
for s in (1, -1): pl("Dark", "f" if s > 0 else "b", s * .7, [(-.4, .5), (.55, .5), (.55, 1.4), (.3, 2.1), (-.4, 2.1)], .03, .012)
with at(mv(-.45, 2.8, 0), rz(90)): lathe("Dark", [(.45, -.2), (.5, 0), (.5, 1.9), (.36, 2.0), (.36, 2.12)], 14, .02); lathe("Metal", [(.5, .35), (.56, .37), (.56, .58), (.5, .6)], 14, 0); lathe("Metal", [(.5, 1.4), (.56, 1.42), (.56, 1.63), (.5, 1.65)], 14, 0)
with group("Rod"), at(mv(-2.5, 2.8, 0), rz(90)): lathe("Metal", [(.26, 0), (.26, 4.0)], 14, 0)
tube("Rubber", [(-.9, 3.25, .2), (-.9, 3.7, .2), (.5, 3.7, .2), (.95, 3.2, .2), (.95, .3, .2)], .07, 6, .3, 1); tube("Rubber", [(-2.0, 3.25, -.2), (-2.0, 3.8, -.2), (.5, 3.8, -.2), (1.0, 3.2, -.2), (1.0, .3, -.2)], .07, 6, .3, 1)

start("BreakerUnit", wall=1, dummy=[((0, 6.5, 2.15), (5, 4.2, .3), ry(0))], look=dict(Handle=RED, Glow=("Neon", [255, 150, 50]), **WALLSTEEL), game="src/server/PowerPlant.luau buildBreaker", replaces=["Cabinet", "Slot", "Lever", "Lamp"],
      place="breaker base * CFrame.new(0, 0, -1) * CFrame.Angles(0, pi, 0)", note="Screen stays: the bezel fits it. Glow is the lamp on top: keep its PointLight.", moving=dict(Handle=dict(pivot=(0, 2.6, 2.05), axis=(1, 0, 0), motion="shown up (35 degrees off upright, towards the player); pull it down 70 degrees about X")))
box("Dark", (0, 4.5, .9), (6.1, 8.8, 1.8), .05); box("Rubber", (0, .1, .95), (6.0, .2, 1.7), 0)
ring("Body", "f", 1.8, (-3.15, 4.05, 3.15, 8.95), (-2.51, 4.39, 2.51, 8.61), .55, .06, .3, .1, .04); bolts("f", 2.35, [(s * 2.83, y) for s in (1, -1) for y in (4.6, 6.5, 8.4)], .08)
for s in both():
    pl("Body", "r", 3.05, (.15, .4, 1.65, 4.3), .12, .04, .16); pl("Body", "r", 3.05, (.15, 4.45, 1.65, 8.7), .12, .04, .16); vent("r", 3.17, (.4, 6.4, 1.4, 8.2), 8, .1, .05); grip("Metal", "r", 3.17, (.9, 2.0), (.9, 2.9), .16, .05)
    pl("Body", "f", 1.8, (1.12, .4, 3.0, 3.9), .14, .04, .16); corners("f", 1.94, (1.12, .4, 3.0, 3.9), .18, r=.06)
    louvre("Dark", "f", 1.945, (1.45, .75, 2.65, 1.7), 6, .05); latch("f", 1.94, (2.6, 2.4), .2, .36)
    for i in range(2): cyl("Dark", "f", (1.6 + i * .5, 3.3, 1.94), .15, .05, 10, .01); cyl("Metal", "f", (1.6 + i * .5, 3.3, 1.99), .1, .08, 8, .015)
    pl("Accent", "f", 1.94, [(1.5, 2.2), (1.7, 2.2), (2.0, 2.7), (1.8, 2.7)], .015, 0)
    bar("Metal", (.62, 2.6, 2.02), (.38, 2.6, 2.02), .16, 10, True)
# lever well, its two cheeks and hot parts seen behind
ring("Metal", "f", 1.8, (-1.0, .6, 1.0, 3.9), (-.7, 1.05, .7, 3.6), .22, .04, .14, .06); pl("Dark", "f", 1.8, (-.7, 1.05, .7, 3.6), .02, 0); pl("Accent", "f", 1.82, (-.12, 1.2, .12, 3.45), .015, 0)
for y in (1.15, 3.4): pl("Rubber", "f", 2.02, (-.45, y - .12 if y < 2 else y + .06, .45, y - .02 if y < 2 else y + .16), .08, .02)
with group("Handle"), at(mv(0, 2.6, 2.05), rx(35)):
    cyl("Metal", "r", (-.4, 0, 0), .2, .8, 12, .02)
    for s in both(): solid("Metal", [(.16, -.12, -.1), (.3, -.12, -.1), (.16, -.12, .1), (.3, -.12, .1), (.2, 1.5, -.08), (.3, 1.5, -.08), (.2, 1.5, .08), (.3, 1.5, .08)], .02)
    cyl("", "r", (-.62, 1.5, 0), .14, 1.24, 10, .03)
box("Dark", (0, 9.02, .9), (1.6, .14, .9), .03)
with at(face("t", 9.06), mv(0, -.9, 0)): prism("Glow", cutc(rect(-.6, -.3, .6, .3), .08), .42, .05)
for x in (-.75, .75): tube("Metal", [(x, 9.05, 1.25), (x, 9.62, 1.25), (x, 9.62, .55), (x, 9.05, .55)], .04, 6, .1, 1)
for x in (-2.4, -1.8, 1.8, 2.4): cyl("Metal", "t", (x, 8.88, .8), .2, .16, 8, .02); bar("Rubber", (x, 9.0, .8), (x, 9.7, .8), .13, 8, True)

start("JunctionUnit", wall=1, dummy=[((0, 5.6, 2.15), (4.6, 3.6, .3), ry(0))], look=dict(Plug=("Metal", [176, 120, 44]), **WALLSTEEL), game="src/server/PowerPlant.luau buildBox", replaces=["Case", "Socket", "Cable", "Plug", "Lamp"], place="box base * CFrame.new(0, 0, -1) * CFrame.Angles(0, pi, 0)",
      note="Boxes A to D. Screen stays.", moving=dict(Plug=dict(pivot=(0, 1.2, 1.2), axis=(0, 1, 0), motion="lifts straight up out of the socket")))
box("Dark", (0, 5.6, .9), (5.4, 4.4, 1.8), .05); ring("Body", "f", 1.8, (-2.85, 3.3, 2.85, 7.9), (-2.31, 3.79, 2.31, 7.41), .55, .06, .3, .1, .04); bolts("f", 2.35, [(s * 2.57, y) for s in (1, -1) for y in (3.95, 5.6, 7.25)], .07)
for s in both(): pl("Body", "r", 2.7, (.15, 3.5, 1.65, 7.7), .1, .04, .16); louvre("Dark", "r", 2.801, (.45, 4.4, 1.35, 6.8), 9, .06); tube("Metal", [(2.0, 3.45, .5), (2.0, .3, .5), (2.0, .3, 0)], .13, 8, .25, 2); box("Dark", (2.0, 2.0, .35), (.44, .2, .6), .03)
box("Dark", (0, 8.0, .9), (1.4, .24, .8), .04)
with at(face("t", 8.1), mv(0, -.9, 0)): prism("Glow", cutc(rect(-.5, -.25, .5, .25), .07), .34, .05)
solid("Dark", [(x, y, z) for x in (-.8, .8) for y, z in ((0, 0), (0, 1.75), (.35, 1.75), (1.1, 1.55), (1.1, 0))], .05); pl("Metal", "t", 1.1, (-.62, .7, .62, 1.52), .06, .02, .1)
for x in (-.8, .8): bolts("r" if x > 0 else "l", x, [(.5, .3), (1.3, .3)], .07)
with group("Plug"):
    with at(mv(0, 1.16, 1.12)): lathe("", [(.36, 0), (.42, .06), (.42, .5), (.3, .62), (.3, .8)], 12, .02); lathe("Dark", [(.3, .8), (.2, .9), (.2, 1.0)], 10, 0)
    for s in both(): tube("Metal", [(.4, 1.35, 1.12), (.62, 1.35, 1.12), (.62, 1.75, 1.12), (.4, 1.75, 1.12)], .04, 5, .08, 1)
    tube("Rubber", [(0, 2.1, 1.12), (0, 2.8, 1.12), (0, 3.4, .9)], .17, 8, .4, 2)

start("ServerDoor", look=dict(Glow=("Neon", [255, 60, 40]), **WALLSTEEL), game="src/server/Room.luau buildServerRoom", replaces=["Door"], place="door.CFrame * CFrame.new(0, -5.5, 0), turned 90 degrees about Y so one face looks into the command room: fit it to the unseen Door part",
      note="8 wide, 11 high, 1.4 deep, the same on both faces. It slides up as now, whole.", moving=dict(Door=dict(pivot=(0, 5.5, 0), axis=(0, 1, 0), motion="the whole prop slides up its Height, 11")))
box("Dark", (0, 5.5, 0), (7.96, 10.96, .8), .04)
for k, q in (("f", 1), ("b", -1)):
    with at(M.Identity(4) if q > 0 else ry(180)):
        for s in both():
            pl("Body", "f", .4, [(.06, 5.7), (1.5, 5.7), (2.1, 6.3), (3.9, 6.3), (3.9, 10.7), (3.6, 10.95), (.06, 10.95)], .22, .06)
            pl("Body", "f", .4, [(.06, .3), (3.9, .3), (3.9, 4.7), (2.1, 4.7), (1.5, 5.3), (.06, 5.3)], .22, .06)
            pl("Metal", "f", .4, [(2.2, 4.82), (3.96, 4.82), (3.96, 6.18), (2.2, 6.18), (1.6, 5.6), (1.6, 5.4)], .3, .05); pl("Dark", "f", .7, (2.5, 5.1, 3.7, 5.9), .02, .008, .1)
            bolts("f", .62, [(3.55, .65), (3.55, 4.35), (3.55, 6.65), (3.4, 10.45), (.4, .65), (.4, 10.6)], .09)
            pl("Dark", "f", .62, [(.7, 7.4), (3.2, 7.4), (3.2, 9.6), (2.8, 10.0), (.7, 10.0)], .02, 0); pl("Body", "f", .64, [(.85, 7.55), (3.05, 7.55), (3.05, 9.5), (2.7, 9.85), (.85, 9.85)], .04, .02)
            for i in range(4): pl("Dark", "f", .62, (.9, 1.2 + i * .5, 3.1, 1.42 + i * .5), .025, .01)
            pl("Glow", "f", .72, (2.65, 5.42, 3.55, 5.5), .012, 0)
        # lock drum over the seam
        with at(mv(0, 5.5, .4)):
            prism("Dark", ngon(1.12, 20), .26, .04); prism("Metal", ngon(.92, 20), .3, .04)
            with at(mv(0, 0, .3)): prism("Dark", ngon(.6, 18), .02, 0); prism("Metal", ngon(.34, 8), .06, .03)
            for i in range(6):
                with at(rz(60 * i), mv(.76, 0, .3)): prism("Dark", rect(-.09, -.1, .09, .1), .03, .01)
            for i in range(3):
                with at(rz(120 * i + 30), mv(0, .46, .32)): prism("Glow", rect(-.12, -.035, .12, .035), .012, 0)
xp("Rubber", [(-.35, 0), (.35, 0), (.35, .1), (-.35, .1)], -3.9, 3.9, 0)

start("ServerCore", look=dict(Core=("Neon", [255, 225, 215]), Ring=("Metal", [118, 120, 120]), Glow=("Neon", [255, 60, 40]), **WALLSTEEL), game="src/server/Room.luau buildServerRoom and src/server/Decor.luau dressServerRoom", replaces=["Core", "CoreCollar", "CorePillar"],
      place="CFrame.new(77, 0, CorePanelPosition.Z), turned so its front looks along -X", note="8.8 across, 13.9 high: it touches the ceiling at 14. Core is the glowing column and keeps the PointLight.",
      moving=dict(Ring=dict(pivot=(0, 7, 0), axis=(0, 1, 0), motion="turns slowly about Y, faster under attack")))
lathe("Dark", [(4.4, 0), (4.4, .35), (4.0, .6), (3.6, .6), (3.4, 1.1), (1.9, 1.4), (1.9, 1.6)], 32, .05)
lathe("Dark", [(1.9, 12.3), (1.9, 12.6), (3.2, 13.0), (3.6, 13.3), (3.6, 13.9)], 32, .05)
with group("Core"): lathe("", [(1.15, 1.4), (1.15, 12.6)], 20, 0)
for y in (3.0, 5.0, 9.0, 11.0): lathe("Dark", [(1.12, y - .1), (1.36, y - .1), (1.36, y + .1), (1.12, y + .1)], 20, .02)
for i in range(8):
    with at(ry(45 * i + 22.5)):
        xp("Body", [(2.9, .55), (3.75, .55), (3.75, 1.5), (3.35, 2.2), (3.35, 11.8), (3.6, 12.6), (3.6, 13.35), (2.9, 13.1), (2.9, 11.9), (3.0, 11.6), (3.0, 2.4), (2.9, 2.1)], -.26, .26, .04)
        pl("Metal", "f", 3.35, (-.14, 2.6, .14, 6.0), .05, .015); pl("Metal", "f", 3.35, (-.14, 8.0, .14, 11.4), .05, .015); pl("Glow", "f", 3.35, (-.05, 6.3, .05, 7.7), .03, 0)
    with at(ry(45 * i)):
        if i % 2 == 0: vent("f", 3.52, (-.8, .72, .8, 1.02), 2, .06, .06)
        for y in (3.2, 10.8): solid("Dark", [(x, y + a, z) for a in (-.22, .22) for x, z in ((-1.12, 2.75), (1.12, 2.75), (-1.24, 3.08), (1.24, 3.08))], .04)
        tube("Rubber", [(.5, 1.0, 2.5), (.5, 2.4, 2.5), (.35, 3.0, 1.35)], .11, 6, .5, 2)
with group("Ring"):
    for y in (6.2, 7.8): lathe("", [(1.75, y - .16), (2.15, y - .16), (2.3, y), (2.15, y + .16), (1.75, y + .16), (1.75, y - .16)], 28, .02)
    for i in range(6):
        with at(ry(60 * i)): box("", (0, 7, 2.02), (.5, 1.5, .3), .04); pl("Dark", "f", 2.17, (-.16, 6.5, .16, 7.5), .02, .006)

start("DishMount", look=dict(Body=("Metal", [126, 128, 124])), game="src/server/RoofDecor.luau dressDish and src/server/Room.luau buildRoof", replaces=["DishBase", "DishColumn", "DishYoke", "Mast"], place="CFrame.new(mast) * CFrame.Angles(0, -pi/2, 0), so the forks stand either side of the dish (mast: roof top at panel x - 14, z - 8)", note="Carries DishHead's middle 13 above its foot.")
lathe("Dark", [(4.2, 0), (4.2, .5), (3.9, .7), (3.9, 1.1), (3.7, 1.2), (1.5, 1.2)], 28, .05)
for i in range(8):
    with at(ry(45 * i)): solid("Body", [(a, y, z) for a in (-.16, .16) for y, z in ((1.15, 1.3), (1.15, 3.5), (1.5, 3.5), (3.4, 1.7), (3.4, 1.3))], .035)
    with at(ry(45 * i + 22.5)): bolts("t", 1.2, [(0, 3.3)], .13, h=.1); bolts("t", .5, [(0, 4.05)], .1, h=.08)
lathe("Body", [(1.5, 1.15), (1.5, 8.2), (1.75, 8.5), (1.75, 8.8)], 20, .04); lathe("Metal", [(1.6, 8.8), (1.95, 8.8), (1.95, 9.3), (1.6, 9.3)], 24, .04); lathe("Dark", [(1.7, 9.3), (1.7, 9.6), (0, 9.6)], 20, .04)
for y in (3.6, 6.0): lathe("Metal", [(1.5, y), (1.6, y + .04), (1.6, y + .22), (1.5, y + .26)], 20, 0)
for s in both(): solid("Body", [(x, y, z) for x, y, z in ((.95, 9.55, -1.0), (1.4, 9.55, -1.0), (.95, 9.55, 1.0), (1.4, 9.55, 1.0), (.95, 13.4, -.5), (1.4, 13.4, -.5), (.95, 13.4, .5), (1.4, 13.4, .5), (.95, 12.4, -.75), (1.4, 12.4, -.75), (.95, 12.4, .75), (1.4, 12.4, .75))], .05); cyl("Dark", "r", (1.38, 13.0, 0), .42, .2, 14, .03); cyl("Metal", "r", (1.56, 13.0, 0), .2, .08, 6, 0)
ring("Dark", "f", 1.4, (-.62, 1.9, .62, 4.4), (-.5, 2.02, .5, 4.28), .2, .03, .1); pl("Body", "f", 1.4, (-.5, 2.02, .5, 4.28), .12, .02); grip("Metal", "f", 1.52, (.3, 2.9), (.3, 3.4), .12, .035)
box("Dark", (1.75, 7.0, 0), (.6, 1.2, .8), .05); tube("Rubber", [(1.8, 7.5, .2), (1.8, 9.9, .2), (.9, 10.6, .2)], .1, 6, .5, 2); tube("Rubber", [(1.8, 6.5, -.1), (1.8, 1.3, -.1)], .1, 6)

start("DishHead", float=1, views=["front", "back"], look=dict(Body=("Metal", [172, 172, 164]), Glow=("Neon", [255, 70, 55])), game="src/server/RoofDecor.luau dressDish and src/server/Room.luau buildRoof", replaces=["Dish", "DishShell", "DishStrut", "DishFeed"],
      place="dish.CFrame * CFrame.Angles(0, -pi/2, 0): the Dish part's +X is this prop's front, -Z. Weld it to the unseen Dish part", note="Origin is the pivot between the mount's forks, not the floor. 16 across. The server turns the Dish part, so it follows.",
      moving=dict(Head=dict(pivot=(0, 0, 0), axis=(0, 0, 1), motion="the whole prop turns with the Dish part")))
with at(mv(0, 0, .55), rx(90)):                           # bowl along +Z: local Y is the look direction
    bowl = lambda r: .035 * r * r
    lathe("Body", [(0, 0), (1.4, bowl(1.4)), (2.9, bowl(2.9)), (4.4, bowl(4.4)), (5.8, bowl(5.8)), (7.1, bowl(7.1)), (7.9, bowl(7.9))][::-1], 36, 0)
    lathe("Body", [(1.0, -.12), (2.9, bowl(2.9) - .14), (4.4, bowl(4.4) - .14), (5.8, bowl(5.8) - .14), (7.1, bowl(7.1) - .14), (7.9, bowl(7.9) - .1)], 36, 0)
    PROPS["DishHead"]["prims"][-1].planes = []           # a bowl, not a solid: it hides nothing
    lathe("Metal", [(7.84, bowl(7.9) - .14), (8.0, bowl(7.9) - .14), (8.0, bowl(7.9) + .1), (7.84, bowl(7.9) + .1)], 36, .02)
    for i in range(12):
        with at(ry(30 * i)):
            solid("Metal", [(a, y, z) for a in (-.07, .07) for y, z in ((-.7, 1.0), (.0 - .08, 1.0), (bowl(4.4) - .12, 4.4), (bowl(4.4) - .55, 4.4))], 0); solid("Metal", [(a, y, z) for a in (-.05, .05) for y, z in ((bowl(4.4) - .55, 4.4), (bowl(4.4) - .12, 4.4), (bowl(7.6) - .12, 7.6), (bowl(7.6) - .24, 7.6))], 0)
            for a, c in ((1.4, 2.9), (2.9, 4.4), (4.4, 5.8), (5.8, 7.1), (7.1, 7.8)): bar("Dark", (0, bowl(a) + .005, a), (0, bowl(c) + .005, c), .025, 3)
    lathe("Metal", [(4.3, bowl(4.4) - .5), (4.5, bowl(4.4) - .5), (4.5, bowl(4.4) - .3), (4.3, bowl(4.4) - .3)], 28, 0)
    lathe("Dark", [(.0, -.9), (1.15, -.9), (1.15, -.55), (1.0, -.1)], 18, .04)
    # feed on three legs
    F = 5.9
    for i in range(3):
        with at(ry(120 * i + 28)): bar("Metal", (0, bowl(6.4), 6.4), (0, F - .1, .42), .11, 6)
    lathe("Dark", [(.0, F - .7), (.22, F - .7), (.4, F - .2), (.5, F - .1), (.5, F + .45), (.3, F + .6), (0, F + .6)], 14, .03)
    lathe("Metal", [(.5, F), (.58, F + .03), (.58, F + .2), (.5, F + .23)], 14, 0)
    with at(face("t", F + .6)): prism("Glow", ngon(.24, 10), .22, .05)
    lathe("Metal", [(.75, .03), (.62, .3), (.34, .7), (.34, 1.4), (.0, 1.5)], 16, .02)
box("Dark", (0, 0, .0), (1.8, 1.1, .9), .06); cyl("Metal", "r", (-.95, 0, 0), .26, 1.9, 12, 0); box("Body", (0, -.2, -1.3), (1.4, 1.2, 1.7), .07, .15); louvre("Dark", "b", -2.151, (-.45, -.5, .45, .2), 5, .06)

start("AntennaMast", look=dict(Body=("Metal", [126, 128, 124]), Glow=("Neon", [255, 70, 55])), game="src/server/RoofDecor.luau dressTowers", replaces=["MastLeg", "MastBrace", "MastDiagonal", "Beacon"], place="CFrame.new(x, top, z)", note="20.9 high, 2.4 square at the foot. Glow is the beacon.")
for s in both():
    for q in (1, -1):
        bar("Metal", (1.0, .1, q * 1.0), (1.0, 19.6, q * 1.0), .11, 6); box("Dark", (1.0, .06, q * 1.0), (.5, .12, .5), .02); bolts("t", .12, [(1.15, q * 1.15)], .06, h=.06)
LV = 6; H = 19.4 / LV
for l in range(LV):
    y0 = .3 + H * l
    for i in range(4):
        with at(ry(90 * i)):
            g = 1 if (l + i) % 2 else -1
            bar("Metal", (-g, y0, 1.0), (g, y0 + H, 1.0), .05, 4); bar("Dark", (-1, y0 + H - .02, 1.0), (1, y0 + H - .02, 1.0), .065, 4)
box("Dark", (0, 19.72, 0), (2.3, .1, 2.3), .02)
for z, y in ((1.12, 17.0), (1.12, 13.6)):                 # drum aerials
    with at(mv(.0, y, z), rx(90)): lathe("Body", [(.0, .0), (.5, 0), (.85, .25), (.85, .62), (.7, .66), (0, .7)], 18, .03)
for i in (1, 2, 3):                                       # sector panels
    with at(ry(90 * i)): box("Body", (0, 15.6, 1.32), (.55, 2.4, .26), .04); box("Dark", (0, 15.0, 1.12), (.2, .16, .3), 0); box("Dark", (0, 16.2, 1.12), (.2, .16, .3), 0)
for x, h in ((-.7, .9), (.7, .7)): bar("Dark", (x, 19.7, -.7), (x, 19.7 + h, -.7), .03, 4, True)
box("Dark", (0, 1.4, 1.2), (1.1, 1.6, .5), .04, .08); pl("Body", "f", 1.45, (-.42, .75, .42, 2.05), .05, .02, .08); bar("Rubber", (.35, 2.2, 1.1), (.35, 16.4, 1.1), .06, 5); bar("Rubber", (.18, 2.2, 1.1), (.18, 13.0, 1.1), .06, 5)
with at(mv(0, 19.76, 0)): lathe("Dark", [(.42, 0), (.42, .22), (.34, .28)], 12, .02); lathe("Glow", [(.32, .26), (.32, .86), (.22, 1.02), (0, 1.08)], 12, 0)
for i in range(4):
    with at(ry(90 * i + 45), mv(0, 19.76, 0)): tube("Metal", [(0, .2, .42), (0, 1.1, .42), (0, 1.14, 0)], .025, 4, .1, 1)


# ================================================================ group 3: the yard
YARD = dict(Body=("Metal", [84, 90, 76]))
YG = "src/server/Outside.luau "

start("FloodlightMast", look=dict(Glow=("Neon", [255, 236, 200]), **YARD), game=YG + "floodMast", replaces=["FloodMast", "FloodHead"], place="CFrame.new(x, 0, z)", note="26.9 high. The lamps look down towards the front. Put the SpotLight in an unseen part at (0, 26, 0), or in the Glow mesh facing down.")
box("Concrete", (0, .3, 0), (3.2, .6, 3.2), .08); box("Dark", (0, .68, 0), (1.9, .16, 1.9), .03); corners("t", .76, (-.95, -.95, .95, .95), .2, r=.1, )
lathe("Body", [(.62, .74), (.5, 9.0)], 12, 0); lathe("Metal", [(.5, 8.9), (.6, 8.95), (.6, 9.35), (.5, 9.4)], 12, .02)
lathe("Body", [(.44, 9.3), (.34, 17.4)], 12, 0); lathe("Metal", [(.35, 17.3), (.44, 17.35), (.44, 17.7), (.35, 17.75)], 12, .02); lathe("Body", [(.3, 17.7), (.22, 25.4)], 12, 0)
for i in range(4):
    with at(ry(90 * i + 45)): solid("Dark", [(a, y, z) for a in (-.06, .06) for y, z in ((.76, .5), (.76, 1.05), (2.2, .6), (2.2, .4))], .01)
pl("Dark", "f", .55, (-.3, 2.6, .3, 4.0), .1, .03, .08); box("Dark", (0, 5.4, .75), (1.1, 1.5, .5), .05, .1); pl("Body", "f", 1.0, (-.42, 4.78, .42, 6.02), .05, .02, .08)
for i in range(16): bar("Metal", (-.38 - .28, 7.2 + i * 1.12, 0), (.66, 7.2 + i * 1.12, 0), .035, 4)
tube("Rubber", [(.2, 6.1, .75), (.2, 6.7, .75), (.2, 7.2, .5), (.2, 24.6, .24)], .05, 5, .2, 1)
box("Dark", (0, 25.45, 0), (.9, .3, .9), .04); box("Metal", (0, 25.75, .0), (4.6, .3, .3), .04); box("Metal", (0, 25.2, .0), (3.4, .22, .22), .03)
for x in (-1.75, 1.75): bar("Metal", (x * .9, 25.2, 0), (x, 25.7, 0), .06, 5); bar("Dark", (0, 24.0, 0), (x * .85, 25.2, 0), .06, 5)
for x in (-1.75, -.58, .58, 1.75):
    with at(mv(x, 25.95, .3), rx(38)):
        solid("Dark", [(a * w, b * w, z) for a in (-1, 1) for b in (-1, 1) for w, z in ((.34, -.36), (.52, .28), (.52, .5))], .04)
        with at(mv(0, 0, 0)): pl("Glow", "f", .49, (-.42, -.42, .42, .42), .03, 0, .08)
        for i in range(4): box("Dark", (-.27 + i * .18, 0, -.42), (.05, .6, .3), 0)
        box("Dark", (0, .56, .56), (1.04, .05, .5), .01)
        for s in (1, -1): box("Metal", (s * .55, -.1, 0), (.05, .7, .16), 0)

start("FenceSection", views=["front", "back"], look=YARD, game=YG + "fence", replaces=["Fence", "FenceRail", "FencePost"], place="every 8 studs along a run, CFrame.new(x, 0, z), turned a quarter for the sides", note="Middle to middle 8: the right post belongs to the next section, so close each run with a FencePost. Front is outwards; 9 high with the wire. Mesh is real rods, no texture.")
def post(x):
    box("Body", (x, 3.9, 0), (.44, 7.8, .44), .05); box("Concrete", (x, .1, 0), (1.2, .2, 1.2), .03); box("Dark", (x, .24, 0), (.8, .1, .8), .01)
    solid("Body", [(x + a, y, z) for a in (-.1, .1) for y, z in ((7.6, -.18), (7.6, .18), (8.95, .95), (8.95, 1.1))], .01)
    for y in (1.0, 3.8, 6.8): box("Metal", (x, y, .24), (.6, .2, .12), .01)
post(-4)
for y in (.62, 4.0, 7.35): box("Body", (0, y, .1), (7.56, .16, .16), .015)
for i in range(38): x = -3.7 + i * .2; box("Metal", (x, 4.0, .2), (.045, 6.7, .045), 0)
for i in range(9): box("Metal", (0, 1.05 + i * .73, .245), (7.6, .06, .045), 0)
for y, z in ((7.95, .42), (8.35, .66), (8.8, .93)):
    bar("Metal", (-4, y, z), (4, y, z), .028, 4)
    for i in range(12):
        x = -3.7 + i * .67; bar("Metal", (x - .07, y - .1, z - .06), (x + .07, y + .1, z + .06), .016, 3)
start("FencePost", look=YARD, game=YG + "buildFence", replaces=["FencePost"], place="end of a run and at corners")
post(0)

start("Barrier", look=dict(Accent=("SmoothPlastic", [176, 142, 62])), game=YG + "buildYard", replaces=[], place="new: rows by the gate and the garage mouth", note="Concrete road block, 8 long, 3.6 high; set end to end every 8.1.")
PR = [(-1.15, 0), (1.15, 0), (1.15, .35), (.62, 1.15), (.4, 3.45), (.28, 3.6), (-.28, 3.6), (-.4, 3.45), (-.62, 1.15), (-1.15, .35)]
xp("Concrete", PR, -3.95, 3.95, .06)
for s in (1, -1):
    for x in (-2.4, 2.4): box("Dark", (x, .16, s * 1.0), (1.2, .33, .34), 0)
    k = "f" if s > 0 else "b"
    with at(M.Identity(4) if s > 0 else ry(180), mv(0, 2.3, .505), rx(-5.5)):
        for i in range(7): x = -2.55 + i * .75; prism("Accent", [(x, -.3), (x + .36, -.3), (x + .72, .3), (x + .36, .3)], .012, 0)
        for x in (-3.3, 3.3): prism("Metal", cutc(rect(x - .34, -.55, x + .34, .55), .08), .05, .02); [prism("Dark", [(x + p[0], yy + p[1]) for p in ngon(.07, 6)], .1, 0) for yy in (-.38, .38)]
for x in (-1.6, 1.6): tube("Metal", [(x - .32, 3.5, 0), (x - .32, 3.95, 0), (x + .32, 3.95, 0), (x + .32, 3.5, 0)], .06, 6, .12, 2)
for s in both():
    for y in (.95, 2.7): box("Metal", (3.98, y, 0), (.14, .16, .4), .02)

start("GateArm", look=dict(Arm=("Metal", [186, 182, 168]), Glow=("Neon", [255, 60, 40]), Accent=("SmoothPlastic", [160, 44, 32]), **YARD), game=YG + "buildFence", replaces=["GateArm"], place="CFrame.new(102.6, 0, 38), turned so the arm lies along the gate line", note="The arm shows shut, lying towards the viewer's right, 13 long.",
      moving=dict(Arm=dict(pivot=(0, 3.4, .75), axis=(0, 0, 1), motion="lifts 0 to 85 degrees about Z")))
box("Concrete", (0, .1, 0), (2.2, .2, 1.8), .03); box("Body", (0, 2.1, 0), (1.5, 3.8, 1.1), .08, .15); box("Dark", (0, 4.06, 0), (1.7, .2, 1.3), .05)
pl("Dark", "f", .55, (-.5, .5, .5, 2.4), .04, .02, .1); latch("f", .59, (.3, 1.5), .18, .3); louvre("Dark", "b", -.551, (-.45, 1.0, .45, 2.4), 6, .05); cyl("Metal", "f", (0, 3.4, .55), .4, .12, 14, .02)
lathe("Glow", [(.2, 4.14), (.2, 4.5), (.12, 4.58), (0, 4.6)], 12, 0)
with group("Arm"), at(mv(0, 3.4, .75)):
    cyl("Dark", "f", (0, 0, -.08), .3, .34, 12, .03); box("Dark", (-1.3, 0, .02), (1.1, .9, .36), .05); box("Dark", (-.4, 0, .02), (1.2, .3, .2), .02)
    solid("", [(x, y, z) for x, h in ((.2, .26), (13.0, .15)) for y in (-h, h) for z in (-.09, .13)], .02)
    for i in range(6): x = 1.6 + i * 2; h = .274 - (x - .2) * .0086; [solid("Accent", [(x + a, y, z) for a, hh in ((0, h), (.95, h - .008)) for y in (-hh, hh) for z in (-.1, .14)], 0)]
    box("Rubber", (12.98, 0, .02), (.12, .4, .3), .02)

start("GuardBooth", views=["front", "side", "flat"], look=dict(Window=("Neon", [150, 120, 70]), Glow=("Neon", [255, 190, 110]), Body=("Metal", [96, 98, 86])), game=YG + "buildFence and src/server/Doors.luau buildGuardHut", replaces=["GuardHut", "HutRoof", "HutWindow", "HutWall", "HutDesk"],
      place="CFrame.new(96, 0, 31) * CFrame.Angles(0, pi, 0): keep the HutWall and HutDesk parts unseen as colliders", note="Hollow, 9 by 10, 0.5 walls and the same doorway as Doors.luau (left of the front, 4 wide, 6.9 high); the door leaf stays theirs. Window is the lit pane: rename it HutWindow so it goes black.")
for z in (-4.75, ): box("Body", (0, 4.6, z), (9, 8.8, .5), 0)
box("Body", (4.25, 4.6, 0), (.5, 8.8, 9), 0)
for z in (-3.25, 3.25): box("Body", (-4.25, 4.6, z), (.5, 8.8, 2.5), 0)
box("Body", (-4.25, 7.95, 0), (.5, 2.1, 4), 0)
box("Body", (0, 2.2, 4.75), (9, 4.0, .5), 0); box("Body", (0, 7.95, 4.75), (9, 2.1, .5), 0)
for s in both(): box("Body", (3.75, 5.55, 4.75), (1.5, 2.7, .5), 0)
box("Dark", (0, .1, 0), (9.3, .2, 10.3), .03)
box("Dark", (0, 9.3, 0), (10.4, .6, 11.4), .08, .2); box("Metal", (0, 9.66, 0), (9.6, .12, 10.6), .03)
for s in both():                                          # corner posts and armour skirts
    for q in (1, -1): box("Dark", (4.42, 4.6, q * 4.92), (.5, 8.8, .5), .06)
ring("Dark", "f", 5.0, (-3.35, 3.95, 3.35, 7.15), (-2.95, 4.3, 2.95, 6.85), .3, .05, .18, .3); bolts("f", 5.3, [(x, y) for y in (4.12, 7.0) for x in (-2.6, 0, 2.6)], .07)
with group("Window"): pl("", "f", 4.72, (-3.0, 4.2, 3.0, 6.9), .06, 0)
for x in (-1.0, 1.0): box("Dark", (x, 5.57, 4.95), (.14, 2.6, .3), .02)
solid("Dark", [(x, y, z) for x in (-3.5, 3.5) for y, z in ((7.2, 4.95), (7.42, 4.95), (7.2, 6.1), (7.12, 6.1), (7.1, 4.95))], .02)
for a, b_ in ((-4.05, -.08), (.08, 4.05)): pl("Body", "f", 5.0, (a, .5, b_, 3.7), .16, .05, .2); corners("f", 5.16, (a, .5, b_, 3.7), .24, r=.07)
for s in (-1, 1): pl("Body", "r", 4.5, (min(s * .1, s * 4.5), .5, max(s * .1, s * 4.5), 3.7), .16, .05, .2); corners("r", 4.66, (min(s * .1, s * 4.5), .5, max(s * .1, s * 4.5), 3.7), .24, r=.07)
box("Dark", (4.95, 6.3, -1.8), (.9, 1.8, 2.6), .08); vent("r", 5.4, (-2.9, 5.6, -.7, 7.0), 7, .1, .06)
tube("Metal", [(4.7, 5.4, -1.2), (4.7, 4.2, -1.2), (4.4, 4.2, -1.2)], .08, 6, .15, 1)
for z in (-2.13, 2.13): box("Dark", (-4.3, 3.6, z), (.72, 6.8, .26), .03)
box("Dark", (-4.3, 7.03, 0), (.72, .26, 4.52), .03); box("Dark", (-4.75, 8.0, 0), (.4, .3, 1.2), .05); pl("Glow", "d", 7.85, (-4.9, -.5, -4.6, .5), .02, 0)
box("Dark", (2.9, 2.85, -2.0), (2.2, .2, 5.0), .03); box("Dark", (3.6, 1.45, -3.9), (.7, 2.6, 1.0), .03); box("Dark", (3.6, 1.45, 0), (.7, 2.6, .6), .03)
for x, h in ((3.4, 2.4), (2.7, 1.5)): bar("Dark", (x, 9.7, -4.0), (x, 9.7 + h, -4.0), .05, 5, True)
box("Body", (2.4, 10.1, 1.5), (2.0, .8, 1.6), .08, .15); vent("t", 10.5, (1.7, .95, 3.1, 2.05), 5, .06, .06)
with at(mv(-3.2, 9.7, 4.6)): cyl("Dark", "t", (0, 0, 0), .12, .5, 8, 0); box("Dark", (0, .7, .15), (.5, .45, .9), .05); cyl("Metal", "f", (0, .7, .6), .16, .06, 10, .01)
# ================================================================ build
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
LOOK = dict(Body=("Metal", [74, 78, 66]), Dark=("Metal", [38, 40, 43]), Metal=("Metal", [118, 120, 120]), Accent=("SmoothPlastic", [158, 138, 100]),
            Rubber=("SmoothPlastic", [22, 23, 24]), Glow=("Neon", [255, 170, 70]), Concrete=("Concrete", [126, 123, 114]), Glass=("Glass", [150, 190, 190]), Water=("Glass", [28, 120, 124]))
SHINE = dict(Body=(.3, .52), Dark=(.35, .5), Metal=(.85, .38), Accent=(.1, .55), Rubber=(0, .75), Glow=(0, .4), Concrete=(0, .9), Glass=(0, .05), Water=(0, .1))
CLEAR = dict(Glass=.75, Water=.15)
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
    info[prop] = dict(file=dict(water="props2_water.glb", machines="props2.glb")[PROPS[prop]["set"]], triangles=t, size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **ex, meshes=meshes)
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
    for key, fn in (("water", "props2_water.glb"), ("machines", "props2.glb")):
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
    T, cols = [], 6
    for prop in info:
        vs = PROPS[prop]["info"].get("views", ["front"]); im = bpy.data.images.load(os.path.join(OUT, "renders", f"{prop}_{vs[0]}.png"))
        p = np.empty(RX * RY * 4, np.float32); im.pixels.foreach_get(p); p = p.reshape(RY, RX, 4); T.append((p[::2, ::2] + p[1::2, ::2] + p[::2, 1::2] + p[1::2, 1::2]) / 4)
    while len(T) % cols: T.append(np.full_like(T[0], .3)); T[-1][..., 3] = 1
    A = np.concatenate([np.concatenate(T[i:i + cols], 1) for i in range(0, len(T), cols)][::-1], 0)
    im = bpy.data.images.new("sheet", A.shape[1], A.shape[0]); im.pixels.foreach_set(A.ravel()); im.filepath_raw = os.path.join(OUT, "renders", "sheet_" + "_".join(SETS) + ".png"); im.file_format = "PNG"; im.save()
