"""Cars left at the kerb years ago (server/Country.luau, leftCar): a saloon, a pickup and a van of no make. Each is one skin
over cross sections, with its wheel wells cut out, its windows in the skin and dead lamps. Body takes the game's colour."""
from shapes import *
def curve(tab, z):
    """Smooth line through [(z, value)]."""
    if z <= tab[0][0]: return tab[0][1]
    for (a, p), (b, q) in zip(tab, tab[1:]):
        if z <= b:
            t = (z - a) / (b - a); return p + (q - p) * t
    return tab[-1][1]
def skin(prop, zs, half, sill, belt, crown, glass=None):
    """The lower body: half widths and heights by z. Rows from the sill over the flank to the middle of the lid."""
    R = []
    for z in zs:
        w, y0, y1, c = curve(half, z), curve(sill, z), curve(belt, z), curve(crown, z); m = y0 + (y1 - y0) * .56
        R.append([(w * .955, y0, z), (w * .99, y0 + (m - y0) * .35, z), (w, m, z), (w * .985, m + .07, z), (w * .965, y1 - .10, z), (w * .90, y1, z), (w * .62, y1 + c * .75, z), (0, y1 + c, z)])
    return R
def closed(rows):
    """Both halves, the ends and the floor, as one closed body for cutting."""
    bm = bmesh.new(); V_ = []
    for r in rows:
        left = [bm.verts.new(p) for p in r]; right = [bm.verts.new((-p[0], p[1], p[2])) for p in r[:-1]]; V_.append(left + right[::-1])
    n = len(V_[0])
    for a, b in zip(V_, V_[1:]):
        for i in range(n): f = bm.faces.new([a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]]); f.material_index = 1 if i == n - 1 else 0
    bm.faces.new(V_[0][::-1]); bm.faces.new(V_[-1]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); return bm
def wells(bm, zs, r, y, w=1.0, x=3.2):
    """Cuts the wheel wells: the edge of the arch is round, the inside dark."""
    me = bpy.data.meshes.new("b"); bm.to_mesh(me); o = bpy.data.objects.new("b", me); bpy.context.scene.collection.objects.link(o)
    for i in range(2): me.materials.append(bpy.data.materials.new(f"w{i}"))
    cut = bmesh.new()
    for z in zs:
        for s in (-1, 1):
            c = bmesh.ops.create_cone(cut, cap_ends=True, segments=18, radius1=r, radius2=r, depth=w)["verts"]
            for v in c: v.co = V((s * (x - w / 2) + v.co.z, y + v.co.y, z + v.co.x))
    for f in cut.faces: f.material_index = 1
    cm = bpy.data.meshes.new("c"); bmesh.ops.recalc_face_normals(cut, faces=cut.faces); cut.to_mesh(cm); co = bpy.data.objects.new("c", cm); bpy.context.scene.collection.objects.link(co)
    for m in me.materials: cm.materials.append(m)
    q = o.modifiers.new("cut", "BOOLEAN"); q.object = co; q.operation = "DIFFERENCE"; q.solver = "EXACT"
    out = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o); bpy.data.objects.remove(co)
    return out
def lay(me, coat="Coat", dark="Bumper", soft=38):
    """The mesh as shapes: soft across the skin, hard at real edges."""
    me.calc_normals(); at_v = defaultdict(list)
    for p in me.polygons:
        for v in p.vertices: at_v[v].append(p)
    for layer, k in ((coat, 0), (dark, 1)):
        P, N, F = [], [], []
        for p in me.polygons:
            if (p.material_index != 0) != (k == 1): continue
            f = []
            for v in p.vertices:
                n = sum((q.normal * q.area for q in at_v[v] if q.normal.angle(p.normal, 0) < D(soft)), V()); P.append(me.vertices[v].co.copy()); N.append(n.normalized() if n.length else p.normal); f.append(len(P) - 1)
            F.append(f)
        if F: emit(layer, P, N, F); PROPS[ORDER[-1]]["prims"][-1].planes = None
