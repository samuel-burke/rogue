"""Builds EON's pursuit helicopter: an attack helicopter with nobody in it, in the same
plates, black frame and red slit as its walking machine (assets/machine).

Run: Blender -b -P build_helicopter.py -- <outdir> [norender] [spp=48] [only=quarter,side]

Everything is written in Roblox axes, in studs, from the joint that a piece hangs on
(+X its right, +Y up, front -Z). One mesh for each bone and material, all of them on one
baked atlas (kit/bake.py). Bolts, rivets, panel lines and small hatches are only baked: they
are `high` shapes here and cost no triangles. The joints are the same as HeliRules.JOINTS (src/shared/HeliRules.luau): tests_pure/helicopter.spec.luau
compares the two.
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector, Euler
from mathutils.bvhtree import BVHTree
ASSETS = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path[:0] = [ASSETS, os.path.join(ASSETS, "kit")]; import compat, bake
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(ARGS[0]) if ARGS else os.path.dirname(os.path.abspath(__file__))
SPP = next((int(a[4:]) for a in ARGS if a.startswith("spp=")), 48)
ONLY = next((a[5:].split(",") for a in ARGS if a.startswith("only=")), None)
bpy.ops.wm.read_factory_settings(use_empty=True)

B = lambda v: Vector((v[0], -v[2], v[1]))          # Roblox to Blender
FRAME = [("Hull", None, (0, 0, 0)), ("Engine", "Hull", (0, 2.1, 2.6)), ("Rotor", "Hull", (0, 4.5, -.4)),
         ("TailRotor", "Hull", (.95, 3.5, 17.1)), ("Lamp", "Hull", (0, -2.75, -4.2)), ("Cannon", "Hull", (0, -2.0, -7.5))]
GEO, HIGH = {}, {}      # HIGH: finer shapes that are only baked onto the mesh of the same name
def bucket(bone, mat, high=False): return (HIGH if high else GEO).setdefault((bone, mat), bmesh.new())

def put(bone, mat, bm, at=(0, 0, 0), rot=(0, 0, 0), mirror=1, high=False):
    r = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
    for v in bm.verts:
        p = r @ v.co + Vector(at); v.co = B((p[0]*mirror, p[1], p[2]))
    me = bpy.data.meshes.new("t"); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bucket(bone, mat, high).from_mesh(me); bpy.data.meshes.remove(me); bm.free()

def sides(both): return (1, -1) if both else (1,)

def box(bone, mat, size, at, rot=(0, 0, 0), bev=.06, top=(1, 1), low=(1, 1), push=0, slide=0, both=False):
    """top, low: the ends made narrower in x and z. push, slide: the top moved in z and in x."""
    for m in sides(both):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            up = v.co.y > 0; t = top if up else low
            v.co = Vector((v.co.x*size[0]*t[0] + (slide if up else 0), v.co.y*size[1], v.co.z*size[2]*t[1] + (push if up else 0)))
        if bev: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
        put(bone, mat, bm, at, rot, m)

def rod(bone, mat, a, b, r, r2=None, seg=12, both=False, bev=0):
    a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
    for m in sides(both):
        bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
        if bev: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs((e.verts[0].co - e.verts[1].co).z) < 1e-6], offset=bev, segments=1, affect="EDGES")
        for v in bm.verts: v.co = q @ v.co + (a + b)/2
        put(bone, mat, bm, mirror=m)

def tube(bone, mat, a, b, r, inner, seg=16, both=False):
    """A pipe that can be looked into."""
    a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
    for m in sides(both):
        bm = bmesh.new(); rings = []
        for rad, z in ((r, 0), (r, d.length), (inner, d.length), (inner, 0)):
            rings.append([bm.verts.new(q @ Vector((math.cos(i/seg*math.tau)*rad, math.sin(i/seg*math.tau)*rad, z)) + a) for i in range(seg)])
        for k in range(4):
            u, w = rings[k], rings[(k+1) % 4]
            for i in range(seg): bm.faces.new((u[i], u[(i+1) % seg], w[(i+1) % seg], w[i]))
        put(bone, mat, bm, mirror=m)

def hose(bone, pts, r=.07, both=False, mat="Rubber", seg=6, steps=4):
    P = [Vector(p) for p in pts]; line = []
    for i in range(len(P)-1):
        p0, p1, p2, p3 = P[max(i-1, 0)], P[i], P[i+1], P[min(i+2, len(P)-1)]
        for k in range(steps):
            t = k/steps; line.append(.5*((2*p1) + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3))
    line.append(P[-1])
    for a, b in zip(line, line[1:]): rod(bone, mat, a, b + (b-a)*.12, r, seg=seg, both=both)

def piston(bone, a, b, r=.12, both=False):
    a, b = Vector(a), Vector(b); m = a.lerp(b, .58)
    rod(bone, "Frame", a, m, r, seg=10, both=both); rod(bone, "Steel", m, b, r*.55, seg=8, both=both)
    for p, k in ((a, 1.15), (b, 1.05)): rod(bone, "Frame", p - Vector((r*1.3, 0, 0)), p + Vector((r*1.3, 0, 0)), r*k, seg=8, both=both)

def bolts(bone, spots, way, r=.06, both=False, mat="Armor", tall=.05):
    """Heads that stand on the mesh of `mat`. Only baked."""
    way = Vector(way).normalized(); q = Vector((0, 0, 1)).rotation_difference(way).to_matrix()
    for m in sides(both):
        bm = bmesh.new()
        for s in spots:
            R = [[bm.verts.new(q @ Vector((math.cos(i/6*math.tau)*k, math.sin(i/6*math.tau)*k, z)) + Vector(s)) for i in range(6)] for k, z in ((r, -.03), (r, tall*.6), (r*.7, tall))]
            bm.faces.new(R[2])
            for u, w in zip(R, R[1:]):
                for i in range(6): bm.faces.new((u[i], u[(i+1) % 6], w[(i+1) % 6], w[i]))
        put(bone, mat, bm, mirror=m, high=True)

def plate(bone, mat, outline, thick, at=(0, 0, 0), rot=(0, 0, 0), bev=.05, both=False):
    """A flat plate cut to an outline in (z, y), `thick` along x."""
    for m in sides(both):
        bm = bmesh.new(); a = [bm.verts.new((thick/2, y, z)) for z, y in outline]; b = [bm.verts.new((-thick/2, y, z)) for z, y in outline]; n = len(outline)
        bm.faces.new(a); bm.faces.new(b[::-1])
        for i in range(n): bm.faces.new((a[i], b[i], b[(i+1) % n], a[(i+1) % n]))
        if bev: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
        put(bone, mat, bm, at, rot, m)

# THE SKIN -------------------------------------------------------------------------
# The body is six flat sides all the way: half of it as z, how wide low, in the middle and
# on top, and how high those are. Armour is laid on it in separate plates with gaps, and
# the black core shows between them, as on the walker.
SHAPE = [(-11.3, .26, .46, .26, -1.30, -.86, -.48), (-9.2, .78, 1.16, .66, -1.74, -.50, .42), (-6.6, 1.14, 1.72, 1.02, -2.02, -.22, 1.42), (-3.2, 1.30, 2.02, 1.20, -2.18, .02, 2.05),
         (1.2, 1.28, 2.0, 1.22, -2.08, .14, 2.16), (4.8, .92, 1.46, .96, -1.34, .40, 1.92), (6.8, .52, .86, .56, -.42, .56, 1.56), (12.0, .38, .62, .42, .22, .86, 1.44), (17.2, .28, .44, .30, .66, 1.08, 1.46)]
def ring(z):
    for a, b in zip(SHAPE, SHAPE[1:]):
        if z <= b[0] or b is SHAPE[-1]:
            t = max(0, min(1, (z - a[0])/(b[0] - a[0]))); wl, wm, wt, yl, ym, yt = [a[i] + (b[i]-a[i])*t for i in range(1, 7)]
            return [Vector((0, yl)), Vector((wl, yl)), Vector((wm, ym)), Vector((wt, yt)), Vector((0, yt))]
def on(z, u, off):
    """The point at u along half a ring: 0 the keel, 1 the low edge, 2 the side's edge, 3 the top edge, 4 the ridge."""
    P = ring(z); i = min(3, int(u)); t = u - i; p = P[i].lerp(P[i+1], t)
    nor = lambda k: Vector(((P[k+1]-P[k]).y, -(P[k+1]-P[k]).x)).normalized()
    if t < 1e-6 and 0 < i < 4: n = nor(i-1) + nor(i); n = n / max(.5, n.dot(nor(i)))
    elif t > 1 - 1e-6 and i < 3: n = nor(i) + nor(i+1); n = n / max(.5, n.dot(nor(i)))
    else: n = nor(i)
    q = p + n*off; return Vector((q.x, q.y, z))
