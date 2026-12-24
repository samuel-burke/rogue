# Builds the two-stage rocket and its tower for the game.
#   Blender --background --python assets/rocket/build/build_rocket.py -- assets/rocket
# Everything is laid out in Roblox axes and studs: Y up, -Z is the windward
# (tiled) side, -X is the side with the crew door and the tower. Y = 0 is the
# pad: the bottom of the booster's engines.
import bpy, bmesh, math, os, sys, json
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))); import compat  # Blender 3 to 5
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import textures as T

OUT = sys.argv[sys.argv.index('--') + 1]
TEX = os.path.join(OUT, 'textures'); os.makedirs(TEX, exist_ok=True)
sin, cos, pi, rad = math.sin, math.cos, math.pi, math.radians

# ---- dimensions (studs). 14 studs = 9 m, so 1 m = 1.5556 studs.
R = 7.0
BOOSTER = 112.5          # 72.3 m
SHIP = 81.0              # 52.1 m
CABIN_IN_SHIP = 46.0     # cabin floor above the ship's base
CABIN = BOOSTER + CABIN_IN_SHIP
DOOR_AZ = (-135, -45); DOOR_H = 12.0
TILE = 0.08              # tiles stand this proud of the steel
SEG = 48
TILES_ROUND = 96         # 0.3 m tiles, as on the real one
PITCH_U = 2 * pi * R * 12 / TILES_ROUND  # one tile-texture repeat, 12 x 14 tiles
PITCH_V = PITCH_U * 14 * .8660254 / 12
FIN_Y = BOOSTER - 10.8
ARM_LEN = 27.0
TOWER_X, TOWER_W, TOWER_H = -25.0, 14.0, 225.0

bpy.ops.wm.read_factory_settings(use_empty=True)

# ------------------------------------------------------------------ mesh kit
def vec(*a): return np.array(a, float)
def polar(az, r, y):
    a = rad(az); return vec(r * sin(a), y, -r * cos(a))
def unit(v): return v / np.linalg.norm(v)

class Mesh:
    def __init__(self, name, mat, origin=(0, 0, 0), smooth=38):
        self.name, self.mat, self.origin, self.smooth = name, mat, vec(*origin), smooth
        self.v, self.f, self.uv = [], [], []
    def face(self, pts, uvs):
        # drop repeated corners, and faces with no area
        keep = [i for i in range(len(pts)) if np.linalg.norm(pts[i] - pts[i - 1]) > 1e-5]
        if len(keep) < 3: return
        b = len(self.v)
        self.v += [pts[i] for i in keep]; self.uv.append([uvs[i] for i in keep])
        self.f.append(list(range(b, b + len(keep))))
    def grid(self, P, UV, flip=False):
        """P[i][j]: i goes up, j goes round. UV has one entry per quad: (i, j) -> 4 uvs."""
        for i in range(len(P) - 1):
            for j in range(len(P[0]) - 1):
                q = [P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1]]
                u = UV(i, j)
                if u is None: continue
                if flip: q, u = q[::-1], u[::-1]
                self.face(q, u)
    def beam(self, a, b, w, h=None, swatch=3, up=(0, 1, 0), caps=True):
        h = h or w; d = unit(b - a); up = vec(*up)
        if abs(d @ up) > .97: up = vec(1, 0, 0) if abs(d[0]) < .9 else vec(0, 0, 1)
        s = unit(np.cross(d, up)); t = np.cross(d, s)
        c = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
        A = [a + s * x + t * y for x, y in c]; B = [b + s * x + t * y for x, y in c]
        L = np.linalg.norm(b - a) / 16; v0 = (a[0] * .13 + a[1] * .07 + a[2] * .11) % 1
        u0, u1 = swatch / 8 + .012, (swatch + 1) / 8 - .012
        for i in range(4):
            j = (i + 1) % 4
            self.face([A[i], A[j], B[j], B[i]], [(u0, v0), (u1, v0), (u1, v0 + L), (u0, v0 + L)])
        if caps:
            k = [(u0, v0), (u1, v0), (u1, v0 + .06), (u0, v0 + .06)]
            self.face(A[::-1], k); self.face(B, k)
    def tube(self, a, b, ra, rb, n=8, swatch=0, caps=True, uv=None, inside=False):
        d = unit(b - a); up = vec(0, 1, 0) if abs(d[1]) < .9 else vec(1, 0, 0)
        s = unit(np.cross(d, up)); t = np.cross(d, s)
        ring = lambda c, r: [c + (s * cos(2 * pi * i / n) + t * sin(2 * pi * i / n)) * r for i in range(n)]
        A, B = ring(a, ra), ring(b, rb); L = np.linalg.norm(b - a) / 16
        u0, u1 = swatch / 8 + .012, (swatch + 1) / 8 - .012
        if uv: u0, u1, v0, v1 = uv
        else: v0, v1 = 0, L
        for i in range(n):
            j = (i + 1) % n; x, y = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
            q, u = [A[i], A[j], B[j], B[i]], [(x, v0), (y, v0), (y, v1), (x, v1)]
            self.face(q[::-1] if inside else q, u[::-1] if inside else u)
        if caps:
            for P_, fl in ((A, True), (B, False)):
                q = [(u0 + (u1 - u0) * (.5 + .45 * cos(2 * pi * i / n)), v0 + min(.06, (v1 - v0)) * (.5 + .45 * sin(2 * pi * i / n))) for i in range(n)]
                if inside and fl: continue
                fl = fl or inside
                self.face(P_[::-1] if fl else P_, q[::-1] if fl else q)
    def rim(self, depth):
        """Turns every open edge inward, toward the axis, so the sheet has thickness."""
        key = lambda p: tuple(np.round(p, 3))
        cnt = {}
        for f, uv in zip(self.f, self.uv):
            for i in range(len(f)):
                a, b = f[i], f[(i + 1) % len(f)]
                cnt.setdefault(frozenset((key(self.v[a]), key(self.v[b]))), []).append((a, b, uv[i], uv[(i + 1) % len(f)]))
        def inward(p):
            r = math.hypot(p[0], p[2])
            return p * vec((r - depth) / r, 1, (r - depth) / r) if r > .2 else p
        for e in [x[0] for x in cnt.values() if len(x) == 1]:
            a, b = self.v[e[0]], self.v[e[1]]
            self.face([b, a, inward(a), inward(b)], [e[3], e[2], e[2], e[3]])
    def build(self):
        me = bpy.data.meshes.new(self.name)
        o = self.origin
        me.from_pydata([(p[0] - o[0], -(p[2] - o[2]), p[1] - o[1]) for p in self.v], [], self.f)
        lay = me.uv_layers.new(name='UVMap')
        flat = [c for f in self.uv for uv in f for c in uv]
        lay.data.foreach_set('uv', flat)
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.002)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.0005)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        bm.to_mesh(me); bm.free()
        me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
        compat.auto_smooth(me, rad(self.smooth))
        me.materials.append(MATS[self.mat])
        ob = bpy.data.objects.new(self.name, me)
        ob.location = (o[0], -o[2], o[1])
        bpy.context.scene.collection.objects.link(ob)
        return ob

