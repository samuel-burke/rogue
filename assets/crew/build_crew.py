"""Builds the crew suit: rigid pieces for a hidden R15 rig, plus preview renders.

Run: Blender -b -P build_crew.py -- <outdir> [norender | quick]

All shape data is in Roblox axes and studs, relative to the centre of the
piece's own body part: +X right, +Y up, front is -Z. Blender gets (x, -z, y);
glTF export with Y up gives the game coordinates back.

How it works: every body part has a smooth parametric surface (Surf). A point
on it is addressed by s (studs around, 0 = front centre, + towards +X) and
v (studs along). Plates, straps, seams and light strips are outlines drawn in
(s, v) and raised from that surface, so everything follows the body exactly.
Every vertex carries an exact normal, so bevels shade cleanly.
"""
import bpy, sys, math, os, json
from bisect import bisect_right
from mathutils import Vector as V, Matrix as M
from mathutils.geometry import delaunay_2d_cdt

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__))
PI = math.pi
to_bl = lambda p: V((p[0], -p[2], p[1]))

# ------------------------------------------------------------ part data
H = dict(UpperTorso=1.6, LowerTorso=.4, UpperArm=1.169, LowerArm=1.052, Hand=.3,
         UpperLeg=1.217, LowerLeg=1.193, Foot=.3, Head=1.2)
SHOULDER_X, HIP_X = .78, .30
SHOULDER_Y = .53            # on the upper torso
ARM_PIVOT = H["UpperArm"] / 2 - .35

# ------------------------------------------------------------ helpers
def hermite(tab, x):
    """Smooth, non-overshooting lookup of a row of values in [(x, v...), ...]."""
    if x <= tab[0][0]: return tab[0][1:]
    if x >= tab[-1][0]: return tab[-1][1:]
    i = bisect_right([r[0] for r in tab], x) - 1
    a, b = tab[i], tab[i + 1]; h = b[0] - a[0]; t = (x - a[0]) / h
    out = []
    for k in range(1, len(a)):
        def slope(j):
            d = lambda m: (tab[m+1][k] - tab[m][k]) / (tab[m+1][0] - tab[m][0])
            if j == 0: return d(0)
            if j == len(tab) - 1: return d(j - 1)
            p, q = d(j - 1), d(j)
            return 0 if p * q <= 0 else 2 * p * q / (p + q)
        out.append((2*t**3-3*t*t+1)*a[k] + (t**3-2*t*t+t)*h*slope(i)
                   + (3*t*t-2*t**3)*b[k] + (t**3-t*t)*h*slope(i+1))
    return out

def spow(c, e): return math.copysign(abs(c) ** e, c)
def bump(x, w): return math.exp(-(x / w) ** 2)
def span(a, b, n): return [a + (b - a) * i / n for i in range(n + 1)]

class Surf:
    """Stacked rounded sections. tab rows: v, y, half width, front depth, back depth, squareness.
    top/bot: height of a dome added past the first and last station (v keeps running as arc length)."""
    def __init__(self, tab, top=0, bot=0, disp=None):
        self.tab = sorted(tab); self.top, self.bot, self.disp = top, bot, disp
        a = max(r[2] for r in tab); d = max((r[3] + r[4]) / 2 for r in tab)
        n = 256; acc = [0]; self.k = n
        for i in range(n):
            t0, t1 = PI * i / n, PI * (i + 1) / n
            acc.append(acc[-1] + math.hypot(a * (math.sin(t1) - math.sin(t0)), d * (math.cos(t1) - math.cos(t0))))
        self.acc, self.L = acc, acc[-1]
        self.v0, self.v1 = self.tab[0][0], self.tab[-1][0]
    def th(self, s):
        s = (s + self.L) % (2 * self.L) - self.L; m = abs(s)
        i = min(bisect_right(self.acc, m) - 1, self.k - 1)
        return math.copysign(PI / self.k * (i + (m - self.acc[i]) / (self.acc[i+1] - self.acc[i])), s)
    def raw(self, s, v):
        th = self.th(s); sc, dy = 1, 0
        if v > self.v1 and self.top: ph = min((v - self.v1) / self.top, PI/2); sc, dy = math.cos(ph), self.top * math.sin(ph)
        if v < self.v0 and self.bot: ph = min((self.v0 - v) / self.bot, PI/2); sc, dy = math.cos(ph), -self.bot * math.sin(ph)
        y, a, f, b, n = hermite(self.tab, v)
        e = 2 / n; c = math.cos(th)
        return V((sc * a * spow(math.sin(th), e), y + dy, -sc * (f if c > 0 else b) * spow(c, e)))
    def nrm(self, f, s, v, e=.004):
        du = f(s + e, v) - f(s - e, v); dv = f(s, v + e) - f(s, v - e)
        n = dv.cross(du)
        return n.normalized() if n.length > 1e-9 else V((0, 1 if v > 0 else -1, 0))
    def base(self, s, v):
        p = self.raw(s, v)
        if self.disp:
            h = self.disp(self.th(s), v)
            if h: p = p + self.nrm(self.raw, s, v) * h
        return p
    def at(self, s, v, h=0):
        n = self.nrm(self.base, s, v)
        return self.base(s, v) + n * h, n
    @property
    def side(self): return self.L / 2

class Func(Surf):
    """Any surface given as a function (s, v) -> point; must be wound like Surf."""
    def __init__(self, fn): self.base = fn; self.L = 1

