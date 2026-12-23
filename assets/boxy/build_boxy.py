"""Builds the blocky crew: the outfit of assets/people on the standard blocky R15 body, plus renders.

Run: Blender -b -P build_boxy.py -- <outdir> [norender | quick] [only=shot,shot] [parts=Head,Hand...]

All shape data is in Roblox axes and studs, relative to the centre of the
piece's own body part: +X right, +Y up, front is -Z. Joints and part sizes are
those of the standard blocky R15 rig.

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
    for _ in range(40):                                       # fill cells that touch only corner to corner: they would give edges with four faces
        S = F < 0; n = 0
        for u, v in ((0, 1), (0, 2), (1, 2)):
            at = lambda i, j: tuple(slice(i, F.shape[a] - 1 + i) if a == u else slice(j, F.shape[a] - 1 + j) if a == v else slice(None) for a in range(3))
            A, B, D, E_ = S[at(0, 0)], S[at(1, 0)], S[at(0, 1)], S[at(1, 1)]; amb = (A == E_) & (B == D) & (A != B); n += int(amb.sum())
            for i, j, out in ((0, 0, ~A), (1, 0, ~B)): F[at(i, j)][amb & out] = -.02*h
        if n == 0: break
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
def reduce(v, fs, ratio, sym):
    me = bpy.data.meshes.new("t"); me.from_pydata(v.tolist(), [], fs.tolist()); o = bpy.data.objects.new("t", me); bpy.context.scene.collection.objects.link(o)
    md = o.modifiers.new("d", "DECIMATE"); md.ratio = min(1, ratio); md.use_collapse_triangulate = True
    if sym: md.use_symmetry = True; md.symmetry_axis = "X"
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); ev.calc_loop_triangles()
    v, fs = np.array([q.co[:] for q in ev.vertices]), np.array([t.vertices[:] for t in ev.loop_triangles])
    bpy.data.objects.remove(o); bpy.data.meshes.remove(me); return v, fs
def settle(f, v0, fc):
    """Back onto the surface; a vertex that would fold a triangle over stays where it was."""
    nm = lambda v: np.cross(v[fc[:, 1]] - v[fc[:, 0]], v[fc[:, 2]] - v[fc[:, 0]])
    N0, v = nm(v0), project(f, v0, 2, .010)
    for _ in range(6):
        N1 = nm(v); fold = (N0*N1).sum(1) < .35*np.linalg.norm(N0, axis=1)*np.linalg.norm(N1, axis=1)
        if not fold.any(): break
        v[np.unique(fc[fold])] = v0[np.unique(fc[fold])]
    return v
def make(f, lo, hi, h, tris, sym=False, keep=.03, soft=.007, flat=.65):
    """Mesh an SDF to about `tris` triangles, most of them where the surface bends."""
    P, Q = nets(f, lo, hi, h)
    par = np.arange(len(P))        # drop stray crumbs
    while True:
        m = par[Q].min(1); new = par.copy()
        for k in range(4): np.minimum.at(new, Q[:, k], m)
        new = new[new]
        if (new == par).all(): break
        par = new
    ids, cn = np.unique(par, return_counts=True); ok = np.isin(par, ids[cn > keep*len(P)]); re = np.cumsum(ok) - 1; Q = re[Q[ok[Q[:, 0]]]]; P = P[ok]
    P = project(f, P, 1, h)
    v, fs = P, Q; cur = 2*len(Q)
    while True:                                               # in stages: flat faces fall apart when reduced in one go
        goal = max(tris, int(cur*.35)); v, fs = reduce(v, fs, goal/cur, sym); v = settle(f, v, fs); cur = len(fs)
        if goal == tris: break
    G = Geo(); G.v, G.f = v, [tuple(int(i) for i in t) for t in fs]
    n = grad(f, G.v, soft); n = n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
    w = np.zeros_like(n); fn = np.cross(v[fs[:, 1]] - v[fs[:, 0]], v[fs[:, 2]] - v[fs[:, 0]])      # leaning towards the biggest faces keeps flat panels even
    for k in range(3): np.add.at(w, fs[:, k], fn)
    n = n*(1 - flat) + flat*w / np.maximum(np.linalg.norm(w, axis=1), 1e-9)[:, None]
    G.n = n / np.maximum(np.linalg.norm(n, axis=1), 1e-6)[:, None]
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

# ============================================================ the standard blocky R15 rig: joints from each part's own centre
SH_T, SH_A, EL_A, EL_F, WR_F, WR_H = .563, .394, -.334, .259, -.501, .125           # shoulder, elbow, wrist
HP_T, HP_L, KN_L, KN_S, AN_S, AN_F = -.2, .421, -.401, .379, -.547, .102            # hip, knee, ankle
def rect(x, z, hx, hz, r):
    """Rounded rectangle in two dimensions."""
    a, b = np.abs(x) - hx + r, np.abs(z) - hz + r
    return np.sqrt(np.maximum(a, 0)**2 + np.maximum(b, 0)**2) + np.minimum(np.maximum(a, b), 0) - r
def knuckle(d, y, z, pv, r, up, k=.04):
    """Rounds the end of a block about the joint's own axis, so a bent limb never opens a gap."""
    t = np.maximum(y - pv, 0) if up else np.minimum(y - pv, 0)
    return smax(d, np.sqrt(t*t + z*z) - r - .10*step(-np.abs(t), -.03, 0), k)
