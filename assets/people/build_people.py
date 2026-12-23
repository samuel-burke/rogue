"""Builds the human crew (staff of a desert base): rigid pieces for a hidden R15 rig, plus renders.

Run: Blender -b -P build_people.py -- <outdir> [norender | quick] [only=shot,shot] [parts=Head,Hand...]

All shape data is in Roblox axes and studs, relative to the centre of the
piece's own body part: +X right, +Y up, front is -Z. Same joints as assets/crew.

How it works: each piece is a signed distance function (negative inside) made
of soft blends of simple solids plus cloth folds or hair strands. It is turned
into a dense mesh, reduced to its triangle budget, then every vertex is put
back on the exact surface and given the exact normal, so few triangles still
shade like the detailed shape.
"""
import bpy, sys, math, os, json
import numpy as np
from mathutils import Vector as V, Matrix as M

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__))
opt = lambda k: next((a[len(k)+1:].split(",") for a in ARGS if a.startswith(k + "=")), None)
PI = math.pi

# ------------------------------------------------------------ solids
def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k; return np.minimum(a, b) - h*h*k*.25
def smax(a, b, k): return -smin(-a, -b, k)
def U(k, *fs):
    r = fs[0]
    for f in fs[1:]: r = smin(r, f, k)
    return r
def ell(x, y, z, c, r):
    a, b, d = (x-c[0]), (y-c[1]), (z-c[2])
    k0 = np.sqrt((a/r[0])**2 + (b/r[1])**2 + (d/r[2])**2); k1 = np.sqrt((a/r[0]**2)**2 + (b/r[1]**2)**2 + (d/r[2]**2)**2)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
def cap(x, y, z, a, b, ra, rb=None, sc=(1, 1, 1)):
    """Capsule from a to b with a radius at each end."""
    rb = ra if rb is None else rb
    d = [b[i]-a[i] for i in range(3)]; p = (x-a[0], y-a[1], z-a[2])
    t = np.clip((p[0]*d[0] + p[1]*d[1] + p[2]*d[2]) / max(sum(i*i for i in d), 1e-9), 0, 1)
    return np.sqrt(((p[0]-d[0]*t)*sc[0])**2 + ((p[1]-d[1]*t)*sc[1])**2 + ((p[2]-d[2]*t)*sc[2])**2) - (ra + (rb-ra)*t)
def chain(x, y, z, pts, k=.02):
    """Joined capsules through [(x, y, z, radius), ...]."""
    return U(k, *[cap(x, y, z, a[:3], b[:3], a[3], b[3]) for a, b in zip(pts, pts[1:])])
def box(x, y, z, c, h, r):
    q = [np.abs(v - c[i]) - h[i] + r for i, v in enumerate((x, y, z))]
    return np.sqrt(sum(np.maximum(v, 0)**2 for v in q)) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r
def look(tab, y):
    """Smooth lookup of columns in [(y, v...), ...]."""
    t = np.array(sorted(tab), float); ys = t[:, 0]; out = []; fine = np.linspace(ys[0], ys[-1], 200)
    w = np.hanning(25); w /= w.sum()
    for k in range(1, t.shape[1]):
        v = np.convolve(np.pad(np.interp(fine, ys, t[:, k]), 12, mode="edge"), w, "valid"); out.append(np.interp(y, fine, v))
    return out
def sect(x, y, z, tab):
    """Stacked rounded sections: y, half width, front depth, back depth, squareness."""
    a, f, b, n = look(tab, y); d = np.where(z < 0, f, b)
    q = ((np.abs(x)/a)**n + (np.abs(z)/d)**n + 1e-9)**(1/n)
    return (q - 1) * np.minimum(a, d)
def step(x, a, b): t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def bell(x, c, w): return np.exp(-((x-c)/w)**2)

# ------------------------------------------------------------ cloth and noise
def noise(x, y, z, seed, k):
    """Smooth random field in about -1..1, k waves per stud (a number or one per axis)."""
    r = np.random.RandomState(seed); k = (k,)*3 if np.isscalar(k) else k; s = 0
    for _ in range(7):
        d = r.normal(size=3); d /= np.linalg.norm(d); f = 2*PI*r.uniform(.6, 1.4)
        s = s + np.sin(f*(d[0]*k[0]*x + d[1]*k[1]*y + d[2]*k[2]*z) + r.uniform(0, 6.28))
    return s / 3.2
def ridge(n): return np.clip(1 - np.abs(n), 0, 1)**1.6           # narrow crests between wide hollows
def crumple(x, y, z, k, twist, seed):
    """Cloth pushed together along a tube: slanted folds that meet and split."""
    th = np.arctan2(x, -z); w = .9*noise(x, y, z, seed, 1.6)
    a = np.sin(k*y + twist*np.sin(th + .5) + 2.2*w); b = np.sin(k*.83*y - twist*np.sin(th - .4) + 2.6*w + 1.3)
    return np.maximum(ridge(a*1.15), .85*ridge(b*1.15)) - .45

# ------------------------------------------------------------ meshing
class Geo:
    def __init__(self): self.v, self.n, self.f = np.zeros((0, 3)), np.zeros((0, 3)), []
    def join(self, o):
        k = len(self.v); self.v = np.vstack([self.v, o.v]); self.n = np.vstack([self.n, o.n])
        self.f += [tuple(i + k for i in f) for f in o.f]; return self
    def mirrored(self):
        g = Geo(); s = np.array([-1, 1, 1]); g.v, g.n = self.v*s, self.n*s; g.f = [tuple(reversed(f)) for f in self.f]; return g
def grad(f, p, e=.0025):
    g = np.zeros_like(p)
    for i in range(3):
        d = np.zeros(3); d[i] = e; a, b = p + d, p - d
        g[:, i] = (f(a[:, 0], a[:, 1], a[:, 2]) - f(b[:, 0], b[:, 1], b[:, 2])) / (2*e)
    return g
def project(f, p, n=3, lim=.012):
    for _ in range(n):
        d = f(p[:, 0], p[:, 1], p[:, 2]); g = grad(f, p); s = d / np.maximum((g*g).sum(1), .05)
        p = p - g * np.clip(s, -lim, lim)[:, None]
    return p