# ------------------------------------------------------------------ profile
# A tangent ogive with a round tip. x is measured down from the ogive's point.
OG_L, TIP = 22.4, 1.55
RHO = (R * R + OG_L ** 2) / (2 * R)
XC = OG_L - math.sqrt((RHO - TIP) ** 2 - (RHO - R) ** 2)     # centre of the round tip
X0 = XC - TIP
NOSE = OG_L - X0                 # real nose length
SHOULDER = SHIP - NOSE           # where the cylinder ends
XT = OG_L - RHO * (OG_L - XC) / (RHO - TIP)
def radius(h):
    if h <= SHOULDER: return R
    x = SHIP - h + X0
    if x >= XT: return math.sqrt(max(RHO ** 2 - (OG_L - x) ** 2, 0)) + R - RHO
    return math.sqrt(max(TIP ** 2 - (XC - x) ** 2, 0))
_h = np.linspace(0, SHIP, 8101); _r = np.array([radius(x) for x in _h])
_arc = np.concatenate([[0], np.cumsum(np.hypot(np.diff(_h), np.diff(_r)))])
arc = lambda h: float(np.interp(h, _h, _arc))

# Edge of the heat shield: degrees from the windward line, at a ship height.
def shield(h):
    if h <= 60.5: return 90.0
    if h <= 63.0: return 90 + 29 * (h - 60.5) / 2.5
    if h <= 73.6: return 119.0
    if h >= 77.4: return 180.0
    t = (h - 73.6) / 3.8
    return 119 + 61 * (1 - math.sqrt(max(0, 1 - t ** 1.7)))

# ------------------------------------------------------------------ uv helpers
STRIPS = 8
def strip_v(s, t): return (s + (.012 + .976 * t)) / STRIPS
def swatch_uv(i, x, y): return ((i + .04 + .92 * x) / 8, (7 + .04 + .92 * y) / 8)
def steel_uv(az, s, t, row): return (az / 180, strip_v(s, t))   # streaks run on from ring to ring
def tile_uv(az, h): return (az * TILES_ROUND / 4320, arc(h) / PITCH_V)
def on_steel(rows_s, P_az):
    def f(i, j):
        s = rows_s[i]
        if s is None: return None
        a = P_az
        return [steel_uv(a[i][j], s, 0, i), steel_uv(a[i + 1][j], s, 1, i),
                steel_uv(a[i + 1][j + 1], s, 1, i), steel_uv(a[i][j + 1], s, 0, i)]
    return f

# ------------------------------------------------------------------ rows
low = [CABIN_IN_SHIP * i / 16 for i in range(17)]
ROWS_CYL = low + [49, 52, 55, 58, 60.5]
ROWS_NOSE = [63.0, 65.6, 68.2, 70.9, 73.6, 74.8, 75.8, 76.6, 77.1, 77.4]
STEEL_ROWS = ROWS_CYL + ROWS_NOSE
S_CYL = [6, 6, 6, 5, 0, 2, 1, 4, 0, 3, 2, 0, 1, 5, 4, 0, 2, 0, 1, 5, 4]
S_NOSE = [0, 2, 4, 0, 2, 4, 4, 4, 4, 4]
STEEL_S = S_CYL + S_NOSE
def door_cell(h0, h1, a0, a1):
    return h0 >= CABIN_IN_SHIP - .01 and h1 <= CABIN_IN_SHIP + DOOR_H + .01 and a0 >= DOOR_AZ[0] - .01 and a1 <= DOOR_AZ[1] + .01

def ship_steel():
    m = Mesh('ShipSteel', 'Steel', (0, CABIN, 0))
    az = [[shield(h) + (360 - 2 * shield(h)) * j / 24 for j in range(25)] for h in STEEL_ROWS]
    P = [[polar(a, radius(h), BOOSTER + h) for a in az[i]] for i, h in enumerate(STEEL_ROWS)]
    base = on_steel(STEEL_S, az)
    m.grid(P, lambda i, j: None if door_cell(STEEL_ROWS[i], STEEL_ROWS[i + 1], az[i][j] - 360, az[i][j + 1] - 360) else base(i, j))
    # open skirt: lip, inner wall, bulkhead
    A = [360 * j / SEG for j in range(SEG + 1)]
    y0, y1 = BOOSTER, BOOSTER + 7.2
    m.grid([[polar(a, 6.72, y0) for a in A], [polar(a, 6.72, y1) for a in A]],
           lambda i, j: [steel_uv(A[j], 6, 0, 3), steel_uv(A[j], 6, 1, 3), steel_uv(A[j + 1], 6, 1, 3), steel_uv(A[j + 1], 6, 0, 3)], flip=True)
    m.grid([[polar(a, 7.05, y0) for a in A], [polar(a, 6.72, y0) for a in A]],
           lambda i, j: [swatch_uv(5, x, y) for x, y in ((0, 0), (0, 1), (1, 1), (1, 0))], flip=True)
    disc(m, A, 6.72, y1, 1, down=True)
    # two raceways down the lee side, each ending in a wide fairing
    for s in (-1, 1):
        half_pipe(m, 180 + 20 * s, [(9.6, .0, .55), (9.7, .55, .62), (14.5, .55, .62), (16.0, .38, .42), (57.6, .38, .42), (58.4, .02, .30)], 4)
        # docking ports
        for h in (43.2, 28.0):
            pad(m, 180 + 36 * s, h, 1.25, .16)
        for h, tilt in ((58.9, 0), (6.6, 0)):       # attitude thrusters
            thruster(m, 180 + 33 * s, h)
    pad(m, 180, 8.0, 1.0, .22, 5, 6)       # fuelling plate
    return m

def disc(m, A, r, y, sw, down):
    n = len(A) - 1
    pts = [polar(a, r, y) for a in A[:-1]]
    uv = [swatch_uv(sw, .5 + .45 * cos(rad(a)), .5 + .45 * sin(rad(a))) for a in A[:-1]]
    c, cu = vec(0, y, 0), swatch_uv(sw, .5, .5)
    for i in range(n):
        j = (i + 1) % n
        t, u = [c, pts[j], pts[i]], [cu, uv[j], uv[i]]
        if down: t, u = t[::-1], u[::-1]
        m.face(t, u)

def half_pipe(m, az, prof, n, y_base=BOOSTER, strip=4, step=2.875):
    """A half-round cover on the hull. prof: (height, how far out, half width)."""
    rows = []
    for (h0, o0, w0), (h1, o1, w1) in zip(prof, prof[1:]):
        k = max(1, round((h1 - h0) / step))
        rows += [(h0 + (h1 - h0) * i / k, o0 + (o1 - o0) * i / k, w0 + (w1 - w0) * i / k) for i in range(k)]
    rows.append(prof[-1])
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0)
    P = []
    for h, o, w in rows:
        P.append([d * (R - .06 + (o + .06) * sin(pi * i / n)) - t * w * cos(pi * i / n) + vec(0, y_base + h, 0) for i in range(n + 1)])
    m.grid(P, lambda i, j: [(.1 * j, strip_v(strip, 0)), (.1 * j, strip_v(strip, 1)), (.1 * j + .02, strip_v(strip, 1)), (.1 * j + .02, strip_v(strip, 0))])
    for i, fl in ((0, False), (-1, True)):
        q = P[i][::-1] if not fl else P[i]
        m.face(q[::-1] if False else q, [swatch_uv(2, .5 + .4 * cos(pi * k / n), .5 + .4 * sin(pi * k / n)) for k in range(n + 1)])