class Geo:
    def __init__(self): self.v, self.n, self.f, self.under = [], [], [], set()
    def add(self, p, n): self.v.append(V(p)); self.n.append(V(n)); return len(self.v) - 1
    def quads(self, r0, r1, wrap=True):
        n = len(r0)
        for i in range(n if wrap else n - 1):
            j = (i + 1) % n; self.f.append((r0[i], r0[j], r1[j], r1[i]))
    def body(self, S, rows, seg):
        """The full closed surface; the first and last rows close at a point."""
        rows = sorted(rows); rings = []
        for v in rows:
            rings.append([self.add(*S.at(2 * S.L * i / seg, v)) for i in range(seg)])
        for a, b in zip(rings, rings[1:]): self.quads(b, a)
        for r, v, up in ((rings[0], rows[0], -1), (rings[-1], rows[-1], 1)):
            c = self.add(sum((self.v[i] for i in r), V()) / seg + V((0, up * .004, 0)), (0, up, 0))
            for i in range(seg):
                j = (i + 1) % seg
                self.f.append((r[i], r[j], c) if up < 0 else (r[j], r[i], c))
    def plate(self, S, pts, t=.03, bev=.012, r=.04, sink=.02, gap=.12, h0=0, soft=1, crown=0):
        """Raise the outline pts [(s, v[, corner radius])] by t, with a rounded edge."""
        gap = min(gap * 1.25, max(gap, .2))                                 # overall fineness
        lp = rounded(pts, r, gap)
        ar = sum(a[0]*b[1] - b[0]*a[1] for a, b in zip(lp, lp[1:] + lp[:1]))
        if ar < 0: lp.reverse()
        n = len(lp); out = []
        for i in range(n):
            d0 = (lp[i] - lp[i-1]).normalized(); d1 = (lp[(i+1) % n] - lp[i]).normalized()
            a, b = V((d0.y, -d0.x)), V((d1.y, -d1.x)); m = (a + b).normalized()
            out.append((m, m / max(.5, m.dot(a))))
        def ring(ins, h, tilt):
            ids = []
            for q, (m, k) in zip(lp, out):
                p = q - k * ins; P, N = S.at(p.x, p.y, h0 + h)
                o = S.at(p.x + m.x*.01, p.y + m.y*.01, h0 + h)[0] - P
                o = (o - N * o.dot(N)).normalized()
                ids.append(self.add(P, (N * (1 - tilt) + o * tilt).normalized()))
            return ids
        r0 = ring(0, -sink, 1); r2 = ring(bev * soft, t, .12) if t > .026 else None
        if r2: r1 = ring(0, t - bev, .92); self.quads(r1, r0); self.quads(r2, r1)
        else: r2 = ring(bev * soft, t, .15); self.quads(r2, r0)              # thin pieces: one soft slope
        inner = [q - k * bev * soft for q, (m, k) in zip(lp, out)]
        self.fill(S, inner, r2, h0 + t, gap, crown)
        # closing face underneath, out of sight
        co, _, tr, *_ = delaunay_2d_cdt([V(q) for q in lp], [], [list(range(n))], 1, 1e-6)
        if len(co) == n:
            for a in tr: self.under.add(len(self.f)); self.f.append(tuple(r0[i] for i in a))
    def fill(self, S, loop, ids, h, gap, crown=0):
        xs = [q.x for q in loop]; ys = [q.y for q in loop]; n = len(loop); extra = []
        def dist(p):
            best = 9
            for a, b in zip(loop, loop[1:] + loop[:1]):
                d = b - a; k = max(0, min(1, (p - a).dot(d) / max(d.dot(d), 1e-12))); best = min(best, (p - a - d * k).length)
            return best
        def inside(p):
            c = False
            for a, b in zip(loop, loop[1:] + loop[:1]):
                if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x: c = not c
            return c
        w, hh = max(xs) - min(xs), max(ys) - min(ys)
        nx, ny = max(1, round(w / gap)), max(1, round(hh / gap))
        for j in range(ny + 1):
            for i in range(nx + 1):
                p = V((min(xs) + w * i / nx, min(ys) + hh * j / ny))
                if inside(p) and dist(p) > gap * .42: extra.append(p)
        co, _, tr, orig, *_ = delaunay_2d_cdt([V(q) for q in loop] + extra, [], [list(range(n))], 1, 1e-6)
        m = {}
        for i, c in enumerate(co):
            o = [k for k in orig[i] if k < n]
            m[i] = ids[o[0]] if o else self.add(*S.at(c.x, c.y, h + crown * min(1, dist(c) / .1)))
        for a in tr: self.f.append(tuple(m[i] for i in reversed(a)))
    def strip(self, S, path, w, **kw):
        """A band of width w along a path in (s, v)."""
        P = [V(p) for p in path]; L, R = [], []
        for i, p in enumerate(P):
            d = (P[min(i+1, len(P)-1)] - P[max(i-1, 0)]).normalized(); q = V((-d.y, d.x)) * w / 2
            L.append(p + q); R.append(p - q)
        kw.setdefault("r", w * .3)
        self.plate(S, L + R[::-1], **kw)
    def band(self, S, v0, v1, t=.02, bev=.01, seg=28, sink=.015, wav=None):
        """A closed ring around the body between two heights."""
        rs = []
        for v, h, k in ((v0, -sink, -.9), (v0+bev, t, -.35), (v1-bev, t, .35), (v1, -sink, .9)):
            r = []
            for i in range(seg):
                s = 2 * S.L * i / seg; dv = wav(S.th(s)) if wav else 0
                P, N = S.at(s, v + dv, h); T = (S.at(s, v + dv + .01, h)[0] - P); T = (T - N * T.dot(N)).normalized()
                r.append(self.add(P, (N * (1 - abs(k)) + T * k).normalized()))
            rs.append(r)
        for a, b in zip(rs, rs[1:] + rs[:1]): self.quads(b, a)
    def tube(self, path, rad, seg=8, flat=1, side=V((0, 0, 1)), cap=.6):
        """Tapered tube with domed ends; flat squashes it across `side`."""
        P = [V(p) for p in path]
        d0, d1 = (P[1]-P[0]).normalized(), (P[-1]-P[-2]).normalized()
        P = [P[0] - d0*rad[0]*cap] + P + [P[-1] + d1*rad[-1]*cap]; rad = [rad[0]*.6] + list(rad) + [rad[-1]*.6]
        rings = []
        for i, p in enumerate(P):
            d = (P[min(i+1, len(P)-1)] - P[max(i-1, 0)]).normalized()
            a = (side - d * side.dot(d)).normalized(); b = d.cross(a); r = []
            en = -d if i == 0 else d if i == len(P)-1 else V()
            for k in range(seg):
                c, z = math.cos(2*PI*k/seg), math.sin(2*PI*k/seg)
                r.append(self.add(p + a*c*rad[i] + b*z*rad[i]*flat, (a*c*flat + b*z + en*1.0).normalized()))
            rings.append(r)
        for a, b in zip(rings, rings[1:]): self.quads(a, b)
        for r, up in ((rings[0], -1), (rings[-1], 1)):
            d = d1 if up > 0 else -d0; c = self.add(sum((self.v[i] for i in r), V())/seg + d*.25*rad[1 if up < 0 else -2], d)
            for i in range(seg):
                j = (i+1) % seg; self.f.append((r[i], r[j], c) if up > 0 else (r[j], r[i], c))
    def mirrored(self):
        g = Geo(); fl = lambda p: V((-p.x, p.y, p.z))
        g.v = [fl(p) for p in self.v]; g.n = [fl(p) for p in self.n]; g.f = [tuple(reversed(f)) for f in self.f]; g.under = self.under
        return g

