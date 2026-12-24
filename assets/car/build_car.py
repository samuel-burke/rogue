"""Builds the car. Run: blender --background --python build_car.py -- <outdir>

All shape data below is in the game's coordinates, in studs, relative to the
chassis centre: +X right, +Y up, front is -Z, the ground is y = -1.6.
Blender gets (x, -z, y), so exporting with Y up and -Z forward gives them back.
"""
import bpy, bmesh, sys, math, os
from mathutils import Vector as V
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat  # Blender 3 to 5
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "out"

# ---------------------------------------------------------------- helpers
def lerp(a, b, t): return a + (b - a) * t
def vl(a, b, t): return tuple(lerp(p, q, t) for p, q in zip(a, b))
def interp(tab, z):
    """Smooth monotone-ish (Catmull-Rom/Hermite) lookup in [(z, v), ...]."""
    if z <= tab[0][0]: return tab[0][1]
    if z >= tab[-1][0]: return tab[-1][1]
    for i in range(len(tab) - 1):
        z0, v0 = tab[i]; z1, v1 = tab[i + 1]
        if z <= z1: break
    def slope(j):
        if j == 0 or j == len(tab) - 1:
            a, b = (0, 1) if j == 0 else (-2, -1)
            return (tab[b][1] - tab[a][1]) / (tab[b][0] - tab[a][0])
        h0 = tab[j][0] - tab[j-1][0]; h1 = tab[j+1][0] - tab[j][0]
        d0 = (tab[j][1] - tab[j-1][1]) / h0; d1 = (tab[j+1][1] - tab[j][1]) / h1
        return (d0 * h1 + d1 * h0) / (h0 + h1)
    h = z1 - z0; t = (z - z0) / h
    return ((2*t**3 - 3*t*t + 1) * v0 + (t**3 - 2*t*t + t) * h * slope(i)
            + (-2*t**3 + 3*t*t) * v1 + (t**3 - t*t) * h * slope(i + 1))

def to_bl(p): return V((p[0], -p[2], p[1]))

