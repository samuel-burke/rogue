"""Store art for Rogue: the icon and five thumbnails, made from the game's own models.

Run: Blender -b -P build_store.py -- <scene> [scale=1] [spp=160] [raw=<dir>] [post]
  scene: icon hero bomb flood fire core      scale=.35 spp=32 gives a quick look
  post : only grade the last raw render again (no new render)

World: Blender axes, studs, Z up. The camera looks along +Y, so +X is right in the picture.
Every model faces +Y in its own file; yaw 0 turns it to the camera, + turns it to the picture's right.
Raw linear renders go to <raw>; the grade (haze, bloom, tone, title) is done here in numpy.
"""
import bpy, sys, os, math, random, re
import numpy as np
from mathutils import Vector as V, Matrix as M, Euler, noise as mnoise
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat  # Blender 3 to 5

ARGS = sys.argv[sys.argv.index("--") + 1:]
opt = lambda k, d: next((a[len(k)+1:] for a in ARGS if a.startswith(k + "=")), d)
HERE = os.path.dirname(os.path.abspath(__file__)); ASSETS = os.path.dirname(HERE); ROOT = os.path.dirname(ASSETS)
NAME, SCALE, SPP = ARGS[0], float(opt("scale", 1)), int(opt("spp", 160))
RAW = opt("raw", os.path.join(os.environ.get("TMPDIR", "/tmp"), "rogue_store")); os.makedirs(RAW, exist_ok=True)
OUTDIR = opt("out", HERE)
FILES = dict(icon="icon_1024", hero="thumb_1_hero", bomb="thumb_2_defuse", flood="thumb_3_flood", fire="thumb_4_fire_drones", core="thumb_5_core")
W, H = (1024, 1024) if NAME == "icon" else (1920, 1080)
D = math.radians
random.seed(7); rng = np.random.default_rng(7)
srgb = lambda c: tuple(((v/255+.055)/1.055)**2.4 if v > 10 else v/255/12.92 for v in c)
RED, HOT, CYAN, BLUE, AMBER = (1, .035, .015), (1, .32, .16), (.10, .75, 1), (.12, .38, 1), (1, .48, .10)

# ================================================================ materials
def mat(name, col=(.5, .5, .5), rough=.6, metal=0, emit=None, power=0, bump=0, bscale=8, sss=0, alpha=1, **kw):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*col[:3], 1); b.inputs["Roughness"].default_value = rough; b.inputs["Metallic"].default_value = metal
    if emit: compat.plug(b, "Emission").default_value = (*emit, 1); b.inputs["Emission Strength"].default_value = power
    if sss: compat.plug(b, "Subsurface").default_value = sss; compat.old_plug(b, "Subsurface Color", (.8, .25, .15, 1)); b.inputs["Subsurface Radius"].default_value = (.12, .05, .03)
    if alpha < 1: b.inputs["Alpha"].default_value = alpha
    for k, v in kw.items(): b.inputs[k.replace("_", " ")].default_value = v
    if bump:
        t = nt.nodes.new("ShaderNodeTexCoord"); n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = bscale; n.inputs["Detail"].default_value = 6
        u = nt.nodes.new("ShaderNodeBump"); u.inputs["Strength"].default_value = bump; u.inputs["Distance"].default_value = .03
        nt.links.new(t.outputs["Object"], n.inputs["Vector"]); nt.links.new(n.outputs["Fac"], u.inputs["Height"]); nt.links.new(u.outputs["Normal"], b.inputs["Normal"])
    return m
def glow(name, col, power):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    e = nt.nodes.new("ShaderNodeEmission"); o = nt.nodes.new("ShaderNodeOutputMaterial"); e.inputs[0].default_value = (*col, 1); e.inputs[1].default_value = power; nt.links.new(e.outputs[0], o.inputs[0]); return m
def pbr(folder, size=8, tint=(1, 1, 1), rough=1.0, wet=0):
    """The game's own surface pictures (assets/materials), box mapped at `size` studs a tile."""
    m = bpy.data.materials.new(folder); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]; L = nt.links.new
    t = nt.nodes.new("ShaderNodeTexCoord"); mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (1/size,)*3; L(t.outputs["Object"], mp.inputs["Vector"])
    def im(f, data):
        n = nt.nodes.new("ShaderNodeTexImage"); n.image = bpy.data.images.load(os.path.join(ASSETS, "materials", folder, f + ".png"), check_existing=True); n.projection = "BOX"; n.projection_blend = .1
        if data: n.image.colorspace_settings.name = "Non-Color"
        L(mp.outputs[0], n.inputs[0]); return n
    c = im("color", False); mx = nt.nodes.new("ShaderNodeMixRGB"); mx.blend_type = "MULTIPLY"; mx.inputs[0].default_value = 1; mx.inputs[2].default_value = (*tint, 1); L(c.outputs[0], mx.inputs[1]); L(mx.outputs[0], b.inputs["Base Color"])
    r = im("roughness", True); q = nt.nodes.new("ShaderNodeMath"); q.operation = "MULTIPLY"; q.inputs[1].default_value = rough; L(r.outputs[0], q.inputs[0]); L(q.outputs[0], b.inputs["Roughness"])
    L(im("metalness", True).outputs[0], b.inputs["Metallic"])
    g = nt.nodes.new("ShaderNodeBump"); g.inputs["Strength"].default_value = .35; g.inputs["Distance"].default_value = .08; L(c.outputs[0], g.inputs["Height"]); L(g.outputs[0], b.inputs["Normal"])
    return m

# ================================================================ geometry
scene = None
def start():
    global scene
    bpy.ops.wm.read_factory_settings(use_empty=True); scene = bpy.context.scene
def obj(name, verts, faces, m, smooth=False, mw=None):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.update()
    if smooth: me.polygons.foreach_set("use_smooth", [True]*len(me.polygons))
    me.materials.append(m); o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    if mw is not None: o.matrix_world = mw
    return o
def box(c, s, m, rot=(0, 0, 0), bevel=.03, mw=None):
    x, y, z = (v/2 for v in s); vs = [(a*x, b*y, d*z) for a in (-1, 1) for b in (-1, 1) for d in (-1, 1)]
    o = obj("box", vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], m)
    q = M.Translation(c) @ Euler([D(a) for a in rot]).to_matrix().to_4x4(); o.matrix_world = (mw @ q) if mw is not None else q
    if bevel: b = o.modifiers.new("b", "BEVEL"); b.width = bevel; b.segments = 3; compat.auto_smooth(o.data, math.radians(30)); o.data.polygons.foreach_set("use_smooth", [True]*6)
    return o
def tubes(name, lines, m, seg=6, mw=None):
    """lines: [(points, radii)], one mesh of tapered tubes."""
    vs, fs = [], []
    for P, R in lines:
        P = [V(p) for p in P]; R = [R]*len(P) if not hasattr(R, "__len__") else R; base = len(vs); up = V((0, 0, 1))
        for i, p in enumerate(P):
            t = (P[min(i+1, len(P)-1)] - P[max(i-1, 0)]).normalized(); a = t.cross(up)
            if a.length < .05: a = t.cross(V((1, 0, 0)))
            a.normalize(); b = t.cross(a)
            for k in range(seg): q = 2*math.pi*k/seg; vs.append(p + (a*math.cos(q) + b*math.sin(q))*R[i])
        for i in range(len(P)-1):
            for k in range(seg): fs.append((base+i*seg+k, base+i*seg+(k+1) % seg, base+(i+1)*seg+(k+1) % seg, base+(i+1)*seg+k))
        fs += [tuple(base+k for k in range(seg))[::-1], tuple(base+(len(P)-1)*seg+k for k in range(seg))]
    return obj(name, vs, fs, m, True, mw)
def card(name, c, w, h, m, cam=None, roll=0):
    """A flat picture that faces the camera."""
    q = ((V(cam) - V(c)).to_track_quat("Z", "Y").to_matrix().to_4x4() if cam is not None else M.Rotation(D(90), 4, "X")) @ M.Rotation(roll, 4, "Z")
    o = obj(name, [(-w/2, -h/2, 0), (w/2, -h/2, 0), (w/2, h/2, 0), (-w/2, h/2, 0)], [(0, 1, 2, 3)], m, mw=M.Translation(c) @ q)
    uv = o.data.uv_layers.new(); [setattr(uv.data[i], "uv", p) for i, p in enumerate(((0, 0), (1, 0), (1, 1), (0, 1)))]
    o.visible_shadow = False; return o

# ================================================================ the game's props
PROP = {}
def load_props(*files):
    for f in files:
        old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.join(ASSETS, f))
        for o in set(bpy.data.objects) - old:
            p, _, l = o.name.partition("_"); PROP.setdefault(p, {})[l] = o.data
            for m in o.data.materials:                       # a little wear, so big flat sides catch light
                if m and m.use_nodes and not m.get("worn") and "Principled BSDF" in m.node_tree.nodes:
                    m["worn"] = 1; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
                    if b.inputs["Emission Strength"].default_value and l == "Glow": continue
                    t = nt.nodes.new("ShaderNodeTexCoord"); n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 2.2; n.inputs["Detail"].default_value = 9; n.inputs["Roughness"].default_value = .7
                    r = nt.nodes.new("ShaderNodeMapRange"); ro = b.inputs["Roughness"].default_value; r.inputs[1].default_value = .3; r.inputs[2].default_value = .7; r.inputs[3].default_value = max(.12, ro-.25); r.inputs[4].default_value = min(1, ro+.15)
                    nt.links.new(t.outputs["Object"], n.inputs["Vector"]); nt.links.new(n.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Roughness"])
            bpy.data.objects.remove(o)
def place(prop, loc=(0, 0, 0), yaw=0, glow_to=None, size=1, mw=None, skip=(), paint={}, spin={}):
    root = mw if mw is not None else M.Translation(loc) @ M.Rotation(D(yaw+180), 4, "Z") @ M.Scale(size, 4); out = {}
    for l, me in PROP[prop].items():
        if l in skip: continue
        o = bpy.data.objects.new(prop + "_" + l, me); scene.collection.objects.link(o); o.matrix_world = root @ spin.get(l, M()); out[l] = o
        new = glow_to if (glow_to and l in ("Glow", "Beacon")) else paint.get(l)
        if new: o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = new
    return out

# ================================================================ the crew
G2B = M(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1))); B2G = G2B.inverted()
SH_T, SH_A, EL_A, EL_F, WR_F, WR_H = .563, .394, -.334, .259, -.501, .125
HP_T, HP_L, KN_L, KN_S, AN_S, AN_F = -.2, .421, -.401, .379, -.547, .102
PIECE, PEOPLE, HEADS, HEAD = {}, {}, {}, None
SLOT = dict(ben=1, ivy=2, ana=3, kai=4, zoe=5, max=6, lee=7, dan=8)       # who is who in assets/boxy2/parts.json
def load_crew():
    """The eight crew of assets/boxy2: what each one wears and its colours come from parts.json."""
    import json
    P = json.load(open(os.path.join(ASSETS, "boxy2", "parts.json")))["people"]; PEOPLE.update({p["slot"]: p for p in P}); old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ASSETS, "boxy2", "crew2.glb"))
    for o in set(bpy.data.objects) - old:
        if o.type == "MESH": PIECE[o.name.split(".")[0]] = o.data
        bpy.data.objects.remove(o)