def rounded(pts, r, gap):
    """Round the corners of an outline and split long edges."""
    P = [V(p[:2]) for p in pts]; R = [p[2] if len(p) > 2 else r for p in pts]; n = len(P); out = []
    for i in range(n):
        a, p, b = P[i-1], P[i], P[(i+1) % n]; da, db = a - p, b - p
        ang = da.angle(db, PI) if da.length and db.length else PI
        if ang > 2.75: out.append(p); continue
        k = min(R[i] / math.tan(ang/2), da.length * .45, db.length * .45)
        q0, q1 = p + da.normalized()*k, p + db.normalized()*k
        for t in ((0, .2, .5, .8, 1) if R[i] > .11 else (0, .5, 1) if R[i] > .035 else (0, 1) if R[i] > .012 else (.5,)): out.append(q0*(1-t)**2 + p*2*t*(1-t) + q1*t*t)
    res = []
    for a, b in zip(out, out[1:] + out[:1]):
        m = max(1, math.ceil((b - a).length / gap - .15)); res += [a.lerp(b, i/m) for i in range(m)]
    return res

def sym(half, c=0):
    """Mirror a half outline about the line s = c. Listed from the centre line out and back."""
    h = [tuple(p) for p in half]
    return h + [(2*c - p[0],) + p[1:] for p in reversed(h) if abs(p[0] - c) > 1e-6]
def flip(pts): return [(-p[0],) + tuple(p[1:]) for p in pts]

PIECES = {}
def piece(name): return PIECES.setdefault(name, Geo())


# ============================================================ torso
def torso_disp(th, v):
    a = abs(th); h = 0
    h += .030 * bump(a - .62, .42) * bump(v - .27, .20)              # chest
    h -= .020 * bump(a, .16) * bump(v - .22, .26)                    # breastbone
    h -= .030 * bump(a - PI, .22) * bump(v + .05, .55)               # spine
    h += .028 * bump(a - 2.45, .40) * bump(v - .30, .24)             # shoulder blades
    h += .018 * bump(a - 2.75, .25) * bump(v + .50, .25)             # lower back
    return h
TORSO = Surf([
    (-.80, -.80, .490, .275, .265, 2.3), (-.56, -.56, .462, .265, .245, 2.3), (-.25, -.25, .515, .290, .270, 2.35),
    (.05, .05, .585, .325, .315, 2.4), (.30, .30, .635, .335, .345, 2.4), (.48, .48, .635, .300, .340, 2.4),
    (.61, .605, .620, .262, .315, 2.3), (.74, .700, .530, .238, .285, 2.2), (.87, .755, .350, .215, .255, 2.1),
    (1.0, .815, .255, .215, .235, 2.0), (1.12, .93, .235, .215, .225, 2.0)], bot=.05, disp=torso_disp)
T = TORSO; B = T.L                                                    # B = middle of the back
g = piece("UpperTorso_Suit")
g.body(T, [-.87, -.80, -.68, -.54, -.40, -.26, -.08, .12, .32, .48, .61, .74, .86, 1.0, 1.12], 28)
for f in (lambda q: q, flip):                         # sewn seams
    g.strip(T, f([(.70, -.74), (.66, -.50), (.74, -.22), (.80, .02)]), .022, t=.014, bev=.008, gap=.26, r=.001)
    g.strip(T, f([(1.20, -.74), (1.10, -.56), (1.02, -.36), (.72, -.26)]), .022, t=.014, bev=.008, gap=.2, r=.001)
p = piece("UpperTorso_Plate"); d = piece("UpperTorso_Dark"); gl = piece("UpperTorso_Glow")
# breast plate in one piece, with a raised panel each side and a control unit in the middle
p.plate(T, sym([(0, -.015, .02), (.16, .0, .03), (.40, .09, .05), (.575, .22, .06), (.625, .40, .06), (.50, .585, .06), (.30, .615, .05), (.19, .505, .13), (0, .475)]),
        t=.050, bev=.024, gap=.15)
p.plate(T, sym([(0, -.215, .02), (.17, -.205, .03), (.40, -.10, .05), (.52, .07, .04), (.47, .085, .02), (.38, .025, .05), (.16, -.075, .03), (0, -.09)]), t=.036, bev=.018, gap=.15)
d.plate(T, sym([(0, .10), (.075, .115, .02), (.095, .16, .02), (.095, .33, .02), (.07, .37, .02), (0, .37)]), t=.074, bev=.014, sink=-.03, gap=.2)
gl.plate(T, sym([(0, .285, .001), (.05, .285, .001), (.05, .31, .001), (0, .31)]), t=.082, bev=.006, sink=-.06, gap=.2)
for f in (lambda q: q, flip):
    p.plate(T, f([(.155, .115, .02), (.33, .165, .03), (.49, .27, .04), (.525, .385, .04), (.44, .47, .03), (.31, .44, .03), (.155, .38, .02)]),
            t=.018, bev=.012, h0=.048, sink=.01, gap=.18)
    gl.strip(T, f([(.24, -.008), (.39, .058), (.50, .135)]), .024, t=.046, bev=.008, gap=.13, r=.01)
    # harness over the shoulders and round the ribs
    d.strip(T, f([(.35, .54), (.40, .67), (.55, .765), (.80, .785), (1.02, .72), (1.14, .58)]), .13, t=.052, bev=.016, gap=.2)
    d.strip(T, f([(.56, .10), (.78, .03), (1.0, .0), (1.22, .0)]), .085, t=.028, bev=.010, gap=.2)
# flexible waist: overlapping rubber bands that wrap round to the sides
for k, (w, y) in enumerate(((.50, -.375), (.47, -.515), (.45, -.655))):
    d.plate(T, sym([(0, y), (w*.5, y + .010, .02), (w, y + .075, .03), (w, y + .165, .03), (w*.5, y + .118, .02), (0, y + .108)]), t=.024, bev=.014, gap=.17)

