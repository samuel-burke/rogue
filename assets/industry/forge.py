"""What build_industry.py works with: shapes for things that are broken or heavy, and the way from
shapes to one light mesh with a baked surface.

Everything here is written in the game's own axes: X, Y up, Z, from the place the game gives the prop,
its front towards -Z. (assets/kit/shapes.py turns a prop half round; prop() undoes that.)

    with prop("BridgeTornA", weight=1.3):            one MeshPart, Prop_Body, and Prop_Glow if it has any
        box("Conc", ...)                             a layer is a key of LOOK in build_industry.py
        with again([M, M, ...]): ...                 baked once, stands there as often as there are matrices
        with fine(): ...                             only baked on: bolts, weld seams. No triangles
"""
import os, sys, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
import shapes, bake

INFO, AGAIN = {}, {}

@contextmanager
def prop(name, **info):
    """weight: how much room in the picture it gets. note, place: for parts.json."""
    start(name); INFO[name] = info; AGAIN[name] = {}
    with at(ry(180)): yield
@contextmanager
def again(spots):
    name = f"r{len(AGAIN[ORDER[-1]])}"; AGAIN[ORDER[-1]][name] = [m.copy() for m in spots]
    with group(name + ":"): yield
@contextmanager
def fine():
    with group("fine:"): yield

def flat(layer, tris):
    """Loose triangles or quads, each with its own flat normal, outside anticlockwise."""
    P, N, F = [], [], []
    for t in tris:
        t = [V(p) for p in t]; n = V()
        for i in range(len(t)): n += t[i].cross(t[(i + 1) % len(t)])
        if n.length < 1e-7: continue
        n.normalize(); k = len(P); P += t; N += [n] * len(t); F.append(list(range(k, k + len(t))))
    if F: emit(layer, P, N, F)

def beam(layer, prof, path, up=(0, 1, 0), caps=True, roll=None):
    """A rolled section [(across, up)], anticlockwise seen from the end it runs to, drawn along the points."""
    path = [V(p) for p in path]; up = V(up); rows = []
    for i, p in enumerate(path):
        d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        s = up.cross(d).normalized(); u = d.cross(s)
        if roll:                                         # it has been twisted
            a = D(roll[i]); s, u = s * math.cos(a) + u * math.sin(a), u * math.cos(a) - s * math.sin(a)
        rows.append([p + s * a + u * b for a, b in prof])
    if area([V(q) for q in prof]) < 0: rows = [r[::-1] for r in rows]
    n = len(prof); T = []
    for a, b in zip(rows, rows[1:]):
        for j in range(n): k = (j + 1) % n; T.append((a[j], a[k], b[k], b[j]))
    # Which way is out is settled by the first quad: away from the middle of the section.
    if caps: T.append(rows[0][::-1]); T.append(rows[-1])
    P, N, F = [], [], []
    for t in T:
        m = V()
        for i in range(len(t)): m += t[i].cross(t[(i + 1) % len(t)])
        if m.length < 1e-8: continue
        k = len(P); P += t; N += [m.normalized()] * len(t); F.append(list(range(k, k + len(t))))
    emit(layer, P, N, F)

def I(w, h, f=.14, t=.12):
    """An I section, hung from its top flange (y 0 to -h)."""
    a, b = w / 2, t / 2
    return [(-a, -h), (a, -h), (a, f - h), (b, f - h), (b, -f), (a, -f), (a, 0), (-a, 0), (-a, -f), (-b, -f), (-b, f - h), (-a, f - h)]
def B(w, h): return rect(-w / 2, -h / 2, w / 2, h / 2)
WRAIL = [(.0, -.48), (.16, -.40), (.16, -.20), (.02, -.08), (.02, .08), (.16, .20), (.16, .40), (.0, .48), (-.05, .48), (.10, .36), (.10, .24), (-.04, .10), (-.04, -.10), (.10, -.24), (.10, -.36), (-.05, -.48)]
WLIGHT = [(.0, -.48), (.16, -.30), (.02, 0), (.16, .30), (.0, .48), (-.06, .48), (.08, .30), (-.05, 0), (.08, -.30), (-.06, -.48)]

def strut(layer, a, b, w=.4, h=None):
    """A plain bar with square ends: the lightest there is."""
    a, b = V(a), V(b); beam(layer, B(w, h or w), [a, b], (0, 1, 0) if abs((b - a).normalized().y) < .98 else (0, 0, 1))

def jag(a, b, amp, k, rnd):
    """The line from a to b, broken: k times halved, each middle put aside."""
    L = [V(a), V(b)]
    for _ in range(k):
        out = [L[0]]
        for p, q in zip(L, L[1:]):
            d = q - p; m = (p + q) / 2 + V((-d.y, d.x)).normalized() * rnd.uniform(-amp, amp) + d * rnd.uniform(-.14, .14); out += [m, q]
        L = out; amp *= .55
    return L