def nets(f, lo, hi, h):
    """Surface nets: one vertex per cell the surface crosses, one quad per crossed edge."""
    ax = [np.arange(lo[i], hi[i] + h, h, dtype=np.float32) for i in range(3)]; nx, ny, nz = map(len, ax)
    F = np.empty((nx, ny, nz), np.float32)
    for i in range(0, nx, 16):
        X, Y, Z = np.meshgrid(ax[0][i:i+16], ax[1], ax[2], indexing="ij"); F[i:i+16] = f(X, Y, Z)
    F[[0, -1]] = np.maximum(F[[0, -1]], h*.5); F[:, [0, -1]] = np.maximum(F[:, [0, -1]], h*.5); F[:, :, [0, -1]] = np.maximum(F[:, :, [0, -1]], h*.5)
    S = F < 0; cs = [(a, b, d) for a in (0,1) for b in (0,1) for d in (0,1)]
    c = sum(S[a:nx-1+a, b:ny-1+b, d:nz-1+d].astype(np.int8) for a, b, d in cs)
    act = (c > 0) & (c < 8); idx = -np.ones(act.shape, np.int64); I = np.argwhere(act); idx[act] = np.arange(len(I))
    P = np.zeros((len(I), 3)); W = np.zeros(len(I))
    for a in cs:
        for k in range(3):
            if a[k]: continue
            b = list(a); b[k] = 1
            fa = F[I[:,0]+a[0], I[:,1]+a[1], I[:,2]+a[2]]; fb = F[I[:,0]+b[0], I[:,1]+b[1], I[:,2]+b[2]]
            m = (fa < 0) != (fb < 0); t = np.where(m, fa / np.where(m, fa - fb, 1), 0); q = np.tile(np.array(a, float), (len(I), 1)); q[:, k] = t
            P += q * m[:, None]; W += m
    P = (I + P / W[:, None]) * h + np.array([a[0] for a in ax]); Q = []
    g = lambda e: idx[e[:,0], e[:,1], e[:,2]]
    for k in range(3):
        u, v = (k+1) % 3, (k+2) % 3; sl = [slice(1, -1)]*3; sl[k] = slice(0, -1); s2 = list(sl); s2[k] = slice(1, None)
        A, B = S[tuple(sl)], S[tuple(s2)]; off = np.ones(3, int); off[k] = 0; E2 = np.argwhere(A != B) + off; inn = A[A != B]
        du = np.zeros(3, int); du[u] = 1; dv = np.zeros(3, int); dv[v] = 1
        q = np.stack([g(E2-du-dv), g(E2-dv), g(E2), g(E2-du)], 1); q[~inn] = q[~inn][:, ::-1]; Q.append(q)
    return P, np.concatenate(Q)
def make(f, lo, hi, h, tris, sym=False, keep=.03, soft=.007):
    """Mesh an SDF to about `tris` triangles, most of them where the surface bends."""
    P, Q = nets(f, lo, hi, h); par = np.arange(len(P))        # drop stray crumbs
    while True:
        m = par[Q].min(1); new = par.copy()
        for k in range(4): np.minimum.at(new, Q[:, k], m)
        new = new[new]
        if (new == par).all(): break
        par = new
    ids, cn = np.unique(par, return_counts=True); ok = np.isin(par, ids[cn > keep*len(P)]); re = np.cumsum(ok) - 1; Q = re[Q[ok[Q[:, 0]]]]; P = P[ok]
    P = project(f, P, 1, h)
    me = bpy.data.meshes.new("t"); me.from_pydata(P.tolist(), [], Q.tolist()); o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o)
    md = o.modifiers.new("d", "DECIMATE"); md.ratio = min(1, tris / (2*len(Q))); md.use_collapse_triangulate = True
    if sym: md.use_symmetry = True; md.symmetry_axis = "X"
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); G = Geo()
    G.v = np.array([v.co[:] for v in ev.vertices]); G.f = [tuple(p.vertices) for p in ev.polygons]
    bpy.data.objects.remove(o); bpy.data.meshes.remove(me)
    fc = np.array([t for t in G.f if len(t) == 3]); nm = lambda v: np.cross(v[fc[:, 1]] - v[fc[:, 0]], v[fc[:, 2]] - v[fc[:, 0]])
    v0, N0 = G.v, nm(G.v); G.v = project(f, G.v, 2, .006)
    for _ in range(6):                                        # a vertex that would fold a triangle over stays where it was
        N1 = nm(G.v); fold = (N0*N1).sum(1) < .35*np.linalg.norm(N0, axis=1)*np.linalg.norm(N1, axis=1)
        if not fold.any(): break
        G.v[np.unique(fc[fold])] = v0[np.unique(fc[fold])]
    n = grad(f, G.v, soft); G.n = n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    return G
def ball_cap(c, r, ang, seg, rings, lift=0, axis=(0, 0, -1)):
    """A dome cut from a sphere, closed at the back."""
    G = Geo(); v, n = [], []; q = V((0, 0, -1)).rotation_difference(V(axis)); c = V(c)
    v.append(c + q @ V((0, 0, -r-lift))); n.append(q @ V((0, 0, -1)))
    for j in range(1, rings+1):
        a = ang*j/rings
        for i in range(seg):
            t = 2*PI*i/seg; d = V((math.sin(a)*math.cos(t), math.sin(a)*math.sin(t), -math.cos(a))); v.append(c + q @ (d*(r + lift*(1-(j/rings)**2)))); n.append(q @ d)
    v.append(c + q @ V((0, 0, -r*math.cos(ang)+.004))); n.append(q @ V((0, 0, 1)))
    G.v, G.n = np.array([p[:] for p in v]), np.array([p[:] for p in n]); e = len(v)-1; k = lambda j, i: 1 + (j-1)*seg + i % seg
    for i in range(seg):
        G.f.append((0, k(1, i+1), k(1, i))); G.f.append((e, k(rings, i), k(rings, i+1)))
        for j in range(1, rings): G.f.append((k(j, i), k(j, i+1), k(j+1, i+1), k(j+1, i)))
    return G

PIECES = {}
WANT = opt("parts")
def part(name, f, lo, hi, h, tris, **kw):
    if WANT and not any(w in name for w in WANT): return None
    PIECES[name] = make(f, lo, hi, h, tris, **kw); return PIECES[name]
def pair(name, f, lo, hi, h, tris, **kw):
    """f describes the right-hand piece; the left is its mirror image."""
    g = part("Right" + name, f, lo, hi, h, tris, **kw)
    if g: PIECES["Left" + name] = g.mirrored()

bpy.ops.wm.read_factory_settings(use_empty=True)

# ============================================================ joints (as in assets/crew)
H = dict(UpperArm=1.169, LowerArm=1.052, UpperLeg=1.217, LowerLeg=1.193)
SHOULDER_X, HIP_X, SHOULDER_Y = .78, .30, .53
E, F, K, C = H["UpperArm"]/2, H["LowerArm"]/2, H["UpperLeg"]/2, H["LowerLeg"]/2
ARM_PIVOT = E - .35

# ============================================================ head
EY = -.06                                  # height of the eye line
EYE, ER = (.100, EY, -.228), .046
def skull(x, y, z): return ell(x, y, z, (0, EY+.10, .055), (.268, .292, .335))
def almond(u, w):
    """Outline of the eye opening round the eye's centre, u outwards, w up."""
    w = w - .10*u
    return np.maximum(np.sqrt(u*u + (w + .050)**2) - .0670, np.sqrt((u-.003)**2 + (w - .066)**2) - .084)