# neck ring the helmet locks onto
NECK = Surf([(.0, .745, .345, .325, .335, 2.0), (.08, .825, .330, .310, .320, 2.0), (.16, .905, .300, .285, .290, 2.0), (.2, .94, .29, .275, .28, 2.0)])
d.band(NECK, .0, .085, t=.020, bev=.018, seg=20, sink=.10)
p.band(NECK, .092, .150, t=.012, bev=.012, seg=20, sink=.08)

# life-support pack: a flat board following the back, deeper towards the middle
def pack(depth):
    def fn(s, v): return V((-s, v, .335 + .035 * bump(v - .28, .35) + depth - .10 * abs(s / .42) ** 2.6 - .10 * max(0, v - .38) ** 1.3))
    return Func(fn)
PK = pack(.0)
half = lambda w, y0, y1, c=.07: [(0, y0), (w - c, y0, .04), (w, y0 + c, .04), (w, y1 - c*1.6, .05), (w - c*1.6, y1, .05), (0, y1)]
d.plate(PK, sym(half(.40, -.46, .60, .09)), t=.085, bev=.03, sink=.10, gap=.2)
p.plate(PK, sym(half(.355, -.40, .55, .09)), t=.150, bev=.045, sink=-.05, gap=.16, soft=.9)
SH = pack(.150)
p.plate(SH, sym([(0, .20), (.15, .20, .02), (.21, .26, .03), (.21, .42, .04), (.15, .48, .03), (0, .48)]), t=.030, bev=.016, sink=.01, gap=.16)
d.plate(SH, sym([(0, -.30), (.13, -.30, .03), (.17, -.25, .03), (.17, .08, .03), (.13, .13, .03), (0, .13)]), t=.010, bev=.008, sink=.01, gap=.2)
for k in range(4):
    y = -.235 + k * .092
    d.plate(SH, sym([(0, y), (.125, y, .001), (.125, y + .045, .001), (0, y + .045)]), t=.030, bev=.014, sink=.0, gap=.3)
for f in (lambda q: q, flip):
    gl.strip(SH, f([(.262, -.24), (.262, .34)]), .026, t=.014, bev=.007, sink=.01, gap=.2)
gl.strip(SH, [(-.10, .34), (.10, .34)], .022, t=.040, bev=.007, sink=-.02, gap=.2)
# side bottles
for sx in (1, -1):
    d.tube([(sx*.43, y, .345) for y in (-.36, -.10, .16)], [.062, .066, .062], seg=6, cap=.7)
    p.tube([(sx*.43, y, .345) for y in (-.24, -.02)], [.074, .074], seg=6, cap=.15)

# ============================================================ pelvis
def pelvis_disp(th, v):
    a = abs(th)
    return .035 * bump(a - 2.55, .40) * bump(v + .13, .16) - .03 * bump(a - PI, .2) * bump(v + .15, .16)
PELV = Surf([(-.42, -.36, .20, .15, .17, 2.0), (-.33, -.335, .33, .225, .25, 2.2), (-.22, -.25, .485, .285, .315, 2.4), (-.10, -.12, .568, .300, .335, 2.4),
             (.02, .0, .560, .297, .315, 2.35), (.16, .14, .520, .287, .285, 2.3), (.24, .22, .485, .270, .262, 2.3)], top=.05, bot=.03, disp=pelvis_disp)
g = piece("LowerTorso_Suit"); g.body(PELV, [-.455, -.40, -.32, -.22, -.12, -.01, .10, .24, .31], 24)
d = piece("LowerTorso_Dark"); PB = PELV.L
d.band(PELV, .085, .235, t=.052, bev=.020, seg=24)
d.plate(PELV, sym([(0, .070), (.085, .070, .02), (.105, .10, .02), (.105, .19, .02), (.085, .22, .02), (0, .22)]), t=.074, bev=.018, gap=.2)
for f in (lambda q: q, flip):
    d.plate(PELV, f([(.98, -.015, .03), (1.20, -.015, .03), (1.20, .20, .02), (.98, .20, .02)]), t=.115, bev=.03, gap=.2)          # pouches
    d.plate(PELV, f([(.97, .12, .02), (1.21, .12, .02), (1.21, .21, .02), (.97, .21, .02)]), t=.132, bev=.018, gap=.2)
p = piece("LowerTorso_Plate")
for f in (lambda q: q, flip):
    p.plate(PELV, f([(.47, -.03, .04), (.58, -.155, .05), (.80, -.175, .05), (.93, -.08, .05), (.93, .07, .02), (.47, .07, .02)]), t=.078, bev=.026, gap=.15)

# ============================================================ arms
def ribs(v, a, b, n, amp):
    """Bellows between a and b: n rounded rolls."""
    if v <= a or v >= b: return 0
    return amp * abs(math.sin(PI * n * (v - a) / (b - a))) ** .7
def rib_rows(a, b, n): return span(a, b, n * 2)

E = H["UpperArm"] / 2; q = ARM_PIVOT
UA = Surf([(-E, -E, .172, .178, .178, 2.0), (-.42, -.42, .174, .180, .182, 2.0), (-.15, -.15, .192, .205, .200, 2.05), (.08, .08, .212, .222, .220, 2.1), (q, q, .222, .228, .228, 2.0)],
          top=.228, bot=.175, disp=lambda th, v: ribs(v, -.70, -.40, 4, .015))
g = piece("UpperArm_Suit")
g.body(UA, [-E - .262, -E - .20] + rib_rows(-.70, -.40, 4) + [-.26, -.10, .08, q, q + .13, q + .25, q + .34], 18)

for c in (0, UA.L): g.strip(UA, [(c - .15, -.36), (c - .12, -.14), (c, -.05), (c + .12, -.14), (c + .15, -.36)], .020, t=.013, bev=.008, gap=.24, r=.001)

# shoulder shell: outer side is +X here (the right arm)
def pad(extra):
    def fn(s, v):                                    # s: front to back, v: up over the shoulder
        A, R = .238 + extra, .240 + extra
        ps = v / R; ga = s / .27
        y = R * math.sin(ps) if ps > 0 else v
        x = A * math.cos(ps) if ps > 0 else A - .10 * v * v * 2
        return V((x * math.cos(ga) ** .8, q + y * (1 - .12 * ga * ga * (ps > 0)), R * math.sin(ga)))
    return Func(fn)