def use_head(who):
    """Two surfaces to lay a face on: the bare head, and the head with its beard."""
    global HEAD
    if who not in HEADS:
        t = lambda ns: BVHTree.FromPolygons(*(lambda vs, fs: (vs, fs))(*join([PIECE[n] for n in ns]))); ns = PEOPLE[SLOT[who]]["meshes"]; sk = [n for n in ns if n.startswith("Head_Skin")]
        HEADS[who] = (t(sk), t(sk + [n for n in ns if "Beard" in n or "Stubble" in n]))
    HEAD = HEADS[who][0]; return HEADS[who]
def join(ms):
    vs, fs = [], []
    for m in ms: k = len(vs); vs += [v.co[:] for v in m.vertices]; fs += [tuple(i + k for i in f.vertices) for f in m.polygons]
    return vs, fs
FLAT = None                                               # set while drawing an eye: one depth for the whole eye
def on_face(x, z, lift=0):
    if FLAT is not None: return V((x, FLAT - abs(abs(x) - EX)*.10 + lift, z))
    h = HEAD.ray_cast(V((x, 2, z)), V((0, -1, 0)))[0]; return V((x, (h.y if h else .3) + lift, z))
def patch(name, f_lo, f_hi, x0, x1, lift, m, nx=24, nz=8, dome=0):
    """A sheet on the face between two curves."""
    vs, fs = [], []
    for i in range(nx+1):
        x = x0 + (x1-x0)*i/nx; a, b = f_lo(x), f_hi(x)
        for j in range(nz+1):
            q = j/nz; s = 1 - (2*i/nx-1)**2; vs.append(on_face(x, a + (b-a)*q, lift + dome*s*4*q*(1-q)))
    for i in range(nx):
        for j in range(nz): a = i*(nz+1)+j; fs.append((a, a+1, a+nz+2, a+nz+1))
    return obj(name, vs, fs, m, True)
EX, EZ = .200, .045
# Grown-ups under strain: narrow lidded eyes, low straight brows, a tense or shouting mouth.
# open: how far the eye is open, brow: (inner, outer) height over the lid, mouth
FACES = dict(
    scared=dict(open=(.074, .052), brow=(.036, .012), pupil=.82, mouth="grit"),
    grit=dict(open=(.040, .040), brow=(-.022, .030), pupil=1, mouth="grit"),
    shout=dict(open=(.056, .046), brow=(-.016, .034), pupil=.9, mouth="shout"),
    alarm=dict(open=(.076, .054), brow=(.022, .020), pupil=.8, mouth="shout"),
    focus=dict(open=(.034, .040), brow=(-.018, .018), pupil=1, mouth="tight"),
    tight=dict(open=(.048, .044), brow=(-.016, .022), pupil=.95, mouth="tight"))
def face(kind, C, mw, gaze=None, who=None, **over):
    global HEAD, FLAT
    bare, bearded = use_head(who); F = dict(FACES[kind], **over); up, dn = F["open"]; gx, gz = gaze or (0, 0); made = []; add = made.append; ew = .108; ks = F.get("mh", 1); c = CAST[who]
    brows, lines, folds = [], [], []
    for s in (1, -1):
        cx = s*EX; e = lambda x: max(0, 1 - abs((x-cx)/ew)**2.3)**.62; hi = lambda x: EZ + up*e(x) - .010*(x-cx)*s/ew; lo = lambda x: EZ - dn*e(x) - .010*(x-cx)*s/ew
        clip = lambda f, px, pz, a, b: [lambda x, q=q: max(lo(x), min(hi(x), pz + q*b*math.sqrt(max(0, 1-((x-px)/a)**2)))) for q in (-1, 1)]
        FLAT = None; FLAT = max(on_face(cx + a, EZ + b).y for a in (-.07, 0, .07) for b in (-.03, 0, .03, .05)) - .004
        add(patch("eye", lo, hi, cx-ew, cx+ew, .004, C["Eyes"], dome=.012)); px, pz = cx - s*.006 + gx, EZ + .008 + gz; k = F["pupil"]
        add(patch("iris", *clip(0, px, pz, .056, .062), px-.056, px+.056, .018, C["Iris"], dome=.004)); add(patch("pupil", *clip(0, px, pz, .031*k, .034*k), px-.031*k, px+.031*k, .024, C["Pupil"], 16, 4))
        add(patch("glint", *clip(0, px+.020, pz+.024, .013, .014), px+.007, px+.033, .029, C["Glint"], 8, 2))
        xs = np.linspace(cx-ew*1.05, cx+ew*1.05, 15); q = np.linspace(0, 1, 15); th = np.sin(math.pi*np.clip(q, .06, .94))
        lines.append(([on_face(x, hi(x), .020) for x in xs], .004 + .011*th)); lines.append(([on_face(x, lo(x), .012) for x in xs], .002 + .004*th))
        FLAT = None; folds.append(([on_face(x, hi(x)+.030, .004) for x in xs], .005 + .013*th))                        # the lid above, the tired skin below
        folds.append(([on_face(x, lo(x)-.026-.012*math.sin(math.pi*t), -.004) for x, t in zip(xs, q)], .003 + .009*th))
        ih, oh = F["brow"]; q = np.linspace(0, 1, 9); bx = np.linspace(.070, .330, 9); bz = EZ + up + .072 + ih*(1-q)**1.3 + oh*q - .030*np.maximum(q-.72, 0)/.28
        brows.append(([on_face(s*x, z, .010) for x, z in zip(bx, bz)], np.array([.026, .035, .038, .038, .036, .033, .028, .021, .011])*c.get("brow", .92)))
        if c.get("age", 40) > 40: folds.append(([on_face(s*x, z, -.003) for x, z in ((.125, -.135), (.165, -.18), (.195, -.23), (.205, -.28))], [.004, .010, .009, .003]))
    if kind in ("grit", "shout", "focus", "tight"): folds += [([on_face(s*.030, z, -.002) for z in (EZ+up+.05, EZ+up+.10, EZ+up+.14)], [.003, .010, .003]) for s in (1, -1)]
    add(tubes("lash", lines, C["Dark"], 6)); add(tubes("fold", folds, C["Fold"], 6)); add(tubes("brow", brows, C["Brow"], 8))
    HEAD = bearded; mo = F["mouth"]; z0 = -.285 - (.03 if who == "lee" else 0)
    if mo in ("grit", "shout"):
        w, u_, d_ = dict(grit=(.165, .036, .044), shout=(.140, .070, .110))[mo]; u_ *= ks; d_ *= ks; e = lambda x: max(0, 1 - abs(x/w)**2.8)**.5
        mid = lambda x: z0 - (.034 if mo == "grit" else .020)*(x/w)**2; top, bot = (lambda x: mid(x) + u_*e(x)), (lambda x: mid(x) - d_*e(x)); add(patch("mouth", bot, top, -w, w, .020, C["Mouth"], 30, 8)); k = .90
        if mo == "shout":
            add(patch("teeth", lambda x: max(bot(x), top(x)-.040), lambda x: top(x)-.005, -w*k, w*k, .034, C["Teeth"], 24, 3, .004)); add(patch("teeth2", lambda x: bot(x)+.004, lambda x: min(top(x), bot(x)+.026), -w*.7, w*.7, .034, C["Teeth"], 20, 2))
            add(patch("tongue", lambda x: bot(x)+.026, lambda x: min(top(x), z0 - d_*.30 - 1.6*x*x), -w*.60, w*.60, .032, C["Tongue"], 20, 4, .006))
        else:
            add(patch("teeth", lambda x: bot(x)+.009, lambda x: top(x)-.009, -w*k, w*k, .030, C["Teeth"], 24, 4, .003)); L = [([on_face(x, mid(x)+.002, .036) for x in np.linspace(-w*k, w*k, 12)], .0042)]
            for x in np.linspace(-w*.75, w*.75, 7): L.append(([on_face(x, bot(x)+.013, .035), on_face(x, top(x)-.013, .035)], .0030))
            add(tubes("gaps", L, C["Mouth"], 5))
        xs = [w*math.cos(t) for t in np.linspace(0, 2*math.pi, 41)]; add(tubes("lips", [([on_face(x, (top if i <= 20 else bot)(x), .020) for i, x in enumerate(xs)], .012)], C["Lip"], 6))
    else: add(tubes("lips", [([on_face(x, z0 - .30*x*x, .006) for x in np.linspace(-.135, .135, 10)], [.004, .009, .011, .012, .012, .012, .012, .011, .009, .004])], C["Dark"], 6)); add(tubes("lip2", [([on_face(x, z0 - .036, .000) for x in np.linspace(-.085, .085, 6)], [.004, .012, .015, .015, .012, .004])], C["Lip"], 6))
    for o in made: o.matrix_world = mw