def pad(m, az, h, r, thick, sw=0, n=16):
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0); up = vec(0, 1, 0)
    y = BOOSTER + h
    def at(x, z, o):          # wrapped onto the cylinder
        a = az + math.degrees(x / R); return polar(a, R + o, y + z)
    ring = [(r * cos(2 * pi * i / n), r * sin(2 * pi * i / n)) for i in range(n)]
    uv = [swatch_uv(sw, .5 + .5 * cos(2 * pi * i / n), .5 + .5 * sin(2 * pi * i / n)) for i in range(n)]
    c = at(0, 0, thick)
    for i in range(n):
        j = (i + 1) % n
        p, q = ring[i], ring[j]
        m.face([c, at(*q, thick), at(*p, thick)], [swatch_uv(sw, .5, .5), uv[j], uv[i]])
        m.face([at(*p, thick), at(*q, thick), at(p[0] * 1.08, p[1] * 1.08, -.05), at(q[0] * 1.08, q[1] * 1.08, -.05)][0:2] +
               [at(q[0] * 1.08, q[1] * 1.08, -.05), at(p[0] * 1.08, p[1] * 1.08, -.05)], [swatch_uv(2, .1, .1), swatch_uv(2, .2, .1), swatch_uv(2, .2, .3), swatch_uv(2, .1, .3)])

def thruster(m, az, h):
    d = polar(az, 1, 0); y = vec(0, BOOSTER + h, 0)
    a = d * (R - .3) + y; b = d * (R + 1.0) + y - vec(0, .25, 0)
    u = (1.05 / 8, 1.95 / 8, 7.1 / 8, 7.9 / 8)
    m.tube(a, b, .34, .62, 10, uv=u, caps=False)
    m.tube(b, a + (b - a) * .35, .62, .3, 10, uv=u, caps=True, inside=True)

def ship_tiles():
    m = Mesh('ShipTiles', 'Tiles', (0, CABIN, 0))
    TR = lambda h: radius(h) + TILE
    rows = ROWS_CYL
    az = [-90 + 7.5 * j for j in range(25)]
    P = [[polar(a, TR(h), BOOSTER + h) for a in az] for h in rows]
    m.grid(P, lambda i, j: None if door_cell(rows[i], rows[i + 1], az[j], az[j + 1]) else
           [tile_uv(az[j], rows[i]), tile_uv(az[j], rows[i + 1]), tile_uv(az[j + 1], rows[i + 1]), tile_uv(az[j + 1], rows[i])])
    # The nose, in bands: each has a whole number of tiles round it, so tiles
    # keep their size as the rings get smaller.
    top = [60.5] + ROWS_NOSE + [78.2, 79.0, 79.7, 80.2, 80.6, 80.87, SHIP]
    bands = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 7), (7, 10), (10, 12), (12, 13), (13, 14), (14, 17)]
    for lo, hi in bands:
        mid = radius((top[lo] + top[hi]) / 2)
        n = max(6, round(TILES_ROUND * mid / R))
        for i in range(lo, hi):
            h0, h1 = top[i], top[i + 1]
            b0, b1 = shield(h0), shield(h1)
            if i >= 10: b0 = b1 = 180
            A0 = [-b0 + 2 * b0 * j / 24 for j in range(25)]; A1 = [-b1 + 2 * b1 * j / 24 for j in range(25)]
            U = lambda a, h: (a / 360 * n / 12, arc(h) / PITCH_V)
            for j in range(24):
                m.face([polar(A0[j], TR(h0), BOOSTER + h0), polar(A1[j], TR(h1) if h1 < SHIP else 0, BOOSTER + h1 + (TILE if h1 == SHIP else 0)),
                        polar(A1[j + 1], TR(h1) if h1 < SHIP else 0, BOOSTER + h1 + (TILE if h1 == SHIP else 0)), polar(A0[j + 1], TR(h0), BOOSTER + h0)],
                       [U(A0[j], h0), U(A1[j], h1), U(A1[j + 1], h1), U(A0[j + 1], h0)])
    # square patches on the lee side
    for s in (-1, 1):
        for a0, a1, h0, h1 in ((25, 58, 19.4, 25.6), (25, 43.5, 45.6, 49.8)):
            A = sorted([180 + s * (a0 + (a1 - a0) * k / 4) for k in range(5)])
            m.grid([[polar(a, R + .1, BOOSTER + h) for a in A] for h in (h0, h1)],
                   lambda i, j: [tile_uv(A[j], h0), tile_uv(A[j], h1), tile_uv(A[j + 1], h1), tile_uv(A[j + 1], h0)])
    m.rim(.16)
    # fairings over the flap hinges
    for s in (-1, 1):
        fairing(m, s * AFT['az'], AFT['base'], [(0.0, .62, .95), (20.7, .62, .95), (22.6, .5, .85), (26.2, -.02, .30)])
        fairing(m, s * FWD['az'], FWD['base'], [(-1.6, -.04, .10), (-.15, .42, .62), (11.0, .42, .62), (12.6, .30, .45), (14.2, -.04, .05)])
    return m

def fairing(m, az, base, prof):
    """A trapezoid cover along a hinge. prof: (height, out, half width)."""
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0)
    P = []; H = []
    rows = []
    for (h0, o0, w0), (h1, o1, w1) in zip(prof, prof[1:]):
        k = max(1, round((h1 - h0) / 3.0))
        rows += [(h0 + (h1 - h0) * i / k, o0 + (o1 - o0) * i / k, w0 + (w1 - w0) * i / k) for i in range(k)]
    rows.append(prof[-1])
    for h, o, w in rows:
        r = radius(base + h) + TILE; y = vec(0, BOOSTER + base + h, 0)
        # the foot follows the round hull
        foot = math.sqrt(max(r * r - (w * 1.7) ** 2, .01)) - .05
        P.append([d * foot - t * w * 1.7 + y, d * (r + o) - t * w * .75 + y, d * (r + o) + t * w * .75 + y, d * foot + t * w * 1.7 + y]); H.append(base + h)
    X = [-2.0, -.8, .8, 2.0]
    m.grid(P, lambda i, j: [(X[j] / PITCH_U, H[i] / PITCH_V), (X[j] / PITCH_U, H[i + 1] / PITCH_V), (X[j + 1] / PITCH_U, H[i + 1] / PITCH_V), (X[j + 1] / PITCH_U, H[i] / PITCH_V)])
    k = [(0, 0), (.05, .1), (.2, .1), (.25, 0)]
    m.face(P[0][::-1][::-1], k); m.face(P[-1][::-1], k)

# ------------------------------------------------------------------ flaps
# Outline points are (distance out from the hinge, height above the flap base).
AFT = dict(az=96, base=.4, span=6.3, height=20.3,
           pts=[(0, 0), (6.0, .7), (6.3, 1.0), (6.3, 12.6), (6.1, 13.3), (.35, 20.3), (0, 20.3)], thick=(.42, .16), tilt=0)
FWD = dict(az=110, base=63.4, span=5.4, height=10.6,
           pts=[(0, 0), (5.2, .1), (5.4, .35), (5.4, 4.1), (5.2, 4.5), (.25, 10.6), (0, 10.6)], thick=(.36, .14), tilt=0)
ATLAS = 22.4
REGION = {('A', 0): (0.1, .9), ('A', 1): (7.2, .9), ('F', 0): (14.6, .3), ('F', 1): (14.6, 11.5)}
REG_S = .45     # room for the part of the flap inside the fairing

def hinge_line(F):
    r0 = radius(F['base']) + TILE + .25; r1 = radius(F['base'] + F['height']) + TILE + .25
    return r0, r1