class Geo:
    """Loose mesh in game coordinates. Same position = same vertex."""
    def __init__(self): self.v = []; self.ix = {}; self.f = []; self.crease = {}
    def vert(self, p):
        k = tuple(round(c, 4) for c in p)
        if k not in self.ix: self.ix[k] = len(self.v); self.v.append(k)
        return self.ix[k]
    def face(self, pts, mat=0):
        ids = []
        for p in pts:
            i = self.vert(p)
            if i not in ids: ids.append(i)
        if len(ids) > 2: self.f.append((ids, mat))
    def grid(self, rows, mat=0, flip=False):
        """rows[j][i]; mat may be a function (j, i)."""
        for j in range(len(rows) - 1):
            for i in range(len(rows[j]) - 1):
                q = [rows[j][i], rows[j][i+1], rows[j+1][i+1], rows[j+1][i]]
                if flip: q.reverse()
                self.face(q, mat(j, i) if callable(mat) else mat)
    def line(self, pts, c=1.0):
        for a, b in zip(pts, pts[1:]):
            i, j = self.vert(a), self.vert(b)
            if i != j: self.crease[(min(i, j), max(i, j))] = c
    def mesh(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([to_bl(p) for p in self.v], [], [f for f, _ in self.f])
        me.polygons.foreach_set("material_index", [m for _, m in self.f])
        me.update()
        return me

def coons(b, t, l, r):
    n, m = len(b), len(l); out = []
    for j in range(m):
        v = j / (m - 1); row = []
        for i in range(n):
            u = i / (n - 1)
            row.append(tuple(
                (1-v)*b[i][k] + v*t[i][k] + (1-u)*l[j][k] + u*r[j][k]
                - ((1-u)*(1-v)*b[0][k] + u*(1-v)*b[-1][k] + (1-u)*v*t[0][k] + u*v*t[-1][k])
                for k in range(3)))
        out.append(row)
    return out
def arcedge(c, e, n):
    """Edge from the centre line out to e: level at x = 0, then falling away."""
    return [(lerp(c[0], e[0], i/n), lerp(c[1], e[1], (i/n)**2), lerp(c[2], e[2], (i/n)**2)) for i in range(n+1)]

# ---------------------------------------------------------------- shell cage
HOOD, COWL, FEND, LAMP, DOOR, QUART, SPOIL, SILL_F, SILL_D, SILL_R, WIND, ROOFC, ROOFS, REARG, SG1, SG2, SG3, RAIL, SKIRT = range(19)
PAINT = {HOOD, COWL, FEND, DOOR, QUART, SPOIL, RAIL}
GLASS = {WIND, ROOFC, ROOFS, REARG, SG1, SG2, SG3}
DARK = {SILL_F, SILL_D, SILL_R, SKIRT}

FW = dict(z=-5.1, y=-0.33, r=1.27, x=3.38, w=0.86, arch=1.375)
RW = dict(z=4.6, y=-0.25, r=1.35, x=3.40, w=1.06, arch=1.465)

# widest half width along the car
W = [(-7.75,2.78),(-7.3,3.17),(-6.7,3.60),(-6.0,3.86),(-5.1,3.96),(-4,3.92),(-2.5,3.83),(-1,3.80),(0.6,3.82),(2.2,3.92),(3.5,3.99),(4.8,4.0),(6.0,3.90),(7.1,3.68)]
NT = (2.60, 0.10, -7.75)
F = [NT,(2.80,0.47,-7.32),(2.94,0.76,-6.88),(3.13,1.15,-6.0),(3.22,1.32,-5.3),(3.28,1.38,-4.72)]
B = [(3.43,1.36,-4.40),(3.47,1.31,-3.75),(3.50,1.29,-3.05),(3.50,1.35,-2.1),(3.48,1.45,-1.1),(3.46,1.56,-0.1),(3.44,1.65,0.65),(3.40,1.71,1.25),(3.26,1.805,2.15),(3.05,1.93,3.05),(2.50,2.30,3.55)]
S = [B[7],(3.46,1.725,2.05),(3.52,1.72,2.85),(3.555,1.71,3.5),(3.58,1.695,4.15),(3.59,1.68,4.8),(3.585,1.675,5.45),(3.57,1.67,6.1)]
top_chain = F + B[:8] + S[1:] + [(3.51,1.68,7.1)]
TX = [(p[2], p[0]) for p in top_chain]; TY = [(p[2], p[1]) for p in top_chain]

POW = [(-7.75,2.0),(-6.8,3.6),(-5.8,5.0),(-4.2,4.6),(-2.5,3.2),(0,2.8),(3,2.8),(4.6,3.2),(7.1,2.2)]
BAND = [(-7.75,0.55),(-7.0,0.95),(-6.0,1.35),(-5.0,1.5),(-2,1.5),(1.2,1.75),(4,1.75),(7.1,1.5)]
def side(z, y):
    """The car's flank: outer x at a height."""
    w, xt, yt = interp(W, z), interp(TX, z), interp(TY, z)
    band = interp(BAND, z)
    s = max(0.0, min(1.0, (y - (yt - band)) / band))
    x = w - (w - xt) * s**interp(POW, z)
    if y < 0.35: x -= 0.10 * ((0.35 - y) / 1.5)**1.4
    return (x, y, z)

g = Geo()
# hood
h = [NT,(2.44,0.36,-7.32),(2.29,0.58,-6.90),(2.12,0.90,-6.25),(2.05,1.02,-5.90),(1.97,1.13,-5.5)]
hc = [(0,0.13,-7.92),(0,0.42,-7.36),(0,0.66,-6.90),(0,0.97,-6.25),(0,1.09,-5.90),(0,1.20,-5.52)]
NX = 4
hood = [arcedge(a, b, NX) for a, b in zip(hc, h)]
g.grid(hood, lambda j, i: HOOD if j < 3 else COWL)
g.line(hood[0]); g.line(h); g.line(hood[-1]); g.line(hood[3])
# facet between hood and fender crest, with the lamp in its front point
g.face([NT, h[1], F[1]], LAMP); g.face([h[1], h[2], F[2], F[1]], LAMP)
for a, b, c, d in ((h[2],h[3],F[3],F[2]), (h[3],h[4],F[4],F[3]), (h[4],h[5],F[5],F[4])): g.face([a,b,c,d], FEND)
g.line([h[2], F[2]]); g.line(F); g.line([h[5], F[5]])

# front flank ring round the arch
def arch_pt(w, a, dz=0):
    a = math.radians(a)
    return (w["z"] - w["arch"]*math.cos(a), w["y"] + w["arch"]*math.sin(a))
def ring(w, outer, angles, ts, mat):
    rows = []
    for o, a in zip(outer, angles):
        az, ay = arch_pt(w, a)
        r = []
        for t in ts:
            r.append(side(lerp(az, o[2], t), lerp(ay, o[1], t)) if t < 1 else o)
        rows.append(r)
    for k in range(len(rows)-1): 
        for i in range(len(ts)-1):
            g.face([rows[k][i], rows[k+1][i], rows[k+1][i+1], rows[k][i+1]], mat(k))
    return rows
NB, NL, NM = (2.72,-1.14,-7.55), (2.77,-0.76,-7.60), (2.72,-0.34,-7.68)
LF = lambda z: interp([(-7.6,-0.76),(-3.7,-0.78),(-2.9,-0.76),(0.6,-0.56),(1.8,-0.42),(3.15,-0.14)], z)
def ds(z, y): return side(z, y)
DT, DU, DM = B[2], ds(-3.0,0.86), ds(-2.93,0.1)
DL, DB = ds(-2.86, LF(-2.86)), ds(-2.86,-1.30)
fo = [NB, NL, NM, NT, F[1], F[2], F[3], F[4], F[5], B[0], B[1], DT, DU, DM, DL, DB]
fa = [-37,-18, 4, 28, 42, 55, 69, 83, 96, 108, 120, 135, 152, 176, 199, 217]
fr = ring(FW, fo, fa, [0,.18,.45,.74,1], lambda k: SILL_F if k in (0, 14) else FEND)
g.line(fr[1]); g.line(fr[14]); g.line(fo[:4]); g.line(fo[11:]); g.line([F[5],B[0]] + B)
# door
RT, RU, RM = B[7], ds(1.08,1.10), ds(0.86,0.25)
RL, RB = ds(0.60, LF(0.6)), ds(0.60,-1.32)
lcol, rcol = [DT,DU,DM,DL,DB], [RT,RU,RM,RL,RB]
door = [B[2:8]]
for j in range(1, 5):
    row = [lcol[j]]
    for i in range(1, 5):
        t = i/5; z = lerp(lcol[j][2], rcol[j][2], t)
        y = LF(z) if j == 3 else lerp(lcol[j][1], rcol[j][1], t)
        row.append(ds(z, y))
    door.append(row + [rcol[j]])
g.grid(door, lambda j, i: DOOR if j < 3 else SILL_D, flip=True)
g.line(door[3]); g.line(rcol)
# rear flank ring
SH1, SH2 = side(6.30,1.22), side(6.56,0.72)
FM, FB = side(6.55,0.02), side(6.35,-0.62)
ro = [RB, RL, RM, RU, RT] + S[1:8] + [SH1, SH2, FM, FB]
ra = [-46, 4, 22, 38, 52, 62, 72, 81, 91, 101, 112, 124, 136, 148, 172, 194]
rr = ring(RW, ro, ra, [0,.18,.45,.74,1], lambda k: SILL_R if k == 0 else (SKIRT if k >= 13 else QUART))
g.line(rr[1]); g.line(rr[13]); g.line([S[7],SH1,SH2,FM,FB])
g.line([r[0] for r in fr]); g.line([r[0] for r in rr])

# rail and glass
RI = [F[5],(3.02,1.75,-3.9),(2.74,2.12,-3.05),(2.47,2.44,-2.2),(2.27,2.65,-1.35),(2.20,2.725,-0.4),(2.17,2.73,0.6),(2.13,2.68,1.63),(2.095,2.605,2.25),(2.03,2.475,2.95),(1.95,2.33,3.65)]
RO = [B[0],(3.14,1.70,-3.55),(2.88,2.03,-2.75),(2.63,2.33,-1.95),(2.43,2.54,-1.15),(2.35,2.62,-0.3),(2.32,2.625,0.65),(2.31,2.59,1.55),(2.34,2.54,2.15),(2.39,2.455,2.8),B[10]]
g.grid([RI, RO], lambda j, i: RAIL)
g.line(RI); g.line(RO)
sg = [RO, [None]*11, B]
for i in range(11):
    m = vl(RO[i], B[i], .5); sg[1][i] = (m[0] + (0.05 if 0 < i < 10 else 0), m[1], m[2])
g.grid(sg, lambda j, i: SG1 if i < 2 else (SG2 if i < 7 else SG3))
g.line([r[2] for r in sg]); g.line([r[7] for r in sg])
# windshield
hdr = arcedge((0,2.79,-1.62), RI[4], NX+1)
wc = [hood[-1][0],(0,1.68,-4.62),(0,2.12,-3.68),(0,2.50,-2.68),hdr[0]]
bot = hood[-1] + [F[5]]
ws = coons(bot, hdr, wc, RI[:5])
g.grid(ws, WIND); g.line(hdr)
# roof
rh = arcedge((0,2.80,1.63), RI[7], NX+1)
roof = coons(hdr, rh, [hdr[0],(0,2.86,-0.5),(0,2.86,0.6),rh[0]], RI[4:8])
g.grid(roof, lambda j, i: ROOFC if i < 1 else ROOFS); g.line(rh); g.line([r[1] for r in roof])
# rear glass
GI = [RI[7],RI[8],RI[9],RI[10],(1.66,2.09,4.5),(1.36,1.90,5.3),(1.06,1.74,6.1)]
rb = arcedge((0,1.78,6.13), GI[-1], NX+1)
rg = coons(rh, rb, [rh[0],(0,2.705,2.25),(0,2.585,2.95),(0,2.42,3.65),(0,2.21,4.45),(0,1.99,5.3),rb[0]], GI)
g.grid(rg, REARG); g.line(GI); g.line(rb)
# buttress: ridge, inner facet, outer haunch
R = [RI[10],(1.85,2.15,4.55),(1.75,2.00,5.3),(1.65,1.88,6.1)]
g.grid([GI[3:], R], QUART, flip=False); g.line(R)
topc = [B[7],B[8],B[9],B[10]] + R
hau = []
for a, b in zip(topc, S):
    col = [a]
    for t in (.25, .5, .75):
        m = vl(a, b, t); k = min(1, max(0, (a[2]-1.25)/2.2)); col.append((m[0], m[1] - 0.03*k, m[2]))
    hau.append(col + [b])
g.grid(list(zip(*hau)), QUART)
for k in range(7): g.line(S[k:k+2], [0,0,.05,.12,.2,.28,.35][k])
# deck / spoiler
TC = [(3.51,1.68,7.12), (3.62,1.22,7.10), (3.66,0.80,6.98)]
d0 = rb + [R[3]] + hau[-1][1:]
n = len(d0) - 1
def tail(x): return (x, 1.72 - 0.04*(x/3.51)**2, 7.30 - 0.18*(x/3.51)**2)
d2 = [tail(x) for x in [0,.22,.44,.66,.88,1.12,1.58,2.1,2.6,3.05]] + [TC[0]]
d1 = [vl(a, b, .5) for a, b in zip(d0, d2)]
g.grid([d0, d1, d2], SPOIL); g.line(d0); g.line(d2); g.line([R[3], d1[6]], .8); g.line([d1[6], d2[6]], .3)
g.grid([[S[7], SH1, SH2], TC], SPOIL, flip=True)
g.line([S[7], TC[0]], 0.4); g.line(TC); g.line([SH2, TC[2]])

# ---------------------------------------------------------------- scene
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
def link(name, me):
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); return o
cage_me = g.mesh("ShellCage"); cage = link("ShellCage", cage_me)
cage_me.use_customdata_edge_crease = True
for e in cage_me.edges:
    e.crease = g.crease.get(tuple(sorted(e.vertices)), 0.0)