def head(x, y, z):
    x = np.abs(x); y = y - EY
    f = ell(x, y, z, (0, .10, .055), (.268, .292, .335))
    f = smin(f, ell(x, y, z, (0, -.07, -.075), (.212, .27, .205)), .10)                    # middle of the face
    jaw = U(.05, cap(x, y, z, (.035, -.335, -.215), (.158, -.225, -.02), .050, .046), cap(x, y, z, (.158, -.225, -.02), (.205, -.04, .035), .046, .05))
    f = smin(f, jaw, .11)
    f = smin(f, ell(x, y, z, (0, -.337, -.230), (.060, .052, .062)), .06)                  # chin
    f = smin(f, ell(x, y, z, (.134, -.090, -.172), (.082, .064, .066)), .09)               # cheekbone
    f = smin(f, ell(x, y, z, (.108, -.195, -.130), (.088, .105, .098)), .10)               # cheek
    f = smin(f, ell(x, y, z, (.085, .062, -.232), (.095, .032, .050)), .07)                # brow ridge
    f = smin(f, ell(x, y, z, (0, -.225, -.205), (.098, .085, .092)), .07)                  # around the mouth
    f = smax(f, -ell(x, y, z, (.108, -.004, -.318), (.070, .036, .056)), .05)              # eye socket
    f = smax(f, -ell(x, y, z, (.215, .05, -.24), (.05, .09, .08)), .08)                    # temple
    n = cap(x, y, z, (0, .035, -.262), (0, -.115, -.342), .021, .025)                      # nose
    n = smin(n, ell(x, y, z, (0, -.132, -.345), (.030, .026, .030)), .025)
    n = smin(n, ell(x, y, z, (.032, -.142, -.306), (.021, .020, .030)), .022)
    n = smin(n, cap(x, y, z, (0, .02, -.245), (0, -.125, -.292), .026, .032), .02)          # root of the nose, joins it to the face
    f = smin(f, n, .038)
    f = smax(f, -ell(x, y, z, (.0165, -.163, -.322), (.0070, .010, .012)), .006)           # nostril
    # lids: a shell round the eyeball, open in the shape of an almond
    lid = np.sqrt((x-EYE[0])**2 + y*y + (z-EYE[2])**2) - ER - .010
    f = smin(f, lid, .022)
    f = smax(f, -np.maximum(almond(x - EYE[0], y), z + .222), .006)
    f = f + .005*bell(np.sqrt((x-EYE[0])**2 + (y+.012)**2), .0585, .006)*step(y, .005, .02)*step(-z, .15, .2)  # fold above the lid
    # lips
    f = smin(f, ell(x, y, z, (.021, -.2180, -.291), (.044, .0140, .021)), .014); f = smin(f, ell(x, y, z, (.012, -.2485, -.289), (.045, .0175, .023)), .014)
    line = np.abs(y + .2335 + .25*x*x - .004*bell(x, 0, .02))
    f = f + .0085*np.exp(-(line/.0045)**2)*step(-x, -.086, -.066)*step(-z, .20, .24)
    f = f + .004*bell(x, 0, .008)*bell(y, -.190, .016)*step(-z, .2, .25)                    # groove under the nose
    f = f + .004*bell(np.sqrt((x-.080)**2 + (y+.236)**2), 0, .012)*step(-z, .15, .22)       # corners of the mouth
    # neck, with its two front cords
    nk = cap(x, y, z, (0, -.22, .075), (0, -.70, .075), .150, .172)
    nk = smin(nk, cap(x, y, z, (.150, -.15, .055), (.045, -.62, -.075), .035, .030), .07)
    f = smin(f, nk, .075)
    f = smin(f, ell(x, y, z, (0, -.50, -.082), (.022, .035, .020)), .05)
    # ear: a tilted shell with a rim, a hollow and a lobe
    a, b, t = y + .035, z - .045, -.22; v = a*math.cos(t) + b*math.sin(t); w = b*math.cos(t) - a*math.sin(t); d = x - .282 - .30*np.maximum(w, 0)
    rr = np.sqrt((v/.082)**2 + ((w-.008)/.050)**2)
    ear = np.maximum((rr - 1)*.05, np.abs(d) - .011)
    ear = smin(ear, np.sqrt(((rr - .90)*.055)**2 + (d-.010)**2) - .0085, .008)
    ear = smax(ear, -ell(d, v, w, (.016, -.006, -.006), (.017, .036, .022)), .010)
    ear = smin(ear, ell(d, v, w, (.002, -.074, -.012), (.011, .020, .017)), .015)
    return smin(f, ear, .018)
part("Head_Skin", head, (-.36, -.84, -.42), (.36, .37, .45), .0055, 4800, soft=.0035)
if "Head_Skin" in PIECES:
    ey, ir, pu = Geo(), Geo(), Geo()
    for s in (1, -1):
        c = (s*EYE[0], EYE[1], EYE[2]); ax = V((s*.035, -.02, -1)).normalized()
        ey.join(ball_cap(c, ER, 1.2, 12, 4, axis=(s*.18, 0, -1))); ir.join(ball_cap(c, ER+.0008, .47, 14, 2, lift=.0022, axis=ax)); pu.join(ball_cap(c, ER+.0030, .19, 10, 1, lift=.0008, axis=ax))
    PIECES["Head_Eyes"], PIECES["Head_Iris"], PIECES["Head_Pupil"] = ey, ir, pu
def surf_z(f, x, y, z0=-.45, z1=-.1):
    """Depth of the front surface at (x, y)."""
    zs = np.linspace(z0, z1, 700); return float(zs[np.argmax(f(np.full(700, x), np.full(700, y), zs) < 0)])
BR = [(a, b + EY, surf_z(head, a, b + EY) + .001, r) for a, b, r in
      [(.034, .049, .0075), (.050, .053, .0095), (.075, .058, .0100), (.105, .0615, .0090), (.135, .058, .0070), (.160, .046, .0040)]]
LS = []
for i in range(9):                                             # lash line on the edge of the upper lid
    u = -.044 + .094*i/8; w = .10*u - .050 + math.sqrt(.067**2 - u*u); d = ER + .0085
    LS.append((EYE[0] + u, EY + w, EYE[2] - math.sqrt(max(d*d - u*u - w*w, 1e-4)), .0022 + .0014*i/8))
def brow(x, y, z):
    x = np.abs(x);
    return np.minimum(chain(x, y, z, BR, .0005), chain(x, y, z, LS, .002))
part("Head_Brow", brow, (-.19, EY-.02, -.36), (.19, EY+.09, -.14), .0025, 400, sym=True, soft=.003)

# ============================================================ hair
def around(x, z): return np.degrees(np.arctan2(np.abs(x), -(z - .03)))      # 0 = front, 180 = back
def hairline(x, z):
    """Height of the hair's lower edge, by direction round the head."""
    return EY + np.interp(around(x, z), [0, 25, 42, 55, 66, 74, 84, 100, 116, 128, 145, 180], [.232, .238, .215, .150, .045, -.055, -.040, .060, .045, -.10, -.205, -.225])*step(np.sqrt(x*x + (z-.03)**2), .03, .20)
def strands(a, x, y, z, n, seed, amp):
    """Locks running away from a pole (a = angle round it), thick and thin mixed."""
    a = a + .35*noise(x, y, z, seed, 2.2)
    return amp*(np.abs(np.sin(n*a*.5 + .8*noise(x, y, z, seed+1, 3)))**.7 + .5*np.abs(np.sin(n*.85*a)) - .8)
def hair_short(x, y, z):
    top = step(y, EY+.12, EY+.34); front = step(-z, .0, .3)
    f = skull(x, y, z) - .018 - .030*top - .016*top*front - .014*top*np.sin(3.0*x + .8)      # parted to one side
    f = f + strands(np.arctan2(x - .05, z - .14), x, y, z, 26, 3, .0095)*(.6 + .4*top)*step(np.sqrt((x-.05)**2 + (z-.14)**2), .02, .11)
    f = smax(f, (hairline(x, z) - y)*.75 + .010*noise(x, y, z, 5, 14), .035)
    return f