def surf_z(f, x, y, z0=-.8, z1=-.1):
    zs = np.linspace(z0, z1, 900); return float(zs[np.argmax(f(np.full(900, x), np.full(900, y), zs) < 0)])

# ============================================================ head
HC, HH = (0, .045, 0), (.580, .550, .565)
def block(x, y, z, g=0, r=.20): return box(x, y, z, HC, tuple(h + g for h in HH), r + g)
def head(x, y, z):
    f = block(x, y, z)
    return smin(f, smax(np.sqrt(x*x + (z-.02)**2) - .275, np.maximum(-(y + .78), y), .02), .06)
part("Head_Skin", head, (-.64, -.82, -.62), (.64, .64, .62), .014, 420, sym=True, soft=.006)
FZ = -HH[2]
def dome(c, rx, ry, lift, seg=20, rings=2):
    """A shallow oval lens on the front of the face."""
    G = Geo(); v, n = [(c[0], c[1], c[2] - lift)], [(0, 0, -1)]
    for j in range(1, rings + 1):
        q = j/rings
        for i in range(seg):
            t = 2*PI*i/seg; e = V((math.cos(t)*q*lift*1.6/rx, math.sin(t)*q*lift*1.6/ry, -1)).normalized()
            v.append((c[0] + rx*q*math.cos(t), c[1] + ry*q*math.sin(t), c[2] - lift*(1 - q*q))); n.append(e[:])
    G.v, G.n = np.array(v), np.array(n); k = lambda j, i: 1 + (j-1)*seg + i % seg
    for i in range(seg):
        G.f.append((0, k(1, i+1), k(1, i)))
        for j in range(1, rings): G.f.append((k(j, i), k(j, i+1), k(j+1, i+1), k(j+1, i)))
    return G
EX, EY = .215, .005
if not WANT or any("Head" in w for w in WANT):
    ey, ir, pu = Geo(), Geo(), Geo()
    for s in (1, -1):
        ey.join(dome((s*EX, EY, FZ + .003), .112, .142, .022)); ir.join(dome((s*(EX-.012), EY-.006, FZ - .0135), .080, .104, .017)); pu.join(dome((s*(EX-.013), EY-.006, FZ - .0265), .048, .064, .007, 16, 1))
        ey.join(dome((s*(EX-.013) + .030, EY+.044, FZ - .0300), .021, .025, .005, 10, 1))      # catch light
    PIECES["Head_Eyes"], PIECES["Head_Iris"], PIECES["Head_Pupil"] = ey, ir, pu
BR = [(.098, .218, FZ-.004, .024), (.150, .240, FZ-.006, .030), (.225, .250, FZ-.006, .031), (.295, .236, FZ-.003, .026), (.345, .208, FZ, .017)]
LS = [(EX + .122*math.cos(t), EY + .152*math.sin(t), FZ - .004, .0135) for t in np.linspace(.42, PI - .42, 8)]
SM = [(.135*math.sin(t), -.262 + .10*(1 - math.cos(t)), FZ - .001, .0125 - .004*abs(t)) for t in np.linspace(0, 1.15, 6)]
def brow(x, y, z):                                             # brows, upper lash line and a small smile
    x = np.abs(x); return np.minimum(np.minimum(chain(x, y, z, BR, .001), chain(x, y, z, LS, .001)), chain(x, y, z, SM, .001))
part("Head_Brow", brow, (-.40, -.30, -.62), (.40, .30, -.53), .0055, 360, sym=True, soft=.004, keep=.01)

# ============================================================ hair, cut to the block
def around(x, z): return np.degrees(np.arctan2(np.abs(x), -z))              # 0 = front, 180 = back
def strands(a, x, y, z, n, seed, amp):
    a = a + .30*noise(x, y, z, seed, 1.1)
    return amp*(np.abs(np.sin(n*a*.5 + .8*noise(x, y, z, seed+1, 1.5)))**.7 + .45*np.abs(np.sin(n*.85*a)) - .8)