for i in range(19): cage_me.materials.append(None)
bm = bmesh.new(); bm.from_mesh(cage_me); bm.verts.ensure_lookup_table()
corners = [g.vert(p) for p in (B[9], B[10], SH2, RI[10])]
vc = bm.verts.layers.crease.verify()
for i in corners: bm.verts[i][vc] = 1.0
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
top = max(bm.faces, key=lambda f: f.calc_center_median().z)
if top.normal.z < 0: bmesh.ops.reverse_faces(bm, faces=bm.faces)
print("cage faces", len(bm.faces), "tris", sum(len(f.verts)==3 for f in bm.faces), "nonmanifold", sum(len(e.link_faces)>2 for e in bm.edges))
bm.to_mesh(cage_me); bm.free()
mm = cage.modifiers.new("Mirror", "MIRROR"); mm.use_clip = True; mm.merge_threshold = 0.001
ss = cage.modifiers.new("Subdivision", "SUBSURF"); ss.levels = ss.render_levels = 1; ss.boundary_smooth = "PRESERVE_CORNERS"
dg = bpy.context.evaluated_depsgraph_get()
shell = bpy.data.meshes.new_from_object(cage.evaluated_get(dg))
cage.hide_render = True; cage.hide_viewport = True

# ---------------------------------------------------------------- split the shell into panels
GAP, DEPTH = 0.025, 0.07     # half gap, flange depth
sb = bmesh.new(); sb.from_mesh(shell); sb.normal_update(); sb.edges.ensure_lookup_table()
strip = Geo()                # dark floor of every gap
def gm(v): return (v.x, v.z, -v.y)
parts = {"Body": bmesh.new(), "Glass": bmesh.new(), "Trim": bmesh.new(), "LightsFront": bmesh.new()}
def owner(m): return "Body" if m in PAINT else "Glass" if m in GLASS else "Trim"
NOGAP = {frozenset((RAIL, QUART)), frozenset((SILL_F, FEND)), frozenset((SILL_D, DOOR)), frozenset((SILL_R, QUART)), frozenset((SKIRT, QUART)), frozenset((SKIRT, SPOIL)), frozenset((SILL_D, SILL_F)), frozenset((SILL_D, SILL_R))}
group = {m: m for m in range(19)}; group[RAIL] = QUART; group[SILL_D] = group[SILL_R] = SILL_F
BEV = [F, R + [d1[6]]]
CR = [(to_bl(a), to_bl(b)) for L in BEV for a, b in zip(L, L[1:])]
def g_is_crease(e):
    p, q = (V((abs(v.co.x), v.co.y, v.co.z)) for v in e.verts)
    return min(max(near(p, a, b), near(q, a, b)) for a, b in CR) < 0.06