def flap(name, F, kind, side):
    az = side * F['az']
    r0, r1 = hinge_line(F)
    lo = polar(az, r0, BOOSTER + F['base']); hi = polar(az, r1, BOOSTER + F['base'] + F['height'])
    mid = (lo + hi) / 2
    axis = unit(hi - lo); d = polar(az, 1, 0)
    lee = polar(az + 90 * side, 1, 0)              # toward the lee side
    lean = (r1 - r0) / F['height']
    m = Mesh(name, 'Flaps', mid)
    F['info_' + str(side)] = dict(hinge=mid, axis=axis, out=d, lee=lee)
    pts = F['pts']; span = F['span']; t0, t1 = F['thick']
    W = lambda s, h, z: lo + d * (s + lean * h) + vec(0, h, 0) + lee * z
    th = lambda s: t0 + (t1 - t0) * s / span
    c = np.mean(np.array(pts), 0)
    inner = [(p[0] + (0 if p[0] == 0 else .34 * np.sign(c[0] - p[0])), p[1] + .34 * np.sign(c[1] - p[1])) for p in pts]
    inner[4] = (pts[4][0] - .34, pts[4][1] - .15); inner[5] = (pts[5][0], pts[5][1] - .5); inner[3] = (pts[3][0] - .34, pts[3][1] - .1)
    n = len(pts)
    def uv(face, p):
        ox, oy = REGION[(kind, face)]
        return ((ox + REG_S + p[0]) / ATLAS, (oy + p[1]) / ATLAS)
    ccw = side > 0        # outline seen from the windward side
    for face, sg in ((0, -1), (1, 1)):
        fl = (side > 0) == (sg > 0)
        def add(q, u):
            m.face(q[::-1] if fl else q, u[::-1] if fl else u)
        # a strip along the root, then the rest as a fan-free polygon
        add([W(*p, sg * th(p[0])) for p in inner], [uv(face, p) for p in inner])
        for i in range(n):
            j = (i + 1) % n
            if i == n - 1: continue
            q = [pts[i], pts[j], inner[j], inner[i]]
            add([W(*pts[i], sg * th(pts[i][0]) * .45), W(*pts[j], sg * th(pts[j][0]) * .45), W(*inner[j], sg * th(inner[j][0])), W(*inner[i], sg * th(inner[i][0]))],
                [uv(face, p) for p in q])
    for i in range(n - 1):
        j = i + 1
        q = [W(*pts[i], th(pts[i][0]) * .45), W(*pts[j], th(pts[j][0]) * .45), W(*pts[j], -th(pts[j][0]) * .45), W(*pts[i], -th(pts[i][0]) * .45)]
        u = [uv(0, pts[i]), uv(0, pts[j]), uv(0, (pts[j][0] - .1, pts[j][1])), uv(0, (pts[i][0] - .1, pts[i][1]))]
        m.face(q if side > 0 else q[::-1], u if side > 0 else u[::-1])
    # the round knuckle that turns inside the fairing
    k = 8; K = []
    for h in (0, F['height']):
        K.append([W(-sin(pi * i / k) * t0, h, cos(pi * i / k) * t0) for i in range(k + 1)])
    ku = lambda i, h: uv(0, (-.4 + .4 * i / k, h * F['height']))
    m.grid(K, lambda i, j: [ku(j, 0), ku(j, 1), ku(j + 1, 1), ku(j + 1, 0)], flip=side < 0)
    for q, h in ((K[0], 0), (K[1], 1)):
        u = [ku(i, h) for i in range(k + 1)]
        f = (h == 1) != (side < 0)
        m.face(q[::-1] if f else q, u[::-1] if f else u)
    orient(m, W(span * .4, F['height'] * .42, 0))
    # hinge lugs on the lee face
    for h in ([2.5, 7.5, 13, 18] if kind == 'A' else [1.6, 5.2, 8.8]):
        a = W(-.35, h, t0 + .02); b = W(1.1, h, t0 + .10)
        beam_uv(m, a, b, .35, .3, uv(1, (.6, 1.5 if kind == 'A' else .6)), lee)
    return m

def orient(m, c):
    for k, f in enumerate(m.f):
        p = [m.v[i] for i in f]; n = sum(np.cross(p[i] - p[0], p[i + 1] - p[0]) for i in range(1, len(p) - 1))
        if n @ (np.mean(p, 0) - c) < 0: m.f[k] = f[::-1]; m.uv[k] = m.uv[k][::-1]

def beam_uv(m, a, b, w, h, uvpt, up):
    d = unit(b - a); s = unit(np.cross(d, up)); t = np.cross(d, s)
    c = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
    A = [a + s * x + t * y for x, y in c]; B = [b + s * x + t * y for x, y in c]
    u = [(uvpt[0] + x * .01, uvpt[1] + y * .01) for x, y in ((0, 0), (1, 0), (1, 1), (0, 1))]
    for i in range(4):
        j = (i + 1) % 4; m.face([A[i], A[j], B[j], B[i]], u)
    m.face(A[::-1], u); m.face(B, u)

def paint_flaps():
    n = 1024
    x, y = np.meshgrid((np.arange(n) + .5) / n * ATLAS, (np.arange(n) + .5) / n * ATLAS)
    dark = T.tile_maps(x / PITCH_U, y / PITCH_V)
    base = np.array([.735, .735, .735])
    grain = T.noise(n, n, 256, 20, 41) * .08 + T.noise(n, n, 7, 7, 42) * .08
    lines = np.minimum(np.abs((y % 2.8) - .05), 9)
    L = .84 + grain - .16 * np.exp(-(lines / .05) ** 2)
    dots = (np.hypot((x % .55) - .27, (y % .35) - .17) < .045)
    L = L - dots * .10
    lee = [base * L[..., None], .34 + grain, np.full((n, n), .85), .6 * np.exp(-(lines / .06) ** 2) - dots * .2]
    out = T.blend(dark, lee, np.ones((n, n), bool))
    def put(maps, mask):
        nonlocal out
        out = T.blend(maps, out, mask)
    # aft, lee side: steel with an inset field of tiles and vent holes at the foot
    ox, oy = REGION[('A', 1)]; s = x - ox - REG_S; h = y - oy
    reg = (x > 7.05) & (x < 14.1)
    put(lee, reg)
    field = reg & (s > .9) & (s < 5.3) & (h > 4.3) & (h < 12.7 + (5.3 - s) * 1.17) & (h < 18.2)
    rimm = reg & (s > .75) & (s < 5.45) & (h > 4.15) & (h < 12.85 + (5.45 - s) * 1.17) & (h < 18.4) & ~field
    put([base * .45 * np.ones((n, n, 1)), np.full((n, n), .5), np.full((n, n), .8), np.full((n, n), 0.)], rimm)
    put(dark, field)
    holes = reg & (h > .9) & (h < 3.7) & (s > 1.6) & (s < 5.4) & (np.hypot(((s + .45 * (np.floor((h - .9) / .8) % 2)) % .9) - .45, ((h - .9) % .8) - .4) < .23)
    put([np.full((n, n, 3), .03), np.full((n, n), .8), np.zeros((n, n)), np.full((n, n), -1.)], holes)
    # forward, lee side: plain light steel
    put(lee, (x > 14.1) & (y > 11.2))
    # a clean dark seal round the root on the windward faces
    for k, x1 in (('A', 7.05), ('F', 22.4)):
        ox, oy = REGION[(k, 0)]
        put([np.full((n, n, 3), .035), np.full((n, n), .6), np.zeros((n, n)), np.zeros((n, n))],
            (x > ox) & (x < ox + REG_S + .55) & (y < (22.4 if k == 'A' else 11.2)))
    T.save_set(TEX, 'Flaps', *[np.asarray(a, float) for a in out[:3]], np.asarray(out[3], float), 2.0)