part("Head_HairShort", hair_short, (-.38, -.36, -.40), (.38, .46, .48), .0065, 2900, soft=.006)
TIE = EY + .06
def tail(x, y, z):
    P = [(0, EY+.06, .40, .040), (0, EY+.05, .455, .062), (0, EY-.06, .505, .078), (0, EY-.20, .515, .076), (0, EY-.34, .500, .058), (0, EY-.45, .480, .026)]
    a = np.arctan2(x, z - .47)
    return chain(x*.88, y, z, P, .05) + .015*(np.abs(np.sin(3.5*a + 5*y + 1.2*noise(x, y, z, 8, 2.5)))**.7 - .5)*step(-y, -EY-.05, -EY+.05)
def hair_long(x, y, z):
    f = skull(x, y, z) - .034 - .012*step(z, .1, .36)*bell(y, EY+.06, .16) - .008*step(y, EY+.2, EY+.36)
    f = f + strands(np.arctan2(x, y - TIE), x, y, z, 40, 13, .0080)
    line = EY + np.interp(around(x, z), [0, 25, 45, 60, 74, 90, 108, 122, 140, 180], [.240, .234, .188, .112, .050, .052, .060, -.02, -.150, -.185])*step(np.sqrt(x*x + (z-.03)**2), .03, .20)
    f = smax(f, (line - y)*.75 + .004*noise(x, y, z, 15, 12), .050)
    r = np.sqrt(x*x + (y-TIE)**2)
    band = np.sqrt(np.maximum(np.abs(r - .046) - .004, 0)**2 + np.maximum(np.abs(z - .420) - .012, 0)**2) - .010
    return smin(smin(f, tail(x, y, z), .02), band, .004)
part("Head_HairLong", hair_long, (-.36, -.60, -.38), (.36, .42, .64), .0065, 3000, soft=.006)
RS = np.random.RandomState(4); CURL = []
for i in range(300):
    t = i + .5; ph = math.acos(1 - 2*t/300); az = PI*(1+5**.5)*t; d = np.array([math.sin(ph)*math.cos(az), math.cos(ph), math.sin(ph)*math.sin(az)])
    d = d + RS.normal(size=3)*.05; d /= np.linalg.norm(d); p = np.array([0, EY+.115, .06]) + d*np.array([.305, .325, .365])*RS.uniform(.96, 1.05); r, tw = RS.uniform(.036, .052), RS.uniform(0, 6.28)
    if p[1] > float(hairline(p[0], p[2])) + .012 and not (abs(p[0]) > .2 and p[1] < EY+.055 and p[2] < .10): CURL.append((p, r, tw, d))
def hair_curly(x, y, z):
    s = skull(x, y, z); f = smax(s - .042, (hairline(x, z) - y)*.75, .03)
    for p, r, tw, d in CURL:
        a, b, c = x - p[0], y - p[1], z - p[2]; q = np.sqrt(a*a + b*b + c*c); near = q < r*2.2
        if not near.any(): continue
        a, b, c, q = a[near], b[near], c[near], q[near]
        e1 = np.cross(d, [0, 1, 0] if abs(d[1]) < .8 else [1, 0, 0]); e1 /= np.linalg.norm(e1); e2 = np.cross(d, e1)
        ang = np.arctan2(a*e1[0]+b*e1[1]+c*e1[2], a*e2[0]+b*e2[1]+c*e2[2])
        f[near] = smin(f[near], q - r + .0085*np.sin(ang + 95*q + tw), .016)          # a little spiral on each curl
    return f
part("Head_HairCurly", hair_curly, (-.44, -.36, -.42), (.44, .52, .52), .0075, 3000, soft=.006)

# ============================================================ headset
def headset(x, y, z):
    yy = y - EY; ax = np.abs(x); r = np.sqrt((x/.316)**2 + ((yy-.075)/.382)**2)            # band over the crown
    f = np.maximum(np.maximum(np.abs(r - 1)*.31 - .008, np.abs(z - .03) - .020), -yy) - .003
    cup = lambda c, rr, h: np.sqrt(np.maximum(np.sqrt((yy + .035)**2 + ((z - .035)*1.12)**2) - rr + .012, 0)**2 + np.maximum(np.abs(ax - c) - h + .012, 0)**2) - .012
    f = np.minimum(f, smin(cup(.300, .082, .024), cup(.328, .060, .022), .006))
    f = smin(f, box(ax, yy, z, (.322, .045, .032), (.010, .06, .014), .006), .008)
    f = smin(f, chain(x, yy, z, [(.335, -.050, .02, .0085), (.330, -.120, -.08, .0070), (.255, -.190, -.215, .0065), (.150, -.225, -.300, .0065)], .001), .008)
    return np.minimum(f, ell(x, yy, z, (.128, -.230, -.318), (.028, .017, .017)))
part("Head_Gear", headset, (-.38, -.33, -.36), (.38, .44, .16), .0055, 740, soft=.004)

# ============================================================ torso
JT = [(-.95, .520, .285, .290, 2.35), (-.80, .530, .295, .300, 2.35), (-.70, .580, .340, .335, 2.3), (-.45, .578, .340, .325, 2.3), (-.10, .595, .350, .335, 2.35),
      (.25, .625, .345, .355, 2.4), (.50, .700, .312, .340, 2.3), (.85, .70, .27, .31, 2.3)]
def torso(x, y, z, grow=0):
    f = sect(x, y, z, JT) - grow
    return smax(f, y - (.862 + grow - .17*np.abs(x) - .10*step(-z, .05, .30)), .11)        # shoulder slope
def open_w(y): return np.interp(y, [-1, -.80, -.4, .1, .45, .62, .75, .9], [.225, .215, .215, .185, .160, .150, .160, .19])
def torso_folds(x, y, z):
    w = crumple(x*.7, y, z, 23, 1.5, 21)*bell(y, -.60, .17)*.021                          # stacked above the waistband
    ax = np.abs(x); d = (y - .18) - (ax - .5)*.9                                           # pull lines from the armpits
    pull = ridge(np.sin(24*d + 1.6*noise(x, y, z, 22, 1.2)) * 1.1)*bell(ax, .46, .20)*bell(y, .12, .28)*.014
    return w + pull + .010*noise(x, y, z, 23, (1.3, 1.0, 1.3))*step(-y, -.4, .3)
def jacket(x, y, z):
    ax = np.abs(x); w = open_w(y); fr = z < 0
    f = torso(x, y, z) - torso_folds(x, y, z)*step(y, -.79, -.70)
    f = f - step(-y, .775, .79)*.006*np.cos(np.arctan2(x/.53, z/.3)*46)                    # ribbed waistband
    f = f - .016*step(z, .02, .06)*step(y, .345 - .05*ax, .358 - .05*ax)                   # back yoke
    f = f - .012*np.exp(-((ax - w - .030)/.026)**2)*fr                                     # stiff front edge with the zip
    pk = np.maximum(np.abs(ax - .395) - .125, np.abs(y - .115) - .135); f = f - .016*step(-pk, -.004, .008)*fr       # chest pockets
    fl = np.maximum(np.abs(ax - .395) - .135, np.abs(y - .225) - .045 - .10*np.maximum(.0, .06 - np.abs(ax - .395))); f = f - .016*step(-fl, -.004, .006)*fr
    f = f - .013*bell((ax - .42)*.90 + (y + .40)*.42, 0, .020)*bell(y, -.40, .12)*fr       # hand-pocket welts
    f = smax(f, -np.maximum((ax - w)*.95, z + .16), .022)                                  # open front
    f = smax(f, -np.maximum(np.sqrt(x*x + (z - .02)**2) - .215, .60 - y), .03)             # neck hole
    return smax(f, -(y + .925), .02)