def under_band(f, x, y, z): return smax(f, block(x, y, z, .040) - .5*step(np.abs(z - .03), .05, .085), .015)      # pressed flat by the headset
def crown(x, y, z, line, wave): return smax(wave, (line - y)*.8, .045)
def hair_short(x, y, z):
    a = around(x, z); line = np.interp(a, [0, 25, 40, 47, 56, 68, 80, 104, 118, 140, 180], [.345, .335, .30, .20, .02, -.10, -.10, -.02, -.22, -.33, -.36])
    top = step(y, .28, .56); fr = step(-z, -.1, .55)
    f = block(x, y, z, .040) - .045*top - .055*top*fr*(.65 + .35*np.sin(2.2*x + .9)) - .010
    lock = lambda u, sd: np.abs(np.sin(u + .9*noise(x, y, z, sd, .9)))**.7 + .4*np.abs(np.sin(1.7*u + 1)) - .8      # combed back over the crown, down at the sides and back
    side = step(np.abs(x), .50, .60)*(1 - top); f = f + .030*((1 - side)*lock(13*x + 2.5*z*top, 3) + side*lock(13*z + 3*y, 5))
    f = smax(f, (line + .035*np.sin(17*x + 1.0)*step(-z, .4, .5) - y)*.8, .045)
    return under_band(f, x, y, z)
part("Head_HairShort", hair_short, (-.74, -.46, -.76), (.74, .80, .74), .0135, 1600, soft=.010, flat=0)
TIE = .16
def tail(x, y, z):
    P = [(0, .17, .60, .085), (0, .17, .74, .125), (0, .02, .84, .160), (0, -.22, .86, .160), (0, -.46, .83, .125), (0, -.62, .79, .060)]
    d = chain(x*.80, y, z, P, .08); a = np.arctan2(x, z - .78)
    return smax(d, np.abs(z - .80) - .20, .05) + .026*(np.abs(np.sin(3*a + 3*y + 1.2*noise(x, y, z, 8, 1.2)))**.7 - .5)*step(-y, -.12, .02)
def hair_long(x, y, z):
    line = np.interp(around(x, z), [0, 20, 40, 47, 56, 66, 84, 104, 122, 145, 180], [.40, .375, .27, .10, -.13, -.16, .02, .02, -.12, -.28, -.30])
    f = block(x, y, z, .048) - .030*step(y, .30, .56) + strands(np.arctan2(x, y - TIE), x, y, z, 38, 13, .024)
    f = smax(f, (line - y)*.8, .05); f = under_band(f, x, y, z)
    r = np.sqrt(x*x + (y-TIE-.01)**2); band = np.sqrt(np.maximum(np.abs(r - .10) - .012, 0)**2 + np.maximum(np.abs(z - .665) - .022, 0)**2) - .016
    return smin(smin(f, tail(x, y, z), .03), band, .005)
part("Head_HairLong", hair_long, (-.72, -.76, -.70), (.72, .76, 1.08), .0135, 1600, soft=.010, flat=0)
RS = np.random.RandomState(4); CURL = []
CLINE = lambda x, z: np.interp(around(x, z), [0, 40, 48, 60, 80, 104, 125, 180], [.40, .34, .20, .04, .06, .04, -.22, -.26])
for i in range(230):
    t = i + .5; ph = math.acos(1 - 2*t/230); az = PI*(1+5**.5)*t; d = np.array([math.sin(ph)*math.cos(az), math.cos(ph), math.sin(ph)*math.sin(az)]) + RS.normal(size=3)*.04
    d = d/np.linalg.norm(d); d = d/(np.abs(d)**6).sum()**(1/6); p = np.array(HC) + d*(np.array(HH) + .035)*RS.uniform(.985, 1.03); r, tw = RS.uniform(.085, .118), RS.uniform(0, 6.28)
    if p[1] > float(CLINE(p[0], p[2])) + .05 and not (abs(p[2] - .03) < .12): CURL.append((p, r, tw, d/np.linalg.norm(d)))
def hair_curly(x, y, z):
    f = smax(block(x, y, z, .045), (CLINE(x, z) - y)*.8, .04)
    for p, r, tw, d in CURL:
        a, b, c = x - p[0], y - p[1], z - p[2]; q = np.sqrt(a*a + b*b + c*c); near = q < r*1.7
        if not near.any(): continue
        a, b, c, q = a[near], b[near], c[near], q[near]
        e1 = np.cross(d, [0, 1, 0] if abs(d[1]) < .8 else [1, 0, 0]); e1 /= np.linalg.norm(e1); e2 = np.cross(d, e1)
        ang = np.arctan2(a*e1[0]+b*e1[1]+c*e1[2], a*e2[0]+b*e2[1]+c*e2[2]); f[near] = smin(f[near], q - r + .012*np.sin(ang + 40*q + tw), .03)
    return under_band(f, x, y, z)