def skin(mat, u0, u1, z0, z1, off=.13, thick=.17, bone="Hull", bev=.045, both=True, skew=0):
    """One plate of armour. skew: its far edge leans, so that the gaps are not all square."""
    us = sorted({u0, u1, *[k for k in range(1, 4) if u0 + .02 < k < u1 - .02]}); zs = sorted({z0, z1, *[s[0] for s in SHAPE if z0 + .05 < s[0] < z1 - .05]})
    for m in sides(both):
        bm = bmesh.new(); G = []
        for d in (off, off - thick):
            G.append([[bm.verts.new(on(z + (skew*(u-u0)/(u1-u0) if z in (z0, z1) else 0), u, d)) for z in zs] for u in us])
        I, J = len(us), len(zs)
        for s in (0, 1):
            for i in range(I-1):
                for j in range(J-1): bm.faces.new((G[s][i][j], G[s][i+1][j], G[s][i+1][j+1], G[s][i][j+1]))
        edge = [(i, 0) for i in range(I)] + [(I-1, j) for j in range(1, J)] + [(i, J-1) for i in range(I-2, -1, -1)] + [(0, j) for j in range(J-2, 0, -1)]
        for (a, b), (c, d) in zip(edge, edge[1:] + edge[:1]): bm.faces.new((G[0][a][b], G[0][c][d], G[1][c][d], G[1][a][b]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bev:
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > .9]
            bmesh.ops.bevel(bm, geom=sharp, offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.triangulate(bm, faces=bm.faces); tree = BVHTree.FromBMesh(bm)
        put(bone, mat, bm, mirror=m)
    if mat == "Armor": sheets(bone, u0, u1, z0, z1, off, both, skew, tree)
def sheets(bone, u0, u1, z0, z1, off, both, skew, tree):
    """What is baked on one plate of armour: thin sheets with gaps between them, which are its panel
    lines, and rivets along every sheet. tree: the plate itself. Its sides are a little twisted, so
    the sheets are laid on what is really there."""
    faces = [(a, b) for a, b in zip(us_of(u0, u1), us_of(u0, u1)[1:])]; many = max(1, round((z1 - z0)/1.7))
    for ua, ub in faces:
        wide = (on((z0+z1)/2, ub - 1e-4, 0) - on((z0+z1)/2, ua + 1e-4, 0)).length
        if wide < .3: continue
        for k in range(many):
            za, zb = z0 + (z1-z0)*k/many, z0 + (z1-z0)*(k+1)/many; g = .055; du = g/wide*(ub-ua)
            # the outer ends lean with the plate, the lines between do not
            la, lb = (skew if k == 0 else 0), (skew if k == many-1 else 0)
            def spot(s, t, o, e=0):
                """s, t: 0 to 1 along and across the sheet. e: how far in from its edge."""
                u = ua + du + (ub-ua-2*du)*(e/wide + t*(1 - 2*e/wide)); f = (u-u0)/(u1-u0); a, b = za + la*f + g + e, zb + lb*f - g - e; z = a + (b-a)*s; u = min(max(u, ua + 1e-3), ub - 1e-3); p = on(z, u, off); d = (on(z, u, off + 1) - p).normalized(); hit, n, _, _ = tree.ray_cast(p + d*.3, -d, .6); return (hit or p) + d*o
            if zb - za < .5: continue
            n = max(2, int((zb-za)/.4))
            for m in sides(both):
                bm = bmesh.new(); T = [[bm.verts.new(spot(i/n, t, .028)) for t in (0, 1)] for i in range(n+1)]; D = [[bm.verts.new(spot(i/n, t, -.03)) for t in (0, 1)] for i in range(n+1)]
                for i in range(n):
                    bm.faces.new((T[i][0], T[i+1][0], T[i+1][1], T[i][1])); bm.faces.new((T[i][0], T[i+1][0], D[i+1][0], D[i][0])); bm.faces.new((T[i][1], T[i+1][1], D[i+1][1], D[i][1]))
                bm.faces.new((T[0][0], T[0][1], D[0][1], D[0][0])); bm.faces.new((T[n][0], T[n][1], D[n][1], D[n][0])); put(bone, "Armor", bm, mirror=m, high=True)
            c = max(1, round((zb-za)/.34)); w = max(1, round(wide/.34)); e = .1
            spots = [spot(i/c, t, .028, e) for i in range(c+1) for t in (0, 1)] + [spot(s, j/w, .028, e) for j in range(1, w) for s in (0, 1)]
            out = (spot(.5, .5, 1) - spot(.5, .5, 0)); bolts(bone, spots, out, .032, both, tall=.024)
def us_of(u0, u1): return sorted({u0, u1, *[k for k in range(1, 4) if u0 + .02 < k < u1 - .02]})

H = "Hull"
# the core under it
bm = bmesh.new(); last = None
for s in SHAPE:
    P = [on(s[0], u, -.05) for u in (0, 1, 2, 3, 4)]; P = P + [Vector((-p.x, p.y, p.z)) for p in P[3:0:-1]]; now = [bm.verts.new(p) for p in P]
    if last:
        for i in range(8): bm.faces.new((last[i], last[(i+1) % 8], now[(i+1) % 8], now[i]))
    else: bm.faces.new(now)
    last = now
bm.faces.new(last[::-1]); put(H, "Frame", bm)

# HEAD: no window anywhere. A brow and a jaw, and the slit deep between them.
skin("Armor", 2.2, 4, -11.35, -7.0, .20, .34, skew=.35); skin("Armor", .0, 1.76, -11.2, -8.75, .17, .28); skin("Armor", 1.0, 1.76, -8.6, -6.3, .17, .28, skew=.3)
skin("Glow", 1.93, 2.09, -11.32, -7.3, -.01, .04, bev=0)
box(H, "Glow", (.8, .075, .05), (0, -.86, -11.30), bev=0)
box(H, "Armor", (.44, .2, 1.5), (0, .74, -8.5), (20, 0, 0), bev=.05, top=(.7, .85))
for i in range(3): box(H, "Frame", (.42, .05, .09), (.55, .95 + .19*i, -8.0 + .5*i), (22, 0, 0), bev=0, both=True)
rod(H, "Steel", (.52, -1.35, -10.4), (.56, -1.35, -12.9), .045, .02, seg=6); rod(H, "Frame", (.5, -1.35, -10.0), (.525, -1.35, -11.2), .1, .07, seg=8)          # a probe
bolts(H, [on(-6.9, 1.2, .16), on(-8.1, 1.2, .16)], (1, -.4, 0), both=True)

# BODY
skin("Armor", 2.12, 3.0, -6.55, -3.35, .15, .2, skew=.3); skin("Armor", 3.08, 4, -6.35, -3.3, .16, .2)
skin("Armor", 1.06, 1.94, -6.05, -2.0, .15, .2, skew=.35)
skin("Armor", 2.1, 2.94, -3.0, .15, .17, .2); skin("Armor", 1.06, 1.94, -1.55, 1.7, .15, .2, skew=.35); skin("Armor", 2.1, 2.9, .3, 3.0, .14, .18, skew=-.3)
skin("Armor", .08, .94, -2.6, 1.3, .13, .16); skin("Armor", 1.06, 1.94, 2.15, 4.7, .13, .16, skew=.2); skin("Armor", .08, .94, 1.6, 4.5, .13, .16)
skin("Armor", 3.1, 4, 2.9, 5.0, .14, .18)
# the edge down each side is a rail of its own
for z0, z1 in ((-6.2, -2.4), (-2.2, 1.2), (1.4, 4.7)): skin("Frame", 1.93, 2.1, z0, z1, .2, .16, bev=0)
# plates bolted over plates, a hatch, vents
box(H, "Armor", (.12, .95, 1.5), (1.83, 1.02, -4.65), (0, 4.6, 21), bev=.04, both=True); box(H, "Armor", (.1, .62, 1.0), (1.80, -1.03, .1), (0, 0, -19), bev=.03, both=True)
for i in range(5): box(H, "Frame", (.1, .5, .07), (1.94, -.98, -4.9 + .24*i), (0, 3, -19), bev=0, both=True)
bolts(H, [(1.98, .72, -5.2), (1.78, 1.36, -5.25), (2.02, .72, -4.1), (1.8, 1.38, -4.1)], (1, .4, 0), both=True)

# WAIST: here the plates stop, and the cables and rams are out in the open.
for i in range(6): rod(H, "Rubber", (0, .42 + .06*i, 4.85 + .34*i), (0, .47 + .06*i, 5.1 + .34*i), 1.24 - .11*i, 1.30 - .11*i, seg=16)
piston(H, (1.12, 1.25, 4.4), (.62, 1.28, 7.5), .13, both=True); piston(H, (1.0, -.55, 4.3), (.5, .18, 7.4), .13, both=True)
hose(H, [(.45, 2.02, 3.6), (.6, 2.3, 5.2), (.4, 1.75, 6.8), (.32, 1.62, 8.4)], .085, both=True); hose(H, [(1.36, .5, 4.2), (1.5, .62, 5.4), (1.02, .8, 6.6), (.72, .84, 7.8)], .075, both=True)

# TAIL
skin("Armor", 1.08, 1.92, 7.3, 11.6, .11, .15); skin("Armor", 2.08, 4, 7.2, 10.6, .12, .16, skew=.3); skin("Armor", 1.08, 1.92, 11.85, 15.4, .1, .14); skin("Armor", 2.08, 4, 10.95, 14.4, .11, .15)
skin("Armor", 0, .92, 7.6, 14.8, .1, .14)
for z in (8.6, 13.0): box(H, "Frame", (.16, .2, .5), (0, ring(z)[4].y + .22, z), bev=.03)
hose(H, [(.12, 1.66, 7.4), (.12, 1.78, 9.8), (.12, 1.74, 12.4), (.1, 1.9, 15)], .06)
plate(H, "Armor", [(14.6, 1.2), (16.0, 1.3), (17.9, 4.9), (18.6, 5.1), (18.5, 4.1), (17.95, .9), (16.6, .55)], .34, bev=.09); plate(H, "Frame", [(15.6, 1.1), (16.3, 1.1), (17.75, 3.9), (17.3, 4.2)], .46, bev=.04)
plate(H, "Armor", [(15.4, .5), (17.3, .75), (18.0, -.9), (17.4, -1.0)], .26, bev=.07); rod(H, "Steel", (0, -.6, 17.3), (0, -1.35, 18.1), .06, seg=6)
box(H, "Armor", (2.7, .14, 1.15), (1.6, 1.02, 14.0), (0, 0, 5), bev=.05, low=(1, 1), top=(.98, .8), both=True); box(H, "Armor", (.12, 1.3, 1.25), (2.95, 1.34, 14.15), (0, 0, 9), bev=.04, top=(1, .62), push=.25, both=True)
piston(H, (.35, .5, 12.6), (1.5, .94, 13.9), .07, both=True)
rod(H, "Frame", (0, 3.5, 17.1), (.82, 3.5, 17.1), .34, .26, seg=12); box(H, "Frame", (.5, .74, 1.0), (.1, 3.45, 17.1), bev=.08); hose(H, [(.22, 1.5, 15.6), (.3, 2.3, 16.3), (.34, 3.0, 16.8)], .07)

# WINGS, short and hanging, with what it carries
box(H, "Frame", (1.0, .55, 2.4), (2.2, .12, -.4), (0, 0, -6), bev=.08, both=True)
for m in sides(True):
    bm = bmesh.new(); T = [(2.0, .30, .23, -1.75, 1.25), (5.7, -.12, .13, -.75, 1.05)]; V = []
    for x, y, h, z0, z1 in T: V.append([bm.verts.new((x, y + dy, z)) for z, dy in ((z0, 0), (z0 + .5, h), (z1 - .4, h*.7), (z1, 0), (z1 - .4, -h*.7), (z0 + .5, -h))])
    for i in range(6): bm.faces.new((V[0][i], V[0][(i+1) % 6], V[1][(i+1) % 6], V[1][i]))
    bm.faces.new(V[0][::-1]); bm.faces.new(V[1]); put(H, "Armor", bm, mirror=m)
box(H, "Frame", (.2, .42, 2.0), (5.75, -.13, .18), bev=.06, low=(1, .8), both=True); box(H, "Armor", (1.1, .1, 1.1), (3.0, .47, -.2), (0, 0, -6.5), bev=.03, both=True)
piston(H, (1.75, -1.25, .1), (3.7, -.12, .1), .11, both=True)
box(H, "Frame", (.22, .5, 1.5), (4.85, -.38, .15), bev=.04, both=True); box(H, "Frame", (.22, .55, 1.3), (3.35, -.3, .15), bev=.04, both=True)
# outer: a pod of rockets
rod(H, "Armor", (4.85, -1.08, -1.35), (4.85, -1.08, 1.7), .55, seg=12, both=True, bev=.05); rod(H, "Frame", (4.85, -1.08, 1.7), (4.85, -1.08, 2.15), .5, .3, seg=12, both=True); rod(H, "Frame", (4.85, -1.08, -1.42), (4.85, -1.08, -1.32), .48, seg=12, both=True)
for i in range(6): a = i/6*math.tau; p = (4.85 + math.cos(a)*.3, -1.08 + math.sin(a)*.3); tube(H, "Steel", (*p, -1.36), (*p, -1.52), .125, .085, seg=8, both=True)
tube(H, "Steel", (4.85, -1.08, -1.36), (4.85, -1.08, -1.52), .125, .085, seg=8, both=True)
for z in (-.75, .95): rod(H, "Frame", (4.85, -1.08, z), (4.85, -1.08, z + .14), .59, seg=12, both=True)
# inner: four missiles on a rail
box(H, "Frame", (.5, .3, 1.7), (3.35, -.72, .15), bev=.04, both=True)
for x, y in ((-.27, -.98), (.27, -.98), (-.27, -1.46), (.27, -1.46)):
    rod(H, "Armor", (3.35 + x, y, -1.15), (3.35 + x, y, 1.25), .17, seg=8, both=True); rod(H, "Frame", (3.35 + x, y, -1.15), (3.35 + x, y, -1.5), .16, .06, seg=8, both=True)
    box(H, "Frame", (.44, .03, .3), (3.35 + x, y, 1.0), (0, 0, 45), bev=0, both=True); box(H, "Frame", (.03, .44, .3), (3.35 + x, y, 1.0), (0, 0, 45), bev=0, both=True)
box(H, "Frame", (.12, .8, .9), (3.35, -1.18, .15), bev=.02, both=True)

# LEGS: a wheel on a ram, drawn up against the body. It has no pilot, but it has to stand somewhere.
box(H, "Frame", (.5, .55, 1.0), (1.35, -1.75, -1.6), bev=.06, both=True); rod(H, "Frame", (1.45, -1.85, -1.8), (2.05, -2.5, -.35), .17, .14, seg=10, both=True); piston(H, (1.55, -1.5, .3), (2.0, -2.4, -.5), .1, both=True)
rod(H, "Rubber", (1.98, -2.6, -.25), (2.38, -2.6, -.25), .56, seg=18, both=True, bev=.08); rod(H, "Steel", (1.95, -2.6, -.25), (2.43, -2.6, -.25), .24, seg=10, both=True)
rod(H, "Frame", (0, .1, 13.4), (0, -.55, 14.1), .1, seg=8); rod(H, "Rubber", (-.13, -.72, 14.2), (.13, -.72, 14.2), .32, seg=14, bev=.05)

# THE TOP, where the engines meet the mast
box(H, "Armor", (1.7, .7, 4.6), (0, 2.42, -.6), bev=.12, top=(.68, .74), push=.15); box(H, "Frame", (1.05, .7, 2.0), (0, 2.95, -.45), bev=.08, top=(.75, .7)); rod(H, "Frame", (0, 3.0, -.4), (0, 4.1, -.4), .36, .3, seg=14); rod(H, "Steel", (0, 3.75, -.4), (0, 4.35, -.4), .2, seg=12)
tube(H, "Steel", (0, 3.55, -.4), (0, 3.68, -.4), .72, .3, seg=18)
for i in range(3): a = i/3*math.tau + .5; c, s = math.cos(a), math.sin(a); rod(H, "Steel", (c*.62, 2.95, -.4 + s*.62), (c*.62, 3.6, -.4 + s*.62), .055, seg=6)
box(H, "Armor", (.8, .5, 1.2), (0, 2.35, -3.5), (13, 0, 0), bev=.08, top=(.6, .6), push=.3); rod(H, "Steel", (-.45, 2.2, 3.4), (-.45, 3.6, 3.9), .035, .015, seg=6); rod(H, "Steel", (.5, 1.7, 9.2), (.5, 2.6, 9.6), .03, .012, seg=6)

# ENGINES: a pair of them, each breathing in at the front and out in a hot slot at the side.
E = "Engine"
box(E, "Frame", (1.25, 1.25, 4.9), (1.35, .12, -.4), bev=.08, both=True)
box(E, "Armor", (1.42, .22, 2.6), (1.38, .78, -1.15), bev=.06, top=(.82, .92), both=True); box(E, "Armor", (.2, .95, 2.5), (2.02, .14, -1.2), (0, 0, -6), bev=.05, top=(1, .94), both=True); box(E, "Armor", (1.38, .2, 1.5), (1.38, .72, 1.3), (-9, 0, 0), bev=.05, top=(.82, .85), both=True)
tube(E, "Armor", (1.38, .12, -2.7), (1.38, .12, -3.25), .66, .5, seg=14, both=True); rod(E, "Steel", (1.38, .12, -2.8), (1.38, .12, -3.2), .24, .05, seg=10, both=True)
for i in range(7): a = i/7*math.tau; box(E, "Frame", (.07, .5, .05), (1.38 + math.sin(a)*.3, .12 + math.cos(a)*.3, -2.95), (0, 0, -math.degrees(a)), bev=0, both=True)
box(E, "Frame", (.5, .8, 1.9), (2.12, .1, 1.05), (0, 10, 0), bev=.05, both=True); box(E, "Glow", (.06, .5, 1.5), (2.36, .1, 1.09), (0, 10, 0), bev=0, both=True)
for i in range(5): box(E, "Frame", (.3, .74, .09), (2.44, .1, .42 + .34*i), (0, -38, 0), bev=0, both=True)
box(E, "Armor", (.42, .14, 2.05), (2.2, .56, 1.05), (0, 10, -12), bev=.04, both=True); rod(E, "Frame", (1.3, .08, 1.95), (1.24, .0, 2.75), .5, .36, seg=12, both=True)
hose(E, [(.75, .75, -2.0), (.6, 1.15, -1.2), (.62, 1.1, .2), (.8, .6, 1.8)], .07, both=True); bolts(E, [(2.14, .45, -2.1), (2.14, .45, -.4), (2.1, -.2, -2.1), (2.1, -.2, -.4)], (1, 0, 0), both=True)

# ROTOR: five blades, each held by a cuff and two rams
R = "Rotor"
rod(R, "Frame", (0, -.35, 0), (0, .25, 0), .62, .5, seg=15, bev=.05); rod(R, "Steel", (0, .2, 0), (0, .42, 0), .3, seg=12); rod(R, "Armor", (0, .38, 0), (0, .66, 0), .5, .3, seg=12, bev=.04)
SPAN = 12.6
for i in range(5):
    turn = Matrix.Rotation(i/5*math.tau, 3, "Y"); w = lambda p: turn @ Vector(p)
    rod(R, "Steel", w((.4, 0, 0)), w((1.3, 0, 0)), .16, seg=8); rod(R, "Rubber", w((.75, 0, 0)), w((1.0, 0, 0)), .24, seg=10); rod(R, "Steel", w((.55, -.3, .42)), w((1.5, -.04, .3)), .05, seg=6)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts: v.co = Vector((1.75 + v.co.x*1.1, v.co.y*(.3 if v.co.x < 0 else .2), v.co.z*(.44 if v.co.x < 0 else .8)))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.04, segments=1, affect="EDGES")
    for v in bm.verts: v.co = turn @ v.co
    put(R, "Frame", bm)
    # it hangs a little when it stands, and its tip is swept back
    bm = bmesh.new(); V = []
    for x, z0, z1, y, h in ((2.1, -.30, .52, 0, .07), (2.9, -.42, .62, -.01, .075), (7.5, -.42, .62, -.12, .06), (11.3, -.42, .62, -.32, .045), (SPAN, .28, .82, -.42, .025)):
        V.append([bm.verts.new((x, y + dy, z)) for z, dy in ((z0, 0), (z0 + (z1-z0)*.3, h), (z1, 0), (z0 + (z1-z0)*.3, -h))])
    for a, b in zip(V, V[1:]):
        for k in range(4): bm.faces.new((a[k], a[(k+1) % 4], b[(k+1) % 4], b[k]))
    bm.faces.new(V[0]); bm.faces.new(V[-1][::-1])
    for v in bm.verts: v.co = turn @ v.co
    put(R, "Rubber", bm)

# TAIL ROTOR: open to the side, four blades in an X. Its axle is x.
Q = "TailRotor"
rod(Q, "Steel", (-.2, 0, 0), (.3, 0, 0), .13, seg=10); rod(Q, "Frame", (-.02, 0, 0), (.2, 0, 0), .4, .3, seg=12, bev=.04); rod(Q, "Armor", (.18, 0, 0), (.34, 0, 0), .24, .12, seg=10)
for i in range(4):
    turn = Matrix.Rotation(math.radians((38, 142, 218, 322)[i]), 3, "X"); w = lambda p: turn @ Vector(p)
    rod(Q, "Steel", w((.09, .25, 0)), w((.09, .75, 0)), .09, seg=8)
    bm = bmesh.new(); V = []
    for y, z0, z1 in ((.62, -.16, .22), (.95, -.26, .32), (2.45, -.26, .32), (2.62, -.05, .3)): V.append([bm.verts.new((.09 + dx, y, z)) for z, dx in ((z0, 0), (z0 + .16, .05), (z1, 0), (z0 + .16, -.05))])
    for a, b in zip(V, V[1:]):
        for k in range(4): bm.faces.new((a[k], a[(k+1) % 4], b[(k+1) % 4], b[k]))
    bm.faces.new(V[0]); bm.faces.new(V[-1][::-1])
    for v in bm.verts: v.co = turn @ v.co
    put(Q, "Rubber", bm)

# SEARCHLIGHT: hangs under the breast in a fork. It turns about the joint and looks along -Z.
rod(H, "Frame", (0, -1.95, -4.2), (0, -2.28, -4.2), .62, .5, seg=16, bev=.04); box(H, "Frame", (1.3, .16, .5), (0, -2.3, -4.2), bev=.04)
for x in (-.62, .62): box(H, "Frame", (.13, .62, .42), (x, -2.55, -4.2), bev=.03, low=(1, .7))
hose(H, [(.35, -1.95, -3.7), (.5, -2.45, -3.45), (.4, -2.6, -3.7)], .06)
P = "Lamp"
rod(P, "Frame", (-.6, 0, 0), (.6, 0, 0), .13, seg=10); rod(P, "Armor", (0, 0, -.42), (0, 0, .38), .5, seg=16, bev=.04); rod(P, "Frame", (0, 0, .36), (0, 0, .62), .4, .24, seg=14)
tube(P, "Frame", (0, 0, -.38), (0, 0, -.78), .56, .47, seg=18); rod(P, "Glow", (0, 0, -.42), (0, 0, -.52), .47, seg=18)
for i in range(3): rod(P, "Frame", (0, 0, .1 + .12*i), (0, 0, .15 + .12*i), .55, seg=16)
box(P, "Armor", (.98, .1, .62), (0, .54, -.62), (-6, 0, 0), bev=.03, top=(.8, .9))

# CANNON: under the chin, on a ring. It fires from (0, -.42, -4.1).
rod(H, "Frame", (0, -1.55, -7.5), (0, -1.98, -7.5), .74, .62, seg=16, bev=.05)
C = "Cannon"
rod(C, "Steel", (0, -.02, 0), (0, -.12, 0), .56, seg=16); box(C, "Frame", (.72, .62, 1.5), (0, -.42, .1), bev=.06); box(C, "Armor", (.16, .56, 1.25), (.42, -.4, .05), bev=.04, low=(1, .8), both=True); box(C, "Armor", (.66, .12, .8), (0, -.13, -.45), (6, 0, 0), bev=.03)
rod(C, "Frame", (0, -.42, -.6), (0, -.42, -1.7), .2, .16, seg=12); rod(C, "Steel", (0, -.42, -1.6), (0, -.42, -3.6), .1, .085, seg=12); tube(C, "Frame", (0, -.42, -3.45), (0, -.42, -4.1), .165, .08, seg=12)
for z in (-1.0, -1.3): rod(C, "Steel", (0, -.42, z), (0, -.42, z - .1), .24, seg=12)
for x in (-.17, .17): rod(C, "Steel", (x, -.62, -.6), (x, -.62, -1.55), .05, seg=6)
hose(C, [(.3, -.55, .6), (.75, -.5, .95), (.8, .05, 1.1), (.55, .35, 1.0)], .13, mat="Steel", seg=8)

# MATERIALS AND OBJECTS
def material(name, col, rough, metal, wear=0, glow=0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*col, 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if glow: compat.plug(b, "Emission").default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow
    if wear:
        n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 1.7; n.inputs["Detail"].default_value = 9; r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position = .42; r.color_ramp.elements[1].position = .66; r.color_ramp.elements[0].color = (*[c*.6 for c in col], 1); r.color_ramp.elements[1].color = (*[min(1, c*1.3) for c in col], 1)
        nt.links.new(n.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Base Color"])
    return m
MATS = dict(Armor=material("Armor", (.115, .125, .105), .52, .35, 1), Frame=material("Frame", (.028, .030, .033), .42, .75, 1), Steel=material("Steel", (.42, .43, .44), .24, 1), Rubber=material("Rubber", (.012, .012, .013), .6, 0), Glow=material("Glow", (1, .012, .004), .4, 0, 0, 3.2))
HEAT = material("Heat", (1, .10, .015), .5, 0, 0, 1.6); LENS = material("Lens", (.55, .60, .66), .12, .3)
BEAM = material("Beam", (.80, .90, 1), .4, 0, 0, 40)
JOINT = {}
for n, p, at in FRAME: JOINT[n] = (JOINT[p] if p else Vector((0, 0, 0))) + Vector(at)
objs = []; info = {}
for (bone, mat), bm in sorted(GEO.items()):
    me = bpy.data.meshes.new(f"{bone}_{mat}"); bm.to_mesh(me); me.materials.append(MATS[mat]); me.polygons.foreach_set("use_smooth", [True]*len(me.polygons)); compat.auto_smooth(me, math.radians(32)); o = bpy.data.objects.new(me.name, me); bpy.context.scene.collection.objects.link(o); objs.append((bone, o))
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]; hi = [max(v.co[i] for v in me.vertices) for i in range(3)]; me.calc_loop_triangles()
    info[me.name] = dict(bone=bone, material=mat, triangles=len(me.loop_triangles), size=[round(hi[0]-lo[0], 3), round(hi[2]-lo[2], 3), round(hi[1]-lo[1], 3)], center=[round((hi[0]+lo[0])/2, 3), round((hi[2]+lo[2])/2, 3), round(-(hi[1]+lo[1])/2, 3)])
    if mat == "Glow": info[me.name]["plain"] = True        # not on the atlas: the game lights it
for n, i in info.items(): print("  ", n, i["triangles"], i["size"])
print("TRIANGLES", sum(i["triangles"] for i in info.values()), "MESHES", len(info), "MOST", max(i["triangles"] for i in info.values()))
highs = {}
for (bone, mat), bm in HIGH.items():
    me = bpy.data.meshes.new(f"{bone}_{mat}_high"); bm.to_mesh(me); me.materials.append(MATS[mat]); o = bpy.data.objects.new(me.name, me); bpy.context.scene.collection.objects.link(o); highs[f"{bone}_{mat}"] = [o]
os.makedirs(os.path.join(OUT, "renders"), exist_ok=True)
json.dump(dict(convention="Studs, Roblox axes. A mesh goes at boneCFrame * CFrame.new(center). Studio's importer turns a GLB half round about Y.", atlas="Helicopter", frame=[dict(name=n, parent=p, at=a) for n, p, a in FRAME], parts=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)

# THE SURFACE: one atlas for all that does not glow
def word(text, at, tall, side=1, up=(0, 1, 0), col=(.50, .50, .46)):
    """A stencil on the right (side 1) or left flank, read from outside. at: in Roblox axes."""
    y = B(up).normalized(); z = B((side, 0, 0)); x = y.cross(z).normalized(); z = x.cross(y); p = B(at)
    return text, Matrix(((x.x, y.x, z.x, p.x), (x.y, y.y, z.y, p.y), (x.z, y.z, z.z, p.z), (0, 0, 0, 1))), tall, col
decals = []
for side in (1, -1):
    decals += [word("EON 07", (side*1.75, 1.10, -1.4), .62, side, (-side*.36, 1, 0)), word("NO STEP", (side*1.6, 1.25, 1.65), .17, side, (-side*.36, 1, 0)),
               word("DANGER", (side*.5, 1.12, 12.3), .28, side, (0, 1, 0), (.45, .045, .03)), word("U-07", (side*.55, 1.2, 9.0), .42, side)]
# Each piece stands where it hangs while it is baked, so that dirt gathers where they really meet.
for o in [o for _, o in objs] + [h for hs in highs.values() for h in hs]: o.location = B(JOINT[o.name.split("_")[0]])
bpy.context.view_layer.update()
bake.atlas([o for _, o in objs], dict(Armor=bake.paint((.105, .115, .095), wear=.42, dirt=.55, rough=.58, rust=.2, edge=.035), Frame=bake.paint((.032, .034, .037), wear=.30, dirt=.4, rough=.5, rust=.15, edge=.03), Steel=bake.steel(dirt=.55), Rubber=bake.rubber(dirt=.25)), OUT, "Helicopter", 2048,
    highs=highs, reach=.12, decals=decals)
for _, o in objs: o.location = (0, 0, 0)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="DESELECT")
for _, o in objs: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "helicopter.glb"), export_format="GLB", use_selection=True, export_yup=True)
if "norender" in ARGS: sys.exit()