# ------------------------------------------------------------------ door, cabin, pins
def ship_door():
    m = Mesh('ShipDoor', 'Door', (-(R + .04), CABIN + DOOR_H / 2, 0))
    g = .05; y0, y1 = CABIN + g, CABIN + DOOR_H - g
    a0, a1 = DOOR_AZ[0] + .35, DOOR_AZ[1] - .35
    A = [a0 + (a1 - a0) * j / 12 for j in range(13)]
    q = lambda a, y: ((a - DOOR_AZ[0]) / 90, (y - CABIN) / DOOR_H)
    f = lambda i, j: [q(A[j], y0), q(A[j], y1), q(A[j + 1], y1), q(A[j + 1], y0)]
    Out = [[polar(a, R + .05, y) for a in A] for y in (y0, y1)]
    In = [[polar(a, R - .35, y) for a in A] for y in (y0, y1)]
    m.grid(Out, f); 
    k = lambda i, j: [(.02, .5), (.02, .52), (.04, .52), (.04, .5)]
    m.grid(In, k, flip=True)
    m.grid([In[0], Out[0]], k); m.grid([Out[1], In[1]], k)
    e = k(0, 0)
    m.face([In[0][0], In[1][0], Out[1][0], Out[0][0]], e)
    m.face([Out[0][-1], Out[1][-1], In[1][-1], In[0][-1]], e)
    return m

def paint_door():
    n = 512
    a, y = np.meshgrid(DOOR_AZ[0] + (np.arange(n) + .5) / n * 90, (np.arange(n) + .5) / n * DOOR_H)
    ST, TI = T.steel(), T.tiles()
    row = np.minimum((y / 3).astype(int), 3); t = y / 3 - row
    strip = np.array(STEEL_S[16:20])[row]
    st = T.sample(ST, (a + 360) / 180, (strip + .012 + .976 * t) / 8)
    ti = T.sample(TI, a * TILES_ROUND / 4320, (CABIN_IN_SHIP + y) / PITCH_V)
    m = T.blend(ti, st, a > -90)
    edge = np.minimum(np.minimum(a - DOOR_AZ[0], DOOR_AZ[1] - a) * R * pi / 180, np.minimum(y, DOOR_H - y))
    m[0] = m[0] * np.clip(.35 + edge / .22, .35, 1)[..., None]
    T.save_set(TEX, 'Door', *m, 2.0)

def ship_cabin():
    """The room behind the door, so the opening does not show an empty hull."""
    m = Mesh('ShipCabin', 'Structure', (0, CABIN, 0))
    A = [-180 + 7.5 * j for j in range(49)]; r = 6.55; y0, y1 = CABIN + .02, CABIN + DOOR_H - .02
    ys = [y0, CABIN + 4, CABIN + 8, y1]
    P = [[polar(a, r, y) for a in A] for y in ys]
    def uv(i, j):
        if A[j] >= DOOR_AZ[0] - .01 and A[j + 1] <= DOOR_AZ[1] + .01: return None
        x0, x1 = 4 / 8 + .004 + (j % 4) * .029, 4 / 8 + .004 + (j % 4 + 1) * .029
        return [(x0, i * .25), (x0, i * .25 + .25), (x1, i * .25 + .25), (x1, i * .25)]
    m.grid(P, uv, flip=True)
    for y, down in ((y0, False), (y1, True)):
        pts = [polar(a, r, y) for a in A[:-1]]; c = vec(0, y, 0)
        s = 3 if not down else 4
        U = lambda p: (s / 8 + .0625 + p[0] / 6.6 * .055, .3 + p[2] / 6.6 * .055)
        for i in range(48):
            q = [c, pts[(i + 1) % 48], pts[i]]
            if down: q = q[::-1]
            m.face(q, [U(p) for p in q])
    # jambs
    D = [DOOR_AZ[0] + 7.5 * j for j in range(13)]
    k = lambda i, j: [(3 / 8 + .02, .1), (3 / 8 + .02, .12), (3 / 8 + .05, .12), (3 / 8 + .05, .1)]
    In = [[polar(a, r, y) for a in D] for y in (CABIN, CABIN + DOOR_H)]
    Ou = [[polar(a, R + .03, y) for a in D] for y in (CABIN, CABIN + DOOR_H)]
    m.grid([Ou[0], In[0]], k); m.grid([In[1], Ou[1]], k)
    m.face([Ou[0][0], Ou[1][0], In[1][0], In[0][0]], k(0, 0)); m.face([In[0][-1], In[1][-1], Ou[1][-1], Ou[0][-1]], k(0, 0))
    return m

def catch_pins():
    m = Mesh('CatchPins', 'Structure', (0, CABIN + 13.1, 0))
    for s in (-1, 1):
        y = CABIN + 13.1
        m.beam(vec(0, y, s * 6.9), vec(0, y, s * 8.5), 1.2, .8, swatch=1)
        m.beam(vec(0, y - .1, s * 6.9), vec(0, y - .1, s * 7.35), 2.0, 1.5, swatch=1)
    return m

# ------------------------------------------------------------------ engines
SEA = [(1.0, 0), (.95, .55), (.84, 1.15), (.67, 1.75), (.46, 2.25), (.33, 2.55)]
HEAD = [(.33, 2.55), (.58, 2.7), (.62, 3.3), (.42, 3.45), (.42, 3.9), (.55, 4.0), (.5, 4.7)]
VAC = [(1.80, 0), (1.72, .9), (1.52, 1.9), (1.22, 2.8), (.86, 3.5), (.48, 4.05), (.36, 4.3)]
def engine(m, c, bell, head, n, dy=0, turn=0):
    A = [360 * j / n + turn for j in range(n + 1)]
    def sweep(prof, v0, v1, flip=False):
        L = np.concatenate([[0], np.cumsum([math.hypot(a[0] - b[0], a[1] - b[1]) for a, b in zip(prof, prof[1:])])]); L = v0 + (v1 - v0) * L / L[-1]
        m.grid([[c + polar(a, r, y) for a in A] for r, y in prof],
               lambda i, j: [(j / n, L[i]), (j / n, L[i + 1]), ((j + 1) / n, L[i + 1]), ((j + 1) / n, L[i])], flip)
    sweep(bell, .005, .495); sweep(head, .705, .995)
    ins = [(bell[0][0] - .07, 0), (bell[2][0] - .09, bell[2][1]), (bell[4][0] - .1, bell[4][1]), (0, bell[-1][1])]
    sweep(ins, .51, .69, True)
    m.grid([[c + polar(a, bell[0][0], 0) for a in A], [c + polar(a, bell[0][0] - .07, 0) for a in A]],
           lambda i, j: [(j / n, .01), (j / n, .02), ((j + 1) / n, .02), ((j + 1) / n, .01)], flip=True)

def ship_engines():
    m = Mesh('ShipEngines', 'Engines', (0, BOOSTER, 0))
    for i in range(3):
        engine(m, polar(120 * i + 60, 1.30, BOOSTER + 1.1), SEA, HEAD[:-1] + [(.5, 6.2)], 12)
        up = [(.36, 4.3), (.62, 4.5), (.66, 5.2), (.45, 5.4), (.45, 7.0)]
        engine(m, polar(120 * i, 4.55, BOOSTER + .25), VAC, up, 18)
    return m