part("Head_HairCurly", hair_curly, (-.80, -.40, -.80), (.80, .82, .80), .0145, 1600, soft=.010, flat=0)

# ============================================================ headset
def headset(x, y, z):
    ax = np.abs(x); d = rect(x, y - .045, .650, .632, .25)
    f = np.maximum(np.maximum(np.abs(d) - .016, np.abs(z - .03) - .036), -(y + .02)) - .006
    f = np.minimum(f, np.maximum(np.maximum(np.abs(d + .010) - .020, np.abs(z - .03) - .048), .60 - y) - .006)     # pad on the crown
    cup = lambda c, rr, h, b: np.sqrt(np.maximum(np.sqrt((y + .02)**2 + (z - .03)**2) - rr + b, 0)**2 + np.maximum(np.abs(ax - c) - h + b, 0)**2) - b
    f = np.minimum(f, np.minimum(cup(.620, .160, .048, .025), cup(.678, .125, .034, .018))); f = np.minimum(f, cup(.708, .060, .016, .008))
    f = np.minimum(f, box(ax, y, z, (.672, .13, .03), (.018, .10, .030), .010))
    f = np.minimum(f, chain(x, y, z, [(.690, -.06, -.02, .018), (.690, -.20, -.30, .016), (.640, -.265, -.55, .015), (.54, -.285, -.655, .015), (.30, -.285, -.665, .015)], .001))
    return np.minimum(f, ell(x, y, z, (.262, -.285, -.660), (.062, .036, .036)))
part("Head_Gear", headset, (-.76, -.36, -.72), (.76, .74, .24), .0095, 660, soft=.006)

# ============================================================ torso
def torso(x, y, z, g=0):
    ax = np.abs(x); f = rect(x, z, .965 + g, .455 + g, .13)
    return smax(f, y - (.800 + g - .075*step(ax, .35, 1.0) - .05*step(np.abs(z), .15, .5)), .09)
def open_w(y): return np.interp(y, [-1, -.80, -.4, .1, .45, .62, .75, .9], [.345, .33, .33, .30, .265, .25, .26, .30])
def torso_folds(x, y, z):
    ax = np.abs(x); w = crumple(x*.5, y, z, 17, 1.4, 21)*bell(y, -.56, .20)*.030                # stacked above the waistband
    d = (y - .16) - (ax - .75)*.9; pull = ridge(np.sin(15*d + 1.6*noise(x, y, z, 22, .8))*1.1)*bell(ax, .76, .26)*bell(y, .02, .32)*.022    # pull lines from the armpits
    return w + pull + .012*noise(x, y, z, 23, (.8, .7, .8))*step(-y, -.45, .3)
def jacket(x, y, z):
    ax = np.abs(x); w = open_w(y); fr = z < 0
    f = torso(x, y, z) - torso_folds(x, y, z)*step(y, -.72, -.62) - .014*step(y, -.72, -.66)*bell(y, -.62, .16)
    f = f + .012*bell(y, -.712, .014)                                                      # seam over the waistband
    f = f - step(-y, .72, .735)*.007*np.cos(np.where(np.abs(z) > .40, x, z)*62)            # ribs
    f = f - .020*step(z, .02, .06)*step(y, .325 - .05*ax, .343 - .05*ax)                   # back yoke
    f = f + .012*bell(ax, .60, .013)*(z > .2)*step(-y, -.32, -.30)*step(y, -.70, -.68)     # back seams
    f = f + .012*bell(y - .60 + .10*ax, 0, .013)*fr*step(ax, .30, .34)                     # shoulder seam
    f = f - .018*np.exp(-((ax - w - .045)/.038)**2)*fr                                     # stiff front edge with the zip
    px = ax - .625; pk = np.maximum(np.abs(px) - .190, np.abs(y - .07) - .190); f = f - .028*step(-pk, -.010, .018)*fr          # chest pockets
    fl = np.maximum(np.abs(px) - .205, np.abs(y - .225) - .058 - .16*np.maximum(0, .09 - np.abs(px))); f = f - .026*step(-fl, -.008, .012)*fr
    f = f - .022*bell((ax - .64)*.90 + (y + .42)*.42, 0, .028)*bell(y, -.42, .15)*fr       # hand-pocket welts
    f = smax(f, -np.maximum((ax - w)*.95, z + .20), .025)                                  # open front
    f = smax(f, -np.maximum(rect(x, z - .01, .33, .33, .22), .56 - y), .03)                # neck hole
    return smax(f, -(y + .885), .03)
