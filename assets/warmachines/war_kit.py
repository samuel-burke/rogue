"""Shapes, paint and pictures for EON's hunters (build_hunters.py). Roblox axes, in studs: +X its right, +Y up, front -Z.
Pieces are written from the joint they hang on. A limb hangs down (-Y) from its joint, unless `at` turns it."""
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector, Euler
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat

S = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))        # Roblox to Blender
def turn(x=0, y=0, z=0): return Euler([math.radians(a) for a in (x, y, z)], "XYZ").to_matrix().to_4x4()
def move(x=0, y=0, z=0): return Matrix.Translation((x, y, z))

LEAN = [False]   # for the game: what is flat or tiny goes to `fine` and is only baked on (export_war.py), and what is round has fewer sides
class Hunter:
    def __init__(s, name): s.name, s.bones, s.geo, s.fine, s.isFine = name, {}, {}, {}, 0
    def bone(s, name, parent=None, at=(0, 0, 0), rot=(0, 0, 0)): s.bones[name] = (parent, Vector(at), rot); return Part(s, name)
    def bucket(s, bone, mat): return (s.fine if LEAN[0] and s.isFine else s.geo).setdefault((bone, mat), bmesh.new())
    def small(s, f): s.isFine += 1; f(); s.isFine -= 1