allgroups = sorted(set(group.values()))
R_ED = 0.011                  # rounded edge along every panel gap
def near(p, a, b):
    d = b - a; t = max(0, min(1, (p-a).dot(d)/max(d.length_squared, 1e-12))); return (a + d*t - p).length
for gid in allgroups:
    faces = [f for f in sb.faces if group[f.material_index] == gid]
    fs = set(faces); segs = []
    for f in faces:
        for l in f.loops:
            e = l.edge; others = [x for x in e.link_faces if x not in fs]
            if len(e.link_faces) == 1 or others:
                gap = 0.0
                if others and frozenset((others[0].material_index, f.material_index)) not in NOGAP: gap = GAP
                if gid == LAMP: gap *= 1.2
                segs.append((e.verts[0].co.copy(), e.verts[1].co.copy(), gap))
    pb = bmesh.new(); vm = {}
    for f in faces:
        for v in f.verts:
            if v not in vm: vm[v] = pb.verts.new(v.co)
        pb.faces.new([vm[v] for v in f.verts]).smooth = True
    pb.normal_update()
    if owner(gid) == "Body":
        sharp = [e for e in pb.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(13) and g_is_crease(e)]
        if sharp and gid != DOOR: bmesh.ops.bevel(pb, geom=sharp, offset=0.035, offset_type="OFFSET", segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
        pb.normal_update()
    acc = {}; bedges = []
    for e in pb.edges:
        if len(e.link_faces) != 1: continue
        f = e.link_faces[0]; l = next(l for l in e.link_loops)
        a, b = l.vert, l.link_loop_next.vert
        if (b.co - a.co).length < 1e-6: continue
        inw = f.normal.cross((b.co - a.co).normalized()).normalized(); m = (a.co + b.co)/2
        gap = min(segs, key=lambda q: near(m, q[0], q[1]))[2]
        bedges.append((a, b, inw, gap, f.normal.copy()))
        for v in (a, b): acc.setdefault(v, []).append((inw, gap, f.normal.copy()))
    A0, A1, A2, FL = {}, {}, {}, {}
    tgt = parts[owner(gid)]; rnd = R_ED if owner(gid) != "Trim" else 0
    for v, L in acc.items():
        nn = V((0,0,0)); 
        for q in L: nn += q[2]
        nn.normalize()
        def offs(extra):
            if len(L) == 2:
                (n1, g1, _), (n2, g2, _) = L; c = n1.dot(n2); g1 += extra; g2 += extra
                if abs(1 - c*c) < 0.02: return (n1+n2)*max(g1, g2)/2 if c > 0 else V((0,0,0))
                # meet of the two offset lines
                k1 = (g1 - g2*c)/(1 - c*c); k2 = (g2 - g1*c)/(1 - c*c); o = n1*k1 + n2*k2
                lim = 2.5*max(g1, g2); return o if o.length <= lim or o.length < 1e-9 else o*(lim/o.length)
            o = V((0,0,0))
            for n1, g1, _ in L: o += n1*(g1+extra)/len(L)
            return o
        A0[v] = v.co + offs(rnd); A1[v] = v.co + offs(0) - nn*rnd; A2[v] = v.co + offs(0) - nn*DEPTH
        FL[v] = (v.co - nn*DEPTH*.8, v.co + offs(.012) - nn*DEPTH*.8)
    for a, b, inw, gap, nr in bedges:
        if gap: strip.face([gm(p) for p in (FL[a][0], FL[b][0], FL[b][1], FL[a][1])])
    n0 = {v: tgt.verts.new(A0.get(v, v.co)) for v in pb.verts}
    n1 = {v: tgt.verts.new(p) for v, p in A1.items()} if rnd else n0
    n2 = {v: tgt.verts.new(p) for v, p in A2.items()}
    for f in pb.faces: tgt.faces.new([n0[v] for v in f.verts]).smooth = True
    for a, b, *_ in bedges:
        if rnd: tgt.faces.new([n0[b], n0[a], n1[a], n1[b]]).smooth = True
        tgt.faces.new([n1[b], n1[a], n2[a], n2[b]]).smooth = True
    pb.free()
sb.free()

def join_geo(bm, geo):
    vs = [bm.verts.new(to_bl(p)) for p in geo.v]
    for f, _ in geo.f:
        try: bm.faces.new([vs[i] for i in f]).smooth = True
        except ValueError: pass
join_geo(parts["Trim"], strip)

# ---------------------------------------------------------------- hand-built parts
trim, lf, lr, body2, inter, seats, noz = (Geo() for _ in range(7))
both_t, both_i = Geo(), Geo()          # skins seen from both sides
def mirror(geo):
    out = Geo()
    for ids, m in geo.f:
        pts = [geo.v[i] for i in ids]; out.face(pts, m); out.face([(-p[0], p[1], p[2]) for p in reversed(pts)], m)
    return out
def add(geo, other):
    for ids, m in other.f: geo.face([other.v[i] for i in ids], m)
def lathe(geo, prof, n, place, mat=0):
    """prof = [(r, h)]; place(a, r, h) -> point."""
    rows = [[place(2*math.pi*k/n, r, h) for k in range(n+1)] for r, h in prof]
    geo.grid(rows, mat)
def box(geo, c, s, bev=0.0, rot=None, seg=2, taper=None):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = V((v.co.x*s[0], v.co.y*s[1], v.co.z*s[2]))
        if taper and v.co.y > 0: v.co.x *= taper
    if bev: bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=seg, profile=0.5, affect="EDGES")
    for f in bm.faces:
        pts = []
        for v in f.verts:
            p = v.co.copy()
            if rot:
                from mathutils import Euler
                p.rotate(Euler(rot))
            pts.append((p.x+c[0], p.y+c[1], p.z+c[2]))
        geo.face(pts)
    bm.free()