def collar(x, y, z):
    """Turned-down collar: a stand round the neck and a leaf folded over it."""
    zz = z - .01; q = rect(x, zz, .345, .335, .24); th = np.arctan2(np.abs(x), -zz); bk = step(zz, -.30, .25)
    top = .865 + .060*bk
    stand = np.sqrt(np.maximum(np.abs(q) - .010, 0)**2 + np.maximum(np.maximum(.68 - y, y - top), 0)**2) - .022
    low = top - .135 - .085*bell(th, .66, .34); t = np.clip((top - y)/.20, 0, 1.4)
    leaf = np.sqrt(np.maximum(np.abs(q - .044 - .115*t**1.2) - .007, 0)**2 + np.maximum(np.maximum(low - y, y - top), 0)**2) - .019
    f = smin(stand, leaf, .026); return smax(f, (.60 - th)*.33 - .40*np.maximum(.82 - y, 0), .030)
if part("UpperTorso_Jacket", jacket, (-1.06, -.92, -.60), (1.06, .84, .60), .0155, 1700, soft=.012):
    PIECES["UpperTorso_Jacket"].join(make(collar, (-.62, .56, -.60), (.62, 1.0, .62), .0095, 540, soft=.012))
def shirt(x, y, z):
    f = np.maximum(rect(x, z, .43, .430, .10), z + .10)
    f = f - (.018*ridge(np.sin(13*(y + .45*np.abs(x)) + 2*noise(x, y, z, 31, .9)))*bell(y, -.62, .26) + .010*noise(x, y, z, 32, 1.1))*(z < -.2)
    f = smax(f, y - (.760 - .10*step(-z, .28, .42)), .06)
    f = np.minimum(f, np.maximum(rect(x, z, .33, .33, .22), np.abs(y - .68) - .06))
    rr = np.sqrt(x*x + (z-.02)**2); f = smin(f, np.sqrt((rr - .305)**2 + (y - (.755 + .10*z))**2*.4) - .024, .012)      # neckband
    return np.maximum(f, -(y + .935))
part("UpperTorso_Shirt", shirt, (-.46, -.97, -.48), (.46, .82, .36), .0145, 300, soft=.010)
CZ = surf_z(jacket, -.70, .12)
def card_at(x, y, z): a = .06; X, Y = x + .70, y - .02; return X*math.cos(a) + Y*math.sin(a), Y*math.cos(a) - X*math.sin(a), z - CZ + .024
def card(x, y, z): X, Y, Z_ = card_at(x, y, z); return box(X, Y, Z_, (0, 0, 0), (.088, .128, .011), .007)
def clip(x, y, z):
    X, Y, Z_ = card_at(x, y, z); return np.minimum(box(X, Y, Z_, (0, .150, -.002), (.027, .048, .018), .007), box(X, Y, Z_, (0, .094, -.013), (.046, .010, .006), .003))
part("UpperTorso_Card", card, (-.82, -.14, -.66), (-.58, .18, -.44), .0055, 44)
part("UpperTorso_Gear", clip, (-.82, .08, -.66), (-.58, .25, -.44), .0050, 60, keep=.01)

# ============================================================ pelvis
def pelvis(x, y, z):
    ax = np.abs(x); f = rect(x, z, .935 - .07*step(y, .05, .10), .450 - .07*step(y, .05, .10), .12); f = smax(smax(f, -(y + .235), .05), y - .20, .02)
    f = smax(f, -np.maximum(np.maximum(ax - .028, -9.), y + .13), .03)                      # split between the legs
    f = f + .013*bell(x, 0, .016)*step(z, .1, .2)*(y < .02)                                 # seat seam
    f = f - .016*bell(x + .028, 0, .045)*step(-z, .1, .2)*(y < .02)                         # fly
    f = f + .016*bell((ax-.68)*.8 + (y+.08)*.6, 0, .018)*step(-z, .02, .1)*(y < .0)         # slant pockets
    f = f - .012*ridge(np.sin(9*ax + 14*y + 1.5*noise(x, y, z, 41, 1.0)))*step(-y, .03, .1)*step(-z, .1, .3)
    bp = np.maximum(np.abs(ax - .48) - .19, np.abs(y + .13) - .055); f = f - .018*step(-bp, -.005, .010)*(z > .2)      # back pocket flaps
    for cx in (.30, .80): f = np.minimum(f, box(ax, y, np.abs(z), (cx, .035, .478), (.026, .078, .028), .010))           # belt loops
    return f