def house(foot, top, x0, x1, pillars, layer="Coat", van=False):
    """The cabin: foot = z of [front, rear] at the belt with heights, top = the same at the roof. pillars: z shares where a post stands.
    The windows lie a little in, the posts and the roof are the coat."""
    (f0, yf), (r0, yr) = foot; (f1, r1), y1 = top
    side = lambda t, u, out=0: V(((x0 + (x1 - x0) * u ** 1.15) + out, (yf + (yr - yf) * t) * (1 - u) + (y1 - .22) * u, (f0 + (r0 - f0) * t) * (1 - u) + (f1 + (r1 - f1) * t) * u))
    for s in both():
        patch("Pane", [[side(t, 0, -.05) for t in (0, 1)], [side(t, 1, -.05) for t in (0, 1)]], (1, .3, 0))
        for a, b in pillars:
            patch(layer, [[side(a, u), side(b, u)] for u in (0, .5, 1)], (1, .3, 0))
            for t, q in ((a, 1), (b, -1)): patch("Bumper", [[side(t, u) for u in (0, 1)], [side(t, u, -.10) for u in (0, 1)]], (0, 0, q))
        patch(layer, [[side(t, 0, .02) for t in (0, 1)], [side(t, .07) for t in (0, 1)]], (1, .3, 0)); patch(layer, [[side(t, .93) for t in (0, 1)], [side(t, 1) for t in (0, 1)]], (1, .3, 0))
    # screens and roof, crowned
    cols = [-1, -.55, 0, .55, 1]; bow = lambda q: 1 - q * q
    A = lambda t, u, q, o=0: V((q * side(t, u).x, side(t, u).y + .04 * bow(q), side(t, u).z + (1 if t == 0 else -1) * (.16 * bow(q) + o)))
    for t, q_ in ((0, 1), (1, -1)):
        if van and t == 1: continue
        patch("Pane", [[A(t, u, q * .94, -.03) for q in cols] for u in (.06, .94)], (0, .5, q_))
        for a, b in ((-1, -.92), (.92, 1)): patch(layer, [[A(t, u, a), A(t, u, b)] for u in (0, 1)], (0, .5, q_))
        for a, b in ((0, .07), (.93, 1)): patch(layer, [[A(t, a, q) for q in cols], [A(t, b, q) for q in cols]], (0, .5, q_))
    rows = []
    for i in range(6):
        t = i / 5; w = side(t, 1).x; z = side(t, 1).z; e = .16 * (1 if i == 0 else -1 if i == 5 else 0)
        L = [(1, y1 - .22, 1), (.985, y1 - .10, .8), (.90, y1, .4), (.5, y1 + .06, .1), (0, y1 + .08, 0)]
        rows.append([(w * a, y - (.05 if i in (0, 5) else 0), z + e * (1 - a * a)) for a, y, _ in L] + [(-w * a, y - (.05 if i in (0, 5) else 0), z + e * (1 - a * a)) for a, y, _ in L[-2::-1]])
    loft(layer, rows[::-1])
def wheels(zs, flat, half=2.86, r=1.08, cap=True):
    """Four wheels. The ones on axle `flat` have no air left and stand on the rim."""
    for k, z in enumerate(zs):
        drop = .16 if k == flat else .04
        for s in both():
            T = [(a, r * math.cos(a), r * math.sin(a)) for a in (2 * PI * i / 18 for i in range(18))]; low = -r + drop
            ringp = lambda x, k_, o=0: [(x + (o if y < low + .25 else 0), r - drop + max(y * k_, low), z + q * k_ * (1.05 if y < low + .3 else 1)) for _, q, y in T]
            R = [ringp(half - .62, 1), ringp(half - .08, 1, .03), ringp(half, .93, .08), ringp(half - .02, .62)]
            R = [[(p[0], max(p[1], foot), p[2]) for p in a] for a, foot in zip(R, (.015, .015, .12, .3))]     # the foot is round towards the outside
            loft("Tyre", [a + a[:1] for a in R[::-1]])
            c = (half - .02, r - drop, z)
            with at(mv(*c), AX): lathe("Chrome", [(r * .62, .0), (r * .59, .03), (r * .53, -.09), (r * .30, -.04), (r * .22, .05), (0, .07)], 14, 0)
            with baked():
                with at(mv(*c), AX):
                    for i in range(8):
                        with at(ry(45 * i)): cyl("Hole", "t", (0, -.075, r * .47), .075, .03, 8, 0)
                    for i in range(5):
                        with at(ry(72 * i)): cyl("Steel", "t", (0, .0, r * .17), .035, .06, 6, 0)