def collar(x, y, z):
    """Turned-down collar: a stand round the neck and a leaf folded over it."""
    zz = z - .02; r = np.sqrt((x/.225)**2 + (zz/.232)**2); th = np.arctan2(np.abs(x), -zz); bk = step(zz, -.22, .18)
    top = .840 + .105*bk; d = (r - 1)*.23
    stand = np.sqrt(np.maximum(np.abs(d) - .008, 0)**2 + np.maximum(np.maximum(.70 - y, y - top), 0)**2) - .018
    low = top - .100 - .055*bell(th, .62, .38); t = np.clip((top - y)/.16, 0, 1.4)
    leaf = np.sqrt(np.maximum(np.abs(d - .032 - .090*t**1.2) - .004, 0)**2 + np.maximum(np.maximum(low - y, y - top), 0)**2) - .014
    f = smin(stand, leaf, .022); return smax(f, (.52 - th)*.22 - .35*np.maximum(.80 - y, 0), .012)
if part("UpperTorso_Jacket", jacket, (-.72, -.96, -.46), (.72, .88, .48), .0115, 2300, soft=.010):
    PIECES["UpperTorso_Jacket"].join(make(collar, (-.44, .55, -.44), (.44, 1.0, .46), .0085, 560))
def shirt(x, y, z):
    f = torso(x, y, z, -.050 + .058*step(-y, .50, .82))
    f = f - (.012*ridge(np.sin(20*(y + .55*np.abs(x)) + 2*noise(x, y, z, 31, 1.4)))*bell(y, -.62, .22) + .007*noise(x, y, z, 32, 1.6))
    f = smin(f, cap(x, y, z, (0, .5, .02), (0, .74, .02), .22, .192), .07)
    tilt = .22*np.clip(z + .08, -.2, .3); f = smax(f, y - (.755 + tilt), .015); r = np.sqrt(x*x + (z-.015)**2)
    f = smin(f, np.sqrt((r - .188)**2*1.4 + (y - (.742 + tilt))**2*.35) - .013, .008)      # neckband
    f = np.maximum(f, -(r - .165) - 9*(y < .60))
    f = np.maximum(f, np.maximum(z - .02, np.abs(x) - open_w(y) - .006) - 9*(y > .62))
    return np.maximum(f, -(y + .93))
part("UpperTorso_Shirt", shirt, (-.34, -.96, -.42), (.34, .86, .30), .010, 420)
# blank card clipped to the left chest pocket
def card_at(x, y, z):
    zz = surf_z(jacket, -.40, .10, -.5, 0); a = .10; X, Y = x + .40, y - .075
    return X*math.cos(a) - (z - zz)*math.sin(a)*2, Y, (z - zz) + X*.22 + .016 + .10*(Y - .10)*0
def card(x, y, z): X, Y, Z_ = card_at(x, y, z); return box(X, Y, Z_, (0, 0, 0), (.058, .084, .0065), .005)
def clip(x, y, z):
    X, Y, Z_ = card_at(x, y, z); return np.minimum(box(X, Y, Z_, (0, .100, -.002), (.018, .032, .010), .005), box(X, Y, Z_, (0, .062, -.007), (.030, .006, .004), .002))
part("UpperTorso_Card", card, (-.50, -.04, -.46), (-.30, .19, -.26), .0035, 60)
part("UpperTorso_Gear", clip, (-.50, .06, -.46), (-.30, .24, -.26), .0035, 60, keep=.01)

# ============================================================ pelvis
PT = [(.26, .488, .262, .262, 2.3), (.10, .510, .275, .278, 2.3), (-.05, .540, .288, .305, 2.35), (-.20, .555, .285, .315, 2.35), (-.45, .50, .24, .28, 2.2)]
def pelvis(x, y, z):
    ax = np.abs(x)
    f = smax(sect(x, y, z, PT), -(y + .30), .10)
    f = smin(f, cap(ax, y, z, (HIP_X-.01, -.16, 0), (HIP_X, -.24, 0), .262), .06)
    f = smin(f, ell(ax, y, z, (.17, -.14, .165), (.165, .165, .155)), .07)
    f = smax(f, -ell(x, y, z, (0, -.48, 0), (.045, .13, .5)), .05)
    f = f + .012*bell(x, 0, .022)*step(z, .1, .2)*step(-y, -.08, .02)                      # seat seam
    f = f - .010*bell(x + .018, 0, .035)*step(-z, .1, .2)*step(-y, -.05, 0)                # fly
    th = np.arctan2(ax - .02, -(y + .33)); f = f - .016*ridge(np.sin(9*th + 1.5*noise(x, y, z, 41, 1.5)))*bell(np.sqrt(x*x + (y+.28)**2), .17, .10)*step(-z, .12, .22)
    f = f + .010*bell((ax-.36)*.8 + (y+.03)*.6, 0, .014)*step(-z, .02, .1)*step(-y, -.06, 0)  # slant pockets
    return smax(f, y - .235, .02)
part("LowerTorso_Trousers", pelvis, (-.66, -.54, -.44), (.66, .28, .46), .0095, 850, soft=.010)
def belt(x, y, z):
    s = sect(x, y, z, PT); f = smax(np.maximum(s - .024, -(s + .02)), np.abs(y - .075) - .042, .012)
    f = smin(f, box(x, y, z, (0, .075, -.305), (.062, .050, .018), .010), .004); f = np.maximum(f, -box(x, y, z, (.006, .075, -.33), (.040, .030, .016), .006))
    X, Z = x - .555, z - .065                                                              # radio in a holster on the right hip
    f = np.minimum(f, box(X, y, Z, (.030, -.045, 0), (.040, .125, .062), .016)); f = np.minimum(f, box(X, y, Z, (.034, -.085, 0), (.048, .075, .070), .012))
    f = np.minimum(f, cap(X, y, Z, (.028, .08, .038), (.028, .245, .038), .013, .009)); f = np.minimum(f, cap(X, y, Z, (.028, .07, -.030), (.028, .100, -.030), .016))
    f = np.minimum(f, cap(x, y, z, (-.585, .055, .05), (-.590, -.150, .05), .026)); f = np.minimum(f, cap(x, y, z, (-.585, .075, .05), (-.585, .100, .05), .038))  # small torch
    f = np.minimum(f, box(x, y, z, (-.572, -.02, .05), (.034, .040, .040), .012))
    return np.minimum(f, box(x, y, z, (-.36, .02, .285), (.075, .070, .045), .018))        # flat pouch at the back
part("LowerTorso_Gear", belt, (-.67, -.21, -.37), (.68, .28, .36), .0080, 780, soft=.004)