part("LowerTorso_Trousers", pelvis, (-1.0, -.27, -.54), (1.0, .29, .54), .0125, 520, soft=.010)
def belt(x, y, z):
    s = rect(x, z, .962, .478, .13); f = smax(np.maximum(s, -(s + .05)), np.abs(y - .035) - .052, .012)
    f = smin(f, box(x, y, z, (0, .035, -.490), (.100, .074, .022), .012), .004); f = np.maximum(f, -box(x, y, z, (.010, .035, -.515), (.066, .044, .018), .008))
    f = np.minimum(f, box(x, y, z, (.030, .035, -.500), (.040, .010, .010), .004))
    X, Z = x - .615, z + .530                                                             # radio in a holster on the right hip, clear of the hand
    f = np.minimum(f, box(X, y, Z, (0, .010, 0), (.105, .150, .052), .018)); f = np.minimum(f, box(X, y, Z, (0, -.065, -.004), (.120, .092, .064), .016))
    f = np.minimum(f, cap(X, y, Z, (.066, .13, 0), (.066, .335, 0), .020, .014)); f = np.minimum(f, cap(X, y, Z, (-.050, .13, 0), (-.050, .185, 0), .026))
    f = np.maximum(f, -box(X, y, Z, (0, .085, -.056), (.070, .034, .012), .004))
    T = x + .615                                                                          # small torch on the left
    f = np.minimum(f, cap(T, y, z, (0, -.17, -.525), (0, .06, -.525), .040)); f = np.minimum(f, np.maximum(np.sqrt(T*T + (z+.525)**2) - .058, np.abs(y - .105) - .045)); f = np.minimum(f, box(T, y, z, (0, -.02, -.500), (.056, .060, .040), .014))
    f = np.minimum(f, box(x, y, z, (-.46, -.015, .520), (.170, .130, .066), .026)); return np.minimum(f, box(x, y, z, (-.46, .055, .530), (.180, .070, .070), .024))     # flat pouch at the back
part("LowerTorso_Gear", belt, (-1.0, -.24, -.62), (1.0, .36, .62), .0110, 780, soft=.006)

# ============================================================ arms (right side; +X is the outside)
def sleeve(x, y, z):
    f = rect(x, z, .462, .462, .12); f = knuckle(f, y, z, EL_A, .452, False)
    f = smax(f, y - (.555 - .05*step(x, -.1, .5) - .03*step(np.abs(z), .1, .5)), .13)
    f = f - .036*crumple(x, y, z, 19, 1.3, 51)*(bell(y, -.30, .16) + .25*bell(y, .02, .16))
    f = f - .020*ridge(np.sin(11*(y - .10) + 1.8*np.arctan2(z, x) + noise(x, y, z, 52, 1.0)))*bell(y, .24, .15)
    return f + .012*bell(y - .10*np.abs(z), .435, .014)*(x > -.4)                            # armhole seam
pair("UpperArm_Jacket", sleeve, (-.54, -.84, -.54), (.54, .60, .54), .0130, 480, soft=.012)
def armband(x, y, z):
    d = rect(x, z, .478, .478, .13); return np.maximum(np.abs(d) - .016, np.abs(y - .045 - .012*np.sin(3*x + 2*z)) - .070) - .006
pair("UpperArm_Trim", armband, (-.53, -.07, -.53), (.53, .16, .53), .0125, 100)
def forearm(x, y, z):                                                                      # sleeve turned back below the elbow
    f = rect(x, z, .468, .468, .12); f = knuckle(f, y, z, EL_F, .455, True)
    f = f - .034*crumple(x, y, z, 20, 1.4, 61)*(bell(y, .23, .15) + .4*bell(y, .04, .10))
    sl = y + .020*np.sin(np.arctan2(x, z) + .8); d = rect(x, z, .468, .468, .12)               # the turn-ups sit a little askew
    roll = lambda c, h, g: np.sqrt(np.maximum(np.abs(sl - c) - h, 0)**2 + np.maximum(d - g, 0)**2) - .024
    f = smin(f, roll(-.045, .062, .020 + .006*noise(x, y, z, 63, 1.6)), .010); f = smin(f, roll(-.115, .050, .002), .008)
    f = smax(f, -(sl + .185), .02); return smax(f, -np.maximum(rect(x, z, .425, .425, .09), sl + .125), .010)
part("LowerArm_Jacket", forearm, (-.55, -.22, -.55), (.55, .76, .55), .0130, 480, soft=.010)
def bare(x, y, z): return smax(rect(x, z, .405, .405, .11), np.maximum(y - .0, -(y + .56)), .04)
part("LowerArm_Skin", bare, (-.44, -.60, -.44), (.44, .03, .44), .0125, 100, sym=True)
def hand(x, y, z):                                                                         # a plain block
    return box(x, y, z, (0, 0, 0), (.425, .150, .425), .085)
pair("Hand_Skin", hand, (-.48, -.18, -.54), (.48, .18, .48), .0110, 120, soft=.008)

