"""The shape tools and the picture studio of assets/props3, as a module, for the sets made after it.

    import os, sys
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
    from shapes import *
    here(__file__)
    start("Crate", game="src/server/Basement.luau dressFood", replaces=["Stores"], place="CFrame.new(...)")
    box("Body", (0, 1, 0), (2, 2, 2), .05)
    build("basement")

Run: python build_x.py -- [norender | quick] [only=Crate,Drum] [views=front,back] [prof] [spp=24]
Writes <set>.glb, parts.json and renders/.

Written in studs with Y up, X to the viewer's right and the front of the prop
towards +Z. The whole prop is then turned half round, so that in the files, and
in the game, the front faces -Z and what was on the viewer's right is at -X.

Every shape is a small closed solid with a chamfered edge. Big faces keep their
own flat normal and the chamfer blends between them (what weighted normals do).
Faces that lie wholly inside or against another solid are thrown away.

start() takes: look (colours by layer), views, dummy (stand-ins for the game's own
screens), wall (its back lies on a wall), float (it hangs, nothing on the floor),
moving (pieces made in group("Name") that turn or slide), note.
"""
import bpy, bmesh, sys, math, os, json
from collections import defaultdict
from contextlib import contextmanager
from mathutils import Vector as V, Matrix as M
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat  # Blender 3 to 5

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = None
def here(file):
    """Where this set's files go: beside its script."""
    global OUT
    OUT = os.path.dirname(os.path.abspath(file))
PI, D = math.pi, math.radians
opt = lambda k: next((a[len(k) + 1:].split(",") for a in ARGS if a.startswith(k + "=")), None)
ONLY, VIEWS = opt("only"), opt("views")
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
            low = {tuple(round(c, 5) for c in p[i][:2]) + tuple(round(c, 3) for c in n[i]): i for i in range(k) if abs(p[i].z - (t - b)) < 1e-4}   # loose: a long one is only so exact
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
    if look[0] == "Neon": compat.plug(b, "Emission").default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 3
    if name in CLEAR: b.inputs["Alpha"].default_value = 1 - CLEAR[name]
    return m, look
# ================================================================ build
def build(name):
    """Makes the meshes of every prop, writes <name>.glb and parts.json, and takes the pictures."""
    file = name + ".glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    info, total = {}, 0
    for prop in ORDER:
        if ONLY and prop not in ONLY: continue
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
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); compat.auto_smooth(me)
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
        info[prop] = dict(file=file, triangles=t, size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **ex, meshes=meshes)
        print(f"{prop:20s} {t:6d} tris  size {info[prop]['size']}  hidden faces cut {cut}  " + " ".join(f"{k.split('_')[1]}:{m['triangles']}" for k, m in meshes.items()))
        fg = fights(prims)
        if "prof" in ARGS and t > 100:
            src = open(sys.argv[0]).read().split("\n"); by = defaultdict(int)
            for q in prims: by[q.line] += sum(len(f) - 2 for f in q.f)
            for ln, c in sorted(by.items(), key=lambda z: -z[1])[:34]: print(f"     {c:5d}  {src[ln - 1].strip()[:110]}")
        if fg: print("  COPLANAR", len(fg), fg[:8])
    print("TOTAL", total)
    if not ONLY:
        path = os.path.join(OUT, "parts.json"); old = json.load(open(path))["props"] if os.path.exists(path) else {}
        allp = {**{k: v for k, v in old.items() if k in ORDER}, **info}; allp = {k: allp[k] for k in ORDER if k in allp}
        json.dump(dict(convention="Same as assets/props/parts.json. Studs, Roblox axes: +X right, +Y up, the front faces -Z. Origin on the floor under the middle, or for wall props the middle of the back at the prop's own foot, unless 'note' says otherwise. A mesh goes at propCFrame * CFrame.new(center). Each GLB holds every mesh about its own prop's origin, so the props overlap there. Studio's importer turns a GLB half round about Y: turn each part back with [[-1,0,0],[0,1,0],[0,0,-1]]. 'place' says where a prop goes in terms of the current game code. 'moving' lists the pieces that move: turn or slide those meshes about 'pivot' along 'axis', both from the prop's origin.",
                       totalTriangles=sum(v["triangles"] for v in allp.values()), props=allp), open(path, "w"), indent=1)
        bpy.ops.object.select_all(action="DESELECT")
        for o in scene.objects:
            if o.type == "MESH": o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, file), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    if "norender" in ARGS: return info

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
    scene.render.engine = "CYCLES"; scene.cycles.samples = int((opt("spp") or [20 if quick else 48])[0]); scene.cycles.use_denoising = True
    try:
        pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
        for dv in pr.devices: dv.use = True
        scene.cycles.device = "GPU"
    except Exception as e: print("cpu render", e)
    compat.filmic(scene, .55)
    R = scene.render; RX, RY = (700, 600) if quick else (1050, 900); R.resolution_x, R.resolution_y = RX, RY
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