# ============================================================ arms (right side; +X is the outside)
def lean(y): return -.100*step(y, -.45, .20)                      # the shoulder sits closer to the body than the joint
def sleeve(x, y, z):
    x = x - lean(y); q = ARM_PIVOT
    r, = look([(-.80, .150), (-E, .157), (-.35, .168), (-.05, .180), (.15, .190), (q, .190), (.5, .190)], y)
    f = np.sqrt(x*x + (y - np.clip(y, -E, q))**2 + (z*.96)**2) - r
    f = f - .024*crumple(x, y, z, 27, 1.5, 51)*(bell(y, -.56, .17) + .35*bell(y, -.16, .2))
    return f - .013*ridge(np.sin(17*(y - .10) + 2.4*np.arctan2(z, x) + noise(x, y, z, 52, 1.5)))*bell(y, .12, .17)
pair("UpperArm_Jacket", sleeve, (-.34, -.80, -.27), (.26, .48, .27), .0095, 640, soft=.010)
def armband(x, y, z): f = sleeve(x, y, z); return np.maximum(np.maximum(f - .013, -(f + .02)), np.abs(y + .115) - .040)
pair("UpperArm_Trim", armband, (-.34, -.18, -.27), (.26, -.05, .27), .0085, 150)
def forearm(x, y, z):                                              # sleeve turned back below the elbow
    r, = look([(-.30, .150), (-.05, .152), (.15, .156), (F, .160), (.8, .160)], y)
    f = np.sqrt(x*x + (y - np.minimum(y, F))**2 + (z*.95)**2) - r
    f = f - .022*crumple(x, y, z, 29, 1.6, 61)*(bell(y, .42, .18) + .5*bell(y, .12, .12))
    sl = y + .03*np.sin(np.arctan2(x, z) + .8)                                             # the turn-ups sit a little askew
    roll = lambda c, h, g: np.sqrt(np.maximum(np.abs(sl - c) - h, 0)**2 + np.maximum(np.sqrt(x*x + (z*.95)**2) - r - g + .012, 0)**2) - .014
    f = smin(f, roll(.0, .055, .022 + .004*noise(x, y, z, 63, 3)), .006); f = smin(f, roll(-.045, .045, .012), .006)
    f = smax(f, -(sl + .095), .012); return smax(f, -np.maximum(np.sqrt(x*x + z*z) - .128, sl + .035), .008)
part("LowerArm_Jacket", forearm, (-.23, -.16, -.23), (.23, .74, .23), .0080, 620, soft=.008)
def bare(x, y, z):
    a, b = look([(-.70, .061, .077), (-F, .0620, .0775), (-.42, .068, .086), (-.22, .092, .106), (-.02, .112, .120), (.10, .115, .122)], y); yc = np.maximum(y, -F)
    q = np.sqrt((x/a)**2 + (z/b)**2); f = (q - 1)*a
    f = smax(f, -(y + .565), .05); f = smin(f, ell(x, y, z, (0, -.500, .066), (.024, .026, .024)), .03)     # wrist bone
    return smax(f, y - .08, .02)
part("LowerArm_Skin", bare, (-.15, -.64, -.16), (.15, .11, .16), .0070, 220)
def hand(x, y, z):                                                 # thumb forward, palm towards the body (-X)
    f = chain(x, y, z*.80, [(0, .22, 0, .067), (0, .135, 0, .067), (.002, .07, 0, .067)], .001); f = smax(f, y - .145, .012)
    f = smin(f, box(x - .006, y, z, (0, -.045, .004), (.040, .105, .112), .036), .07)
    f = smin(f, ell(x, y, z, (-.022, -.02, -.080), (.036, .080, .042)), .035)              # ball of the thumb
    f = smin(f, ell(x, y, z, (-.020, -.04, .080), (.030, .080, .034)), .03); fin = None
    for i, (zz, ln, sp, cu) in enumerate(((-.082, .92, -.10, .85), (-.028, 1.0, -.03, 1.0), (.027, .95, .03, 1.1), (.078, .76, .10, 1.25))):
        k = 1 if i < 3 else .88; ang = .16*cu; p = np.array([.008, -.115, zz]); pts = [(*p, .0290*k)]
        for L, da, r in ((.115, .34, .0265), (.075, .42, .0245), (.055, .25, .0205)):
            p = p + np.array([-math.sin(ang), -math.cos(ang), sp])*L*ln; pts.append((*p, r*k)); ang += da*cu
        g = chain(x, y, z, pts, .012); fin = g if fin is None else np.minimum(fin, g)
        f = smin(f, ell(x, y, z, (.030, -.118, zz), (.018, .026, .020)), .02)              # knuckle
    f = smin(f, fin, .024)
    return smin(f, chain(x, y, z, [(-.018, .005, -.075, .036), (-.034, -.085, -.140, .031), (-.046, -.165, -.158, .028), (-.056, -.225, -.150, .0215)], .02), .028)
pair("Hand_Skin", hand, (-.24, -.44, -.22), (.10, .30, .16), .0065, 700, soft=.004)

# ============================================================ legs (right side; +X is the outside)
def thigh(x, y, z):
    r, = look([(-.9, .188), (-K, .190), (-.42, .200), (-.10, .232), (.25, .262), (K, .268), (1, .268)], y)
    f = np.sqrt((x*1.02)**2 + (y - np.clip(y, -K, K))**2 + (z*.97)**2) - r
    f = f - .024*crumple(x, y, z, 24, 1.5, 71)*(bell(y, -.60, .17) + .30*bell(y, -.15, .22))
    f = f - .016*ridge(np.sin(13*(y - .35 + .5*x) + noise(x, y, z, 72, 1.5)))*bell(y, .40, .17)
    pk = box(x, y, z, (.215, -.07, .01), (.062, .150, .120), .024); pk = smax(pk, -box(x, y, z, (.285, -.10, .01), (.016, .10, .012), .006), .008)
    return smin(smin(f, pk, .014), box(x, y, z, (.226, .060, .01), (.066, .042, .130), .016), .006)
pair("UpperLeg_Trousers", thigh, (-.31, -.84, -.32), (.33, .90, .32), .0110, 780, soft=.010)
def shin(x, y, z):
    r, = look([(-.55, .165), (-.47, .172), (-.38, .196), (-.20, .196), (.15, .204), (C, .193), (1, .193)], y)
    f = np.sqrt(x*x + (y - np.minimum(y, C))**2 + ((z - .022*bell(y, .15, .3))*.96)**2) - r
    f = f - .024*crumple(x, y, z, 26, 1.5, 81)*(.9*bell(y, .46, .17) + bell(y, -.34, .13) + .25)
    f = f - .013*bell(y, C-.02, .16)*bell(np.arctan2(x, -z), 0, .85)                       # knee patch
    f = smax(f, -(y + .47), .035); return smax(f, -np.maximum(np.sqrt(x*x + z*z) - .148, y + .43), .015)
part("LowerLeg_Trousers", shin, (-.28, -.50, -.28), (.28, .84, .30), .0105, 680, soft=.010)

# ============================================================ boots
def lace_line(s): return .235 - .185*s**.8, -.128 - .215*s**1.2                         # height and depth down the instep
def upper(x, y, z):
    ax = np.abs(x)
    f = U(.09, cap(x, y, z, (0, .20, .012), (0, .04, .05), .136, .136), cap(x, y, z, (0, .10, -.05), (0, -.03, -.36), .128, .112), ell(x, y, z, (0, -.055, -.445), (.156, .118, .185)), ell(x, y, z, (0, -.03, .115), (.140, .125, .142)), ell(x, y, z, (0, -.06, -.16), (.142, .10, .22)))
    f = smax(f, -(y + .09), .012)
    f = f - .013*step(-z - .35*y, .385, .397) - .013*step(z - .25*y, .075, .087)*step(-y, -.13, -.11)         # toe cap and heel counter
    return f - .014*step(ax, .052 + .02*step(-z, .1, .3), .062 + .02*step(-z, .1, .3))*step(y, .045, .06)*step(-z, .02, .04)*step(z, -.35, -.33)   # facings either side of the laces