# PICTURES
for bone, o in objs:
    if o.name in ("Lamp_Glow", "Engine_Glow"): o.data.materials[0] = LENS if bone == "Lamp" else HEAT
S = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
def pose(base=(0, 0, 0), up=0, turns={}):
    """base: how the whole of it leans, in degrees. up: how high it is."""
    e = lambda t: Euler([math.radians(a) for a in t], "XYZ").to_matrix().to_4x4(); M = {}
    for n, p, at in FRAME: M[n] = (M[p] if p else Matrix.Translation((0, up, 0)) @ e(base)) @ Matrix.Translation(at) @ e(turns.get(n, (0, 0, 0)))
    for bone, o in objs: o.matrix_world = S @ M[bone] @ S.inverted()
    return M
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = SPP; sc.cycles.use_denoising = True
try: compat.filmic(sc, .5)
except Exception as err: print("filmic", err)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.12, .15, .20, 1); bg.inputs[1].default_value = .8
bpy.ops.mesh.primitive_plane_add(size=600); floor = bpy.context.object; floor.data.materials.append(material("Floor", (.10, .10, .105), .75, 0, 1))
lamps = []
def lamp(at, to, e, size, col=(1, 1, 1)):
    l = bpy.data.lights.new("l", "AREA"); l.energy, l.size, l.color = e, size, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); o.location = at; o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler(); lamps.append(o)