def details(prop, doors, y0, y1, handles, lid=None, boot=None):
    """Shut lines, handles, rust, laid on the skin."""
    sk = Skin(prop, ["Coat"])
    with baked():
        for s in (-1, 1):
            o = (-s, 0, 0)
            for z in doors: ribbon("Hole", sk, [(s * 7, y0, z), (s * 7, y1, z)], o, .045, .012, .3)
            for a, b in zip(doors, doors[1:]): ribbon("Hole", sk, [(s * 7, y0, a), (s * 7, y0, b)], o, .04, .012, .4)
            for z in handles: spot("Bumper", sk, (s * 7, y1 - .42, z), o, [(-.28, -.07), (.28, -.07), (.28, .07), (-.28, .07)], .03)
            ribbon("Bumper", sk, [(s * 7, y0 + (y1 - y0) * .40, -6.0), (s * 7, y0 + (y1 - y0) * .40, 6.0)], o, .13, .03, .4)
        for z, w in (lid or []) + (boot or []):
            ribbon("Hole", sk, [(-w, 7, z), (w, 7, z)], (0, -1, 0), .045, .012, .3)
        for z0, z1, w in ([(lid[0][0], lid[1][0], lid[0][1])] if lid and len(lid) > 1 else []):
            for s in (-1, 1): ribbon("Hole", sk, [(s * w, 7, z0), (s * w * .97, 7, z1)], (0, -1, 0), .045, .012, .3)
def face_(z, y, tall, x0, x1, grille, plate=True, gh=.42):
    for s in both():
        solid("Bumper", [(x, y + b, z + c) for x in (x0 - .06, x1 + .05) for b in (-tall / 2 - .05, tall / 2 + .05) for c in (-.3, .0)], .02)
        solid("Lens", [(x, y + b, z + c - (.14 if x == x1 else 0)) for x in (x0, x1) for b in (-tall / 2, tall / 2) for c in (0, .05)], 0)
    solid("Bumper", [(q * grille, y + b, z + c) for q in (-1, 1) for b in (-gh / 2, gh / 2) for c in (-.3, .045)], .02)
    with baked():
        for i in range(4): pl("Chrome", "f", z + .045, (-grille + .1, y - gh / 2 + .05 + i * gh / 4.2, grille - .1, y - gh / 2 + .09 + i * gh / 4.2), .02, 0)
def back_(z, y, tall, x0, x1):
    for s in both(): solid("Red", [(x, y + b, z - c + (.12 if x == x1 else 0)) for x in (x0, x1) for b in (-tall / 2, tall / 2) for c in (-.2, .05)], .02); 
def bumper(z, way, y, h, half=2.92):
    L = [(-half, -.85), (-half + .02, -.25), (-half * .82, .06), (0, .16), (half * .82, .06), (half - .02, -.25), (half, -.85)]
    rows = [[(x * k, yy, z + way * (d + e)) for x, d in L] for yy, k, e in ((y - h / 2, .97, -.10), (y - h * .3, 1, .02), (y + h * .3, 1, .02), (y + h / 2, .98, -.06), (y + h / 2, .9, -.4))]
    loft("Bumper", rows if way > 0 else [r[::-1] for r in rows])
def mirror(z, y, x):
    for s in both(): solid("Bumper", [(x + a, y + b, z + c) for a, b in ((-.05, 0), (.38, .02), (.42, .30), (0, .34)) for c in (-.14, .10)], .03)