CAST = {w: dict(age=a) for w, a in dict(ben=42, ivy=36, ana=33, kai=44, zoe=53, max=60, lee=49, dan=41).items()}
TEAL = (18, 176, 168)
LOUD = dict(Jacket=(104, 110, 68), CollarHigh=(104, 110, 68), Collar=(104, 110, 68), JacketLong=(104, 110, 68), Shirt=(58, 60, 60), Trousers=(176, 152, 112), PatrolCap=(176, 152, 112), Scarf=(196, 38, 26), WatchCap=(226, 134, 34), Trim=TEAL, Eyes=(240, 240, 238), Boots=(150, 108, 66), Satchel=(140, 92, 50), Fleece=(222, 208, 176))
CLOTH = ("Jacket", "JacketLong", "Collar", "CollarHigh", "Shirt", "Trousers", "PatrolCap", "WatchCap", "Rig", "Scarf", "Fleece", "BeardShort", "BeardGrey")
def crew_mats(who):
    P = PEOPLE[SLOT[who]]; sk = np.array(P["skin"], float); C = {}; k = lambda n, v, **a: C.__setitem__(n, mat(who+n, srgb(v), **a))
    for n, c in P["meshes"].items():
        l = n.split("_")[1].rstrip("12345678"); c = LOUD.get(l, c)
        if l == "Skin": k(l, c, rough=.45, sss=.05)
        elif l in CLOTH: k(l, c, rough=.82, bump=.5, bscale=26 if "Beard" not in l else 34, Sheen=.3)
        elif l == "Trim": k(l, c, rough=.5, emit=srgb(TEAL), power=.35)
        elif l == "Screen": k(l, c, rough=.2, emit=(.1, .8, 1), power=3)
        elif "Hair" in l or l == "Moustache": k(l, c, rough=.55, Specular=.35)
        else: k(l, c, rough=.4)
    hair = np.array(P["hairColor"], float); ir = [c for n, c in P["meshes"].items() if "Iris" in n][0]
    k("Brow", hair*.85, rough=.7); k("Iris", np.array(ir)*1.25, rough=.2, emit=srgb(ir), power=.4); k("Eyes", (240, 240, 238), rough=.18, emit=(1, 1, 1), power=.10); k("Pupil", (5, 5, 6), rough=.1); C["Glint"] = glow("glint", (1, 1, 1), 1.6); k("Dark", (34, 20, 16), rough=.6)
    k("Mouth", (44, 10, 12), rough=.7); k("Teeth", (240, 236, 224), rough=.25, emit=(1, 1, 1), power=.06); k("Tongue", (186, 74, 70), rough=.4); k("Fold", sk*.80, rough=.5); k("Lip", sk*.66 + np.array((26, 4, 4)), rough=.45)
    if "Stubble" in C: k("Stubble", sk*.74 + hair*.14, rough=.8, bump=.6, bscale=40)
    return C
rot = lambda a: M.Rotation(D(a[2]), 4, "Z") @ M.Rotation(D(a[1]), 4, "Y") @ M.Rotation(D(a[0]), 4, "X")
T = lambda *p: M.Translation(V(p))
def fk(P):
    w = {"LowerTorso": rot(P.get("Root", (0, 0, 0)))}
    def j(a, b, p, q, k): w[b] = w[a] @ T(*p) @ rot(P.get(k, (0, 0, 0))) @ T(*[-c for c in q])
    j("LowerTorso", "UpperTorso", (0, .2, 0), (0, -.8, 0), "Waist"); j("UpperTorso", "Head", (0, .8, 0), (0, -.6, 0), "Neck")
    for s, x in (("Left", -1), ("Right", 1)):
        j("UpperTorso", s+"UpperArm", (x, SH_T, 0), (-.5*x, SH_A, 0), s+"Shoulder"); j(s+"UpperArm", s+"LowerArm", (0, EL_A, 0), (0, EL_F, 0), s+"Elbow"); j(s+"LowerArm", s+"Hand", (0, WR_F, 0), (0, WR_H, 0), s+"Wrist")
        j("LowerTorso", s+"UpperLeg", (.5*x, HP_T, 0), (0, HP_L, 0), s+"Hip"); j(s+"UpperLeg", s+"LowerLeg", (0, KN_L, 0), (0, KN_S, 0), s+"Knee"); j(s+"LowerLeg", s+"Foot", (0, AN_S, 0), (0, AN_F, 0), s+"Ankle")
    return w
STAND = dict(LeftShoulder=(3, 0, -6), RightShoulder=(3, 0, 6), LeftElbow=(18, 0, 0), RightElbow=(18, 0, 0), LeftHip=(4, 0, -6), RightHip=(-4, 0, 6), LeftKnee=(-6, 0, 0), RightKnee=(-6, 0, 0))
CROUCH = dict(Waist=(-14, 0, 0), LeftHip=(48, 0, -10), RightHip=(2, 0, 10), LeftKnee=(-56, 0, 0), RightKnee=(-40, 0, 0), LeftAnkle=(8, 0, 0), RightAnkle=(30, 0, 0), LeftShoulder=(30, 0, -14), RightShoulder=(30, 0, 14), LeftElbow=(60, 0, 0), RightElbow=(60, 0, 0))
RUN = dict(Root=(-10, 0, 0), Waist=(-10, 12, 0), Neck=(16, -10, 0), RightShoulder=(70, 0, 8), LeftShoulder=(-60, 0, -10), RightElbow=(50, 0, 0), LeftElbow=(80, 0, 0), LeftHip=(78, 0, 0), LeftKnee=(-78, 0, 0), RightHip=(-34, 0, 0), RightKnee=(-52, 0, 0), LeftAnkle=(8, 0, 0), RightAnkle=(-20, 0, 0))
MATS = {}
def crew(who, loc, yaw, P=STAND, mood="grit", reach={}, float_=False, gaze=None, look=None, sink=0, **over):
    """Pose one of the crew. reach = {"Right": world point} moves that arm so the hand gets there."""
    C = MATS.setdefault(who, None) or crew_mats(who); MATS[who] = C; P = dict(P)
    base = lambda z: M.Translation((loc[0], loc[1], z)) @ M.Rotation(D(yaw+180), 4, "Z") @ G2B
    w = fk(P); low = min((G2B @ w[s+"Foot"] @ B2G @ v.co).z for s in ("Left", "Right") for v in PIECE["Foot_Sole"].vertices)
    B = base(loc[2] - (0 if float_ else low) - sink)
    if look is not None:                                  # turn the head to a point
        d = (B @ w["UpperTorso"]).inverted() @ V(look) - V((0, 1.4, 0)); P["Neck"] = (D(0) + math.degrees(math.atan2(d.y, math.hypot(d.x, d.z))), max(-70, min(70, math.degrees(math.atan2(-d.x, -d.z)))), P.get("Neck", (0, 0, 0))[2])
    for s, tgt in reach.items():
        g = B.inverted() @ V(tgt); q0 = np.array([*P[s+"Shoulder"], P[s+"Elbow"][0]], float); q = q0.copy()
        def err(q):
            Q = dict(P); Q[s+"Shoulder"] = tuple(q[:3]); Q[s+"Elbow"] = (q[3], 0, 0); e = (fk(Q)[s+"Hand"] @ V((0, -.05, 0))) - g
            return np.array([*e*12, *((q-q0)*.004), min(0, q[3]-4)*.2, max(0, q[3]-125)*.2])
        for _ in range(60):
            r = err(q); J = np.stack([(err(q + np.eye(4)[i]*.5) - r)/.5 for i in range(4)], 1); q = q - np.clip(np.linalg.solve(J.T@J + np.eye(4)*.002, J.T@r), -14, 14)
        P[s+"Shoulder"] = tuple(q[:3]); P[s+"Elbow"] = (q[3], 0, 0); print(who, s, "hand off by", round(float(np.linalg.norm(err(q)[:3])/12), 2), [round(float(a)) for a in q])
    w = fk(P)
    for n in PEOPLE[SLOT[who]]["meshes"]:
        pn, l = n.split("_"); l = l.rstrip("12345678")
        if l in ("Brow", "Eyes", "Iris", "Pupil", "Line", "Lips", "Shade") or n not in PIECE: continue            # face() draws these in the mood
        for pt, mw in w.items():
            if pn == pt or (pt[:4] in ("Left", "Righ") and pn == pt.replace("Left", "").replace("Right", "")):
                o = bpy.data.objects.new(f"{who}:{pt}:{l}", PIECE[n]); scene.collection.objects.link(o); o.matrix_world = B @ mw @ B2G; o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = C[l]
    face(mood, C, B @ w["Head"] @ B2G, gaze, who, **over)
    return {k: B @ v @ B2G for k, v in w.items()}

# ================================================================ EON, screens, effects
def lerp(a, b, t): return a + (b-a)*t
def eon_eye(c, R, power=1, mw=None, wave=True, wide=2.6, core=True):
    """EON on a screen: its red wave running into a ringed eye. Flat, faces the camera at c."""
    root = mw if mw is not None else M.Translation(c)
    def ring(r0, r1, m, a0=0, a1=360, y=0, n=96):
        ts = np.radians(np.linspace(a0, a1, n)); vs = [(r*math.cos(t), y, r*math.sin(t)) for t in ts for r in (r0, r1)]
        return obj("eon", vs, [(2*i, 2*i+1, 2*i+3, 2*i+2) for i in range(n-1)], m, mw=root)
    hot, red, dim = glow("eHot", (1, .30, .12), 16*power), glow("eRed", (1, .03, .012), 9*power), glow("eDim", (1, .02, .01), 1.6*power)
    ring(.93*R, R, red); ring(.60*R, .84*R, dim)
    for a in range(0, 360, 30): ring(.62*R, .82*R, red, a+3, a+20, -.02, 12)
    ring(.50*R, .56*R, hot, y=-.03); ring(0.001, .50*R, glow("eIris", (1, .02, .008), 2.6*power), y=-.02)
    for a in range(0, 360, 10): ring(.30*R, (.44+.05*(a % 20 == 0))*R, red, a, a+4, -.04, 4)
    if core:
        ring(.001, .27*R, glow("eBlack", (.02, 0, 0), .2), y=-.05); ring(.001, .13*R, glow("eCore", (1, .75, .6), 30*power), y=-.07)
    for a0, a1 in ((20, 70), (110, 160), (200, 250), (290, 340)): ring(1.06*R, 1.10*R, red, a0, a1, 0, 20)
    if wave:
        for s in (1, -1):
            n = 34; pts = []
            for i in range(n):
                q = i/(n-1); amp = (.10 + .42*math.sin(math.pi*min(1, q*1.15))**1.5)*R*rng.uniform(.35, 1); pts.append((s*lerp(1.12*R, wide*R, q), -.02, (1 if i % 2 else -1)*amp*(1-q*.6)))
            tubes("wave", [(pts, .022*R)], red, 5, root)
def world_map(mw, k, power=1, red=1.0):
    """The map wall of the game (src/shared/WorldMap.luau), regions lost to EON lit red."""
    s = open(os.path.join(ROOT, "src", "shared", "WorldMap.luau")).read(); lines, f1, f2 = [], ([], []), ([], [])
    held = ("Australia", "Brazil", "Southern Africa", "Canada", "Western Africa")
    num = lambda t: [float(v) for v in re.findall(r"-?[\d.]+", t)]
    P = lambda x, y, d=0: ((x-1012)*k, d, (240-y)*k)      # the world part is centred near x = 860 of 1680
    P = lambda x, y, d=0: ((x-860)*k, d, (225-y)*k)
    for b in re.split(r'name = "', s)[1:]:
        name = b.split('"')[0]; pa, _, fi = b.partition("fills")
        for r in re.findall(r"\{([^{}]*)\}", pa):
            n = num(r); pts = [P(n[i], n[i+1], -.03) for i in range(0, len(n)-1, 2)]
            if len(pts) > 1: lines.append((pts, .75*k))
        vs, fs = f2 if name in held else f1
        for r in re.findall(r"\{([^{}]*)\}", fi):
            n = num(r)
            if len(n) == 4: a = len(vs); x, y, w, h = n; h *= .8; vs += [P(x, y), P(x+w, y), P(x+w, y+h), P(x, y+h)]; fs.append((a, a+1, a+2, a+3))
    obj("land", *f1, glow("lost", (1, .022, .010), 1.3*power), mw=mw); obj("land", *f2, glow("held", (.02, .30, .42), .8*power), mw=mw)
    tubes("coast", lines, glow("coast", (1, .10, .05), 4.5*power), 4, mw)