lamp((16, 22, 26), (0, 0, 4), 15000, 12, (1, .94, .86)); lamp((-24, 12, 14), (0, 0, 4), 7000, 14, (.7, .82, 1)); lamp((-10, -26, 24), (0, 0, 5), 13000, 10, (.8, .9, 1)); lamp((18, -18, 10), (0, 0, 5), 2600, 8, (1, .62, .5))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
def shot(name, at, to, size=(1500, 900), lens=50):
    if ONLY and name not in ONLY: return
    cam.lens = lens; co.location = at; co.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler(); sc.render.resolution_x, sc.render.resolution_y = size; sc.render.filepath = os.path.join(OUT, "renders", name + ".png"); bpy.ops.render.render(write_still=True)
LOOK = dict(Rotor=(0, 20, 0), Lamp=(-38, 8, 0), Cannon=(-10, -6, 0))
pose(up=3.3, turns=LOOK)
shot("quarter", (24, 33, 11), (0, -2.0, 4.4)); shot("side", (52, 0, 7), (0, -3.6, 5.0), (1600, 760), 50); shot("back", (22, -37, 15), (0, -4, 4.4)); shot("head", (8.5, 24, 4.6), (0, 6.5, 3.3), (1200, 900), 62)
pose((0, 0, 0), 17, LOOK); shot("below", (14, 30, 2.0), (0, -2, 18), (1500, 1000), 48)