class Part:
    """Where pieces are put: a bone, and a turn for all that follows."""
    def __init__(s, h, bone, T=None): s.h, s.b, s.T = h, bone, T or Matrix()
    def at(s, x=0, y=0, z=0, rot=(0, 0, 0)): return Part(s.h, s.b, s.T @ move(x, y, z) @ turn(*rot))
    def flip(s): return Part(s.h, s.b, s.T @ Matrix.Diagonal((-1, 1, 1, 1)))
    def both(s): return (s, s.flip())
    def put(s, mat, bm):
        bm.transform(s.T); bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new("t"); bm.to_mesh(me); s.h.bucket(s.b, mat).from_mesh(me); bpy.data.meshes.remove(me); bm.free()
    def box(s, mat, size, at=(0, 0, 0), rot=(0, 0, 0), bev=.05, top=(1, 1), low=(1, 1), push=0):
        bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            up = v.co.y > 0; t = top if up else low
            v.co = Vector((v.co.x*size[0]*t[0], v.co.y*size[1], v.co.z*size[2]*t[1] + (push if up else 0)))
        if bev: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES", clamp_overlap=True)
        bm.transform(move(*at) @ turn(*rot)); s.put(mat, bm)
    def loft(s, mat, rings, side=(1, 0, 0), n=12, p=2.6, caps=True):
        """Rings along a line: (x, y, z, a, b), a half wide along `side`, b across it. p: 1 a blade's edge, 2 round, 4 a box."""
        bm = bmesh.new(); pts = [Vector(r[:3]) for r in rings]; side = Vector(side); loops = []
        for i, r in enumerate(rings):
            f = (pts[min(i+1, len(pts)-1)] - pts[max(i-1, 0)]).normalized(); w = (side - f*side.dot(f)).normalized(); u = f.cross(w); ring = []
            for k in range(n):
                t = 2*math.pi*(k + (0 if p <= 1.3 else .5))/n; c, d = math.cos(t), math.sin(t); m = (abs(c)**p + abs(d)**p)**(-1/p)
                ring.append(bm.verts.new(pts[i] + w*c*m*r[3] + u*d*m*r[4]))
            loops.append(ring)
        for a, b in zip(loops, loops[1:]):
            for k in range(n): bm.faces.new((a[k], a[(k+1) % n], b[(k+1) % n], b[k]))
        if caps: bm.faces.new(loops[0]); bm.faces.new(loops[-1])
        s.put(mat, bm)
    def blade(s, mat, rings, side=(1, 0, 0)): s.loft(mat, rings, side, n=4, p=1)
    def rod(s, mat, a, b, r, r2=None, seg=14, bev=0):
        if LEAN[0] and not s.h.isFine: seg = max(6, round(seg*(.62 if max(r, r2 or 0) > .5 else .5))); bev = bev if r > .5 else 0
        a, b = Vector(a), Vector(b); d = b - a; q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4(); bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
        if bev: bmesh.ops.bevel(bm, geom=[e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6], offset=bev, segments=1, affect="EDGES")
        bm.transform(Matrix.Translation((a + b)/2) @ q); s.put(mat, bm)
    def ball(s, mat, at, r, squash=(1, 1, 1)):
        bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=r); bm.transform(move(*at) @ Matrix.Diagonal((*squash, 1))); s.put(mat, bm)
    def ring(s, mat, R, r, at=(0, 0, 0), axis="x", seg=48, n=8, b=None, p=3, part=1.0, first=0.0):
        """A hoop round an axis. r half thick, b half wide."""
        A = dict(x=lambda c, d, o: (o, c, d), y=lambda c, d, o: (c, o, d), z=lambda c, d, o: (c, d, o))[axis]; bm = bmesh.new(); loops = []; b = b or r; closed = part >= 1; m = seg if closed else int(seg*part) + 1
        for i in range(m):
            t = 2*math.pi*(first + i/seg); ring = []
            for k in range(n):
                u = 2*math.pi*(k + .5)/n; c, d = math.cos(u), math.sin(u); q = (abs(c)**p + abs(d)**p)**(-1/p); ring.append(bm.verts.new(Vector(A((R + c*q*r)*math.cos(t), (R + c*q*r)*math.sin(t), d*q*b)) + Vector(at)))
            loops.append(ring)
        for i in range(m if closed else m - 1):
            a, c = loops[i], loops[(i+1) % m]
            for k in range(n): bm.faces.new((a[k], a[(k+1) % n], c[(k+1) % n], c[k]))
        if not closed: bm.faces.new(loops[0]); bm.faces.new(loops[-1])
        s.put(mat, bm)
    def hose(s, pts, r=.06, mat="Rubber", steps=5, n=7):
        if LEAN[0]: steps, n = 3, 5
        P = [Vector(p) for p in pts]; line = []
        for i in range(len(P)-1):
            p0, p1, p2, p3 = P[max(i-1, 0)], P[i], P[i+1], P[min(i+2, len(P)-1)]
            for k in range(steps): t = k/steps; line.append(.5*((2*p1) + (p2-p0)*t + (2*p0-5*p1+4*p2-p3)*t*t + (3*p1-p0-3*p2+p3)*t**3))
        line.append(P[-1]); d = (P[-1] - P[0]).normalized(); side = (.31, .93, .2) if abs(d.y) < .8 else (.93, .2, .31)
        s.loft(mat, [(*q, r, r) for q in line], side, n=n, p=2)
        for q, q2 in ((line[0], line[1]), (line[-2], line[-1])): s.rod("Steel", q, q2, r*1.45, seg=8)
    def piston(s, a, b, r=.1):
        a, b = Vector(a), Vector(b); m = a.lerp(b, .58); s.rod("Frame", a, m, r, seg=12); s.rod("Steel", m, b, r*.55, seg=10); s.rod("Steel", m - (b-a).normalized()*r*.6, m, r*1.2, seg=12)
        for q in (a, b): s.rod("Frame", q - Vector((r*1.4, 0, 0)), q + Vector((r*1.4, 0, 0)), r*1.1, seg=10)
    def bolts(s, spots, way=(0, 0, -1), r=.045):
        s.h.small(lambda: [s.rod("Steel", Vector(q) - Vector(way)*.03, Vector(q) + Vector(way)*.05, r, seg=6) for q in spots])
    def joint(s, r, wide):
        s.rod("Frame", (-wide, 0, 0), (wide, 0, 0), r, seg=20, bev=r*.12); s.rod("Steel", (-wide*1.12, 0, 0), (wide*1.12, 0, 0), r*.58, seg=12); s.rod("Frame", (-wide*1.17, 0, 0), (wide*1.17, 0, 0), r*.28, seg=6)
    def limb(s, long, a, b, armor=(.12, .86), piston=True, hose=True, spikes=0, plates=True):
        """A joint, a bone, a shell of armour round it that is open behind, a piston and a hose. a, b: how thick at each end."""
        s.joint(a*1.05, a*.95); s.rod("Frame", (0, 0, 0), (0, -long, 0), a*.5, b*.5); t0, t1 = armor; w = lambda t: a + (b - a)*t; y = lambda t: -long*t; f = -a*.18
        s.loft("Armor", [(0, y(t0), f, w(t0)*.72, w(t0)*.62), (0, y(t0 + .07), f, w(t0)*1.0, w(t0)*.92), (0, y((t0+t1)/2), f*1.3, w(.5)*1.02, w(.5)*.98), (0, y(t1 - .06), f, w(t1)*.95, w(t1)*.9), (0, y(t1), f, w(t1)*.7, w(t1)*.6)], p=3.4, n=16)
        if plates:
            h = long*(t1 - t0); c = y((t0+t1)/2); s.box("Armor", (w(.5)*1.25, h*.5, a*.2), (0, c + h*.1, f*1.3 - w(.5)*.95), bev=.03, low=(.72, 1)); s.box("Frame", (a*.7, h*.07, a*.2), (0, c - h*.27, f*1.3 - w(.7)*.92), bev=.01)
            s.bolts([(x*w(.5)*.45, c + h*k, f*1.3 - w(.5)*1.05) for x in (-1, 1) for k in (-.06, .28)], r=a*.1)
            for q in s.both(): q.box("Frame", (.05, h*.34, a*.5), (w(.5)*1.0, c, f*1.3), bev=.01); q.rod("Steel", (w(t0)*.9, y(t0 + .13), f), (w(t0)*1.07, y(t0 + .13), f), a*.17, seg=8)
        if piston: s.piston((0, -long*.12, a*1.0), (0, -long*.93, b*.9), a*.2)
        if hose:
            for q in s.both(): q.hose([(a*.75, -a*.2, a*.5), (a*1.0, -long*.32, a*.85), (a*.8, -long*.7, a*.75), (b*.6, -long*.97, b*.4)], a*.11)
        for i in range(spikes): k = t0 + (t1 - t0)*(i + .6)/spikes; s.blade("Steel", [(0, y(k), f - w(k)*.8, a*.12, a*.3), (0, y(k) - a*.25, f - w(k)*1.3, a*.07, a*.17), (0, y(k) - a*.7, f - w(k)*1.65, .005, .01)])
    def eye(s, at, r, deep=.12, way=(0, 0, -1)):
        a, w = Vector(at), Vector(way).normalized(); s.rod("Frame", a - w*deep, a + w*deep, r*1.5, r*1.25, seg=16); s.rod("Steel", a + w*deep*.8, a + w*deep*1.15, r*1.12, seg=16); s.rod("Glow", a + w*deep*.9, a + w*deep*1.35, r*.85, r*.6, seg=16)
    def claw(s, long, r, mat="Steel", bend=.45):
        """Hangs down and hooks forward."""
        s.blade(mat, [(0, 0, 0, r*.55, r), (0, -long*.35, bend*long*.14, r*.5, r*.95), (0, -long*.7, -bend*long*.04, r*.32, r*.62), (0, -long, -bend*long*.55, .006, .012)])
    def word(s, text, tall, mat="Mark"):
        """Paint on a plate: seen from the front (-Z) of where this is."""
        cu = bpy.data.curves.new("w", "FONT"); cu.body = text; cu.align_x = "CENTER"; cu.align_y = "CENTER"; cu.size = tall; cu.extrude = .004
        for f in ("/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf",):
            if os.path.exists(f): cu.font = bpy.data.fonts.load(f, check_existing=True)
        o = bpy.data.objects.new("w", cu); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bm = bmesh.new(); bm.from_mesh(me); bm.transform(turn(0, 180, 0)); s.T.determinant() < 0 and bm.transform(Matrix.Diagonal((-1, 1, 1, 1))); bpy.data.objects.remove(o); s.h.small(lambda: s.put(mat, bm))