# --- nose: light bar, black fascia, intake, splitter
half = Geo(); bar = Geo()
corner = [(NT[1],NT[0],NT[2]),(NM[1],NM[0],NM[2]),(NL[1],NL[0],NL[2]),(NB[1],NB[0],NB[2])]
def nose_edge(y):
    t = sorted((c[0], c[1], c[2]) for c in corner)
    return interp([(a,b) for a,b,_ in t], y) - 0.03, interp([(a,c) for a,_,c in t], y)
cols = [0,.2,.4,.6,.78,.92,1.0]
def nose_row(y, dz, shut=None, rise=0.0):
    ex, ez = nose_edge(y); row = []
    for i, u in enumerate(cols):
        d = dz if (shut is None or i < len(cols)-1) else shut
        bow = -7.92 + (ez + 7.92)*u*u
        row.append((ex*u, y + rise*u**4, bow + d))
    return row
rows = [nose_row(0.075,.10), nose_row(-.005,.045), nose_row(-.03,.02), nose_row(-.36,.13), nose_row(-.41,.17), nose_row(-.44,.75,.2),
        nose_row(-.86,.75,.2), nose_row(-.90,.10,.10), nose_row(-.94,-.03,.03,.05), nose_row(-1.0,-.09,.0,.06), nose_row(-1.09,-.08,.0,.05), nose_row(-1.16,.05,.05), nose_row(-1.25,.7,.7)]
half.grid(rows)
# slim horizontal blade in the intake
half.grid([nose_row(-.62,.40,.2), nose_row(-.66,.30,.19), nose_row(-.70,.40,.2)])
bar.grid([nose_row(.085,.07), nose_row(.075,.005), nose_row(.025,.0), nose_row(.0,.05)])
a, b, c = V(NT), V(h[2]), V(F[2]); nl = (b-a).cross(c-a); nl = nl if nl.y > 0 else -nl; nl.normalize()
def lp(t, q): p = a.lerp(b.lerp(c, q), t) + nl*.035; return tuple(p)
def lq(*p): bar.face([lp(*x) for x in p])
lq((.93,.10),(.93,.93),(.74,.91),(.74,.12))                       # main beam
lq((.70,.76),(.70,.90),(.24,.80),(.24,.56))                       # running light down the edge
add(trim, mirror(half)); add(lf, mirror(bar))

# --- tail
half = Geo(); red = Geo(); pan = Geo()
tx = [0,.7,1.4,2.1,2.8,3.25]
def tail_row(y, dz, ex, ez=None):
    r = [(x*ex/3.5, y, tail(x*ex/3.5)[2] + dz) for x in tx]
    return r + [(ex, y, tail(ex)[2] + dz if ez is None else ez)]
half.grid([tail_row(1.69,-.03,3.50), tail_row(1.65,-.10,3.49), tail_row(1.24,-.10,3.53), tail_row(1.21,-.02,3.55)], flip=True)
red.grid([tail_row(1.535,-.11,3.42), tail_row(1.525,-.055,3.42), tail_row(1.455,-.055,3.42), tail_row(1.445,-.11,3.42)], flip=True)
red.grid([tail_row(1.295,-.11,3.45), tail_row(1.29,-.07,3.45), tail_row(1.26,-.07,3.45), tail_row(1.25,-.11,3.45)], flip=True)
pan.grid([tail_row(1.205,-.09,3.58,7.03), tail_row(1.20,.0,3.59,7.10), tail_row(1.165,.02,3.60,7.10), tail_row(1.03,-.07,3.615,7.06), tail_row(.86,-.19,3.63,7.00), tail_row(.62,-.29,3.58,6.90), tail_row(.40,-.33,3.45,6.84), tail_row(.38,-.45,3.40,6.70)], flip=True)
# black corner behind each rear wheel
A = [SH2, FM, FB]; Bc = [TC[2], (3.64,.02,6.92), (3.46,-.62,6.78)]; C = [(2.70,.42,6.80), (2.62,.02,6.78), (2.60,-.55,6.70)]
two = Geo(); two.grid([A, Bc, C]); two.face([FB, (2.6,-.55,6.1), C[2], Bc[2]])
# thin red marker along the paint edge, wrapping the corner
def off(p, d): return (p[0]+d[0], p[1]+d[1], p[2]+d[2])
m0, m1 = vl(SH2, TC[2], .12), TC[2]
red.face([off(m0,(.03,-.045,0)), off(m1,(.03,-.045,.02)), off(m1,(.03,-.10,.02)), off(m0,(.03,-.075,0))][::-1])
0 and red.face([off(m1,(.03,-.045,.02)), off(m1,(-.55,-.045,.03)), off(m1,(-.55,-.08,.03)), off(m1,(.03,-.10,.02))][::-1])
two.face([(2.2,.44,6.74),(2.8,.44,6.74),(2.8,-.5,6.74),(2.2,-.5,6.74)][::-1])
# diffuser housing: outline, frame, nozzle panel, fan bays
o = [(0,.40),(1.98,.40),(2.36,.22),(2.50,-.08),(2.50,-.92),(2.28,-1.34),(0,-1.34)]
i_ = [(0,.32),(1.94,.32),(2.27,.16),(2.38,-.12),(2.38,-.90),(2.20,-1.22),(0,-1.22)]
zf = lambda y: 7.10 if y > -.2 else 7.10 - (-.2 - y)*0.38
mk = lambda pts, dz, abs_=None: [(x, y, (abs_ if abs_ is not None else zf(y) + dz)) for x, y in pts]
two.grid([mk(o,0,6.2), mk(o,-.04), mk([(a*.99,b*.985) for a,b in o],0), mk(i_,0), mk(i_,-.05), mk(i_,0,6.86)], flip=True)
two.face([(0,.32,6.9),(1.94,.32,6.9),(2.27,.16,6.9),(2.38,-.12,6.9),(2.38,-.22,6.9),(0,-.22,6.9)][::-1])
two.grid([[(0,-.20,6.9),(2.38,-.20,6.9)],[(0,-.20,7.08),(2.38,-.20,7.08)],[(0,-.29,7.08),(2.38,-.29,7.08)],[(0,-.29,6.45),(2.38,-.29,6.45)],[(0,-.88,6.45),(2.38,-.88,6.45)],[(0,-.92,6.80),(2.38,-.92,6.80)],[(0,-1.22,6.69),(2.2,-1.22,6.69)]], flip=True)
for x in (0.0, 1.17): box(half, (x if x else .0, -.60, 6.76), (.07, .62, .56), 0)
for x in (0.58, 1.76):
    P = lambda a, r, h, x=x: (x + r*math.cos(a), -.585 + r*math.sin(a), 6.45 + h)
    lathe(half, [(.27,.02),(.27,.20),(.235,.20),(.235,.05)], 14, P)
    lathe(half, [(.09,.03),(.08,.16),(.0,.19)], 8, P)
    for k in range(6):
        a = k*math.pi/3; b = a + .55
        half.face([P(a,.08,.10), P(a,.235,.06), P(b,.235,.13), P(b,.08,.13)])