PD = pad(0); PD2 = pad(.031)
p = Geo(); gl = Geo()
p.plate(PD, sym([(0, -.07, .05), (.13, -.05, .05), (.255, .05, .06), (.275, .20, .06), (.23, .42, .06), (.13, .52, .05), (0, .53)]), t=.034, bev=.020, sink=.045, gap=.13)
p.plate(PD2, sym([(0, .05, .03), (.09, .06, .03), (.155, .13, .04), (.150, .30, .04), (.09, .385, .04), (0, .40)]), t=.022, bev=.014, sink=.01, gap=.16)
p.plate(PD, sym([(0, -.28, .05), (.10, -.26, .05), (.19, -.16, .05), (.225, -.03, .03), (.13, -.115, .05), (0, -.135)]), t=.022, bev=.014, sink=.03, gap=.12)
gl.strip(PD, [(-.215, -.022), (-.125, -.083), (0, -.103), (.125, -.083), (.215, -.022)], .024, t=.036, bev=.008, sink=.03, gap=.10)
PIECES["RightUpperArm_Plate"] = p; PIECES["LeftUpperArm_Plate"] = p.mirrored()
PIECES["RightUpperArm_Glow"] = gl; PIECES["LeftUpperArm_Glow"] = gl.mirrored()

F = H["LowerArm"] / 2
LA = Surf([(-F, -F, .112, .120, .120, 2.0), (-.36, -.36, .124, .132, .134, 2.05), (-.05, -.05, .155, .160, .170, 2.1), (.22, .22, .172, .176, .186, 2.05), (F, F, .164, .170, .170, 2.0)],
          top=.166, bot=.11, disp=lambda th, v: ribs(v, .32, .50, 3, .012))
g = piece("LowerArm_Suit")
g.body(LA, [-F - .15, -F - .07, -.42, -.22, 0, .20] + rib_rows(.32, .50, 3) + [F + .06, F + .15, F + .235], 16)
p = piece("LowerArm_Plate"); gl = piece("LowerArm_Glow"); Lb = LA.L
# bracer: a long outer shell and a shorter inner one, with a gap down each side
p.plate(LA, sym([(Lb, -.43, .02), (Lb + .15, -.42, .04), (Lb + .20, -.30, .05), (Lb + .235, .06, .05), (Lb + .16, .20, .06), (Lb, .27)], Lb), t=.036, bev=.018, gap=.15)
p.plate(LA, sym([(0, -.42), (.13, -.41, .04), (.17, -.30, .05), (.20, -.02, .05), (.12, .10, .05), (0, .12)]), t=.030, bev=.016, gap=.12)
S2 = Func(lambda s, v: LA.at(Lb + s, v, .034)[0])
for sx in (1, -1): p.plate(S2, [(sx*.035, -.36, .02), (sx*.11, -.345, .03), (sx*.145, .02, .03), (sx*.10, .12, .03), (sx*.035, .16, .02)], t=.014, bev=.010, sink=.01, gap=.14)
gl.strip(S2, [(0, -.34), (0, .15)], .024, t=.020, bev=.007, sink=.01, gap=.2)
p.band(LA, -.485, -.44, t=.030, bev=.012, seg=14)

# ============================================================ hands (right hand; thumb forward, palm towards the body)
h = Geo()
CUFF = Surf([(-.02, -.02, .105, .125, .125, 2.2), (.15, .15, .118, .128, .128, 2.0), (.22, .22, .122, .132, .132, 2.0)], top=.03, bot=.04)
h.body(CUFF, [-.07, -.01, .22, .26], 10); h.band(CUFF, .105, .185, t=.024, bev=.012, seg=12)
PALM = Surf([(-.17, -.17, .058, .125, .125, 2.7), (-.08, -.08, .066, .140, .135, 2.6), (.02, .02, .070, .120, .125, 2.4), (.10, .10, .080, .100, .105, 2.2)], top=.03, bot=.035)
h.body(PALM, [-.21, -.17, -.08, .02, .12], 10)
zs = [-.096, -.033, .031, .092]; ln = [.93, 1.0, .95, .80]
for z, l in zip(zs, ln):
    h.tube([(.010, -.165, z), (.004, -.165 - .115*l, z*1.02), (-.040, -.165 - .195*l, z), (-.100, -.165 - .215*l, z*.98)], [.035, .034, .031, .026], seg=6, cap=.5)
h.tube([(-.010, .02, -.085), (-.030, -.075, -.150), (-.045, -.155, -.165), (-.060, -.215, -.150)], [.044, .037, .032, .027], seg=7, cap=.5, side=V((1, 0, 0)))
h.plate(PALM, [(PALM.side - .10, -.10), (PALM.side + .10, -.10), (PALM.side + .075, .04), (PALM.side - .075, .04)], t=.018, bev=.012, gap=.2, r=.03)
h.plate(PALM, [(PALM.side - .12, -.175), (PALM.side + .12, -.175), (PALM.side + .115, -.115), (PALM.side - .115, -.115)], t=.026, bev=.014, gap=.2, r=.02)
PIECES["RightHand_Dark"] = h; PIECES["LeftHand_Dark"] = h.mirrored()

# ============================================================ legs
K = H["UpperLeg"] / 2
def thigh_disp(th, v): return ribs(v, -.75, -.42, 4, .016) + .014 * bump(th, .7) * bump(v - .12, .28)
UL = Surf([(-K, -K, .186, .196, .192, 2.05), (-.40, -.40, .194, .206, .204, 2.05), (-.10, -.10, .228, .246, .238, 2.1), (.20, .20, .260, .272, .270, 2.1), (.42, .42, .276, .282, .286, 2.1), (K, K, .272, .278, .284, 2.0)],
          top=.26, bot=.19, disp=thigh_disp)