def booster_engines():
    m = Mesh('BoosterEngines', 'Engines', (0, 0, 0))
    for n, r, y, t in ((3, 1.28, 0, 0), (10, 3.75, 0, 18), (20, 6.22, .35, 0)):
        for i in range(n): engine(m, polar(360 * i / n + t, r, y), [(a * .97, b) for a, b in SEA], HEAD[:-1] + [(.5, 5.2)], 10)
    return m

# ------------------------------------------------------------------ booster
HULL0, HULL1 = 4.6, BOOSTER - 5.3
def booster_steel():
    m = Mesh('BoosterSteel', 'Steel', (0, 0, 0))
    k = 36; rows = [HULL0 + (HULL1 - HULL0) * i / k for i in range(k + 1)]
    S = [6, 6, 6] + [[0, 2, 1, 4, 3][i % 5] for i in range(33)]
    S[24] = 5
    az = [[7.5 * j for j in range(SEG + 1)] for _ in rows]
    m.grid([[polar(a, R, y) for a in az[0]] for y in rows], on_steel(S, az))
    disc(m, az[0], R, HULL0, 1, down=True)
    disc(m, az[0], R, HULL1, 2, down=False)
    # pipes round the engine bay
    for y, r in ((6.1, .16), (8.4, .2), (12.6, .13)):
        T_ = [90 * i for i in range(5)]
        P = [[polar(a, R + .06 + r * cos(rad(q)), y + r * sin(rad(q))) for a in az[0]] for q in (-90, 0, 90)]
        m.grid(P, lambda i, j: [swatch_uv(6, *c) for c in ((.1, .1), (.1, .3), (.4, .3), (.4, .1))])
    for i in range(24):          # covers over the aft bay's bottles
        a = 15 * i + 7.5
        cover(m, a, 9.0, 12.2, .55, .34)
    # four long fins; two flank the raceway on the lee side
    for a, top in ((180 - 30, 43), (180 + 30, 43), (180 - 130, 36), (180 + 130, 36)):
        chine(m, a, 5.0, top)
    half_pipe(m, 180, [(13.4, 0, .5), (13.6, .55, .5), (HULL1 - 1.6, .55, .5), (HULL1 - .8, 0, .4)], 4, y_base=0)
    d = polar(180, 1, 0)         # clips along the raceway
    for i in range(20):
        y = 16 + i * 4.5
        m_clip(m, d * (R + .52) + vec(0, y, 0))
    return m

def m_clip(m, c):
    a, b, h = .50, .10, .16
    q = [(-a, -h), (-a, h), (a, h), (a, -h)]
    F = [c + vec(x, y, b) for x, y in q]; K = [c + vec(x, y, -.5) for x, y in q]
    u = [swatch_uv(1, *k) for k in ((.1, .1), (.1, .9), (.9, .9), (.9, .1))]
    m.face(F[::-1], u)
    for i in range(4):
        j = (i + 1) % 4; m.face([F[i], F[j], K[j], K[i]], u)

def cover(m, az, y0, y1, w, out):
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0)
    c = lambda x, o, y: d * (6.95 + o) + t * x + vec(0, y, 0)
    a = [c(-w, 0, y0), c(-w, 0, y1), c(w, 0, y1), c(w, 0, y0)]
    b = [c(-w * .85, out, y0 + .1), c(-w * .85, out, y1 - .1), c(w * .85, out, y1 - .1), c(w * .85, out, y0 + .1)]
    u = [swatch_uv(2, *q) for q in ((.1, .1), (.1, .9), (.9, .9), (.9, .1))]
    m.face(b, u)
    for i in range(4):
        j = (i + 1) % 4; m.face([a[i], a[j], b[j], b[i]], u)

def chine(m, az, y0, y1):
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0)
    slope = 5.5; n = round((y1 - y0) / 2.85); O, Wb, Wt = 2.0, 1.25, .5
    rows = [(y0 + (y1 - slope - y0) * i / n, 1) for i in range(n + 1)] + [(y1, .02)]
    P = [[d * (R - .16) - t * Wb + vec(0, y, 0), d * (R + O * k) - t * (Wt * k + (1 - k) * .1) + vec(0, y, 0),
          d * (R + O * k) + t * (Wt * k + (1 - k) * .1) + vec(0, y, 0), d * (R - .16) + t * Wb + vec(0, y, 0)] for y, k in rows]
    X = [0, .1, .145, .245]
    m.grid(P, lambda i, j: [(X[j] + az / 90, strip_v(4, 0)), (X[j] + az / 90, strip_v(4, 1)), (X[j + 1] + az / 90, strip_v(4, 1)), (X[j + 1] + az / 90, strip_v(4, 0))])
    m.face(P[0], [swatch_uv(5, *q) for q in ((0, 0), (.3, 1), (.7, 1), (1, 0))])

def staging_ring():
    m = Mesh('StagingRing', 'Structure', (0, BOOSTER, 0))
    A = [7.5 * j for j in range(SEG + 1)]
    u = lambda sw, x: sw / 8 + .012 + .1 * x
    y1, y0 = BOOSTER - .02, BOOSTER - .95
    prof = [(6.45, y0), (7.0, y0), (7.08, y0 + .15), (7.08, y1), (6.45, y1), (6.45, y0)]
    P = [[polar(a, r, y) for a in A] for r, y in prof]
    m.grid(P, lambda i, j: [(u(0, i / 5), j * .055), (u(0, (i + 1) / 5), j * .055), (u(0, (i + 1) / 5), j * .055 + .055), (u(0, i / 5), j * .055 + .055)])
    # the booster's forward dome shows between the struts
    D = [(6.95, HULL1 - .02), (6.9, HULL1 + .3), (6.55, HULL1 + 1.5), (5.8, HULL1 + 2.6), (4.6, HULL1 + 3.45), (2.6, HULL1 + 4.1), (0, HULL1 + 4.3)]
    m.grid([[polar(a, r, y) for a in A] for r, y in D],
           lambda i, j: [(u(0, (j % 6) / 6), i * .1), (u(0, (j % 6) / 6), i * .1 + .1), (u(0, (j % 6 + 1) / 6), i * .1 + .1), (u(0, (j % 6 + 1) / 6), i * .1)])
    n = 18; foot = HULL1 - .1
    for i in range(n):
        a = 360 * i / n
        base = polar(a, R + .14, foot)
        for s in (-1, 1):
            m.tube(polar(a + s * 1.2, R + .12, foot), polar(a + s * 8.3, 6.85, y0 + .1), .22, .22, 6, 0, caps=False)
        # forked foot bolted to the hull
        m.beam(polar(a, R + .12, foot + .55), polar(a, R + .12, foot - .5), .72, .34, 1, up=tuple(polar(a, 1, 0)))
        for s in (-1, 1):
            m.beam(polar(a + s * 1.9, R + .08, foot - .4), polar(a + s * 1.9, R + .08, foot - 1.5), .22, .26, 1, up=tuple(polar(a, 1, 0)))
    return m