for x in (0.95, 1.75):   # lower strakes
    box(half, (x, -1.13, 6.50), (.05, .36, .50), 0)
add(both_t, mirror(two)); add(trim, mirror(half)); add(lr, mirror(red)); add(body2, mirror(pan))

# --- nozzles: four at the back, four below
for x in (-1.6, -.55, .55, 1.6):
    P = lambda a, r, h, x=x: (x + r*math.cos(a), .06 + r*math.sin(a), 6.90 + h)
    lathe(noz, [(.17,.0),(.18,.07),(.235,.24),(.245,.27),(.225,.28),(.205,.26),(.13,.05),(.0,.04)], 18, P)
for x in (-2.24, 2.24):
    for z in (-2.4, 2.4):
        P = lambda a, r, h, x=x, z=z: (x + r*math.cos(a), -1.22 - h, z + r*math.sin(a))
        lathe(noz, [(.15,.0),(.16,.05),(.27,.23),(.28,.25),(.25,.25),(.12,.04),(.0,.03)], 14, P)

# --- floor and arch liners
half = Geo(); two = Geo()
bel = [(-7.2,2.3),(-6.6,2.5),(-3.95,2.5),(-3.6,3.6),(3.0,3.62),(3.3,2.5),(6.2,2.5)]
half.grid([[(0,-1.25,z) for z,_ in bel], [(x,-1.25 if x<3 else -1.29,z) for z,x in bel]], flip=False)
for w, a0, a1 in ((FW,-40,220),(RW,-50,200)):
    n = 20; xi = 2.42; rows = [[],[]]
    for k in range(n+1):
        a = a0 + (a1-a0)*k/n; z, y = arch_pt(w, a); c = ((z-w["z"])*1.02+w["z"], (y-w["y"])*1.02+w["y"])
        rows[0].append((side(c[0], c[1])[0]-.05, c[1], c[0])); rows[1].append((xi, c[1], c[0]))
    two.grid(rows)
    for k in range(n): two.face([(xi, w["y"], w["z"]), rows[1][k], rows[1][k+1]])
add(both_t, mirror(two))
# black slot (camera housing) between front arch and door
sl = [(-3.84,.86),(-3.02,.84),(-3.04,.66),(-3.66,.67)]
top_ = [off(side(z,y),(.035,0,0)) for z,y in sl]; low_ = [off(side(z,y),(-.03,0,0)) for z,y in sl]
half.face(top_[::-1])
for k in range(4): half.face([low_[k], low_[(k+1)%4], top_[(k+1)%4], top_[k]][::-1])
# side skirt blade under the sill
bl = [(-3.55,.0),(-2.8,.05),(0,.08),(2.2,.08),(2.95,.02)]
half.grid([[ (side(z,-1.28)[0]-.05+d*0,-1.22,z) for z,d in bl],[(side(z,-1.28)[0]+d,-1.27,z) for z,d in bl],[(side(z,-1.28)[0]+d,-1.32,z) for z,d in bl],[(side(z,-1.28)[0]-.25,-1.33,z) for z,d in bl]], flip=False)
add(trim, mirror(half))

# --- interior
half = Geo(); fl = -1.14
wall = [(-4.6,3.0,3.15,1.0),(-3.05,3.2,3.40,1.22),(-1.1,3.3,3.38,1.36),(.65,3.3,3.34,1.55),(1.6,3.25,3.22,1.68),(2.35,3.2,3.0,1.78)]
half.grid([[(0,fl,z) for z,*_ in wall],[(2.75,fl,z) for z,*_ in wall],[(b-.12,-.5,z) for z,b,_,_ in wall],[(b-.1,.35,z) for z,b,_,_ in wall],[(b-.32,.5,z) for z,b,_,_ in wall],[(b-.3,.75,z) for z,b,_,_ in wall],[(c-.08,y-.06,z) for z,_,c,y in wall],[(c+.02,y-.03,z) for z,_,c,y in wall]], flip=True)
# inner lining of the pillars and roof rails
half.grid([[off(p,(-.05,-.05,0)) for p in RI],[off(p,(-.05,-.05,0)) for p in RO]], flip=True)
# bulkhead and rear shelf under the glass
two = Geo(); two.face([(0,fl,2.3),(2.75,fl,2.3),(3.1,.4,2.33),(2.95,1.72,2.35),(2.28,2.36,2.3),(1.9,2.46,2.3),(0,2.54,2.3)][::-1])
half.grid([[ (p[0]*.99,p[1]-(.05 if j in (0,) else .24 if j<5 else .1),p[2]) for p in rg[j]] for j in range(1,7)], flip=False)
add(both_i, mirror(two))
# dash
dp = [(-5.35,.98),(-4.4,1.10),(-3.0,1.06),(-2.72,.98),(-2.66,.86),(-2.80,.70),(-3.1,.60),(-3.3,.1),(-3.5,-1.12)]
dx = [0,1.0,2.0,2.75,3.02]
half.grid([[(x*(1 if z>-4 else .9 if z>-5 else .66), y-.04*(x/3)**2, z-.10*(x/3)**2) for x in dx] for z, y in dp], flip=False)
add(inter, mirror(half))
box(inter, (0,.92,-2.52), (1.30,.78,.07), .03, (-.18,0,0), 1)                       # screen
box(inter, (0,-.78,-.6), (.62,.74,4.2), .10, None, 2)                                # console
sx = -1.35
def yoke(a, s):   # rounded rectangle
    c, si = math.cos(a), math.sin(a); e = .45
    return (math.copysign(abs(c)**e, c)*.55, math.copysign(abs(si)**e, si)*.36)