ROT = "Its colour is the game's. Flat tyres, dust, no lamp that shines. The game keeps two unseen blocks to bump into."
INTO = dict(Coat="Body"); K = dict(mesh=INTO, default="Dark", game="src/server/Country.luau leftCar", replaces=["Car*"])

start("ParkedSedan", stage=(-34, 0, 0), note="A saloon of no make, twenty years old. " + ROT, **K)
zs = [-6.3, -6.1, -5.2, -3.95, -2.7, -1, 1, 2.7, 4.05, 5.2, 6.05, 6.3]
lay(wells(closed(skin("", zs, [(-6.3, 2.62), (-6.1, 2.78), (-4, 2.93), (3, 2.95), (5.2, 2.86), (6.05, 2.66), (6.3, 2.45)], [(-6.3, 1.15), (-5, .95), (5, .95), (6.3, 1.1)], [(-6.3, 2.78), (-6.1, 2.92), (-4, 3.02), (3, 2.98), (5.2, 2.72), (6.05, 2.5), (6.3, 2.3)], [(-6.3, .02), (-3, .12), (3, .16), (6.3, .02)])), (4.05, -3.95), 1.30, 1.08, 1.0, 3.2))
house(((3.45, 2.98), (-4.65, 3.0)), ((1.35, -2.55), 4.72), 2.66, 2.06, [(0, .10), (.50, .57), (.80, 1)])
wheels((4.05, -3.95), 0); details("ParkedSedan", [3.0, .05, -2.75], 1.15, 2.86, [.55, -2.25], [(3.4, 2.2), (6.1, 2.0)], [(-4.75, 2.0), (-6.2, 2.1)])
face_(6.35, 2.12, .40, 1.35, 2.45, 1.05); back_(-6.34, 2.35, .42, 1.5, 2.56); bumper(6.34, 1, 1.35, .72, 2.82); bumper(-6.34, -1, 1.40, .72, 2.86); mirror(2.7, 3.05, 2.66)
box("Bumper", (0, 1.2, 0), (4.4, .5, 11.4), 0); box("Lens", (0, 1.95, -6.40), (1.3, .34, .04), 0)

start("ParkedPickup", stage=(-34, 0, 18), note="A working pickup with an empty bed and its tailgate shut. " + ROT, **K)
zs = [-6.3, -6.2, -5.2, -4.0, -2.8, -1.5, 0, 1.2, 2.7, 4.05, 5.2, 6.05, 6.3]
lay(wells(closed(skin("", zs, [(-6.3, 2.86), (-4, 2.94), (3, 2.95), (5.2, 2.88), (6.05, 2.72), (6.3, 2.55)], [(-6.3, 1.25), (-4, 1.15), (5, 1.1), (6.3, 1.25)], [(-6.3, 3.35), (-1.6, 3.35), (3, 3.3), (5.2, 3.12), (6.05, 2.98), (6.3, 2.75)], [(-6.3, -.02), (-1.5, -.02), (0, .1), (3, .18), (6.3, .03)])), (4.05, -4.0), 1.38, 1.12, 1.0, 3.2))
# the bed: a hole in the lid, drawn on top of it as a lined box with raised sides
box("Bumper", (0, 3.36, -3.85), (4.9, .06, 4.5), 0)
for s in both(): box("Coat", (2.62, 3.52, -3.85), (.36, .34, 4.9), .05)
box("Coat", (0, 3.52, -6.18), (5.6, .34, .22), .05); box("Coat", (0, 3.50, -1.5), (5.4, .32, .2), .04)
house(((3.2, 3.3), (-1.35, 3.35)), ((1.55, -1.1), 5.02), 2.68, 2.16, [(0, .13), (.60, .68), (.93, 1)])
wheels((4.05, -4.0), 1, r=1.14); details("ParkedPickup", [2.75, -.2, -1.45], 1.35, 3.14, [.25, -1.05], [(3.2, 2.2), (6.1, 2.1)])
face_(6.35, 2.45, .52, 1.55, 2.52, 1.35, gh=.60); back_(-6.34, 2.55, .75, 2.42, 2.82); bumper(6.34, 1, 1.5, .62, 2.86); bumper(-6.34, -1, 1.45, .45, 2.86); mirror(2.45, 3.45, 2.66)
box("Bumper", (0, 1.35, 0), (4.4, .5, 11.4), 0); word("4x4", "b", -6.30, (0, 2.85), .5, (.35, .34, .30))
with baked(): 
    for i in range(12): pl("Bumper", "t", 3.39, (-2.3 + i * .4, -6.0, -2.18 + i * .4, -1.7), .04, .015)