part("Foot_Boots", upper, (-.20, -.12, -.66), (.20, .36, .30), .0080, 620, soft=.004)
def surf_y(f, z):
    ys = np.linspace(.4, -.1, 600); d = f(np.zeros(600), ys, np.full(600, z)); return float(ys[np.argmax(d < 0)])
LACE = []
for i in range(5):
    zz = -.150 - .043*i; LACE.append((surf_y(upper, zz), zz))
def sole(x, y, z):
    ax = np.abs(x); w = np.interp(z, [-.66, -.55, -.44, -.30, -.12, .05, .18, .30], [.10, .150, .176, .164, .138, .146, .156, .12])
    f = smax((ax - w)*.95, np.sqrt(np.maximum(np.abs(z + .195) - .365, 0)**2 + (ax*.55)**2) - .10, .02)
    f = smax(f, np.abs(y + .1125) - .0375, .012); f = np.maximum(f, -box(x, y, z, (0, -.156, -.02), (.3, .024, .075), .008))
    for yy, zz in LACE: f = np.minimum(f, cap(ax, y, z, (0, yy + .006, zz), (.070, yy - .012, zz + .012), .0125))
    return f
part("Foot_Sole", sole, (-.21, -.158, -.68), (.21, .30, .31), .0070, 420, soft=.004, keep=.005)

# ============================================================ make the objects
COL = dict(Skin=[198, 148, 118], Eyes=[232, 228, 222], Iris=[84, 60, 42], Pupil=[14, 12, 12], Brow=[48, 34, 26], Hair=[52, 36, 27], Jacket=[84, 88, 62], Shirt=[62, 62, 60],
           Trousers=[142, 126, 98], Boots=[156, 124, 86], Sole=[88, 70, 52], Gear=[38, 38, 36], Trim=[176, 84, 48], Card=[214, 210, 198])
MATS = dict(Sole="SmoothPlastic", Skin="SmoothPlastic", Eyes="SmoothPlastic", Iris="SmoothPlastic", Pupil="SmoothPlastic", Gear="SmoothPlastic", Card="SmoothPlastic")
layer = lambda n: "Hair" if "Hair" in n else n.split("_")[1]
to_bl = lambda p: V((p[0], -p[2], p[1]))
scene = bpy.context.scene; MAT = {}
srgb = lambda c: tuple(((v/255+.055)/1.055)**2.4 for v in c)
def material(k, c, rough):
    m = bpy.data.materials.new(k); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*srgb(c), 1); b.inputs["Roughness"].default_value = rough; b.inputs["Specular"].default_value = .35; m.diffuse_color = (*srgb(c), 1); return m
for k, c in COL.items(): MAT[k] = material(k, c, dict(Skin=.52, Eyes=.15, Iris=.12, Pupil=.08, Hair=.55, Brow=.7, Boots=.7, Gear=.5, Card=.5).get(k, .9))
pieces = bpy.data.collections.new("Pieces"); scene.collection.children.link(pieces)
info = {}
import bmesh
for name in sorted(PIECES):
    G = PIECES[name]; me = bpy.data.meshes.new(name)
    me.from_pydata([to_bl(p) for p in G.v], [], G.f); me.update()
    bad = sum(1 for f in me.polygons if f.normal.dot(sum((to_bl(G.n[i]) for i in f.vertices), V())) < -.2 * len(f.vertices))
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.use_auto_smooth = True; me.auto_smooth_angle = PI
    me.normals_split_custom_set_from_vertices([to_bl(n).normalized() for n in G.n])
    bm = bmesh.new(); bm.from_mesh(me); op = sum(1 for e in bm.edges if not e.is_manifold); vol = bm.calc_volume(signed=True); bm.free()
    me.materials.append(MAT[layer(name)]); pieces.objects.link(bpy.data.objects.new(name, me))
    tris = sum(len(f.vertices) - 2 for f in me.polygons); lo, hi = G.v.min(0), G.v.max(0)
    info[name] = dict(part=name.split("_")[0], triangles=tris, size=[round(float(v), 4) for v in hi - lo], center=[round(float(v), 4) for v in (lo + hi)/2],
                      material=MATS.get(layer(name), "Fabric" if layer(name) != "Hair" and layer(name) != "Brow" else "SmoothPlastic"), color=COL[layer(name)], reflectance=0)
    print(f"{name:24s} tris {tris:5d}  open edges {op}  flipped {bad}  volume {vol:.4f}")
both = lambda n: n[:4] not in ("Left", "Righ") and any(k in n for k in ("Arm", "Leg", "Foot"))
hairs = {n: d["triangles"] for n, d in info.items() if "Hair" in n}; total = sum(d["triangles"] for d in info.values())
worn = total - sum(hairs.values()) + max(hairs.values(), default=0) + sum(d["triangles"] for n, d in info.items() if both(n))
print("TOTAL", len(info), "objects", total, "triangles;", worn, "worn, with both arms and legs and the heaviest hair")
joints = dict(note="Offsets from each part's own centre, in studs, Roblox axes. Left side: negate x.",
    Waist=dict(LowerTorso=[0, .2, 0], UpperTorso=[0, -.8, 0]), Neck=dict(UpperTorso=[0, .8, 0], Head=[0, -.6, 0]),
    RightShoulder=dict(UpperTorso=[SHOULDER_X, SHOULDER_Y, 0], RightUpperArm=[0, round(ARM_PIVOT, 4), 0]),
    RightElbow=dict(RightUpperArm=[0, -.5845, 0], RightLowerArm=[0, .526, 0]), RightWrist=dict(RightLowerArm=[0, -.526, 0], RightHand=[0, .15, 0]),
    RightHip=dict(LowerTorso=[HIP_X, -.2, 0], RightUpperLeg=[0, .6085, 0]), RightKnee=dict(RightUpperLeg=[0, -.6085, 0], RightLowerLeg=[0, .5965, 0]),
    RightAnkle=dict(RightLowerLeg=[0, -.5965, 0], RightFoot=[0, .15, 0]))