# ============================================================ legs (right side; +X is the outside)
def thigh(x, y, z):
    f = rect(x, z, .462, .462, .11); f = knuckle(f, y, z, HP_L, .395, True); f = knuckle(f, y, z, KN_L, .452, False)
    f = f - .034*crumple(x, y, z, 17, 1.3, 71)*(bell(y, -.38, .16) + .18*bell(y, .05, .2))
    f = f - .022*ridge(np.sin(9*(y - .2 + .5*x) + noise(x, y, z, 72, 1.0)))*bell(y, .22, .15)*(z < .3)
    f = f + .012*bell(z, .02, .013)*(np.abs(x) > .3)*(y < .33)                               # side seam
    pk = box(x, y, z, (.468, -.075, .02), (.080, .205, .270), .035); pk = smax(pk, -box(x, y, z, (.555, -.13, .02), (.020, .17, .018), .008), .010)
    return smin(smin(f, pk, .018), box(x, y, z, (.478, .110, .02), (.090, .064, .290), .022), .008)
pair("UpperLeg_Trousers", thigh, (-.55, -.92, -.55), (.62, .90, .55), .0145, 590, soft=.012)
def shin(x, y, z):
    d = rect(x, z, .466 + .012*bell(y, -.22, .1), .466 + .012*bell(y, -.22, .1), .12); f = knuckle(d, y, z, KN_S, .455, True)
    f = f - .036*crumple(x, y, z, 18, 1.3, 81)*(.8*bell(y, .33, .15) + 1.1*bell(y, -.20, .13) + .15)
    kp = np.maximum(np.abs(x) - .33, np.abs(y - .20) - .21); f = f - .020*step(-kp, -.005, .012)*(z < -.2)        # knee patch
    f = f + .012*bell(z, .02, .013)*(np.abs(x) > .3)*(y < .3)
    f = smax(f, -(y + .335 + .012*np.sin(3*np.arctan2(x, z))), .045); return smax(f, -np.maximum(rect(x, z, .425, .425, .09), y + .27), .015)
part("LowerLeg_Trousers", shin, (-.56, -.38, -.56), (.56, .86, .56), .0140, 520, soft=.012)

# ============================================================ boots: the shaft moves with the shin, the shoe with the foot
def shaft(x, y, z):
    f = rect(x, z, .400, .400, .13); f = f - .020*bell(y, -.295, .035)                       # padded top
    fac = np.maximum(.115 - np.abs(x), np.abs(x) - .235); f = f - .020*step(-fac, -.006, .010)*(z < -.2)             # facings either side of the laces
    f = f + .010*bell(z, .10, .013)*(np.abs(x) > .3)
    return smax(smax(f, y + .24, .03), -(y + .625), .03)
part("LowerLeg_Boots", shaft, (-.46, -.66, -.46), (.46, -.20, .46), .0115, 220, soft=.008)
def shaft_lace(x, y, z):
    ax = np.abs(x); f = 9
    for i, yy in enumerate((-.375, -.450, -.525)): f = np.minimum(f, cap(ax, y, z, (0, yy + .012, -.418), (.160, yy - .012, -.424), .0195))
    return f
part("LowerLeg_Sole", shaft_lace, (-.22, -.58, -.47), (.22, -.33, -.37), .0065, 130, soft=.005)
def shoe(x, y, z):
    ax = np.abs(x); f = rect(x, z + .085, .432, .535, .17)
    top = np.interp(z, [-.70, -.62, -.52, -.42, -.36, .5], [.02, .055, .090, .140, .150, .150]); f = smax(f, y - top, .085)
    f = smax(f, -(y + .09), .012)
    f = f - .018*step(-z - .20*y, .455, .470) - .018*step(z - .25*y, .20, .215)               # toe cap and heel counter
    return f
part("Foot_Boots", shoe, (-.48, -.12, -.68), (.48, .20, .50), .0110, 300, soft=.006)
def sole(x, y, z):
    ax = np.abs(x); f = smax(rect(x, z + .085, .458, .562, .185), np.abs(y + .1075) - .0425, .014)
    f = np.maximum(f, -box(x, y, z, (0, -.158, .10), (.6, .026, .11), .008))                  # step before the heel
    yy = .145; f = np.minimum(f, cap(ax, y, z, (0, yy + .004, -.455), (.160, yy - .012, -.440), .0195))
    return f
part("Foot_Sole", sole, (-.48, -.158, -.67), (.48, .20, .50), .0105, 290, soft=.006, keep=.004)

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
    RightShoulder=dict(UpperTorso=[1, SH_T, 0], RightUpperArm=[-.5, SH_A, 0]), RightElbow=dict(RightUpperArm=[0, EL_A, 0], RightLowerArm=[0, EL_F, 0]),
    RightWrist=dict(RightLowerArm=[0, WR_F, 0], RightHand=[0, WR_H, 0]), RightHip=dict(LowerTorso=[.5, HP_T, 0], RightUpperLeg=[0, HP_L, 0]),
    RightKnee=dict(RightUpperLeg=[0, KN_L, 0], RightLowerLeg=[0, KN_S, 0]), RightAnkle=dict(RightLowerLeg=[0, AN_S, 0], RightFoot=[0, AN_F, 0]))