def slab(top, side, P, y0, y1, torn, rnd, rough=.3, rows=3, lean=.35, under=True):
    """A plate lying flat, outline P [(x, z)], from y0 up to y1. torn: indexes of edges (from point i to the
    next) that are broken; `side` is what the break shows. The others are cast faces of `top`."""
    P = [V(p) for p in P]; torn = set(torn)
    if area(P) > 0: n = len(P); P = P[::-1]; torn = {(n - 2 - i) % n for i in torn}   # clockwise in x, z is up in x, y, z
    n = len(P); ring = [[V((p.x, y1, p.y)) for p in P]]; mid = sum(P, V((0, 0))) / n
    isTorn = [(i in torn) or ((i - 1) % n in torn) for i in range(n)]
    for r in range(1, rows + 1):
        t = r / rows; row = []
        for i, p in enumerate(P):
            q = V((p.x, y1 + (y0 - y1) * t, p.y))
            if isTorn[i]:
                a, b = P[i - 1], P[(i + 1) % n]; e = (b - a).normalized(); o = V((e.y, -e.x))
                if o.dot(p - mid) < 0: o = -o
                push = rnd.uniform(-rough, rough) + lean * math.sin(t * PI) * rnd.uniform(.2, 1) - lean * .5 * t
                q += V((o.x * push, rnd.uniform(-.12, .12) * (0 if r == rows else 1), o.y * push))
            row.append(q)
        ring.append(row)
    flat(top, [ring[0]])
    if under: flat(top, [ring[-1][::-1]])
    A, C = [], []
    for i in range(n):
        j = (i + 1) % n
        if i in torn:
            for a, b in zip(ring, ring[1:]):
                q = [a[i], b[i], b[j], a[j]]; A += [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if rnd.random() < .5 else [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
        else: C.append((ring[0][i], ring[-1][i], ring[-1][j], ring[0][j]))
    flat(side, A); flat(top, C)

def iron(layer, a, way, long, rnd, r=.075, n=4):
    """A bar of reinforcement sticking out of a break, bent by what fell."""
    a = V(a); d = V(way).normalized(); L = [a - d * .3, a + d * long * .4]
    d = (d + V((rnd.uniform(-.5, .5), rnd.uniform(-.75, .25), rnd.uniform(-.3, .3)))).normalized(); L.append(L[-1] + d * long * .35)
    d = (d + V((rnd.uniform(-.6, .6), rnd.uniform(-1.1, -.1), rnd.uniform(-.3, .3)))).normalized(); L.append(L[-1] + d * long * .3)
    tube(layer, L, r, n, .2, 1)

def stone(layer, size, rnd, cuts=7, fine_=1, square=.0):
    """A boulder or a lump of concrete about the origin: a ball with sides broken off it."""
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=fine_, radius=1)
    P = [v.co.copy() for v in bm.verts]; F = [[v.index for v in f.verts] for f in bm.faces]; bm.free()
    if square: P = [V([math.copysign(abs(c) ** (1 - square), c) for c in p]) for p in P]
    for _ in range(cuts):
        n = V((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized(); d = rnd.uniform(.5, .82)
        P = [p - n * max(0, p.dot(n) - d) for p in P]
    P = [V((p.x * size[0] / 2, p.y * size[1] / 2, p.z * size[2] / 2)) * rnd.uniform(.97, 1.03) for p in P]
    # Soft over the round parts, hard where a side broke off.
    fn = [(P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]) for f in F]; at_v = defaultdict(list); Q, N, G = [], [], []
    for k, f in enumerate(F):
        for i in f: at_v[i].append(k)
    for k, f in enumerate(F):
        for i in f: Q.append(P[i]); N.append(sum((fn[j] for j in at_v[i] if fn[j].normalized().dot(fn[k].normalized()) > .80), V()).normalized())
        G.append([len(Q) - 3, len(Q) - 2, len(Q) - 1])
    emit(layer, Q, N, G)

# ================================================================ from shapes to meshes
def to_mesh(name, prims, others, floor):
    P, N, F, S, slots = [], [], [], [], []
    for q in prims:
        layer = q.layer.split(":")[-1]
        if layer not in slots: slots.append(layer)
        near = [o for o in others if o is not q and all(o.lo[k] <= q.hi[k] + .01 and o.hi[k] >= q.lo[k] - .01 for k in range(3))]
        ids = {}
        for f in q.f:
            if buried(q, f, near): continue
            if floor is not None and all(q.p[i].y < floor + .002 for i in f): continue
            g = []
            for i in f:
                key = (tuple(round(c, 4) for c in q.p[i]), tuple(round(c, 3) for c in q.n[i]))
                if key not in ids: ids[key] = len(P); P.append(to_bl(q.p[i])); N.append(to_bl(q.n[i]))
                if ids[key] not in g: g.append(ids[key])
            if len(g) > 2: F.append(g); S.append(slots.index(layer))
    me = bpy.data.meshes.new(name); me.from_pydata(P, [], F); me.update()
    for s in slots: me.materials.append(bpy.data.materials.get(s) or bpy.data.materials.new(s))
    me.polygons.foreach_set("material_index", S); me["normals"] = 1
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY"); bm.to_mesh(me); bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); compat.auto_smooth(me); me.normals_split_custom_set_from_vertices(N)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o

def count(o): return sum(len(f.vertices) - 2 for f in o.data.polygons)

def make(names, floor={}):
    """The objects of these props, apart from each other so none shades another. {prop: [(object, spots)]}"""
    out, highs, place = {}, {}, {}
    for i, name in enumerate(names):
        by = defaultdict(list)
        for q in PROPS[name]["prims"]:
            g, layer = q.layer.split(":") if ":" in q.layer else ("", q.layer)
            by["glow" if layer == "Glow" else g].append(q)
        solid_ = [q for g, L in by.items() if g not in ("fine", "glow") for q in L]
        place[name] = V((i % 5 * 90, i // 5 * 90, 0)); out[name] = []
        for g, L in by.items():
            if g == "fine": continue
            o = to_mesh(f"{name}_{'Glow' if g == 'glow' else 'Body'}{g if g not in ('', 'glow') else ''}", L, solid_ if g != "glow" else L, INFO[name].get("floor"))
            o.location = place[name]; out[name].append((o, AGAIN[name].get(g, [M.Identity(4)])))
        if by.get("fine"):
            h = to_mesh(name + "_fine", by["fine"], [], None); h.location = place[name]
            # Each piece of the low one gets what is near it.
            for o, _ in out[name]:
                if "Glow" not in o.name: highs[o.name] = [h]
    bpy.context.view_layer.update()
    return out, highs, place

def finish(made):
    """Puts the repeated pieces together: one object for each mesh of the game, at the origin."""
    done = {}
    turn = M.Rotation(PI, 4, "Y")                        # a matrix of the game, in the axes of shapes.py
    A = M(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))    # shapes.py to Blender
    for name, L in made.items():
        kinds = {k: [(o, s) for o, s in L if f"_{k}" in o.name] for k in ("Body", "Glow")}
        for kind, mine in kinds.items():
            if not mine: continue
            all_ = []
            for o, spots in mine:
                o.location = (0, 0, 0)
                for m in spots:
                    c = o.copy(); c.data = o.data.copy(); bpy.context.scene.collection.objects.link(c)
                    b = A @ turn @ m @ turn.inverted() @ A.inverted()
                    n = [b.to_3x3() @ l.normal for l in (c.data.calc_normals_split() or c.data.loops)] if b != M.Identity(4) else None
                    c.data.transform(b)
                    if n: c.data.normals_split_custom_set([v.normalized() for v in n])
                    all_.append(c)
                bpy.data.objects.remove(o)
            bpy.ops.object.select_all(action="DESELECT")
            for c in all_: c.select_set(True)
            bpy.context.view_layer.objects.active = all_[0]
            if len(all_) > 1: bpy.ops.object.join()
            o = bpy.context.view_layer.objects.active; o.name = o.data.name = f"{name}_{kind}"; done[o.name] = o
    return done

def measure(o):
    G = [(v.co.x, v.co.z, -v.co.y) for v in o.data.vertices]           # the game's axes
    lo = [min(p[k] for p in G) for k in range(3)]; hi = [max(p[k] for p in G) for k in range(3)]
    return [round(b - a, 4) for a, b in zip(lo, hi)], [round((a + b) / 2, 4) for a, b in zip(lo, hi)]

def preview(objs, look, marks, highs):
    """The surfaces without baking them, for a first look."""
    key = lambda m: m.name.split(".")[0]; made = {}
    for o in objs:
        for s in o.material_slots:
            k = key(s.material)
            if k in look and k not in made:
                mat, pick = bake._surface(k, look[k], [], list(marks), len(made), None); g = bake.N(mat); show = next(n for n in g.n if n.type == "EMISSION").inputs[0]
                b = g.add("ShaderNodeBsdfPrincipled")
                for side, to in (("Color", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic")):
                    pick(side)
                    if show.links: g.l.new(show.links[0].from_socket, b.inputs[to])
                    elif to == "Base Color": b.inputs[to].default_value = show.default_value
                    else: b.inputs[to].default_value = show.default_value[0]
                d = next(n for n in g.n if n.type == "BSDF_DIFFUSE").inputs["Normal"].links[0].from_socket
                g.l.new(d, b.inputs["Normal"]); g.l.new(b.outputs[0], next(n for n in g.n if n.type == "OUTPUT_MATERIAL").inputs[0]); made[k] = mat
            if k in made: s.material = made[k]