# ------------------------------------------------------------------ grid fins
def grid_fin(name, az):
    root = polar(az, R, FIN_Y)
    m = Mesh(name, 'Structure', root, smooth=25)
    d, t = polar(az, 1, 0), polar(az + 90, 1, 0); up = vec(0, 1, 0)
    C = 4.75; a, b, cut = 3.35, 3.75, 1.75          # an octagon, a little wider than long
    W = lambda x, z, y: root + d * x + t * z + up * y
    oc = [(-a, -b + cut), (-a, b - cut), (-a + cut, b), (a - cut, b), (a, b - cut), (a, -b + cut), (a - cut, -b), (-a + cut, -b)]
    top, low, high = .42, -.60, -.30
    u0, u1 = 1 / 8 + .012, 2 / 8 - .012
    def slat(p, q, nodes, th):
        """An upright blade; its lower edge hangs down at each crossing."""
        p, q = np.array(p), np.array(q); L = np.linalg.norm(q - p); e = (q - p) / L; s = np.array([-e[1], e[0]]) * th / 2
        ts = [0] + [x for x in nodes if .12 < x < L - .12] + [L]
        prof = []
        for i in range(len(ts) - 1):
            prof += [(ts[i], low), ((ts[i] + ts[i + 1]) / 2, high)]
        prof.append((L, low))
        for sg in (-1, 1):
            for (x0, y0), (x1, y1) in zip(prof, prof[1:]):
                A, B = p + e * x0 + s * sg, p + e * x1 + s * sg
                f = [W(C + A[0], A[1], y0), W(C + B[0], B[1], y1), W(C + B[0], B[1], top), W(C + A[0], A[1], top)]
                g = [(u0, x0 / 8), (u0 + .02, x1 / 8), (u1, x1 / 8), (u1, x0 / 8)]
                m.face(f if sg > 0 else f[::-1], g if sg > 0 else g[::-1])
        for (x0, y0), (x1, y1) in zip(prof, prof[1:]):
            A0, A1, B0, B1 = p + e * x0 - s, p + e * x0 + s, p + e * x1 - s, p + e * x1 + s
            m.face([W(C + A0[0], A0[1], y0), W(C + B0[0], B0[1], y1), W(C + B1[0], B1[1], y1), W(C + A1[0], A1[1], y0)], [(u0, 0), (u0, .1), (u0 + .02, .1), (u0 + .02, 0)])
        c = [p + s, q + s, q - s, p - s]
        m.face([W(C + k[0], k[1], top) for k in c], [(u0, 0), (u0, .5), (u0 + .02, .5), (u0 + .02, 0)])
        for P_, f in ((p, True), (q, False)):
            f_ = [W(C + (P_ - s)[0], (P_ - s)[1], low), W(C + (P_ + s)[0], (P_ + s)[1], low), W(C + (P_ + s)[0], (P_ + s)[1], top), W(C + (P_ - s)[0], (P_ - s)[1], top)]
            m.face(f_ if f else f_[::-1], [(u0, 0), (u0 + .02, 0), (u0 + .02, .1), (u0, .1)])
    pitch = .84; w = math.sqrt(.5)
    lines = [(k * pitch) for k in range(-4, 5)]
    for fam in (1, -1):
        nrm = np.array([w, w * fam]); e = np.array([w, -w * fam])
        for off in lines:
            t0, t1 = -99, 99; bad = False
            hs = [((1, 0), a), ((-1, 0), a), ((0, 1), b), ((0, -1), b)] + [((sx * w, sz * w), (a + b - cut) * w) for sx in (-1, 1) for sz in (-1, 1)]
            for nn, lim in hs:
                nn = np.array(nn, float); den = nn @ e; num = lim - nn @ (nrm * off)
                if abs(den) < 1e-6: bad |= num <= .05; continue
                if den > 0: t1 = min(t1, num / den)
                else: t0 = max(t0, num / den)
            if bad or t1 - t0 < .5: continue
            p, q = nrm * off + e * t0, nrm * off + e * t1
            slat(p, q, [l - t0 for l in lines], .10)
    for i in range(8):
        p, q = oc[i], oc[(i + 1) % 8]
        L = math.dist(p, q); k = max(2, round(L / .84 * w))
        slat(q, p, [L * j / k for j in range(1, k)], .20)
    # shaft, bracket and the round plate on the hull
    m.tube(W(-.4, 0, 0), W(1.6, 0, 0), .62, .62, 12, 1)
    m.tube(W(-.35, 0, 0), W(.12, 0, 0), 1.55, 1.45, 20, 0)
    for s in (-1, 1):
        m.beam(W(.9, s * .55, 0), W(2.6, s * 1.9, -.05), .30, .85, 1)
    m.beam(W(1.35, -2.0, -.05), W(1.35, 2.0, -.05), .35, .85, 1)
    return m

# ------------------------------------------------------------------ tower
def tower_frame():
    y0 = -8.0
    m = Mesh('TowerFrame', 'Structure', (TOWER_X, y0, 0), smooth=30)
    h = TOWER_W / 2; P = lambda x, y, z: vec(TOWER_X + x, y0 + y, z)
    bays = 15; bh = TOWER_H / bays; i_ = h - .8
    for x in (-1, 1):
        for z in (-1, 1):
            for b in range(5):
                m.beam(P(x * i_, b * TOWER_H / 5, z * i_), P(x * i_, (b + 1) * TOWER_H / 5, z * i_), 1.6, 1.6, 2, caps=b in (0, 4))
            m.beam(P(x * i_, 0, z * i_), P(x * i_, 3, z * i_), 3.0, 3.0, 7)
    for z in (-1, 1):            # rails the arms ride on
        m.beam(P(h + .05, 14, z * i_), P(h + .05, TOWER_H - 6, z * i_), .55, .35, 6)
    faces = [(lambda s, y: P(h - .8, y, s)), (lambda s, y: P(-h + .8, y, s)), (lambda s, y: P(s, y, h - .8)), (lambda s, y: P(s, y, -h + .8))]
    e = h - 1.5
    for b in range(bays):
        y, y2 = b * bh, (b + 1) * bh
        for k, F in enumerate(faces):
            m.beam(F(-e, y2), F(e, y2), .9, .9, 5)
            if b == 0 and k == 0: 
                continue         # an open doorway at the foot, toward the pad
            m.beam(F(-e, y + .3), F(0, y2 - .3), .8, .8, 5, caps=False)
            m.beam(F(e, y + .3), F(0, y2 - .3), .8, .8, 5, caps=False)
            # lighter secondary braces
            for s in (-1, 1):
                m.beam(F(s * e, y + bh * .5), F(s * e * .5, y + bh * .5), .4, .4, 5, caps=False)
                m.beam(F(s * e, y2 - .3), F(s * e * .5, y + bh * .5), .4, .4, 5, caps=False)
        if b in (1, 2, 3, 4, 5, 6):    # cladding on two sides, low down
            for F in faces[2:]:
                a, c = F(-e, y + .5), F(e, y + .5)
                off = vec(0, 0, .35 * np.sign(a[2]))
                m.beam((a + c) / 2 + off, (a + c) / 2 + off + vec(0, bh - 1, 0), 2 * e, .25, 7, up=(0, 0, 1))
    # top house, reaching out toward the rocket
    y = TOWER_H
    m.beam(P(1.6, y + 4.6, -h - .6), P(1.6, y + 4.6, h + .6), 18.5, 7.0, 7)
    m.beam(P(1.6, y + .6, -h - .9), P(1.6, y + .6, h + .9), 19.2, 1.0, 2)
    m.beam(P(1.6, y + 8.4, -h - .9), P(1.6, y + 8.4, h + .9), 19.2, .6, 2)
    for z in (-3, 3):
        m.beam(P(9.8, y - .1, z), P(6.4, y - 7, z), .6, .6, 3)
    m.beam(P(-4, y + 8.7, 0), P(-4, y + 17, 0), .5, .5, 2)
    return m