if not WANT:
    json.dump(dict(totalTriangles=total, wornTriangles=worn, hair="wear exactly one Head_Hair* mesh", joints=joints, pieces=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "people.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)

# ============================================================ assembled previews
def rot(x=0, y=0, z=0): return M.Rotation(z, 4, "Z") @ M.Rotation(y, 4, "Y") @ M.Rotation(x, 4, "X")
D = math.radians
G2B = M(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1)))
def pose(name, origin, P, hair="Short", look={}):
    """Forward kinematics in Roblox axes. +x rotation swings a limb forward."""
    col = bpy.data.collections.new(name); scene.collection.children.link(col); own = {k: material(name + k, c, MAT[k].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value) for k, c in look.items()}
    Tm = lambda p: M.Translation(V(p)); W = {}
    W["LowerTorso"] = Tm(origin)
    def j(par, child, a, b, key): W[child] = W[par] @ Tm(a) @ rot(*[D(k) for k in P.get(key, (0, 0, 0))]) @ Tm([-c for c in b])
    j("LowerTorso", "UpperTorso", (0, .2, 0), (0, -.8, 0), "Waist"); j("UpperTorso", "Head", (0, .8, 0), (0, -.6, 0), "Neck")
    for s, x in (("Left", -1), ("Right", 1)):
        j("UpperTorso", s+"UpperArm", (x*SHOULDER_X, SHOULDER_Y, 0), (0, ARM_PIVOT, 0), s+"Shoulder")
        j(s+"UpperArm", s+"LowerArm", (0, -E, 0), (0, F, 0), s+"Elbow"); j(s+"LowerArm", s+"Hand", (0, -F, 0), (0, .15, 0), s+"Wrist")
        j("LowerTorso", s+"UpperLeg", (x*HIP_X, -.2, 0), (0, K, 0), s+"Hip")
        j(s+"UpperLeg", s+"LowerLeg", (0, -K, 0), (0, C, 0), s+"Knee"); j(s+"LowerLeg", s+"Foot", (0, -C, 0), (0, .15, 0), s+"Ankle")
    for pt, w in W.items():
        for n in PIECES:
            pn = n.split("_")[0]
            if "Hair" in n and hair not in n: continue
            if pn == pt or (pt[:4] in ("Left", "Righ") and pn == pt.replace("Left", "").replace("Right", "")):
                o = bpy.data.objects.new(f"{name}:{pt}:{n}", bpy.data.objects[n].data); col.objects.link(o); o.matrix_world = G2B @ w @ G2B.inverted()
                if layer(n) in own: o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = own[layer(n)]
    return col
Y0 = .3 + 1.193 + 1.217 + .2
STAND = dict(LeftShoulder=(4, 0, -7), RightShoulder=(4, 0, 7), LeftElbow=(14, 0, 3), RightElbow=(14, 0, -3), LeftHip=(0, 0, -4), RightHip=(0, 0, 4), LeftAnkle=(0, 0, 4), RightAnkle=(0, 0, -4))
RUN = dict(Waist=(-8, 0, 0), Neck=(6, 0, 0), RightShoulder=(55, 0, 6), LeftShoulder=(-55, 0, -6), RightElbow=(85, 0, 0), LeftElbow=(80, 0, 0),
           LeftHip=(60, 0, 0), LeftKnee=(-80, 0, 0), RightHip=(-20, 0, 0), RightKnee=(-80, 0, 0), LeftAnkle=(5, 0, 0), RightAnkle=(-20, 0, 0))
B_ = dict(Skin=[232, 190, 160], Hair=[120, 78, 44], Brow=[92, 60, 38], Iris=[70, 96, 84], Jacket=[132, 120, 88], Trousers=[78, 76, 66], Shirt=[108, 104, 88], Trim=[52, 104, 150])
C_ = dict(Skin=[104, 68, 48], Hair=[24, 20, 19], Brow=[24, 18, 16], Iris=[44, 28, 20], Jacket=[62, 64, 62], Trousers=[122, 116, 88], Shirt=[128, 118, 96], Trim=[196, 156, 52])
cast = dict(Stand=pose("Stand", (0, Y0, 0), STAND), Run=pose("Run", (12, Y0 + .1, 0), RUN, "Long", B_), Long=pose("Long", (24, Y0, 0), STAND, "Long", B_), Curly=pose("Curly", (36, Y0, 0), STAND, "Curly", C_))
pieces.hide_render = True
bpy.ops.mesh.primitive_plane_add(size=300); fl = bpy.context.object; fl.data.materials.append(material("Floor", (112, 108, 102), .8))
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.36, .37, .38, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .6
def light(loc, size, power, col, at):
    l = bpy.data.lights.new("L", "AREA"); l.size = size; l.energy = power; l.color = col; o = bpy.data.objects.new("L", l); scene.collection.objects.link(o)
    o.location = to_bl(loc); o.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler()
for cx in (0, 12, 24, 36):
    for sg in (1, -1): light((cx + 4, 8, -6*sg), 2.5, 360, (1, .95, .88), (cx, 3, 0)); light((cx - 5*sg, 5, -4*sg), 3, 110, (.8, .9, 1), (cx, 3, 0))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam
def view(loc, at, lens=85):
    cam.location = to_bl(loc); cam.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens
view((6, 4, -16), (0, 2.9, 0))
if not WANT:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "people.blend"), compress=True)
    if os.path.exists(os.path.join(OUT, "people.blend1")): os.remove(os.path.join(OUT, "people.blend1"))
sys.stdout.flush()
if "norender" in ARGS: sys.exit()
quick = "quick" in ARGS
scene.render.engine = "CYCLES"; scene.cycles.samples = 16 if quick else 80; scene.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = True
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .35
R = scene.render; R.resolution_x, R.resolution_y = (640, 1000) if quick else (900, 1400)
SHOTS = dict(front=("Stand", (0, 3.1, -17), (0, 2.85, 0), 90), back=("Stand", (0, 3.4, 17), (0, 2.85, 0), 90), quarter=("Stand", (9.5, 4, -14), (0, 2.85, 0), 90), side=("Stand", (17, 3.1, 0), (0, 2.85, 0), 90),
    game_view=("Long", (3, 8.0, 10), (0, 3.3, 0), 70), face=("Stand", (1.6, 5.35, -5.5), (0, 5.1, 0), 170), face_front=("Stand", (0, 5.2, -6), (0, 5.1, 0), 190), profile=("Stand", (6, 5.2, -.3), (0, 5.1, 0), 175),
    face_long=("Long", (-1.8, 5.35, -5.5), (0, 5.05, 0), 165), face_curly=("Curly", (1.8, 5.35, -5.5), (0, 5.1, 0), 165),
    hair_short=("Stand", (-2.6, 7, 5), (0, 5.05, 0), 150), hair_long=("Long", (-2.6, 7, 5), (0, 4.95, 0), 140), hair_curly=("Curly", (-2.6, 7, 5), (0, 5.05, 0), 145),
    jacket_back=("Stand", (-3, 5.6, 8.5), (0, 3.9, 0), 90), jacket_front=("Curly", (2.5, 4.6, -9), (0, 3.9, 0), 100), hand=("Stand", (4.5, 3, -4), (.95, 2.5, 0), 150), boots=("Stand", (4, 2, -5), (0, .5, 0), 90),
    run=("Run", (17, 3.4, -5), (0, 2.9, 0), 85), run_front=("Run", (8, 4.4, -14), (0, 2.9, 0), 85), run_back=("Run", (-7, 5, 14.5), (0, 2.9, 0), 85), run_joints=("Run", (10, 2.6, -3), (0, 2.3, 0), 105))
CX = dict(Stand=0, Run=12, Long=24, Curly=36)
for n, (who, l, a, f) in SHOTS.items():
    if opt("only") and n not in opt("only"): continue
    for k, c in cast.items(): c.hide_render = k != who
    view((l[0] + CX[who], *l[1:]), (a[0] + CX[who], *a[1:]), f); R.filepath = os.path.join(OUT, "renders", n + ".png"); bpy.ops.render.render(write_still=True)