# PAINT: olive plates worn to the steel at their edges, dirt where pieces meet, as the walkers have it.
def paint(name, col, rough, metal, wear=0., dirt=.5, bump=.25, glow=0, under=(.30, .29, .28), scale=1.):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; N, L = t.nodes, t.links; b = next(n for n in N if n.type == "BSDF_PRINCIPLED"); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal; b.inputs["Base Color"].default_value = (*col, 1)
    if glow: compat.plug(b, "Emission").default_value = (*col, 1); b.inputs["Emission Strength"].default_value = glow; return m
    def node(kind, **k):
        n = N.new(kind)
        for a, v in k.items(): setattr(n, a, v)
        return n
    def ramp(src, a, b_, ca=0, cb=1): r = node("ShaderNodeMapRange"); r.inputs[1].default_value = a; r.inputs[2].default_value = b_; r.inputs[3].default_value = ca; r.inputs[4].default_value = cb; L.new(src, r.inputs[0]); return r.outputs[0]
    def noise(sc, det=8, ro=.6): n = node("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = sc*scale; n.inputs["Detail"].default_value = det; n.inputs["Roughness"].default_value = ro; L.new(at, n.inputs["Vector"]); return n.outputs[0]
    def math_(op, x, y): n = node("ShaderNodeMath", operation=op); L.new(x, n.inputs[0]); (L.new(y, n.inputs[1]) if not isinstance(y, (int, float)) else setattr(n.inputs[1], "default_value", y)); return n.outputs[0]
    def mix(f, a, c): n = node("ShaderNodeMixRGB"); L.new(f, n.inputs[0]); [L.new(v, n.inputs[i]) if not isinstance(v, tuple) else setattr(n.inputs[i], "default_value", (*v, 1)) for i, v in ((1, a), (2, c))]; return n.outputs[0]
    at = node("ShaderNodeTexCoord").outputs["Object"]; big, fine = noise(.9), noise(9, 10, .7)
    c = mix(ramp(big, .35, .68), tuple(x*.62 for x in col), tuple(min(1, x*1.28) for x in col))
    geo = node("ShaderNodeNewGeometry"); bev = node("ShaderNodeBevel", samples=4); bev.inputs[0].default_value = .05; dot = node("ShaderNodeVectorMath", operation="DOT_PRODUCT"); L.new(geo.outputs["Normal"], dot.inputs[0]); L.new(bev.outputs[0], dot.inputs[1]); edge = ramp(dot.outputs["Value"], .999, .95)
    ao = node("ShaderNodeAmbientOcclusion", samples=6); ao.inputs["Distance"].default_value = .55; deep = ramp(ao.outputs["AO"], .75, .2)
    if dirt: c = mix(math_("MULTIPLY", ramp(math_("ADD", deep, ramp(big, .4, .8, 0, .5)), .15, 1.1), dirt), c, (.035, .026, .018)); L.new(ramp(fine, .3, .75, rough - .12, min(1, rough + .2)), b.inputs["Roughness"])
    if wear:
        worn = math_("MULTIPLY", ramp(math_("ADD", edge, ramp(fine, .35, .8, -.35, .45)), .36, .54), wear); scratch = node("ShaderNodeTexNoise"); st = node("ShaderNodeMapping"); st.inputs["Scale"].default_value = (1.3, 16, 3); st.inputs["Rotation"].default_value = (.4, .2, .7); L.new(at, st.inputs[0]); L.new(st.outputs[0], scratch.inputs["Vector"]); scratch.inputs["Scale"].default_value = 2.2; scratch.inputs["Detail"].default_value = 4
        worn = math_("MAXIMUM", worn, math_("MULTIPLY", ramp(scratch.outputs[0], .70, .74), wear*.7)); rusty = mix(ramp(fine, .48, .66), under, (.17, .065, .025)); c = mix(worn, c, rusty); L.new(math_("MAXIMUM", math_("MULTIPLY", worn, .8), metal), b.inputs["Metallic"])
    L.new(c, b.inputs["Base Color"]); bu = node("ShaderNodeBump"); bu.inputs["Strength"].default_value = bump; bu.inputs["Distance"].default_value = .02; L.new(fine, bu.inputs["Height"]); L.new(bu.outputs[0], b.inputs["Normal"]); return m

def mats(): return dict(Armor=paint("Armor", (.058, .067, .048), .46, .3, 1., .9), Frame=paint("Frame", (.030, .032, .036), .42, .7, .55, .5), Steel=paint("Steel", (.42, .42, .43), .27, 1, 0, .28, .08), Rubber=paint("Rubber", (.014, .014, .015), .7, 0, 0, .3), Glow=paint("Glow", (1, .03, .012), .4, 0, glow=26), Hot=paint("Hot", (1, .42, .10), .4, 0, glow=60), Mark=paint("Mark", (.42, .39, .28), .6, 0, .5, .5), Warn=paint("Warn", (.50, .30, .03), .5, .1, .9, .8), Cloth=paint("Cloth", (.050, .058, .075), .95, 0, 0, .7, 1.0, scale=2), Trouser=paint("Trouser", (.20, .165, .105), .95, 0, 0, .8, 1.0, scale=2), Leather=paint("Leather", (.045, .028, .018), .6, 0, 0, .6, .6), Blood=paint("Blood", (.05, .004, .003), .25, 0, 0, .2), Man=paint("Man", (.30, .31, .33), .8, 0, 0, .1))

def build(h, M):
    objs = []; total = 0
    for (bone, mat), bm in sorted(h.geo.items()):
        me = bpy.data.meshes.new(f"{h.name}_{bone}_{mat}"); bm.to_mesh(me); me.materials.append(M[mat]); me.polygons.foreach_set("use_smooth", [True]*len(me.polygons)); compat.auto_smooth(me, math.radians(38)); me.calc_loop_triangles(); total += len(me.loop_triangles)
        o = bpy.data.objects.new(me.name, me); bpy.context.scene.collection.objects.link(o); objs.append((bone, o))
    print("HUNTER", h.name, "triangles", total, "meshes", len(objs)); return objs

def frames(h, turns):
    W = {}
    for n, (p, a, r) in h.bones.items(): W[n] = (W[p] if p else Matrix()) @ Matrix.Translation(a) @ turn(*r) @ turn(*turns.get(n, (0, 0, 0)))
    return W
def ground(h, turns, feet, stand):
    """Bends each knee until its foot is on the floor, `stand` under the root. feet: (knee, foot, axis)."""
    turns = dict(turns)
    for knee, foot, axis in feet:
        pts = [v.co.copy() for (b, _), bm in h.geo.items() if b == foot for v in bm.verts]; was = turns.get(knee, (0, 0, 0)); best = None
        for d in range(-70, 71):
            t = list(was); t[axis] += d; turns[knee] = tuple(t); W = frames(h, turns)[foot]; low = min((W @ q).y for q in pts); cost = abs(low + stand)*40 + abs(d)*.1
            if best is None or cost < best[0]: best = (cost, tuple(t), low + stand)
        turns[knee] = best[1]
        if abs(best[2]) > .12: print("FLOATS", h.name, foot, round(best[2], 2))
    return turns
def pose(h, objs, turns, drop=True, at=(0, 0, 0), sink=0):
    W = frames(h, turns)
    for b, o in objs: o.matrix_world = S @ W[b]
    bpy.context.view_layer.update(); low = min((o.matrix_world @ v.co).z for _, o in objs for v in o.data.vertices) if drop else 0
    for _, o in objs: o.matrix_world = Matrix.Translation((at[0], -at[2], at[1] - low - sink)) @ o.matrix_world

def stage(M, spp):
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = spp; sc.cycles.use_denoising = True; compat.filmic(sc, .55)
    try: import importlib; sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "kit")); importlib.import_module("bake")._gpu(sc)
    except Exception as e: print("gpu", e)
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.10, .13, .18, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .55
    t = w.node_tree; seen = t.nodes.new("ShaderNodeBackground"); seen.inputs[0].default_value = (.020, .026, .036, 1); lp = t.nodes.new("ShaderNodeLightPath"); mx = t.nodes.new("ShaderNodeMixShader"); t.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); t.links.new(t.nodes["Background"].outputs[0], mx.inputs[1]); t.links.new(seen.outputs[0], mx.inputs[2]); t.links.new(mx.outputs[0], next(n for n in t.nodes if n.type == "OUTPUT_WORLD").inputs[0])
    bpy.ops.mesh.primitive_plane_add(size=300); bpy.context.object.data.materials.append(paint("Floor", (.085, .085, .088), .62, 0, 0, .6, .5, scale=.5))
    def lamp(at, to, e, size, col): l = bpy.data.lights.new("l", "AREA"); l.energy, l.size, l.color = e, size, col; o = bpy.data.objects.new("l", l); sc.collection.objects.link(o); o.location = at; o.rotation_euler = (Vector(to) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    lamp((9, 13, 14), (0, 0, 4), 3400, 5, (1, .93, .84)); lamp((-13, 7, 8), (0, 0, 4), 1500, 6, (.66, .80, 1)); lamp((-6, -12, 13), (0, 0, 4), 3600, 4, (.75, .87, 1)); lamp((8, -10, 6), (0, 0, 4), 1500, 3, (1, .42, .32))
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; return sc, co
def shot(sc, co, path, at, to, lens=55, size=(1200, 1000)):
    """at, to: in Roblox axes."""
    B = lambda v: Vector((v[0], -v[2], v[1])); co.data.lens = lens; co.location = B(at); co.rotation_euler = (B(to) - B(at)).to_track_quat("-Z", "Y").to_euler(); sc.render.resolution_x, sc.render.resolution_y = size; sc.render.filepath = path; bpy.ops.render.render(write_still=True)

# ARMY PLATE: what the walker is made of. A thick slab with its edges cut off, a panel let on to it, screws, slats.
FACES = {"-z": (0, 0, 0), "+z": (0, 180, 0), "+x": (0, -90, 0), "-x": (0, 90, 0), "+y": (90, 0, 0)}
def slab(p, size, at=(0, 0, 0), rot=(0, 0, 0), bev=.09, top=(1, 1), low=(1, 1), push=0, mat="Armor", panels=()):
    """panels: (face, share of its width, of its height, along, up, slats, words). They follow a face that leans."""
    p.box(mat, size, at, rot, bev, top, low, push); w, h, d = size
    for f in panels:
        face, pw, ph, x, y, slats, words = (tuple(f) + (0, 0, 0, None)[len(f) - 3:])[:7]; W, H, D = (d, h, w) if face[1] == "x" else (w, d, h) if face[1] == "y" else (w, h, d)
        lean, out = 0, D/2
        if face[1] != "y":
            k = 1 if face[1] == "z" else 0; a = (low[k]*D/2, top[k]*D/2); s = (push if face == "+z" else -push if face == "-z" else 0); lean = math.degrees(math.atan2(a[1] + s - a[0], h)); out = (a[0] + a[1] + s)/2
        q = p.at(*at, rot=rot).at(rot=FACES[face]).at(0, 0, -out).at(rot=(-lean if face[1] != "y" else 0, 0, 0)).at(x, y, 0); a, b = W*pw, H*ph
        q.h.isFine += 1
        q.box(mat, (a, b, .11), (0, 0, 0), bev=.025)
        if slats:
            q.box("Frame", (a*.84, b*.8, .13), (0, 0, 0), bev=.01)
            for i in range(slats): q.box(mat, (a*.8, b*.42/slats, .09), (0, b*.74*((i + .5)/slats - .5), -.05), (24, 0, 0), bev=.008)
        r = min(.055, min(a, b)*.08); q.bolts([(i*(a/2 - r*2), j*(b/2 - r*2), -.05) for i in (-1, 1) for j in (-1, 1)], r=r)
        if words: q.at(0, 0, -.058).word(words, min(b*.8, a*.5))
        q.h.isFine -= 1
def cap(p, r, wide, at=(0, 0, 0)):
    """A round joint across, with a steel cap at each end."""
    x, y, z = at; p.rod("Frame", (x - wide, y, z), (x + wide, y, z), r, seg=28, bev=r*.1)
    for m in (-1, 1): p.rod("Steel", (x + m*wide, y, z), (x + m*(wide + .06), y, z), r*.66, seg=22, bev=.015); p.rod("Frame", (x + m*(wide + .05), y, z), (x + m*(wide + .09), y, z), r*.24, seg=6)
def track(t, L, R, wide, wheels=3, mat="Rubber", tread=None):
    """`tread`: the bone of the links alone. Moved to and fro by one link it seems to run."""
    belt = tread or t
    N = int((4*L + 2*math.pi*R)/.36); per = 4*L + 2*math.pi*R
    for i in range(N):
        d = per*i/N
        if d < 2*L: y, z, a = R, -L + d, 0
        elif d < 2*L + math.pi*R: q = (d - 2*L)/R; y, z, a = R*math.cos(q), L + R*math.sin(q), q
        elif d < 4*L + math.pi*R: y, z, a = -R, L - (d - 2*L - math.pi*R), math.pi
        else: q = (d - 4*L - math.pi*R)/R; y, z, a = -R*math.cos(q), -L - R*math.sin(q), math.pi + q
        k = belt.at(0, y, z, (math.degrees(a), 0, 0)); k.box(mat, (wide, .15, per/N*.88), (0, 0, 0), bev=0 if LEAN[0] else .03); k.box("Frame", (wide*.86, .1, .11), (0, .1, 0), bev=0 if LEAN[0] else .02)
    for z in (-L, L): t.rod("Frame", (-wide*.4, 0, z), (wide*.44, 0, z), R*.86, seg=28, bev=.05); t.rod("Steel", (wide*.42, 0, z), (wide*.5, 0, z), R*.4, seg=20, bev=.02)
    for i in range(wheels): z = -L + 2*L*(i + 1)/(wheels + 1); t.rod("Frame", (-wide*.4, -R*.45, z), (wide*.44, -R*.45, z), R*.5, seg=22, bev=.04); t.rod("Steel", (wide*.42, -R*.45, z), (wide*.49, -R*.45, z), R*.22, seg=16)

def walker_parts():
    """The game's own walker: {bone: [(material, mesh)]}, each from its joint, and its frame."""
    import json
    d = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "machine"); had = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.join(d, "machine.glb")); out = {}
    for o in [o for o in bpy.data.objects if o not in had]:
        if o.type == "MESH":
            b, m = o.name.split(".")[0].rsplit("_", 1); me = o.data.copy(); me.transform(S.inverted() @ o.matrix_world); out.setdefault(b, []).append((m, me))
        bpy.data.objects.remove(o)
    return out, json.load(open(os.path.join(d, "parts.json")))["frame"]
def give(p, parts, bone, scale=1.):
    for m, me in parts[bone]:
        bm = bmesh.new(); bm.from_mesh(me); bm.transform(Matrix.Diagonal((scale, scale, scale, 1))); p.put(m, bm)
def whole_walker(parts, frame):
    h = Hunter("walker")
    for f in frame:
        if f["name"] == "Ally": continue
        give(h.bone(f["name"], f["parent"], f["at"]), parts, f["name"])
    return h