tilt = .35
def yk(u, v, h): return (sx+u, .62 + v*math.cos(tilt) + h*math.sin(tilt), -1.42 + v*math.sin(-tilt) + h*math.cos(tilt))
rows = []
for k in range(7):
    b = 2*math.pi*k/6; row = []
    for q in range(25):
        u, v = yoke(2*math.pi*q/24, 1); m = 1 + .115*math.cos(b)
        row.append(yk(u*m, v*(1+.17*math.cos(b)), .065*math.sin(b)))
    rows.append(row)
inter.grid(rows)
box(inter, (sx,.62,-1.45), (1.02,.17,.10), .03, (-tilt,0,0), 1); box(inter, (sx,.60,-1.45), (.40,.32,.15), .05, (-tilt,0,0), 1)
box(inter, (sx,.76,-2.15), (.16,.16,1.3), .03, (.25,0,0), 1)
for s in (-1, 1):
    X = s*1.35
    box(seats, (X,-1.03,.35), (1.55,.20,2.5), .08, (.03,0,0))                          # cushion
    for q in (-1, 1): box(seats, (X+q*.84,-.93,.45), (.22,.42,2.2), .09, None)         # side rolls
    box(seats, (X,.42,1.86), (1.45,2.6,.26), .11, (.13,0,0), 2, .86)                   # back
    for q in (-1, 1): box(seats, (X+q*.76,.25,1.74), (.22,2.0,.42), .10, (.13,0,q*.05), 2)
    box(seats, (X,1.93,2.03), (.86,.62,.24), .10, (.13,0,0), 2, .85)                   # head rest

# --- wheels, built about the hub, outer face towards +x
def wheel(w):
    r, hw = w["r"], w["w"]/2; ty, rim, disc = Geo(), Geo(), Geo()
    P = lambda a, rr, h: (h, rr*math.sin(a), rr*math.cos(a))
    N = 40; gd = .975
    pr = [(.795,.70),(.80,.93),(.83,.985),(.90,1.0),(.955,.97),(.988,.87),(1,.70),(1,.36),(gd,.33),(gd,.25),(1,.22),(1,-.22),(gd,-.25),(gd,-.33),(1,-.36),(1,-.70),(.988,-.87),(.93,-1.0),(.80,-.9),(.79,-.6)]
    lathe(ty, [(a*r, b*hw) for a, b in pr], N, P)
    lathe(rim, [(.80*r,-.55*hw),(.77*r,-.5*hw),(.77*r,.55*hw),(.775*r,.90*hw),(.80*r,.94*hw),(.815*r,.90*hw)][::-1], N, P)
    lathe(disc, [(.77*r,.52*hw),(.72*r,.60*hw),(.45*r,.56*hw),(.10*r,.50*hw)], N, P)
    lathe(rim, [(.79*r,-.58*hw),(0,-.58*hw)], 20, P)
    lathe(rim, [(.185*r,.55*hw),(.18*r,.80*hw),(.15*r,.86*hw),(.10*r,.87*hw),(.09*r,.83*hw),(0,.83*hw)], 24, P)
    st = [(.10,.105,.80),(.24,.088,.82),(.50,.082,.86),(.68,.115,.90),(.785,.165,.90)]
    for k in range(6):
        a = math.pi/2 + k*math.pi/3; rows = []
        for rr, wd, tp in st:
            c = []
            for q, h in ((-1,.50),(-1,tp-.10),(-.82,tp),(-.22,tp),(-.10,tp-.09),(.10,tp-.09),(.22,tp),(.82,tp),(1,tp-.10),(1,.50)):
                t = q*wd*r; R0 = rr*r
                c.append((h*hw, R0*math.sin(a) + t*math.cos(a), R0*math.cos(a) - t*math.sin(a)))
            rows.append(c)
        rim.grid(rows)
    return ty, rim, disc

# ---------------------------------------------------------------- materials and objects
def mat(name, col, metal=0, rough=.4, emit=0, alpha=1, coat=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; n = m.node_tree.nodes["Principled BSDF"]; b = n.inputs
    b["Base Color"].default_value = (*col, 1); b["Metallic"].default_value = metal; b["Roughness"].default_value = rough
    compat.plug(n, "Clearcoat").default_value = coat; compat.plug(n, "Clearcoat Roughness").default_value = .03
    if emit: compat.plug(n, "Emission").default_value = (*col, 1); b["Emission Strength"].default_value = emit
    if alpha < 1: b["Alpha"].default_value = alpha; m.blend_method = "BLEND"
    m.diffuse_color = (*col, alpha); return m
M = dict(
    paint=mat("Paint", (.74,.755,.78), .25, .24, coat=1), dark=mat("Dark", (.012,.013,.015), 0, .32), glass=mat("Glass", (.020,.013,.008), 0, .03, alpha=.86, coat=1),
    white=mat("LightWhite", (.85,.93,1), emit=6), red=mat("LightRed", (1,.02,.01), emit=2.5), cabin=mat("Cabin", (.03,.031,.035), 0, .6),
    seat=mat("SeatWhite", (.62,.62,.62), 0, .55), metal=mat("NozzleMetal", (.42,.30,.18), 1, .28), tyre=mat("Tyre", (.012,.012,.013), 0, .75),
    rim=mat("RimDark", (.02,.021,.024), .6, .25), disc=mat("RimDisc", (.62,.64,.67), .3, .35))
def finish(name, bm, m, loc=(0,0,0), angle=30, fix=False, wn=False):
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    if fix: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    compat.auto_smooth(me, math.radians(angle))
    me.materials.append(m); ob = link(name, me); ob.location = to_bl(loc)
    if wn:
        q = ob.modifiers.new("wn", "WEIGHTED_NORMAL"); q.mode = "FACE_AREA"; q.weight = 80; q.keep_sharp = True
        ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get())); ob.data.name = name
        ob.modifiers.clear()
    return ob