start("ParkedVan", stage=(-34, 0, 36), note="A tradesman's panel van, the side door still shut. " + ROT, **K)
zs = [-6.32, -6.15, -5.1, -3.9, -2.8, -1, 1, 2.8, 4.05, 5.2, 6.05, 6.3]
lay(wells(closed(skin("", zs, [(-6.32, 2.82), (-6.15, 2.92), (3, 2.95), (5.2, 2.88), (6.05, 2.72), (6.3, 2.5)], [(-6.32, 1.15), (5, 1.0), (6.3, 1.15)], [(-6.32, 3.15), (3.2, 3.15), (5.2, 2.95), (6.05, 2.72), (6.3, 2.5)], [(-6.32, .02), (3, .1), (5, .16), (6.3, .03)])), (4.05, -3.9), 1.34, 1.10, 1.0, 3.2))
house(((3.9, 3.05), (-6.28, 3.12)), ((2.1, -6.15), 6.22), 2.78, 2.42, [(0, .055), (.225, 1)], van=True)
patch("Coat", [[(q, 3.1, -6.28) for q in (-2.78, 2.78)], [(q * .985, 4.6, -6.26) for q in (-2.65, 2.65)], [(q * .97, 6.02, -6.15) for q in (-2.49, 2.49)], [(q * .9, 6.22, -6.12) for q in (-2.42, 2.42)]], (0, 0, -1))
for s in both(): solid("Pane", [(1.35 + a, y, -6.24 - c) for a in (-.95, .95) for y in (3.75, 5.45) for c in (0, .06)], .02)
wheels((4.05, -3.9), 0, r=1.1); details("ParkedVan", [3.35, 1.0, -2.0], 1.2, 3.0, [1.5, .5], [(3.95, 2.2), (6.1, 2.0)])
sk = Skin("ParkedVan", ["Coat"])
with baked():
    for s in (-1, 1):
        for z in (.95, -2.0): ribbon("Hole", sk, [(s * 7, 3.2, z), (s * 7, 5.9, z)], (-s, 0, 0), .045, .012, .3)
        ribbon("Hole", sk, [(s * 7, 4.1, -2.0), (s * 7, 4.1, -6.0)], (-s, 0, 0), .09, .03, .4); ribbon("Coat", sk, [(s * 7, 3.6, -5.8), (s * 7, 3.6, .8), (s * 7, 5.6, .8), (s * 7, 5.6, -5.8)], (-s, 0, 0), .16, .04, .4, True)
    pl("Hole", "b", -6.28, (-.03, 1.4, .03, 6.1), .04, 0)
face_(6.35, 2.12, .55, 1.6, 2.52, 1.2, gh=.5); back_(-6.36, 2.6, 1.0, 2.44, 2.80); bumper(6.34, 1, 1.4, .72, 2.86); bumper(-6.36, -1, 1.35, .5, 2.86); mirror(3.1, 3.35, 2.76)
box("Bumper", (0, 1.25, 0), (4.4, .5, 11.6), 0); word("HOLLIS PLUMBING", "r", 2.8, (-3.4, 5.0), .52, (.20, .24, .30)); word("HOLLIS PLUMBING", "l", -2.8, (-3.4, 5.0), .52, (.20, .24, .30))
for z in (-4.6, -1.6): box("Bumper", (0, 6.40, z), (4.3, .10, .14), 0); [box("Bumper", (q * 1.9, 6.32, z), (.12, .16, .14), 0) for q in (-1, 1)]