g = piece("UpperLeg_Suit")
g.body(UL, [-K - .285, -K - .22] + rib_rows(-.75, -.42, 4) + [-.30, -.12, .06, .24, .42, K, K + .15, K + .28, K + .37], 18)
Ls = UL.side
g.plate(UL, sym([(0, -.36, .04), (.12, -.35, .04), (.22, -.18, .06), (.27, .05, .04), (0, .05)]), t=.029, bev=.018, soft=1.3, gap=.17)
g.plate(UL, sym([(0, .185, .04), (.29, .185, .04), (.30, .36, .06), (.16, .50, .06), (0, .52)]), t=.029, bev=.018, soft=1.3, gap=.17)
for c in (Ls, -Ls): g.strip(UL, [(c, .04), (c + .04, -.12), (c - .02, -.40)], .022, t=.014, bev=.008, gap=.3, r=.001)
d = piece("UpperLeg_Dark")
d.band(UL, .080, .155, t=.024, bev=.010, seg=16)
for c in (Ls, -Ls): d.plate(UL, [(c - .07, .065), (c + .07, .065), (c + .07, .170), (c - .07, .170)], t=.040, bev=.014, r=.02, gap=.2)

C = H["LowerLeg"] / 2
def calf_disp(th, v): return ribs(v, .38, .57, 3, .013)
LL = Surf([(-C, -C, .136, .140, .145, 2.0), (-.42, -.42, .140, .146, .152, 2.0), (-.15, -.15, .170, .168, .200, 2.05), (.14, .14, .204, .188, .252, 2.1), (.36, .36, .198, .190, .222, 2.05), (C, C, .182, .190, .188, 2.0)],
          top=.184, bot=.13, disp=calf_disp)
g = piece("LowerLeg_Suit")
g.body(LL, [-C - .18, -C - .08, -.46, -.26, -.06, .12, .28] + rib_rows(.38, .57, 3) + [C + .08, C + .18, C + .265], 18)
p = piece("LowerLeg_Plate"); LB = LL.L
p.plate(LL, sym([(0, -.415, .03), (.115, -.40, .05), (.175, -.29, .05), (.225, .06, .06), (.235, .24, .05), (.14, .335, .05), (0, .345)]), t=.044, bev=.022, gap=.16)
S3 = Func(lambda s, v: LL.at(s, v, .042)[0])
p.plate(S3, sym([(0, -.31, .03), (.055, -.29, .03), (.10, .10, .04), (.065, .22, .04), (0, .24)]), t=.020, bev=.014, sink=.01, gap=.14)
# knee cap
KN = Func(lambda s, v: V((.215 * math.sin(s / .215), .555 + v, -(.075 + .165 * math.cos(s / .215) - .9 * v * v))))
p.plate(KN, sym([(0, -.165, .04), (.095, -.15, .04), (.185, -.05, .05), (.185, .07, .05), (.10, .165, .05), (0, .175)]), t=.034, bev=.022, sink=.05, gap=.14)
p.plate(KN, sym([(0, -.075, .03), (.06, -.065, .03), (.10, 0, .03), (.06, .085, .03), (0, .09)]), t=.045, bev=.014, sink=-.02, gap=.14)
p.plate(LL, sym([(LB, -.28, .05), (LB + .10, -.24, .05), (LB + .19, -.02, .06), (LB + .17, .20, .06), (LB, .26)], LB), t=.028, bev=.018, gap=.15)

# ============================================================ boots
BOOT = Surf([(-.115, -.115, .182, .625, .262, 2.7), (-.05, -.05, .186, .628, .264, 2.7), (.015, .015, .178, .590, .255, 2.6), (.075, .070, .166, .470, .235, 2.4), (.15, .120, .160, .330, .212, 2.25),
             (.23, .19, .160, .225, .195, 2.1), (.32, .28, .160, .185, .185, 2.0), (.42, .38, .165, .180, .190, 2.0)], top=.02, bot=.02)
def foot_w(P):                                       # waist of the sole, so the boot is not a slab
    t = (-P.z + .26) / .89
    return V((P.x * (1 - .13 * bump(t - .36, .20)), P.y, P.z))
raw0 = BOOT.raw; BOOT.raw = lambda s, v: foot_w(raw0(s, v))
d = piece("Foot_Dark"); d.body(BOOT, [-.135, -.115, -.03, .03, .08, .14, .21, .30, .42, .44], 24)
SOLE = Surf([(-.15, -.15, .186, .640, .272, 2.8), (-.06, -.06, .196, .652, .280, 2.8)]); raw1 = SOLE.raw; SOLE.raw = lambda s, v: foot_w(raw1(s, v))
d.body(SOLE, [-.15, -.075, -.06], 24)
d.band(BOOT, .335, .405, t=.022, bev=.012, seg=16)
p = piece("Foot_Plate")
p.plate(BOOT, sym([(0, -.045), (.30, -.045, .03), (.40, -.02, .04), (.30, .045, .05), (0, .060)]), t=.040, bev=.018, gap=.085)      # toe cap
p.plate(BOOT, sym([(0, .115, .03), (.09, .12, .03), (.125, .20, .04), (.10, .30, .04), (0, .315)]), t=.026, bev=.016, gap=.12)       # instep
BL = BOOT.L
p.plate(BOOT, sym([(BL, -.045), (BL + .20, -.045, .03), (BL + .24, .02, .05), (BL + .12, .13, .05), (BL, .15)], BL), t=.022, bev=.014, gap=.12)  # heel

# ============================================================ helmet
def helm_disp(th, v):
    a = abs(th)
    return -.016 * bump(a - 1.95, .35) * bump(v + .20, .12) + .012 * bump(a, .5) * bump(v + .33, .07)
HM = Surf([(-.50, -.485, .285, .300, .290, 2.0), (-.42, -.42, .345, .395, .345, 2.1), (-.30, -.31, .400, .462, .410, 2.2), (-.14, -.15, .438, .500, .470, 2.2), (.06, .05, .448, .505, .500, 2.15)],
          top=.448, bot=0, disp=helm_disp)
HT = HM.v1 + .448 * PI / 2
g = piece("Head_Plate")
g.body(HM, [-.50, -.42, -.34, -.24, -.10, .06] + [.06 + .448 * a for a in (.22, .44, .68, .92, 1.16, 1.38, 1.5)], 32)
HB = HM.L; Hs = HM.side
HDROP, HSCALE = .05, .94                              # sits low on the neck ring, slightly smaller than drawn
d = piece("Head_Dark"); vz = piece("Head_Visor"); gl = piece("Head_Glow")
VIS = [(0, .335), (.32, .325, .20), (.58, .245, .16), (.705, .105, .12), (.690, -.03, .12), (.53, -.135, .16), (.26, -.215, .16), (0, -.235)]
# the gasket outline is the visor's, grown outwards
def grow(pts, k): return [(a * (1 + k / .70), .05 + (b - .05) * (1 + k / .29)) + tuple(r) for a, b, *r in pts]
d.plate(HM, sym(grow(VIS, .036)), t=.020, bev=.014, gap=.2)
vz.plate(HM, sym(VIS), t=.036, bev=.020, gap=.08, soft=1.6, sink=.0)
# low spine running from the brow over the crown
def crest(s, v):                                     # v: front to back over the crown
    a = v / .478; k = math.sqrt(1 - (s / .448) ** 2)
    return V((s, .05 + .448 * k * math.sin(a), -(.505 if a < PI/2 else .50) * k * math.cos(a)))