def tower_arm(name, side):
    """side -1 is TowerArmL. Built shut: the inner rail runs along the hull."""
    piv = vec(-18, CABIN + 12, side * 8.6)
    m = Mesh(name, 'Structure', piv, smooth=30)
    P = lambda x, y, z: piv + vec(x, y, z * side)
    L = ARM_LEN
    m.beam(P(0, 0, 0), P(L, 0, 0), 1.3, 1.4, 3)                     # the rail that takes the pins
    m.beam(P(6, .78, 0), P(L - .3, .78, 0), .8, .16, 6)
    # outer top chord and a keel that is deep at the tower and shallow at the tip
    n = 9; xs = [L * i / n for i in range(n + 1)]
    outz = lambda x: 4.2 - 1.6 * x / L
    keel = lambda x: -9.0 + 6.6 * min(1, x / (L * .72)) ** .8
    for i in range(n):
        a, b = xs[i], xs[i + 1]
        m.beam(P(a, 0, outz(a)), P(b, 0, outz(b)), .8, .8, 3)
        m.beam(P(a, keel(a), outz(a) * .5), P(b, keel(b), outz(b) * .5), .85, .85, 3)
        # webs
        q = (a, b) if i % 2 == 0 else (b, a)
        m.beam(P(q[0], 0, 0), P(q[1], keel(q[1]), outz(q[1]) * .5), .42, .42, 3, caps=False)
        m.beam(P(q[0], 0, outz(q[0])), P(q[1], keel(q[1]), outz(q[1]) * .5), .42, .42, 3, caps=False)
        m.beam(P(q[0], 0, .3), P(q[1], 0, outz(q[1])), .36, .36, 3, caps=False)
    for x in xs:
        m.beam(P(x, 0, 0), P(x, 0, outz(x)), .5, .5, 3, caps=False)
        m.beam(P(x, 0, 0), P(x, keel(x), outz(x) * .5), .5, .5, 3, caps=False)
        m.beam(P(x, 0, outz(x)), P(x, keel(x), outz(x) * .5), .5, .5, 3, caps=False)
    # the upright it turns on
    m.tube(P(0, -10.2, 0), P(0, 1.6, 0), .9, .9, 12, 3)
    m.beam(P(0, -9, 0), P(0, -9, 2.1), .9, .9, 3)
    # walkway rail along the outer edge
    for x in xs[1:]:
        m.beam(P(x, .4, outz(x)), P(x, 1.9, outz(x)), .12, .12, 2, caps=False)
    m.beam(P(xs[1], 1.9, outz(xs[1])), P(L, 1.9, outz(L)), .14, .14, 2)
    return m

def tower_carriage():
    """Rides the tower's front legs and holds both arm pivots."""
    y = CABIN + 12
    m = Mesh('TowerCarriage', 'Structure', (-18, y, 0), smooth=30)
    Q = lambda x, dy, z: vec(-18 + x, y + dy, z)
    for dy in (.6, -9.2):
        m.beam(Q(1.0, dy, -9.4), Q(1.0, dy, 9.4), 1.3, 1.3, 3)
        for s in (-1, 1):
            m.beam(Q(1.0, dy, s * 8.6), Q(-3.6, dy, s * 8.6), 1.1, 1.1, 3)
    for s in (-1, 1):
        m.beam(Q(1.0, -9.2, s * 6.2), Q(1.0, .6, s * 6.2), 1.0, 1.0, 3)
        m.beam(Q(1.0, -9.2, s * 6.2), Q(1.0, .6, 0), .6, .6, 3, caps=False)
    return m

# ------------------------------------------------------------------ materials
MATS = {}
def material(name):
    mt = bpy.data.materials.new(name); mt.use_nodes = True
    nt = mt.node_tree; bsdf = nt.nodes['Principled BSDF']
    def tex(k, data):
        n = nt.nodes.new('ShaderNodeTexImage')
        n.image = bpy.data.images.load(os.path.join(TEX, '%s_%s.png' % (name, k)), check_existing=True)
        n.image.colorspace_settings.name = 'Non-Color' if data else 'sRGB'
        return n
    nt.links.new(tex('Color', False).outputs[0], bsdf.inputs['Base Color'])
    nt.links.new(tex('Roughness', True).outputs[0], bsdf.inputs['Roughness'])
    nt.links.new(tex('Metalness', True).outputs[0], bsdf.inputs['Metallic'])
    nm = nt.nodes.new('ShaderNodeNormalMap'); nt.links.new(tex('Normal', True).outputs[0], nm.inputs['Color'])
    nt.links.new(nm.outputs[0], bsdf.inputs['Normal'])
    mt.use_backface_culling = True
    MATS[name] = mt

def srgb(c): return np.where(c <= .0031308, c * 12.92, 1.055 * np.power(np.clip(c, 1e-6, 1), 1 / 2.4) - .055)

def main():
    for n, f, k in (('Steel', T.steel, 1.4), ('Tiles', T.tiles, 2.0), ('Structure', T.structure, 1.2), ('Engines', T.engines, 1.0)):
        T.save_set(TEX, n, *f(), k)
    paint_flaps(); paint_door()
    for n in ('Steel', 'Tiles', 'Flaps', 'Door', 'Engines', 'Structure'): material(n)
    parts = [ship_steel(), ship_tiles(), flap('FlapFL', FWD, 'F', -1), flap('FlapFR', FWD, 'F', 1),
             flap('FlapAL', AFT, 'A', -1), flap('FlapAR', AFT, 'A', 1), ship_engines(), ship_door(), ship_cabin(), catch_pins(),
             staging_ring(), booster_steel(), booster_engines(), grid_fin('GridFinF', 0), grid_fin('GridFinL', -90), grid_fin('GridFinR', 90),
             tower_frame(), tower_carriage(), tower_arm('TowerArmL', -1), tower_arm('TowerArmR', 1)]
    info = {}; total = 0
    for p in parts:
        ob = p.build(); me = ob.data
        co = np.array([v.co for v in me.vertices]); lo, hi = co.min(0), co.max(0)
        rb = lambda c: [round(float(x), 3) + 0. for x in (c[0], c[2], -c[1])]
        size = hi - lo; mid = (hi + lo) / 2
        tris = len(me.polygons); total += tris
        info[p.name] = dict(tris=tris, material=p.mat, origin=[round(float(x), 3) for x in p.origin],
                            size=[round(float(x), 3) for x in (size[0], size[2], size[1])],
                            centre=[round(a + float(b), 3) for a, b in zip(rb(mid), p.origin)])
    for F, k in ((FWD, 'F'), (AFT, 'A')):
        for s, l in ((-1, 'L'), (1, 'R')):
            i = F['info_' + str(s)]
            info['Flap' + k + l].update({q: [round(float(x), 4) for x in v] for q, v in i.items()})
    info['total'] = total
    json.dump(info, open(os.path.join(OUT, 'parts.json'), 'w'), indent=1)
    for k, v in info.items(): print(k, v)
    for i in bpy.data.images: i.filepath = bpy.path.abspath(i.filepath)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'rocket.glb'), export_format='GLB', export_yup=True, export_apply=True, export_tangents=False)
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, 'rocket.fbx'), axis_forward='-Z', axis_up='Y', bake_space_transform=True,
                             apply_scale_options='FBX_SCALE_ALL', object_types={'MESH'}, mesh_smooth_type='FACE', path_mode='RELATIVE', add_leaf_bones=False, bake_anim=False)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, 'rocket.blend'), relative_remap=True)
main()