def sparks(c, n, speed, m, dirn=(0, 0, 1), spread=1.0, life=(.1, .7), r=.02, g=9, tail=.06, seed=1):
    q = random.Random(seed); L = []
    for _ in range(n):
        d = (V(dirn) + V((q.gauss(0, spread), q.gauss(0, spread), q.gauss(0, spread)))).normalized()*speed*q.uniform(.3, 1); t = q.uniform(*life); at = lambda t: V(c) + d*t + V((0, 0, -g*t*t/2))
        L.append(([at(t + tail*k/3) for k in range(4)], [r*.10, r*.40, r*.62, r*.3]))
    return tubes("sparks", L, m, 5)
def fire_mat():
    m = bpy.data.materials.new("fire"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); N = lambda t, **k: [n := nt.nodes.new("ShaderNode" + t), [setattr(n, a, b) for a, b in k.items()]][0]; L = nt.links.new
    def mth(op, a, b=None, c=None):
        n = N("Math", operation=op)
        for i, v in enumerate((a, b, c)):
            if v is None: continue
            if isinstance(v, (int, float)): n.inputs[i].default_value = v
            else: L(v, n.inputs[i])
        return n.outputs[0]
    uv = N("TexCoord"); sp = N("SeparateXYZ"); L(uv.outputs["UV"], sp.inputs[0]); u, v = sp.outputs[0], sp.outputs[1]; ob = N("ObjectInfo")
    cm = N("CombineXYZ"); L(mth("MULTIPLY", u, 2.2), cm.inputs[0]); L(mth("MULTIPLY", v, 1.5), cm.inputs[1]); L(mth("MULTIPLY", ob.outputs["Random"], 60.), cm.inputs[2])
    n1 = N("TexNoise"); n1.inputs["Scale"].default_value = 1.5; n1.inputs["Detail"].default_value = 5; n1.inputs["Distortion"].default_value = .9; L(cm.outputs[0], n1.inputs["Vector"])
    n2 = N("TexNoise"); n2.inputs["Scale"].default_value = 5.5; n2.inputs["Detail"].default_value = 4; n2.inputs["Distortion"].default_value = 1.4; L(cm.outputs[0], n2.inputs["Vector"])
    x = mth("ABSOLUTE", mth("ADD", mth("SUBTRACT", u, .5), mth("MULTIPLY", mth("SUBTRACT", n1.outputs[0], .5), mth("MULTIPLY", v, .95))))
    wid = mth("MULTIPLY", mth("POWER", mth("SUBTRACT", 1.0, v), .75), .40)
    body = mth("SUBTRACT", wid, x)
    f = mth("ADD", mth("MULTIPLY", body, 3.2), mth("MULTIPLY", mth("SUBTRACT", n2.outputs[0], .52), mth("ADD", mth("MULTIPLY", v, 1.6), .5)))
    f = mth("MULTIPLY", f, mth("MINIMUM", 1.0, mth("MULTIPLY", v, 9.0))); f = mth("MINIMUM", mth("MAXIMUM", f, 0.0), 1.0)
    r = N("ValToRGB"); e = r.color_ramp.elements; e[0].position = 0; e[0].color = (.8, .02, 0, 1); e[1].position = .8; e[1].color = (1, .78, .30, 1)
    for p, c in ((.12, (1, .06, .004, 1)), (.38, (1, .26, .02, 1))): q = e.new(p); q.color = c
    L(f, r.inputs[0]); em = N("Emission"); L(r.outputs[0], em.inputs[0]); L(mth("ADD", mth("MULTIPLY", f, 5.5), 1.0), em.inputs[1])
    tr = N("BsdfTransparent"); mx = N("MixShader"); a = mth("MINIMUM", 1.0, mth("MULTIPLY", f, 4.5)); L(a, mx.inputs[0]); L(tr.outputs[0], mx.inputs[1]); L(em.outputs[0], mx.inputs[2]); o = N("OutputMaterial"); L(mx.outputs[0], o.inputs[0]); return m
def fire(c, w, h, cam, n=6, seed=1, lamp=600):
    q = random.Random(seed); m = bpy.data.materials.get("fire") or fire_mat()
    for i in range(n):
        s = q.uniform(.55, 1) if i else 1; hh = h*s; x, y = c[0] + (q.uniform(-.5, .5)*w if i else 0), c[1] + q.uniform(-.7, .7)
        card("flame", (x, y, c[2] + hh/2 - .15), w*q.uniform(.55, .9), hh, m, (cam[0]*.6+x*.4, cam[1], c[2] + hh/2 - .15))
    if lamp: point((c[0], c[1]-.6, c[2]+h*.35), lamp, (1, .36, .08), .8)