CR = Func(crest)
g.plate(CR, sym([(0, .37), (.10, .365, .04), (.135, .50, .06), (.080, 1.20, .05), (0, 1.22)]), t=.020, bev=.014, gap=.17)
for f in (lambda q: q, flip):
    # visor hinge: a tapered plate running back from the visor corner
    g.plate(HM, f([(Hs - .02, -.10, .03), (Hs + .16, -.12, .04), (Hs + .36, -.02, .04), (Hs + .34, .055, .03), (Hs + .10, .12, .05), (Hs - .02, .10, .03)]), t=.034, bev=.018, gap=.17)
    d.plate(HM, f([(Hs + .10 + .052*math.cos(PI*i/4), .0 + .052*math.sin(PI*i/4), .001) for i in range(8)]), t=.046, bev=.010, gap=.2, sink=-.01)
# chin guard
g.plate(HM, sym([(0, -.42), (.15, -.415, .04), (.40, -.335, .05), (.60, -.235, .04), (.55, -.205, .04), (.27, -.292, .05), (0, -.312)]), t=.018, bev=.014, gap=.17)
# nape shell with one light bar
g.plate(HM, sym([(HB, -.42), (HB + .24, -.40, .04), (HB + .40, -.27, .05), (HB + .30, -.15, .05), (HB, -.12)], HB), t=.026, bev=.016, gap=.17)
gl.strip(HM, [(HB - .15, -.235), (HB + .15, -.235)], .026, t=.036, bev=.007, gap=.16, sink=-.01, r=.01)

# ============================================================ make the objects
COL = dict(Suit=((.030, .034, .042), 0, .82), Plate=((.56, .58, .60), .15, .42), Dark=((.012, .013, .015), 0, .55),
           Glow=((.10, .65, 1.0), 0, .4), Visor=((.004, .006, .010), .35, .06))
HINT = dict(Suit=("Fabric or SmoothPlastic", [46, 50, 58], 0), Plate=("SmoothPlastic", [196, 200, 204], .05), Dark=("SmoothPlastic", [27, 28, 31], 0),
            Glow=("Neon", [90, 200, 255], 0), Visor=("Glass or SmoothPlastic", [8, 10, 14], .45))
for n in PIECES:
    if n.startswith("Head"): PIECES[n].v = [V((p.x * HSCALE, (p.y + .485) * HSCALE - .485 - HDROP, p.z * HSCALE)) for p in PIECES[n].v]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
MAT = {}
for k, (c, me, ro) in COL.items():
    m = bpy.data.materials.new(k); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Metallic"].default_value = me; b.inputs["Roughness"].default_value = ro
    if k == "Glow": b.inputs["Emission"].default_value = (*c, 1); b.inputs["Emission Strength"].default_value = 2.5
    m.diffuse_color = (*c, 1); MAT[k] = m
pieces = bpy.data.collections.new("Pieces"); scene.collection.children.link(pieces)
info, total = {}, 0
import bmesh
for name in sorted(PIECES):
    G = PIECES[name]; me = bpy.data.meshes.new(name)
    me.from_pydata([to_bl(p) for p in G.v], [], G.f); me.update()
    bad = sum(1 for f in me.polygons if f.index not in G.under and f.normal.dot(sum((to_bl(G.n[i]) for i in f.vertices), V())) < -.2 * len(f.vertices))
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.use_auto_smooth = True; me.auto_smooth_angle = PI
    me.normals_split_custom_set_from_vertices([to_bl(n).normalized() for n in G.n])
    bm = bmesh.new(); bm.from_mesh(me); op = sum(1 for e in bm.edges if not e.is_manifold); vol = bm.calc_volume(signed=True); bm.free()
    kind = name.split("_")[1]; me.materials.append(MAT[kind])
    o = bpy.data.objects.new(name, me); pieces.objects.link(o)
    tris = sum(len(f.vertices) - 2 for f in me.polygons); total += tris
    lo = [min(p[k] for p in G.v) for k in range(3)]; hi = [max(p[k] for p in G.v) for k in range(3)]
    info[name] = dict(part=name.split("_")[0], triangles=tris, size=[round(b - a, 4) for a, b in zip(lo, hi)],
                      center=[round((a + b) / 2, 4) for a, b in zip(lo, hi)], material=HINT[kind][0], color=HINT[kind][1], reflectance=HINT[kind][2])
    print(f"{name:24s} tris {tris:5d}  open edges {op}  flipped {bad}  volume {vol:.4f}")
both = lambda n: n[:4] not in ("Left", "Righ") and any(k in n for k in ("Arm", "Leg", "Foot"))
worn = total + sum(d["triangles"] for n, d in info.items() if both(n))
print("TOTAL", len(info), "objects", total, "triangles;", worn, "worn, with both arms and legs")
joints = dict(note="Offsets from each part's own centre, in studs, Roblox axes. Left side: negate x.",
    Root_or_Waist=dict(LowerTorso=[0, .2, 0], UpperTorso=[0, -.8, 0]), Neck=dict(UpperTorso=[0, .8, 0], Head=[0, -.6, 0]),
    RightShoulder=dict(UpperTorso=[SHOULDER_X, SHOULDER_Y, 0], RightUpperArm=[0, round(ARM_PIVOT, 4), 0]),
    RightElbow=dict(RightUpperArm=[0, -.5845, 0], RightLowerArm=[0, .526, 0]), RightWrist=dict(RightLowerArm=[0, -.526, 0], RightHand=[0, .15, 0]),
    RightHip=dict(LowerTorso=[HIP_X, -.2, 0], RightUpperLeg=[0, .6085, 0]), RightKnee=dict(RightUpperLeg=[0, -.6085, 0], RightLowerLeg=[0, .5965, 0]),
    RightAnkle=dict(RightLowerLeg=[0, -.5965, 0], RightFoot=[0, .15, 0]))