def frm(geo, bm=None):
    bm = bm or bmesh.new(); join_geo(bm, geo); return bm

# Turn each hand-built piece so that its visible side is the front: the game
# does not draw back faces. Visible = more rays from that side get away.
from mathutils.bvhtree import BVHTree
import random
random.seed(4)
WHEELS = {}
def bm_of(geo):
    b = bmesh.new(); join_geo(b, geo); return b
hand = dict(trim=trim, lf=lf, lr=lr, body2=body2, inter=inter, seats=seats, noz=noz)
hand = {k: bm_of(v) for k, v in hand.items()}
scene_v, scene_f = [], []
def push(b, off=V((0,0,0)), flipx=False):
    b.verts.index_update(); n = len(scene_v)
    for v in b.verts: scene_v.append(V((-v.co.x if flipx else v.co.x, v.co.y, v.co.z)) + off)
    for f in b.faces: scene_f.append([n + v.index for v in f.verts])
for k, b in hand.items(): push(b)
for k in ("Body", "Trim"): push(parts[k])
push(bm_of(both_t)); push(bm_of(both_i))
for nm, w in (("F", FW), ("R", RW)):
    WHEELS[nm] = [bm_of(x) for x in wheel(w)]
    for b in WHEELS[nm]:
        push(b, to_bl((w["x"], w["y"], w["z"]))); push(b, to_bl((-w["x"], w["y"], w["z"])), True)
tree = BVHTree.FromPolygons(scene_v, scene_f)
def orient(b, off=V((0,0,0))):
    bmesh.ops.recalc_face_normals(b, faces=b.faces); b.normal_update()
    seen = set(); flips = 0
    for f0 in b.faces:
        if f0 in seen: continue
        comp = [f0]; seen.add(f0)
        for f in comp:
            for e in f.edges:
                for h_ in e.link_faces:
                    if h_ not in seen: seen.add(h_); comp.append(h_)
        smp = random.sample(comp, min(60, len(comp))); score = 0
        for f in smp:
            c = f.calc_center_median() + off
            for _ in range(24):
                d = V((random.gauss(0,1), random.gauss(0,1), random.gauss(0,1))).normalized(); dn = d.dot(f.normal)
                if tree.ray_cast(c + d*.003, d)[0] is None: score += (1 if dn > 0 else -1) * f.calc_area()
        if score < 0: bmesh.ops.reverse_faces(b, faces=comp); flips += 1
    return flips
for k, b in hand.items(): print("turned round in", k, orient(b))
for nm, w in (("F", FW), ("R", RW)):
    for b in WHEELS[nm]: orient(b, to_bl((w["x"], w["y"], w["z"])))
def absorb(dst, src):
    me = bpy.data.meshes.new("t"); src.to_mesh(me); dst.from_mesh(me); bpy.data.meshes.remove(me)
def skins(dst, geo):
    b = bm_of(geo); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.normal_update(); c = b.copy()
    for v in c.verts: v.co -= v.normal*.006
    bmesh.ops.reverse_faces(c, faces=c.faces); absorb(dst, b); absorb(dst, c)
skins(hand["trim"], both_t); skins(hand["inter"], both_i)
absorb(parts["Body"], hand["body2"]); absorb(parts["Trim"], hand["trim"]); absorb(parts["LightsFront"], hand["lf"])
objs = [finish("Body", parts["Body"], M["paint"], angle=52, wn=True), finish("Trim", parts["Trim"], M["dark"]), finish("Glass", parts["Glass"], M["glass"], angle=52, wn=True),
        finish("LightsFront", parts["LightsFront"], M["white"]), finish("LightsRear", hand["lr"], M["red"]),
        finish("Interior", hand["inter"], M["cabin"]), finish("InteriorSeats", hand["seats"], M["seat"]), finish("Nozzles", hand["noz"], M["metal"])]
for nm, w, s in (("WheelFL",FW,-1),("WheelFR",FW,1),("WheelRL",RW,-1),("WheelRR",RW,1)):
    for suf, src, m in zip(("","_Rim","_Disc"), WHEELS[nm[5]], ("tyre","rim","disc")):
        q = src.copy()
        if s < 0:
            for v in q.verts: v.co.x = -v.co.x
            bmesh.ops.reverse_faces(q, faces=q.faces)
        objs.append(finish(nm+suf, q, M[m], (s*w["x"], w["y"], w["z"])))

# ---------------------------------------------------------------- report and export
os.makedirs(OUT, exist_ok=True)
tot = 0; lines = []
for ob in objs:
    me = ob.data; me.calc_loop_triangles(); t = len(me.loop_triangles); tot += t
    P = [ob.matrix_world @ v.co if False else v.co + ob.location for v in me.vertices]
    lo = [min(p[k] for p in P) for k in range(3)]; hi = [max(p[k] for p in P) for k in range(3)]
    rlo, rhi = (lo[0], lo[2], -hi[1]), (hi[0], hi[2], -lo[1])
    lines.append("%-14s %6d  size (%.2f, %.2f, %.2f)  centre (%.2f, %.2f, %.2f)" % (ob.name, t, *[b-a for a, b in zip(rlo, rhi)], *[(a+b)/2 for a, b in zip(rlo, rhi)]))
lines.append("TOTAL %d" % tot); print("\n".join(lines))
open(os.path.join(OUT, "stats.txt"), "w").write("\n".join(lines))
bpy.ops.object.select_all(action="DESELECT")
for ob in objs: ob.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(OUT, "car.blend")))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "car.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "car.fbx"), use_selection=True, object_types={"MESH"}, axis_forward="-Z", axis_up="Y", bake_space_transform=True, apply_scale_options="FBX_SCALE_UNITS", mesh_smooth_type="OFF", bake_anim=False)