def puff_mat(name, col, emit, dens, scale=3.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear(); L = nt.links.new; N = nt.nodes.new
    t = N("ShaderNodeTexCoord"); ob = N("ShaderNodeObjectInfo"); ad = N("ShaderNodeVectorMath"); L(t.outputs["UV"], ad.inputs[0]); cb = N("ShaderNodeCombineXYZ"); mu = N("ShaderNodeMath"); mu.operation = "MULTIPLY"; mu.inputs[1].default_value = 90; L(ob.outputs["Random"], mu.inputs[0]); L(mu.outputs[0], cb.inputs[2]); L(cb.outputs[0], ad.inputs[1])
    n = N("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = 7; n.inputs["Distortion"].default_value = .5; L(ad.outputs[0], n.inputs["Vector"])
    d = N("ShaderNodeVectorMath"); d.operation = "DISTANCE"; d.inputs[1].default_value = (.5, .5, 0); L(t.outputs["UV"], d.inputs[0])
    a = N("ShaderNodeMapRange"); a.inputs[1].default_value = .5; a.inputs[2].default_value = .08; a.interpolation_type = "SMOOTHSTEP"; L(d.outputs["Value"], a.inputs[0])
    b = N("ShaderNodeMapRange"); b.inputs[1].default_value = .36; b.inputs[2].default_value = .66; L(n.outputs[0], b.inputs[0])
    p = N("ShaderNodeMath"); p.operation = "MULTIPLY"; L(a.outputs[0], p.inputs[0]); L(b.outputs[0], p.inputs[1]); p2 = N("ShaderNodeMath"); p2.operation = "MULTIPLY"; p2.inputs[1].default_value = dens; L(p.outputs[0], p2.inputs[0])
    df = N("ShaderNodeBsdfDiffuse"); df.inputs[0].default_value = (*col, 1); tl = N("ShaderNodeBsdfTranslucent"); tl.inputs[0].default_value = (*col, 1); m1 = N("ShaderNodeMixShader"); L(df.outputs[0], m1.inputs[1]); L(tl.outputs[0], m1.inputs[2])
    em = N("ShaderNodeEmission"); em.inputs[0].default_value = (*emit[:3], 1); em.inputs[1].default_value = emit[3]; as_ = N("ShaderNodeAddShader"); L(m1.outputs[0], as_.inputs[0]); L(em.outputs[0], as_.inputs[1])
    tr = N("ShaderNodeBsdfTransparent"); mx = N("ShaderNodeMixShader"); L(p2.outputs[0], mx.inputs[0]); L(tr.outputs[0], mx.inputs[1]); L(as_.outputs[0], mx.inputs[2]); o = N("ShaderNodeOutputMaterial"); L(mx.outputs[0], o.inputs[0]); return m
def jet(a, b, r0, r1, n, m, cam, seed=1, sag=0):
    q = random.Random(seed); a, b = V(a), V(b)
    for i in range(n):
        t = ((i+.5)/n)**1.15; r = lerp(r0, r1, t); p = a.lerp(b, t) + V((q.gauss(0, 1), q.gauss(0, 1), q.gauss(0, 1)))*r*.34 + V((0, 0, -sag*t*t)); s = r*q.uniform(1.6, 2.6); card("puff", p, s, s, m, cam, q.uniform(0, 6.3))

# ================================================================ light and camera
def aim(o, at): o.rotation_euler = (V(at) - o.location).to_track_quat("-Z", "Y").to_euler()
def area(loc, at, power, col, size=3, sy=None):
    l = bpy.data.lights.new("A", "AREA"); l.energy = power; l.color = col; l.size = size; o = bpy.data.objects.new("A", l); scene.collection.objects.link(o); o.location = loc; aim(o, at)
    if sy: l.shape = "RECTANGLE"; l.size_y = sy
    o.visible_glossy = size < 6; return o
def point(loc, power, col, r=.3):
    l = bpy.data.lights.new("P", "POINT"); l.energy = power; l.color = col; l.shadow_soft_size = r; o = bpy.data.objects.new("P", l); scene.collection.objects.link(o); o.location = loc; return o
CAM = None
def camera(loc, at, lens, focus, fstop=2.0, roll=0, mist=(12, 60)):
    global CAM
    c = bpy.data.cameras.new("C"); o = bpy.data.objects.new("C", c); scene.collection.objects.link(o); scene.camera = o; o.location = loc
    o.matrix_world = M.Translation(loc) @ (V(at)-V(loc)).to_track_quat("-Z", "Y").to_matrix().to_4x4() @ M.Rotation(D(roll), 4, "Z"); c.lens = lens; c.clip_end = 600
    c.dof.use_dof = True; c.dof.focus_distance = (V(focus)-V(loc)).length; c.dof.aperture_fstop = fstop/3.6; CAM = V(loc)     # studs are not metres
    MIST[:] = mist
MIST = [12, 60]
def world(col, power):
    w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; b = w.node_tree.nodes["Background"]; b.inputs[0].default_value = (*col, 1); b.inputs[1].default_value = power
    w.mist_settings.start, w.mist_settings.depth = MIST[0], MIST[1]-MIST[0]; w.mist_settings.falloff = "LINEAR"


# ================================================================ sets shared by the scenes
def screen(mw, w, h, col=RED, kind="wave", power=1, seed=1):
    """A lit game screen on the +Y side of mw."""
    q = random.Random(seed); obj("scr", [(-w/2, 0, -h/2), (w/2, 0, -h/2), (w/2, 0, h/2), (-w/2, 0, h/2)], [(0, 1, 2, 3)], glow("scrBack", tuple(c*.05+.002 for c in col), 1.0*power), mw=mw)
    m = glow("scrLine", col, 5*power); L = []; b = lambda x0, z0, x1, z1: obj("bar", [(x0, .02, z0), (x1, .02, z0), (x1, .02, z1), (x0, .02, z1)], [(0, 1, 2, 3)], m, mw=mw)
    if kind == "wave": L.append(([(w*(-.44+.88*i/40), .03, h*.36*math.sin(math.pi*i/40)*q.uniform(-1, 1)) for i in range(41)], .035))
    if kind == "bars":
        for i in range(6): z = h*(.36-.145*i); b(-w*.42, z-h*.035, -w*.42 + w*.84*q.uniform(.25, 1), z+h*.035)
    if kind == "warn": L += [([(-h*.34, .03, -h*.28), (h*.34, .03, -h*.28), (0, .03, h*.34), (-h*.34, .03, -h*.28)], .05)]; b(-.05, -h*.06, .05, h*.14); b(-.05, -h*.18, .05, -h*.11)
    if L: tubes("line", L, m, 4, mw)
def station(loc, yaw, col=RED, power=1, seed=1):
    place("StationConsole", loc, yaw, glow("sg", col, 4)); R = M.Translation(loc) @ M.Rotation(D(yaw+180), 4, "Z")
    for i, (x, y, z, w, h, a, k) in enumerate(((0, -1.03, 5.1, 5.1, 3.2, 0, "wave"), (4.3, -.43, 5.1, 3.4, 3.2, TURN, "bars"), (-4.3, -.43, 5.1, 3.4, 3.2, -TURN, "warn"), (0, -1.03, 7.5, 6.3, 1.2, 0, "bars"))): screen(R @ T(x, y, z) @ M.Rotation(D(a), 4, "Z"), w, h, col, k, power, seed+i)
TURN = 24.06
def hall(floor_y=(-30, 30), wall_y=15, half=20, high=20, tint=(.75, .75, .78)):
    box((0, 0, -.5), (half*2+20, 90, 1), pbr("BunkerFloor", 10, tint, .55), bevel=0); box((0, wall_y+1, high/2), (half*2+20, 1, high+6), pbr("BunkerConcrete", 12, (.5, .5, .52)), bevel=0)
    for s in (1, -1): box((s*(half+.5), 0, high/2), (1, 90, high+6), pbr("BunkerConcrete", 12, (.5, .5, .52)), bevel=0)
    for s in (1, -1):
        for y in range(-10, wall_y, 10): place("WallPanel", (s*half, y+4, 0), -90*s)
def finish(name):
    """Render, keeping the light as it is; the grade happens after."""
    R = scene.render; R.engine = "CYCLES"; c = scene.cycles; c.samples = SPP; c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"; c.max_bounces = 8; c.transparent_max_bounces = 48; c.sample_clamp_indirect = 6; c.caustics_reflective = c.caustics_refractive = False; c.volume_bounces = 0
    try:
        pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
        for dv in pr.devices: dv.use = dv.type == "METAL"
        c.device = "GPU"
    except Exception as e: print("cpu", e)
    R.threads_mode = "FIXED"; R.threads = max(1, (os.cpu_count() or 8)//2); R.resolution_x, R.resolution_y = W, H; R.resolution_percentage = int(SCALE*100); R.use_persistent_data = False
    scene.view_layers[0].use_pass_mist = True; scene.use_nodes = True; nt = scene.node_tree; nt.nodes.clear(); rl = nt.nodes.new("CompositorNodeRLayers"); f = nt.nodes.new("CompositorNodeOutputFile"); f.base_path = RAW; f.format.file_format = "OPEN_EXR"; f.format.color_depth = "16"
    f.file_slots.clear(); f.file_slots.new(name + "_img_"); f.file_slots.new(name + "_mist_"); nt.links.new(rl.outputs["Image"], f.inputs[0]); nt.links.new(rl.outputs["Mist"], f.inputs[1]); cp = nt.nodes.new("CompositorNodeComposite"); nt.links.new(rl.outputs["Image"], cp.inputs[0])
    bpy.ops.render.render()

# ================================================================ scenes. Each returns its grade
def icon():
    camera((-.4, -6.6, 4.35), (.16, 0, 4.72), 98, (0, -.6, 4.7), 5.0, roll=-5, mist=(8, 30)); world((.05, .08, .16), .25); load_crew()
    crew("ben", (-.30, 0, 0), 8, dict(STAND, Waist=(-6, 0, 3), Neck=(3, 4, 6), LeftShoulder=(20, 0, -10), RightShoulder=(20, 0, 10)), "shout", gaze=(.006, .002), open=(.066, .048), brow=(-.018, .036), mh=1.35)
    box((0, 7.4, 5), (30, .3, 20), mat("wall", (.012, .008, .012), .5), bevel=0); eon_eye((1.50, 6.9, 6.52), 1.22, 1.1, wide=2.6)
    for x in range(-8, 9, 2): box((x, 7.2, 5), (.06, .1, 20), mat("seam", (.03, .02, .03), .4), bevel=0)
    area((4.2, .6, 6.2), (0, 0, 4.7), 900, (1, .05, .03), 2.2); area((3.0, -3.2, 5.2), (0, 0, 4.7), 80, (1, .16, .08), 2)
    area((-3.6, -.8, 5.6), (0, 0, 4.6), 950, (.05, .30, 1), 2); area((.9, -6.0, 6.2), (0, 0, 4.7), 150, (.80, .88, 1), 2.5)
    sm = glow("spark", (1, .24, .05), 38)
    sparks((1.7, -.8, 3.2), 70, 5, sm, (-.3, -.1, 1), .55, (.05, .6), .013, 7, .05, 3); sparks((-2.0, .6, 6.4), 45, 4, sm, (.4, 0, -.2), .8, (.05, .6), .012, 7, .05, 5)
    return dict(exp=1.15, bloom=.09, haze=(.10, .008, .012), fog=.25, vig=.35, sat=1.12)

def hero():
    camera((0, -14.2, 3.3), (0, 0, 4.55), 32, (0, -2.4, 4.6), 2.6, mist=(15, 60)); world((.10, .05, .08), .35); load_crew(); load_props("props/props.glb", "props2/props2.glb"); hall()
    box((0, 14.6, 11), (36, .6, 17), mat("frame", (.02, .02, .022), .35, .6)); box((0, 14.2, 11), (35, .1, 16), mat("back", (.004, .006, .010), .25), bevel=0)
    world_map(T(0, 14.05, 11.2), .0475, .42); eon_eye((0, 13.6, 11.9), 3.3, 1.15, wide=3.6)
    for s in (1, -1): station((s*11.2, 7.5, 0), -s*32, RED, .8, 3+s); place("PowerColumn", (s*17.4, 11.5, 0), 0, glow("pc", AMBER, 5))
    P = dict(CROUCH, LeftHip=(20, 0, -12), LeftKnee=(-26, 0, 0), RightHip=(-6, 0, 12), RightKnee=(-14, 0, 0))
    crew("ben", (0, -2.9, 0), 0, dict(P, Waist=(-8, 6, 0), Neck=(4, -4, 4)), "tight", dict(Right=(-.95, -4.15, 3.05), Left=(.85, -4.2, 2.65)), brow=(-.022, .026))
    place("Extinguisher", mw=T(-.75, -4.45, 1.95) @ M.Rotation(D(196), 4, "Z") @ M.Rotation(D(10), 4, "Y") @ M.Scale(.85, 4), paint=dict(Body=mat("exred", srgb((226, 24, 18)), .28)))
    crew("ana", (-2.45, -2.0, 0), -22, dict(P, Neck=(4, 14, -6)), "shout", dict(Right=(-4.05, -2.75, 4.15), Left=(-1.75, -3.15, 2.8)), look=(-4.2, -12, 4.6)); wrench((-4.1, -2.85, 4.3), (6, -20, 0), .95)
    crew("kai", (2.45, -2.0, 0), 22, dict(P, Neck=(4, -14, 6)), "grit", dict(Left=(3.75, -3.1, 3.1), Right=(1.75, -3.15, 3.0)), look=(4.2, -12, 4.5))
    crew("max", (-4.75, -.5, 0), -44, dict(P, Neck=(4, 26, 4)), "tight", dict(Right=(-5.75, -1.7, 3.0), Left=(-4.7, -1.9, 3.1)), look=(-8, -11, 5))
    crew("zoe", (4.75, -.5, 0), 44, dict(P, Neck=(4, -26, -4)), "tight", dict(Right=(4.75, -1.95, 3.1), Left=(6.0, -1.35, 3.1)), look=(8, -11, 5)); place("FuelCell", (5.55, -2.0, 2.0), 20, glow("cell", (1, .55, .06), 9), .85); point((5.5, -2.9, 3.3), 40, (1, .6, .15))
    crew("lee", (-1.3, .9, .25), -8, dict(P, Neck=(4, 0, -5)), "alarm", look=(-4, -13, 8)); crew("ivy", (1.35, .9, .25), 8, dict(P, Neck=(4, 0, 5)), "tight", look=(4, -13, 8))
    box((0, .9, .12), (6, 1.8, .26), mat("step", (.05, .05, .055), .5))
    place("Drone", (-6.6, 1.5, 7.3), 22, glow("dg", RED, 22), 1.0); place("Drone", (6.8, 2.5, 7.7), -22, glow("dg", RED, 22), 1.0)
    for x in (-9, 0, 9): area((x, 9.5, 12), (x*.7, -2, 4), 1500, (1, .055, .03), 5)
    for s in (1, -1): area((s*11, 1, 8), (s*3, -2, 4), 1500, (1, .09, .04) if s > 0 else (.10, .40, 1), 3.5)
    area((-4, -13, 8), (0, -2, 4), 2000, (.90, .93, 1), 4.5); area((6, -12, 5), (0, -2, 4), 420, (1, .66, .5), 4)
    sm = glow("spark", (1, .24, .05), 38); sparks((7.6, 2, 7.6), 110, 8, sm, (-.3, -.2, .3), .7, (.05, .8), .034, 10, .06, 3); sparks((-8.0, 2, 6.2), 90, 7, sm, (.4, -.2, .4), .7, (.05, .8), .034, 10, .06, 9)
    return dict(exp=1.0, bloom=.075, haze=(.15, .012, .012), fog=.5, vig=.30, title="ROGUE", tsize=3.05, ty=-4.22)

def wrench(c, r, s=1):
    m = mat("steel", (.55, .57, .6), .25, 1); q = T(*c) @ Euler([D(a) for a in r]).to_matrix().to_4x4() @ M.Scale(s, 4)
    box((0, 0, .45), (.20, .12, 2.1), m, mw=q); box((-.19, 0, 1.72), (.2, .16, .62), m, (0, 14, 0), mw=q); box((.19, 0, 1.72), (.2, .16, .62), m, (0, -14, 0), mw=q); box((0, 0, 1.45), (.5, .16, .22), m, mw=q)
WIRES = [("red", (230, 26, 20)), ("blue", (28, 92, 240)), ("green", (24, 176, 60)), ("gold", (250, 176, 24)), ("white", (235, 235, 235))]
def seven(text, c, h, m, mw):
    """Clock digits made of bars, on the -Y side."""
    seg = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"}; w, t = h*.52, h*.13; x = c[0]
    for ch in text:
        if ch == ":": [box((x+t, c[1], c[2]+z*h), (t*1.1, .03, t*1.1), m, bevel=0, mw=mw) for z in (.2, -.2)]; x += t*3.4; continue
        for s in seg[ch]:
            px, pz, hz = dict(a=(0, .5, 1), g=(0, 0, 1), d=(0, -.5, 1), b=(.5, .25, 0), c=(.5, -.25, 0), f=(-.5, .25, 0), e=(-.5, -.25, 0))[s]
            box((x + w/2 + px*w, c[1], c[2] + pz*h), (w-t*.7, .03, t) if hz else (t, .03, h/2-t*.7), m, bevel=0, mw=mw)
        x += w + t*2.1
def bomb():
    camera((1.0, -11.9, 4.9), (1.0, 0, 3.6), 32.5, (.0, -3.2, 4.0), 2.4, roll=-2, mist=(12, 40)); world((.05, .07, .12), .3); load_crew(); load_props("props/props.glb", "props2/props2.glb"); hall(half=17)
    station((-9.0, 8, 0), 24, RED, .8, 2); station((10.5, 8.5, 0), -24, RED, .8, 6); place("WallConsole", (.6, 14.3, 0), 0, glow("wg", RED, 6))
    screen(T(.6, 13.2, 5.6) @ M.Rotation(D(180), 4, "Z"), 4.8, 3, RED, "warn", 1.0)
    place("SupplyCrateLarge", (.45, -2.7, 0), 0); place("SupplyCrateSmall", (-5.0, 1.2, 0), 25); place("SupplyCrateLarge", (6.8, 1.5, 0), -30)
    # the device: five wires, a clock and a lamp, as in the game's two-person strike
    q = T(.45, -3.0, 2.16) @ M.Rotation(D(-14), 4, "X") @ M.Scale(.90, 4); dark, olive, steel = mat("dv", (.03, .032, .036), .35, .5), mat("ol", srgb((86, 92, 60)), .5, .2, bump=.2), mat("st", (.5, .52, .55), .28, 1)
    box((0, .3, .85), (4.3, .9, 1.9), olive, bevel=.10, mw=q); box((0, -.17, .85), (4.0, .06, 1.66), dark, bevel=.02, mw=q)
    for x in (-2.02, 2.02):
        for z in (.05, 1.65): box((x, .25, z), (.3, 1.08, .3), steel, bevel=.05, mw=q)
    box((.02, -.24, 1.27), (2.3, .12, .78), mat("clk", (.012, .004, .004), .15), bevel=.03, mw=q); seven("0:07", (-.80, -.32, 1.27), .56, glow("led", (1, .035, .012), 16), q)
    box((1.60, -.26, 1.30), (.60, .16, .60), steel, bevel=.05, mw=q); obj("lamp", *ball(.22), glow("lp", (1, .05, .02), 14), True, q @ T(1.60, -.36, 1.30)); L = []
    for i, (n, c) in enumerate(WIRES):
        z = .74 - i*.155; m = mat("w" + n, srgb(c), .3, emit=srgb(c), power=.4); bow = .16 + .10*((i*2) % 3); P = [(-1.75, -.2, z), (-1.55, -.3, z), *[(-1.3+2.6*k/10, -.32 - bow*math.sin(math.pi*k/10), z + .05*math.sin(k*1.1+i)) for k in range(11)], (1.55, -.3, z), (1.75, -.2, z)]
        tubes("wire", [(P, .056)], m, 10, q); [box((s*1.76, -.22, z), (.22, .14, .12), steel, bevel=.02, mw=q) for s in (1, -1)]
    tip = q @ V((-1.02, -.62, .62)); hand = tip + V((-.80, -.22, .72))
    crew("ben", (-2.62, -2.75, 0), 50, dict(STAND, Waist=(-22, 0, 0), Neck=(-4, -4, -4), RightShoulder=(50, 0, 0), LeftShoulder=(60, 0, 4), LeftElbow=(40, 0, 0), RightElbow=(40, 0, 0)), "scared", dict(Right=hand, Left=(-1.0, -2.55, 4.15)), look=(-.2, -7.6, 3.1), gaze=(.012, -.012))
    cutters(hand, tip)
    crew("zoe", (3.75, -2.2, 0), -30, dict(STAND, Waist=(-12, 0, -4), Neck=(0, 0, 8), RightShoulder=(70, 0, 10), LeftShoulder=(60, 0, -30), LeftElbow=(60, 0, 0), RightElbow=(30, 0, 0)), "shout", dict(Right=(2.95, -3.45, 3.45), Left=(4.75, -3.2, 3.7)), look=(-1.2, -9.5, 4.4), gaze=(-.012, 0), mh=1.15)
    page(T(4.88, -3.62, 4.58) @ M.Rotation(D(-14), 4, "Z") @ M.Rotation(D(8), 4, "Y") @ M.Rotation(D(-8), 4, "X") @ M.Scale(.88, 4))
    point(q @ V((-.1, -1.3, 1.6)), 65, (1, .06, .03), .4); point(q @ V((1.6, -.9, 1.5)), 20, (1, .10, .04), .2)
    area((-8, 1.5, 8), (-2.6, -2.6, 4), 900, (.10, .42, 1), 3); area((9, 1.5, 8), (3.6, -2.2, 4), 1050, (1, .07, .03), 3); area((1.5, -11, 9.5), (.6, -2.6, 3.8), 980, (.92, .94, 1), 4); area((0, 6, 9), (0, -2.6, 4), 700, (1, .08, .04), 5)
    sm = glow("spark", (1, .24, .05), 38); sparks(q @ V((1.75, -.3, .5)), 70, 5.0, sm, (.2, -.4, .8), .6, (.03, .5), .022, 9, .05, 4)
    return dict(exp=1.08, bloom=.075, haze=(.09, .012, .016), fog=.5, vig=.32)

def ball(r, n=20, k=12):
    vs = [(r*math.sin(math.pi*j/k)*math.cos(2*math.pi*i/n), r*math.sin(math.pi*j/k)*math.sin(2*math.pi*i/n), r*math.cos(math.pi*j/k)) for j in range(k+1) for i in range(n)]
    return vs, [(j*n+i, j*n+(i+1) % n, (j+1)*n+(i+1) % n, (j+1)*n+i) for j in range(k) for i in range(n)]
def cutters(hand, tip):
    st, rd = mat("cst", (.6, .62, .65), .22, 1), mat("crd", srgb((226, 40, 24)), .4); a, b = V(hand), V(tip); d = (b-a).normalized(); s = d.cross(V((0, 1, 0))).normalized(); n = (b-a).length; p = b - d*.34
    tubes("jaw", [([p - d*.06, p + d*.14 + s*o*.13, p + d*.26 + s*o*.10, b + s*o*.03], [.08, .11, .08, .02]) for o in (1, -1)], st, 8); tubes("piv", [([p - V((0, .13, 0)), p + V((0, .13, 0))], .09)], st, 12)
    tubes("grip", [([p, p - d*.18 + s*o*.13, a + s*o*.24, a - d*.40 + s*o*.24], [.07, .085, .09, .08]) for o in (1, -1)], rd, 8)

def page(q):
    pap = mat("pap", (.92, .90, .82), .7, emit=(1, .95, .85), power=.16); box((0, 0, 0), (1.75, .025, 2.25), pap, bevel=.01, mw=q); ink = mat("ink", (.03, .03, .035), .8)
    box((0, -.02, .90), (1.4, .01, .20), mat("hd", srgb((190, 30, 22)), .7), bevel=0, mw=q)
    for i, (n, c) in enumerate(WIRES[:4]):
        z = .55 - i*.40; box((-.52, -.02, z), (.40, .012, .15), mat("pg" + n, srgb(c), .6), bevel=0, mw=q); box((.22, -.02, z+.05), (.85, .01, .055), ink, bevel=0, mw=q); box((.10, -.02, z-.07), (.62, .01, .055), ink, bevel=0, mw=q)

def water(z, m, size=(44, 36), n=(200, 160), amp=.32, wakes=(), y0=-14):
    vs, fs = [], []; nx, ny = n
    for j in range(ny+1):
        for i in range(nx+1):
            x, y = -size[0]/2 + size[0]*i/nx, y0 + size[1]*j/ny; h = amp*(mnoise.fractal(V((x*.32, y*.32, 1.7)), 1, 2, 5) + .35*math.sin(x*.7+y*.5))
            for wx, wy, a in wakes: d = math.hypot(x-wx, y-wy); h += a*math.exp(-d*.42)*math.sin(d*3.1)
            vs.append((x, y, z+h))
    for j in range(ny):
        for i in range(nx): a = j*(nx+1)+i; fs.append((a, a+1, a+nx+2, a+nx+1))
    o = obj("water", vs, fs, m, True); at = o.data.color_attributes.new("foam", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(vs):
        f = max(0, (v[2]-z)/amp - .28)*1.0
        for wx, wy, a in wakes: d = math.hypot(v[0]-wx, v[1]-wy); f += max(0, 1.25 - d/(1.9 + 3*a))*(.6+.5*math.sin(d*5))
        at.data[i].color = (f, f, f, 1)
    return o
def water_mat():
    m = mat("water", (.004, .085, .10), .05, Specular=.8); nt = m.node_tree; b = nt.nodes["Principled BSDF"]; L = nt.links.new
    v = nt.nodes.new("ShaderNodeVertexColor"); v.layer_name = "foam"; t = nt.nodes.new("ShaderNodeTexCoord"); n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 2.6; n.inputs["Detail"].default_value = 10; n.inputs["Distortion"].default_value = 1.2; L(t.outputs["Object"], n.inputs["Vector"])
    a = nt.nodes.new("ShaderNodeMath"); a.operation = "MULTIPLY_ADD"; L(v.outputs[0], a.inputs[0]); a.inputs[1].default_value = .55; q = nt.nodes.new("ShaderNodeMath"); q.operation = "SUBTRACT"; L(n.outputs[0], q.inputs[0]); q.inputs[1].default_value = .62; L(q.outputs[0], a.inputs[2])
    r = nt.nodes.new("ShaderNodeMapRange"); r.inputs[1].default_value = 0; r.inputs[2].default_value = .16; L(a.outputs[0], r.inputs[0]); mx = nt.nodes.new("ShaderNodeMixRGB"); L(r.outputs[0], mx.inputs[0]); mx.inputs[1].default_value = (.004, .10, .12, 1); mx.inputs[2].default_value = (.75, .9, .92, 1); L(mx.outputs[0], b.inputs["Base Color"])
    r2 = nt.nodes.new("ShaderNodeMapRange"); r2.inputs[3].default_value = .05; r2.inputs[4].default_value = .7; L(r.outputs[0], r2.inputs[0]); L(r2.outputs[0], b.inputs["Roughness"])
    u = nt.nodes.new("ShaderNodeBump"); u.inputs["Strength"].default_value = .35; u.inputs["Distance"].default_value = .12; L(n.outputs[0], u.inputs["Height"]); L(u.outputs[0], b.inputs["Normal"]); return m
def spray(c, dirn, speed, n, spread, r, seed, m, g=12, life=(.03, .9)): sparks(c, n, speed, m, dirn, spread, life, r, g, .045, seed)
def flood():
    camera((0, -15.0, 6.9), (0, -1, 3.45), 34, (0, -2.4, 4.4), 3.2, roll=2, mist=(14, 46)); world((.04, .10, .13), .5); load_crew(); load_props("props2/props2_water.glb", "props2/props2.glb", "props/props.glb")
    wc = pbr("WetConcrete", 11, (.62, .74, .76), .6); box((0, 13, 9), (60, 1, 24), wc, bevel=0); [box((s*19, 0, 9), (1, 60, 24), wc, bevel=0) for s in (1, -1)]
    place("WaterTank", (-9.5, 6.5, -2), 20, glow("tg", CYAN, 6)); place("PumpUnit", (9.0, 5.0, 1.0), -18, glow("pg", CYAN, 6)); place("Sluice", (0, 11.6, 2.2), 0, glow("sg", RED, 12), 1.25, skip=("GateDark", "GateBody", "GateMetal", "GateRubber")); place("GaugePanel", (-6.0, 12.3, 8.2), 0, glow("gg", RED, 10), 1.2)
    white = mat("foam", (.80, .93, .96), .25, emit=(.45, .85, 1), power=.30); depth = 1.85; red = mat("wheel", srgb((228, 26, 18)), .32, emit=(1, .03, .01), power=.15); X = 3.15
    for x in (-8, 0, 8): place("PipeStraight", (x, -4.2, 1.35), 0)
    for s in (1, -1):                                   # a wheel on top of the main, tipped to the picture; the crew haul from behind it
        N = V((0, -.42, .91)).normalized(); W0 = T(s*X, -4.2, 1.35) @ N.to_track_quat("Y", "X").to_matrix().to_4x4() @ T(0, .62, 0) @ M.Scale(1.05, 4); hub = V((0, 1.5, 0))
        place("ValveWheel", mw=W0, spin=dict(Wheel=T(*hub) @ M.Rotation(D(20+s*24), 4, "Y") @ T(*-hub)), paint=dict(Wheel=red)); c = W0 @ hub; ax = [c + (V((math.cos(t), math.sin(t), 0)) - N*N.dot(V((math.cos(t), math.sin(t), 0))))*1.42 for t in (D(0), D(180), D(35), D(145))]; rim = lambda i: ax[i] + N*.12
        P = dict(CROUCH, Waist=(-20, -s*14, -s*8), RightShoulder=(60, 0, 10), LeftShoulder=(60, 0, -10), LeftElbow=(30, 0, 0), RightElbow=(30, 0, 0))
        r, l = (rim(1), rim(2)) if s < 0 else (rim(3), rim(0))
        crew("kai" if s < 0 else "ana", (s*X, -2.55, .35), -s*10, dict(P, Neck=(8, 0, -s*8)), "grit" if s < 0 else "shout", dict(Right=r, Left=l), look=(s*.6, -12, 4.9))
        point(c + V((s*1.6, -2.0, 1.6)), 70, (1, .30, .12), .4)
    water(depth, water_mat(), wakes=((-X, -2.4, .22), (X, -2.4, .22), (0, 5.5, .8), (0, -3.9, .30)), amp=.26)
    cam = CAM; pm = puff_mat("mist", (.80, .95, 1), (.35, .75, .85, .10), .70, 3.2)
    jet((0, 11.4, 6.8), (0, 4.6, 1.9), 2.3, 2.6, 34, pm, cam, 3, 1.0); jet((-3.5, 4.4, 2), (3.5, 4.4, 2), 1.5, 1.7, 22, pm, cam, 8)
    for k in range(5): spray((-2.6+1.3*k, 11, 5.8), (0, -.8, .12), 13, 500, .13, .040, 20+k, white, 12, (.05, .75))
    spray((0, 4.6, 1.9), (0, -.25, 1), 10, 700, .55, .036, 4, white, 14)
    for k, (d, sp) in enumerate((((-.13, .05, 1), 9.5), ((.15, .1, 1), 9.0), ((.02, .2, 1), 10.5))):    # the main splitting between them
        o = V((k*.35-.35, -4.25, 2.1)); spray(o, d, sp, 800, .10, .026, 30+k, white, 12, (.01, 1.1)); u = V(d).normalized(); jet(o, o + u*3.2, .20, .85, 14, pm, cam, 40+k, .3)
    for s in (1, -1): spray((s*X*1.3, -3.4, depth), (s*.3, -.5, 1), 5, 260, .6, .026, 50+s, white, 12, (.03, .7))
    area((0, 9.5, 13.5), (0, -2, 4), 2400, (.32, .86, 1), 6); area((-12, 1, 10), (-3, -2.5, 4.4), 1400, (.2, .75, 1), 3); area((12, 1, 10), (3, -2.5, 4.4), 1600, (1, .13, .05), 3); area((0, -13, 11), (0, -2.5, 4.2), 1700, (.88, .95, 1), 5)
    point((0, 9.6, 11.6), 500, (1, .10, .05), .5)
    return dict(exp=1.05, bloom=.06, haze=(.02, .13, .17), fog=.5, vig=.28)

def fire_():
    camera((1.0, -13.8, 3.6), (.2, 0, 4.35), 34, (1.6, -2.6, 4.4), 2.6, roll=-3, mist=(12, 46)); world((.07, .06, .09), .35); load_crew(); load_props("props/props.glb", "props2/props2.glb"); hall(half=18)
    for i, x in enumerate((-13, -8.6, 7.6, 12)): place("ServerRack", (x, 9.5, 0), 0, glow("rg", RED, 8))
    station((0, 9, 0), 0, RED, .8, 5); place("SupplyCrateLarge", (-6.8, 2.6, 0), 30); place("SupplyCrateSmall", (-8.6, .5, 0), -20)
    cam = CAM
    fire((-4.9, -.2, 0), 3.6, 5.4, cam, 7, 2, 700); fire((-7.4, 1.6, 0), 4.2, 7.8, cam, 7, 5, 800); fire((-2.6, 4.4, 0), 3.4, 4.6, cam, 5, 9, 400); fire((8.6, 4.6, 0), 3.6, 5.6, cam, 5, 12, 700); fire((-6.2, -4.6, 0), 2.4, 2.9, cam, 4, 21, 250)
    # the extinguisher: its nozzle is at (0, .55, 1.9) in its own file, pointing +Y
    noz = V((.10, -3.95, 3.35)); d = (V((-4.7, -1.4, 2.0)) - noz).normalized(); R = d.to_track_quat("Y", "Z").to_matrix().to_4x4(); E = T(*noz) @ R @ M.Rotation(D(10), 4, "X") @ T(0, -.58, -1.88)
    place("Extinguisher", mw=E, paint=dict(Body=mat("exred", srgb((226, 24, 18)), .28)))
    crew("ana", (1.95, -2.75, 0), -38, dict(CROUCH, Waist=(-12, 0, 6), RightShoulder=(40, 0, 8), LeftShoulder=(40, 0, -8), RightElbow=(40, 0, 0), LeftElbow=(40, 0, 0)), "grit", dict(Right=E @ V((-.1, -.50, 1.95)), Left=E @ V((-.42, .05, .55))), look=(-3.0, -10.5, 3.7), gaze=(-.012, 0))
    pm = puff_mat("spray", (.80, .84, .88), (.6, .75, 1, .04), .42, 2.4); jet(noz + d*.25, noz + d*4.8, .14, 1.35, 60, pm, cam, 3, .1); wh = mat("pow", (.95, .97, 1), .6, emit=(.8, .9, 1), power=.4); sparks(noz + d*.1, 900, 11, wh, d, .10, (.01, .45), .022, 3, .05, 6)
    crew("ivy", (5.2, -1.2, 0), -6, dict(CROUCH, Waist=(-16, 0, -8), Neck=(10, 0, 8), RightShoulder=(120, 0, 10), LeftShoulder=(60, 0, -20)), "alarm", dict(Right=(3.85, -2.1, 4.75), Left=(6.4, -2.3, 3.2)), look=(4.0, -9.5, 5.0)); wrench((3.85, -2.15, 4.85), (4, -24, 0), .9)
    g = glow("dg", RED, 24)
    for loc, r, s in (((3.25, -3.9, 6.35), (10, 10, 186), .72), ((-1.5, 1.6, 7.2), (12, -14, 196), 1.05), ((7.4, 3.0, 7.4), (10, 14, 160), 1.0), ((-5.6, 5.5, 9.4), (8, 10, 205), 1.0)):
        q = T(*loc) @ Euler([D(a) for a in r]).to_matrix().to_4x4() @ M.Scale(s, 4); place("Drone", mw=q, glow_to=g); point(q @ V((0, 1.5, .8)), 35, (1, .05, .03), .12)
    area((-8, 3, 6), (0, -2, 4), 1300, (1, .30, .07), 4); area((10, 1, 9), (3, -2, 4.4), 1500, (.12, .42, 1), 3); area((3.5, -13, 8), (2.4, -2, 3.9), 850, (.88, .93, 1), 4); area((2, 7, 11), (2, -2, 4), 1100, (1, .16, .06), 5)
    sm = glow("spark", (1, .24, .05), 38); sparks((-5.4, -1, 2), 200, 8, sm, (.25, -.1, 1), .5, (.1, 1.1), .034, 2, .05, 3); sparks((3.3, -3.6, 6.2), 60, 6, sm, (.2, .2, -.2), .9, (.03, .4), .024, 9, .05, 8)
    return dict(exp=1.0, bloom=.065, haze=(.17, .036, .012), fog=.5, vig=.28)

def core():
    camera((-.9, -13.6, 3.0), (.1, 0, 3.75), 34, (-1.2, -3.2, 4.4), 2.6, roll=3, mist=(12, 50)); world((.06, .05, .10), .35); load_crew(); load_props("props/props.glb", "props2/props2.glb"); hall(half=15, wall_y=22, high=16)
    for s in (1, -1):
        for i in range(6): place("ServerRack", (s*(8.5 + .25*i), 1.0 + i*4.1, 0), -s*78, glow("rg", RED, 9))
    for y in (9, 16): place("CeilingLight", (-1, y, 14.6), 0, glow("cl", (1, .10, .05), 5))
    place("ServerDoor", (-2.6, 21.3, 0), 0, glow("sd", RED, 14), .85); eon_eye((-2.6, 20.9, 12.2), 2.2, 1.0, wide=2.6)
    place("ServerCore", mw=T(5.5, -1.2, -.3) @ M.Rotation(D(188), 4, "Z"), glow_to=glow("cg", RED, 22), paint=dict(Core=glow("cc", (1, .13, .07), 4.2)))
    # the drive, standing out of the core on its rails
    dv = T(1.75, -3.8, 3.85) @ M.Rotation(D(-16), 4, "Z") @ M.Scale(1.05, 4); st, dk = mat("dst", (.5, .52, .56), .25, 1), mat("ddk", (.03, .034, .04), .3, .4)
    box((.55, 0, 0), (1.9, .95, .72), dk, bevel=.06, mw=dv); box((-.42, 0, 0), (.14, 1.1, .88), st, bevel=.04, mw=dv); cy = glow("dcy", (.05, .75, 1), 14)
    for z in (-.20, .0, .20): box((.5, -.485, z), (1.3, .03, .06), cy, bevel=0, mw=dv)
    box((-.51, .30, 0), (.04, .16, .50), cy, bevel=0, mw=dv); tubes("hnd", [([(-.45, -.34, .28), (-.90, -.34, .28), (-.90, -.34, -.28), (-.45, -.34, -.28)], .07)], st, 8, dv)
    for z in (-.48, .48): box((1.7, 0, z), (2.8, .5, .10), st, bevel=.02, mw=dv)
    point(dv @ V((-.7, -1.1, .3)), 110, (.10, .75, 1), .3)
    crew("dan", (-1.25, -3.1, .45), 52, dict(RUN, Root=(-12, 0, 0), Waist=(-10, -10, 0), LeftShoulder=(88, 0, 10), LeftElbow=(14, 0, 0), RightShoulder=(-55, 0, 14), RightElbow=(70, 0, 0), RightHip=(66, 0, 0), RightKnee=(-80, 0, 0), LeftHip=(-34, 0, 0), LeftKnee=(-50, 0, 0)), "grit", dict(Left=dv @ V((-1.10, -.36, .02))), look=(1.9, -9.5, 4.3), gaze=(.012, -.003))
    crew("max", (-5.0, 1.6, .35), 24, dict(RUN, LeftShoulder=(60, 0, -6), LeftElbow=(70, 0, 0), RightShoulder=(-50, 0, 10)), "shout", look=(-2.5, -10, 4.6))
    for y, x in ((9, -4.4), (8, 1.4)): place("Drone", (x, y, 8.0), 8 if x < 0 else -14, glow("dg", RED, 26), 1.0)
    area((-8, 1, 9), (-1.5, -3, 4), 1400, (.12, .45, 1), 3.5); area((3.4, 2.5, 7), (-1.6, -3, 4.2), 1300, (1, .08, .035), 3); area((-4, -13, 7), (-1, -3, 3.6), 1300, (.90, .94, 1), 4); area((-1, 14, 13), (-1, 4, 2), 2000, (1, .06, .03), 6); point((5.4, -6.8, 6.5), 170, (1, .13, .06), .8)
    sm = glow("spark", (1, .24, .05), 38); sparks((2.6, -4.6, 4.6), 130, 6.5, sm, (-.3, -.4, .7), .7, (.03, .6), .026, 9, .05, 4); sparks((5.2, -5.6, 7.4), 80, 6, sm, (-.3, -.5, .1), .8, (.03, .8), .026, 9, .05, 5)
    return dict(exp=1.0, bloom=.07, haze=(.13, .013, .022), fog=.5, vig=.30)

# ================================================================ grade
def pixels(path):
    im = bpy.data.images.load(path, check_existing=False); w, h = im.size; a = np.empty(w*h*4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); return a.reshape(h, w, 4)
def save(path, a):
    h, w = a.shape[:2]; im = bpy.data.images.new("o", w, h, alpha=False); b = np.ones((h, w, 4), np.float32); b[..., :3] = np.clip(a, 0, 1); im.pixels.foreach_set(b.ravel()); im.filepath_raw = path; im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
def blur(a, s):
    h, w = a.shape[:2]; p = int(min(3*s, h//2)); b = np.pad(a, ((p, p), (p, p)) + ((0, 0),)*(a.ndim-2), mode="edge"); H_, W_ = b.shape[:2]
    g = np.exp(-2*(math.pi*s)**2*(np.fft.fftfreq(H_)[:, None]**2 + np.fft.rfftfreq(W_)[None]**2)); g = g[..., None] if a.ndim == 3 else g
    return np.fft.irfft2(np.fft.rfft2(b, axes=(0, 1))*g, s=(H_, W_), axes=(0, 1))[p:p+h, p:p+w].astype(np.float32)
def small(a, k): h, w = a.shape[0]//k*k, a.shape[1]//k*k; return a[:h, :w].reshape(h//k, k, w//k, k, -1).mean((1, 3))
def title_mask(text, w, h, size, y):
    start(); c = bpy.data.curves.new("t", "FONT"); c.body = text; c.font = bpy.data.fonts.load("/System/Library/Fonts/Supplemental/Arial Black.ttf"); c.align_x = "CENTER"; c.size = size; c.space_character = .98; o = bpy.data.objects.new("t", c); scene.collection.objects.link(o); o.data.materials.append(glow("w", (1, 1, 1), 1)); o.location = (0, y, 0); o.scale = (1.02, 1.12, 1)
    k = bpy.data.objects.new("c", bpy.data.cameras.new("c")); scene.collection.objects.link(k); scene.camera = k; k.location = (0, 0, 5); k.data.type = "ORTHO"; k.data.ortho_scale = 16; R = scene.render; R.engine = "CYCLES"; scene.cycles.samples = 24; scene.cycles.device = "CPU"; R.threads_mode = "FIXED"; R.threads = 4; R.resolution_x, R.resolution_y = w, h; R.film_transparent = True; scene.view_settings.view_transform = "Raw"; R.filepath = os.path.join(RAW, "title.png"); bpy.ops.render.render(write_still=True); return pixels(R.filepath)[..., 3]
def grade(name, G):
    a = pixels(os.path.join(RAW, name + "_img_0001.exr"))[..., :3]; mist = pixels(os.path.join(RAW, name + "_mist_0001.exr"))[..., :1]; h, w = a.shape[:2]; u = h/1080
    a = np.nan_to_num(a); m = np.clip(mist, 0, 1)*G["fog"]; gy = np.linspace(1.15, .75, h)[:, None, None]; a = a*(1-m*.65) + np.array(G["haze"], np.float32)*m*gy
    hot = np.minimum(np.maximum(a - .8, 0), 14); a = a + G["bloom"]*(blur(hot, 6*u)*.9 + blur(hot, 22*u)*.8 + blur(hot, 80*u)*1.0)
    a *= G["exp"]
    if G.get("title"):
        t = title_mask(G["title"], w, h, G.get("tsize", 3.7), G.get("ty", -4.15)); t0 = t.copy()
        for y0, y1, dx in ((.115, .135, .012), (.165, .178, -.010)): t[int(y0*h):int(y1*h)] = np.roll(t[int(y0*h):int(y1*h)], int(dx*w), 1)      # EON's cuts
        rows = np.where(t.max(1) > .5)[0]; lo, hi = rows[0], rows[-1]; v = np.clip((np.arange(h)-lo)/(hi-lo), 0, 1)[:, None, None]
        shade = blur(t, 34*u); a *= (1 - .80*np.clip(shade*1.8, 0, 1))[..., None]; a *= 1 - .35*np.clip(1-np.arange(h)/h/.30, 0, 1)[:, None, None]
        edge = np.clip(blur(t, 5*u)*3.2, 0, 1); a = a*(1-edge[..., None]) + edge[..., None]*np.array([.012, .003, .004])
        a += (np.clip(blur(t, 16*u)-t*.5, 0, 1)*1.0 + blur(t, 46*u)*.5)[..., None]*np.array([1.5, .05, .02])
        face_ = np.array([1.0, .10, .05])*(1-v)**1.2*2.2 + np.array([1.0, .93, .88])*v**.8*2.6; a = a*(1-t[..., None]) + face_*t[..., None]
    lum = a@np.array([.2126, .7152, .0722], np.float32); a = np.maximum(lum[..., None] + (a-lum[..., None])*G.get("sat", 1.10), 0)
    # filmic curve per channel, with a touch of the brightest channel's roll-off so reds go hot instead of flat
    f = lambda x: (x*(2.51*x+.03))/(x*(2.43*x+.59)+.14); pk = a.max(2, keepdims=True); a = a + np.maximum(pk-1.6, 0)*np.array([0, .034, .028]); a = f(a*.82)
    yy, xx = np.mgrid[-1:1:h*1j, -1:1:w*1j]; a *= (1 - G["vig"]*np.clip((xx**2*.75+yy**2*.75)-.35, 0, 1))[..., None]
    a = np.clip(a, 0, 1)**(1/2.2); a = np.clip(a + .10*(a-.5)*(1-np.abs(2*a-1)), 0, 1)
    a = np.clip(a + (a-blur(a.astype(np.float32), 1.4*u))*.35, 0, 1); return a
fn = dict(icon=icon, hero=hero, bomb=bomb, flood=flood, fire=fire_, core=core)[NAME]
import json, time
gp = os.path.join(RAW, NAME + "_grade.json"); t0 = time.time()
if "post" not in ARGS: start(); G = fn(); json.dump(G, open(gp, "w")); print("built", round(time.time()-t0)); finish(NAME)
else: G = json.load(open(gp))
for a_ in ARGS:
    if a_.startswith("g."): k, v = a_[2:].split("="); G[k] = float(v)
out = grade(NAME, G); save(os.path.join(OUTDIR, FILES[NAME] + ".png"), out); print("saved", FILES[NAME], "in", round(time.time()-t0), "s")
if NAME == "icon" and out.shape[0] == 1024: save(os.path.join(OUTDIR, "icon.png"), small(out, 2))
k = max(1, out.shape[0]//(64 if NAME == "icon" else 150)); save(os.path.join(RAW, NAME + "_small.png"), small(out, k))