json.dump(dict(totalTriangles=total, wornTriangles=worn, joints=joints, pieces=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "crew.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)

# ============================================================ assembled previews
def rot(x=0, y=0, z=0): return M.Rotation(z, 4, "Z") @ M.Rotation(y, 4, "Y") @ M.Rotation(x, 4, "X")
D = math.radians
def pose(name, origin, P):
    """Forward kinematics in Roblox axes. +x rotation swings a limb forward."""
    col = bpy.data.collections.new(name); scene.collection.children.link(col)
    Tm = lambda p: M.Translation(V(p)); W = {}
    W["LowerTorso"] = Tm(origin) @ rot(*P.get("Root", (0, 0, 0)))
    def j(par, child, a, b, key): W[child] = W[par] @ Tm(a) @ rot(*[D(k) for k in P.get(key, (0, 0, 0))]) @ Tm([-c for c in b])
    j("LowerTorso", "UpperTorso", (0, .2, 0), (0, -.8, 0), "Waist"); j("UpperTorso", "Head", (0, .8, 0), (0, -.6, 0), "Neck")
    for s, x in (("Left", -1), ("Right", 1)):
        j("UpperTorso", s+"UpperArm", (x*SHOULDER_X, SHOULDER_Y, 0), (0, ARM_PIVOT, 0), s+"Shoulder")
        j(s+"UpperArm", s+"LowerArm", (0, -E, 0), (0, F, 0), s+"Elbow"); j(s+"LowerArm", s+"Hand", (0, -F, 0), (0, .15, 0), s+"Wrist")
        j("LowerTorso", s+"UpperLeg", (x*HIP_X, -.2, 0), (0, K, 0), s+"Hip")
        j(s+"UpperLeg", s+"LowerLeg", (0, -K, 0), (0, C, 0), s+"Knee"); j(s+"LowerLeg", s+"Foot", (0, -C, 0), (0, .15, 0), s+"Ankle")
    G2B = M(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1))); inv = G2B.inverted()
    for part, w in W.items():
        for n in PIECES:
            pn = n.split("_")[0]
            if pn == part or (part[:4] in ("Left", "Righ") and pn == part.replace("Left", "").replace("Right", "")):
                o = bpy.data.objects.new(f"{name}:{part}:{n}", bpy.data.objects[n].data); col.objects.link(o); o.matrix_world = G2B @ w @ inv
    return col
Y0 = .3 + 1.193 + 1.217 + .2
STAND = dict(LeftShoulder=(4, 0, -9), RightShoulder=(4, 0, 9), LeftElbow=(12, 0, 2), RightElbow=(12, 0, -2), LeftHip=(0, 0, -4), RightHip=(0, 0, 4), LeftAnkle=(0, 0, 4), RightAnkle=(0, 0, -4))
RUN = dict(Waist=(-8, 0, 0), Neck=(6, 0, 0), RightShoulder=(55, 0, 6), LeftShoulder=(-55, 0, -6), RightElbow=(85, 0, 0), LeftElbow=(80, 0, 0),
           LeftHip=(60, 0, 0), LeftKnee=(-80, 0, 0), RightHip=(-20, 0, 0), RightKnee=(-80, 0, 0), LeftAnkle=(5, 0, 0), RightAnkle=(-20, 0, 0))
stand = pose("Stand", (0, Y0, 0), STAND); run = pose("Run", (12, Y0 + .1, 0), RUN)

pieces.hide_render = True
bpy.ops.mesh.primitive_plane_add(size=200); fl = bpy.context.object; fm = bpy.data.materials.new("Floor"); fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.16, .17, .19, 1); fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .7; fl.data.materials.append(fm)
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.32, .36, .42, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .55
def light(loc, size, power, col, at):
    l = bpy.data.lights.new("L", "AREA"); l.size = size; l.energy = power; l.color = col; o = bpy.data.objects.new("L", l); scene.collection.objects.link(o)
    o.location = to_bl(loc); o.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler()
for cx in (0, 12):
    for sg in (1, -1):
        light((cx + 5, 8, -6*sg), 3, 420, (1, .96, .9), (cx, 3, 0)); light((cx - 6*sg, 5, -4*sg), 3, 130, (.75, .87, 1), (cx, 3, 0))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam; cam.data.lens = 85
def view(loc, at, lens=85):
    cam.location = to_bl(loc); cam.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens
view((6, 4, -16), (0, 2.9, 0))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "crew.blend"), compress=True)
bak = os.path.join(OUT, "crew.blend1")
if os.path.exists(bak): os.remove(bak)
if "norender" in ARGS: sys.exit()
quick = "quick" in ARGS
scene.render.engine = "CYCLES"; scene.cycles.samples = 16 if quick else 96; scene.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = True
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .3
R = scene.render; R.resolution_x, R.resolution_y = (640, 1000) if quick else (900, 1400)
only = [a[5:] for a in ARGS if a.startswith("only=")]; only = only[0].split(",") if only else None
SHOTS = dict(front=((0, 3.1, -17), (0, 2.95, 0), 85), back=((0, 3.4, 17), (0, 2.95, 0), 85), side=((17, 3.1, 0), (0, 2.95, 0), 85), quarter=((9.5, 4.0, -14), (0, 2.95, 0), 85),
    quarter_back=((-8, 6.0, 14), (0, 2.95, 0), 85), head=((3, 5.4, -7), (0, 5.05, 0), 110), back_close=((-3, 5.0, 8.5), (0, 4.0, 0), 85),
    run=((29, 3.4, -5), (12, 2.9, 0), 85), run_front=((20, 4.4, -14), (12, 2.9, 0), 85), run_back=((5, 5, 14.5), (12, 2.9, 0), 85), run_joints=((22, 2.6, -3), (12, 2.1, 0), 120))
for n, (l, a, f) in SHOTS.items():
    if only and n not in only: continue
    stand.hide_render = n.startswith("run"); run.hide_render = not stand.hide_render
    view(l, a, f); R.filepath = os.path.join(OUT, "renders", n + ".png"); bpy.ops.render.render(write_still=True)