# in flight at night, the light on
for l in lamps: l.data.energy *= .16
bg.inputs[0].default_value = (.045, .06, .10, 1); bg.inputs[1].default_value = .55
for bone, o in objs:
    if o.name == "Lamp_Glow": o.data.materials[0] = BEAM
    if bone in ("Rotor", "TailRotor") and o.name.endswith("Rubber"): o.hide_render = True
M = pose((-9, 0, 7), 21, dict(Lamp=(-40, 10, 0), Cannon=(-14, 6, 0)))
def disc(bone, r, axis):
    m = bpy.data.materials.new("blur"); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value = (.02, .02, .022, 1); b.inputs["Alpha"].default_value = .30
    bpy.ops.mesh.primitive_circle_add(vertices=64, radius=r, fill_type="NGON"); o = bpy.context.object; o.data.materials.append(m); o.matrix_world = S @ M[bone] @ S.inverted() @ (Matrix.Rotation(math.pi/2, 4, "Y") if axis == "x" else Matrix())
road = bpy.data.materials.new("road"); road.use_nodes = True; next(n for n in road.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (.045, .046, .05, 1)
bpy.ops.mesh.primitive_plane_add(size=1); o = bpy.context.object; o.scale = (22, 600, 1); o.location = (0, 0, .03); o.data.materials.append(road)
paint = material("Paint", (.55, .55, .52), .7, 0)
for i in range(-20, 20): bpy.ops.mesh.primitive_plane_add(size=1); o = bpy.context.object; o.scale = (.6, 5, 1); o.location = (0, i*11, .05); o.data.materials.append(paint)
disc("Rotor", SPAN, "y"); disc("TailRotor", 2.6, "x")
at = (S @ M["Lamp"] @ S.inverted()); way = at.to_3x3() @ Vector((0, 1, 0)); eye = at.translation
sp = bpy.data.lights.new("spot", "SPOT"); sp.energy, sp.spot_size, sp.spot_blend, sp.color, sp.shadow_soft_size = 160000, math.radians(22), .18, (.84, .92, 1), .3; so = bpy.data.objects.new("spot", sp); sc.collection.objects.link(so); so.location = eye + way*.9; so.rotation_euler = way.to_track_quat("-Z", "Y").to_euler()
long = eye.z / -way.z; end = eye + way*long*1.02
bpy.ops.mesh.primitive_cone_add(vertices=48, radius1=math.tan(math.radians(11))*long, radius2=.4, depth=long, end_fill_type="NOTHING", location=(eye + end)/2); cone = bpy.context.object; cone.rotation_euler = (-way).to_track_quat("Z", "Y").to_euler()
m = bpy.data.materials.new("cone"); m.use_nodes = True; nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); nt.nodes.remove(b); em = nt.nodes.new("ShaderNodeEmission"); em.inputs[0].default_value = (.7, .82, 1, 1); em.inputs[1].default_value = .55; tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mx = nt.nodes.new("ShaderNodeMixShader"); mx.inputs[0].default_value = .07
nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(em.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL").inputs[0]); cone.data.materials.append(m); cone.visible_shadow = False
shot("flight", (44, 56, 15), (1, 9, 12.5), (1600, 1000), 44)