if not WANT:
    json.dump(dict(totalTriangles=total, wornTriangles=worn, hair="wear exactly one Head_Hair* mesh", joints=joints, pieces=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "boxy.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)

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
        j("UpperTorso", s+"UpperArm", (x, SH_T, 0), (-.5*x, SH_A, 0), s+"Shoulder"); j(s+"UpperArm", s+"LowerArm", (0, EL_A, 0), (0, EL_F, 0), s+"Elbow")
        j(s+"LowerArm", s+"Hand", (0, WR_F, 0), (0, WR_H, 0), s+"Wrist"); j("LowerTorso", s+"UpperLeg", (.5*x, HP_T, 0), (0, HP_L, 0), s+"Hip")
        j(s+"UpperLeg", s+"LowerLeg", (0, KN_L, 0), (0, KN_S, 0), s+"Knee"); j(s+"LowerLeg", s+"Foot", (0, AN_S, 0), (0, AN_F, 0), s+"Ankle")
    for pt, w in W.items():
        for n in PIECES:
            pn = n.split("_")[0]
            if "Hair" in n and hair not in n: continue
            if pn == pt or (pt[:4] in ("Left", "Righ") and pn == pt.replace("Left", "").replace("Right", "")):
                o = bpy.data.objects.new(f"{name}:{pt}:{n}", bpy.data.objects[n].data); col.objects.link(o); o.matrix_world = G2B @ w @ G2B.inverted()
                if layer(n) in own: o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = own[layer(n)]
    return col
Y0 = .15 + AN_F - AN_S + KN_S - KN_L + HP_L - HP_T
STAND = dict(LeftShoulder=(3, 0, -4), RightShoulder=(3, 0, 4), LeftElbow=(10, 0, 0), RightElbow=(10, 0, 0), LeftHip=(-2, 0, 0), RightHip=(2, 0, 0), LeftAnkle=(2, 0, 0), RightAnkle=(-2, 0, 0))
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
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "boxy.blend"), compress=True)
    if os.path.exists(os.path.join(OUT, "boxy.blend1")): os.remove(os.path.join(OUT, "boxy.blend1"))
sys.stdout.flush()
if "norender" in ARGS: sys.exit()
quick = "quick" in ARGS
scene.render.engine = "CYCLES"; scene.cycles.samples = 16 if quick else 40; scene.cycles.use_denoising = True
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = True
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .35
R = scene.render; R.resolution_x, R.resolution_y = (640, 1000) if quick else (900, 1400)
SHOTS = dict(front=("Stand", (0, 3.1, -17), (0, 2.6, 0), 90), back=("Stand", (0, 3.4, 17), (0, 2.6, 0), 90), quarter=("Stand", (9.5, 4, -14), (0, 2.85, 0), 90), side=("Stand", (17, 3.1, 0), (0, 2.6, 0), 90),
    game_view=("Long", (3, 8.0, 10), (0, 3.0, 0), 65), face=("Stand", (2.6, 5.1, -6.5), (0, 4.6, 0), 120), face_long=("Long", (-2.6, 5.1, -6.5), (0, 4.5, 0), 115), face_curly=("Curly", (2.6, 5.1, -6.5), (0, 4.6, 0), 115),
    hair_short=("Stand", (-3.4, 7, 6), (0, 4.6, 0), 115), hair_long=("Long", (-3.4, 7, 6), (0, 4.4, 0), 105), hair_curly=("Curly", (-3.4, 7, 6), (0, 4.6, 0), 110),
    jacket_back=("Stand", (-3, 5.6, 8.5), (0, 3.3, 0), 75), jacket_front=("Curly", (2.5, 4.6, -9), (0, 3.2, 0), 80), boots=("Stand", (4, 2, -5), (0, .7, 0), 65),
    run=("Run", (17, 3.4, -5), (0, 2.7, 0), 80), run_front=("Run", (8, 4.4, -14), (0, 2.7, 0), 80), run_back=("Run", (-7, 5, 14.5), (0, 2.7, 0), 80))
CX = dict(Stand=0, Run=12, Long=24, Curly=36)
for n, (who, l, a, f) in SHOTS.items():
    if opt("only") and n not in opt("only"): continue
    for k, c in cast.items(): c.hide_render = k != who
    view((l[0] + CX[who], *l[1:]), (a[0] + CX[who], *a[1:]), f); R.filepath = os.path.join(OUT, "renders", n + ".png"); bpy.ops.render.render(write_still=True)
