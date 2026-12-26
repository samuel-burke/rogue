"""The town's vehicles, baked like the others: see assets/vehicles/build_vehicles.py, patrol.py draws them.

Run: tools/blender.sh -b -P assets/patrol/build_patrol.py -- [bake] [render] [views=scout_front] [spp=24] [wide=900]
"""
import bpy, bmesh, json, math, os, sys
from collections import defaultdict
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, "..", "vehicles"), os.path.join(HERE, "..", "kit")]
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
opt = lambda k, d=None: next((a[len(k) + 1:].split(",") for a in ARGS if a.startswith(k + "=")), d)
ALL = ["patrol"]
SETS = opt("set", ALL)
if "car" not in SETS: bpy.ops.wm.read_factory_settings(use_empty=True)
import shapes, bake
from shapes import *
mine = {}
for name in ALL:                                    # the car first: it opens a file
    if name in SETS:
        n = len(ORDER)
        try: __import__(name)
        except Exception:                           # the other sets still show while one is being drawn
            if "bake" in ARGS: raise
            import traceback; traceback.print_exc()
        for p in ORDER[n:]: mine[p] = name
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ================================================================ what things are made of
P_, ST, RU = bake.paint, bake.steel, bake.rubber
def cloth(col, **k): return dict(P_(col, wear=0, rust=0, rough=.92, bump=1.1, dirt=.6), **k)
def dead(look, much=.85): return bake.driven(look, 0, 2.6, much)
CARL = dict(
    White=bake.driven(P_((.60, .61, .63), wear=.04, dirt=.22, rough=.20, rust=0, bump=.12, edge=.02, under=(.30, .30, .31)), 0, 1.8, .45),
    Sill=bake.driven(P_((.02, .021, .024), wear=.1, dirt=.4, rough=.45, rust=0, bump=.4, edge=.02), 0, 1.2, .38),
    Black=bake.driven(P_((.017, .018, .020), wear=.12, dirt=.35, rough=.42, rust=0, bump=.35, edge=.02, under=(.09, .09, .09)), 0, 1.0, .30),
    Slot=P_((.008, .008, .009), wear=0, dirt=.1, rough=.7, rust=0, bump=.1), Gap=P_((.006, .006, .007), wear=0, dirt=.2, rough=.8, rust=0, bump=.1), Under=bake.driven(P_((.025, .025, .026), wear=.2, dirt=.8, rough=.8, rust=0), 0, .9, .75),
    Titan=ST((.36, .27, .20), rough=.30, dirt=.55, rust=.1, bump=.3), Alloy=ST((.50, .50, .52), rough=.32, dirt=.35, rust=0, bump=.25, edge=.02),
    Cabin=P_((.022, .023, .026), wear=.06, dirt=.12, rough=.68, rust=0, bump=.7, under=(.10, .10, .10), edge=.02),
    Seat=P_((.40, .39, .37), wear=.08, dirt=.30, rough=.62, rust=0, bump=.7, under=(.26, .25, .23), edge=.03),
    SeatDark=P_((.075, .076, .080), wear=.12, dirt=.4, rough=.75, rust=0, bump=.9, under=(.16, .16, .16)), Stitch=P_((.18, .175, .165), wear=0, dirt=.5, rough=.8, rust=0),
    Belt=cloth((.030, .030, .033), dirt=.3), Mat=P_((.014, .014, .015), wear=.12, dirt=.35, rough=.88, rust=0, under=(.12, .10, .08)),
    Screen=P_((.008, .012, .018), wear=0, dirt=.12, rough=.12, rust=0, bump=.05), Pixel=P_((.25, .62, .75), wear=0, dirt=0, rough=.3, rust=0), Red=P_((.45, .03, .02), wear=.05, dirt=.2, rough=.35, rust=0),
    Amber=P_((.62, .22, .02), wear=0, dirt=.2, rough=.2, rust=0), Plate=P_((.50, .50, .47), wear=.1, dirt=.4, rough=.4, rust=0),
    Tyre=bake.driven(RU((.017, .017, .018), dirt=.35), 0, 2.6, .12), Letter=RU((.040, .040, .042), dirt=.5), Rim=bake.driven(P_((.040, .042, .047), wear=.35, dirt=.45, rough=.30, metal=.6, rust=0, bump=.25, edge=.02, under=(.42, .42, .43)), 0, 2.6, .10),
    Disc=ST((.34, .33, .32), rough=.28, dirt=.35, rust=.4, bump=.3))
OLIVE = (.082, .094, .052)
TRUCKL = dict(
    Olive=bake.driven(P_(OLIVE, wear=.42, dirt=.55, rough=.62, rust=.35, bump=.6, edge=.035, under=(.23, .22, .19)), 0, 3.6, .62),
    Lid=bake.driven(P_((.066, .076, .043), wear=.5, dirt=.6, rough=.62, rust=.35, edge=.03), 0, 3.6, .5),
    Dark=bake.driven(P_((.022, .023, .025), wear=.35, dirt=.6, rough=.62, rust=.5, edge=.03, under=(.20, .19, .18)), 0, 3.0, .7),
    Steel=bake.driven(ST((.30, .30, .30), rough=.42, dirt=.6, rust=.5), 0, 3.0, .5), Hole=P_((.007, .007, .008), wear=0, dirt=.2, rough=.9, rust=0, bump=.1),
    Tyre=bake.driven(RU((.022, .022, .023), dirt=.7), 0, 5.0, .42), Rubber=bake.driven(RU((.024, .024, .025), dirt=.6), 0, 3.6, .6), Letter=RU((.045, .045, .045)),
    Tarp=bake.driven(cloth((.115, .108, .066), bump=1.4, dirt=.75), 2.6, 7.4, .38), Strap=cloth((.17, .135, .085)), Bow=cloth((.050, .047, .032)), Pad=cloth((.085, .077, .050), dirt=.7), Plank=bake.wood((.20, .145, .088), dirt=.7),
    Lamp=P_((.42, .42, .41), wear=0, dirt=.35, rough=.18, metal=.5, rust=0, bump=.1), Amber=P_((.55, .19, .02), wear=0, dirt=.35, rough=.22, rust=0), Red=P_((.30, .02, .015), wear=0, dirt=.35, rough=.22, rust=0),
    Dial=P_((.50, .49, .44), wear=0, dirt=.3, rough=.3, rust=0), Pane=P_((.010, .013, .014), wear=0, dirt=.95, rough=.14, rust=0, bump=.15),
    Eon=bake.driven(P_((.043, .047, .046), wear=.38, dirt=.55, rough=.52, metal=.15, rust=.2, bump=.6, edge=.05, seams=0, under=(.30, .30, .30)), 0, 5.0, .55),
    EonPlate=bake.driven(P_((.070, .076, .074), wear=.42, dirt=.6, rough=.55, metal=.15, rust=.25, bump=.7, edge=.05, under=(.32, .32, .32)), 0, 5.5, .5),
    Coat=dead(P_((.62, .62, .62), wear=.55, dirt=.8, rough=.55, rust=.9, bump=.6, edge=.05, under=(.34, .24, .19)), .75),
    Bumper=dead(P_((.040, .041, .043), wear=.3, dirt=.8, rough=.75, rust=0, under=(.10, .10, .10))), Chrome=dead(ST((.42, .42, .42), rough=.35, dirt=.7, rust=.7), .6), Lens=P_((.40, .39, .35), wear=0, dirt=.7, rough=.25, rust=0, bump=.2))
TRUCKL.update(Metal=TRUCKL["Steel"], Accent=TRUCKL["Strap"], Body=TRUCKL["Olive"])          # what the tools of shapes.py call them
ATLAS = {"Patrol": ("patrol",)}
# Outside the atlases: what light goes through or comes from.
PLAIN = {"Alert": ("Neon", [255, 70, 40], 0), "Warm": ("Neon", [255, 150, 60], 0), "Amberlight": ("Neon", [255, 170, 70], 0), "Pixel": ("Neon", [110, 210, 235], 0), "CarShell_Glass": ("SmoothPlastic", [39, 30, 22], .3), "Glass": ("SmoothPlastic", [24, 34, 40], .35), "LightsFront": ("Neon", [237, 247, 255], 0), "LightsRear": ("Neon", [255, 39, 25], 0),
         "Glow": ("Neon", [255, 236, 200], 0), "Tail": ("Neon", [150, 30, 24], 0), "Slit": ("Neon", [255, 50, 30], 0)}
def plain(prop, layer):
    if layer == "Glass" and prop.startswith("Car"): return PLAIN["CarShell_Glass"]
    return PLAIN.get(layer)
TRUCKL.update(
    Night=bake.driven(P_((.040, .050, .062), wear=.24, dirt=.14, rough=.50, metal=0.15, rust=.2, bump=.45, edge=.035, under=(.26, .28, .30)), 0, 3.0, .22),
    Field=bake.driven(P_((.090, .104, .060), wear=0.36, dirt=.55, rough=.50, metal=0.05, rust=.2, bump=.45, edge=.035, under=(.24, .23, .19)), 0, 4.2, .5),
    Ash=bake.driven(P_((.150, .160, .150), wear=0.36, dirt=.55, rough=.50, metal=0.05, rust=.2, bump=.45, edge=.035, under=(.33, .33, .32)), 0, 4.2, .5),
    Bronze=bake.driven(P_((.105, .074, .050), wear=.26, dirt=.30, rough=.42, metal=.25, rust=.1, bump=.4, edge=.03, under=(.30, .27, .24)), 0, 4.0, .35),
    Dust=bake.driven(P_((.215, .180, .120), wear=0.30, dirt=.55, rough=.50, metal=0.05, rust=.2, bump=.45, edge=.035, under=(.36, .34, .30)), 0, 4.2, .5),
    Plate2=bake.driven(P_((.050, .054, .057), wear=.42, dirt=.28, rough=.50, metal=.2, rust=.15, bump=.5, edge=.04, under=(.36, .36, .36)), 0, 3.4, .3),
    Case=bake.driven(P_((.085, .094, .060), wear=.5, dirt=.6, rough=.6, rust=.3, edge=.04), 0, 5, .5),
    Tyre=P_((.030, .030, .031), wear=.1, dirt=.3, rough=.82, metal=0, bump=.5), Pad=CARL["SeatDark"], Screen=CARL["Screen"])
CLOTHES = {**TRUCKL, **CARL}

# ================================================================ meshes
def buried(q, f, others):
    """True if one other solid covers the whole face."""
    n = (q.p[f[1]] - q.p[f[0]]).cross(q.p[f[2]] - q.p[f[1]])
    if n.length < 1e-10: n = q.n[f[0]].copy()
    n.normalize(); pts = [q.p[i] + n * .0015 for i in f]
    return any(o is not q and o.planes and all((p - a).dot(m) < 2e-4 for m, a in o.planes for p in pts) for o in others)
MATS = {}
def material(layer, prop):
    kind = plain(prop, layer); key = layer if not kind else f"{layer}_plain_{'car' if prop.startswith('Car') else 'x'}"
    if key in MATS: return MATS[key]
    m = MATS[key] = bpy.data.materials.new(key); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"].inputs
    if kind:
        c = tuple((v / 255) ** 2.2 for v in kind[1]); b["Roughness"].default_value = .05 if kind[2] else .4
        if kind[0] == "Neon": b["Emission"].default_value = (*c, 1); b["Emission Strength"].default_value = 3
        if kind[2]: b["Alpha"].default_value = 1 - kind[2]; m.blend_method = "BLEND"
    else:
        L = (CARL if mine[prop] == "car" else TRUCKL).get(layer) or (print("NO LOOK", prop, layer) or TRUCKL["Dark"]); c = L["col"]; b["Metallic"].default_value = L["metal"]; b["Roughness"].default_value = L["rough"]
    b["Base Color"].default_value = (*c, 1); m.diffuse_color = (*c, 1); return m
def make(name, prop, prims, others):
    P, N, F, I, layers = [], [], [], [], []
    for q in prims:
        near = [o for o in others if o is not q and all(o.lo[k] <= q.hi[k] + .01 and o.hi[k] >= q.lo[k] - .01 for k in range(3))]
        ids = {}; keep = [f for f in q.f if q.high or not buried(q, f, near)]
        if q.layer not in layers: layers.append(q.layer)
        for f in keep:
            g = []
            for i in f:
                key = (tuple(round(c, 4) for c in q.p[i]), tuple(round(c, 3) for c in q.n[i]))
                if key not in ids: ids[key] = len(P); P.append(q.p[i]); N.append(q.n[i])
                if ids[key] not in g: g.append(ids[key])
            if len(g) > 2: F.append(g); I.append(layers.index(q.layer))
    me = bpy.data.meshes.new(name); me.from_pydata([to_bl(p) for p in P], [], F); me.polygons.foreach_set("material_index", I); me.update()
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], quad_method="BEAUTY", ngon_method="BEAUTY"); bm.to_mesh(me); bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons)); me.use_auto_smooth = True; me.auto_smooth_angle = PI
    me.normals_split_custom_set_from_vertices([to_bl(n) for n in N])
    for l in layers: me.materials.append(material(l, prop))
    o = bpy.data.objects.new(name, me); scene.collection.objects.link(o)
    assert P, ("buried", name)
    G = [V((-p.x, p.y, -p.z)) for p in P]; lo = [min(p[k] for p in G) for k in range(3)]; hi = [max(p[k] for p in G) for k in range(3)]
    return o, dict(triangles=sum(len(f.vertices) - 2 for f in me.polygons), size=[round(b - a, 4) for a, b in zip(lo, hi)], center=[round((a + b) / 2, 4) for a, b in zip(lo, hi)])
info, OBJ, HI, STAGE = {}, {}, {}, {}
shift = {}
for prop in ORDER:
    data = PROPS[prop]; ex = data["info"]; meshes = {}; low, high = defaultdict(list), defaultdict(list)
    into = lambda l: l if plain(prop, l) else ex.get("mesh", {}).get(l, ex.get("default", "Body"))
    for q in data["prims"]: (high if q.high else low)[into(q.layer)].append(q)
    solid_ = [q for q in data["prims"] if not q.high]
    for l, prims in low.items():
        name = f"{prop}_{l}" if l != "-" else prop; o, d = make(name, prop, prims, solid_); kind = plain(prop, l)
        meshes[name] = dict(d, material=kind[0], color=kind[1], **({"transparency": kind[2]} if kind[2] else {}), plain=True) if kind else dict(d, material="SmoothPlastic", color=[163, 162, 165], atlas=next(a for a, s in ATLAS.items() if mine[prop] in s))
        OBJ[name] = o
        if high.get(l): HI[name] = make(name + "_high", prop, high.pop(l), [])[0]
    assert not high, (prop, "baked onto nothing", list(high))
    lo = [min(m["center"][k] - m["size"][k] / 2 for m in meshes.values()) for k in range(3)]; hi = [max(m["center"][k] + m["size"][k] / 2 for m in meshes.values()) for k in range(3)]
    turn = lambda p: [round(-p[0], 4) + 0, round(p[1], 4), round(-p[2], 4) + 0]
    info[prop] = dict(triangles=sum(m["triangles"] for m in meshes.values()), size=[round(b - a, 3) for a, b in zip(lo, hi)], low=[round(a, 3) for a in lo], high=[round(a, 3) for a in hi], **{k: v for k, v in ex.items() if k not in ("mesh", "default", "stage")}, meshes=meshes)
    STAGE[prop] = ex.get("stage", (0, 0, 0))
    print(f"{prop:16s} {info[prop]['triangles']:6d} tris  size {info[prop]['size']}  low {info[prop]['low']}  " + " ".join(f"{k.split('_')[-1]}:{m['triangles']}" for k, m in meshes.items()), flush=True)
# Whatever is another mesh again.
def again(prop, meshes, **ex):
    """meshes: [(name, of, size or None, centre, half round)]"""
    out = {}
    for name, of, size, centre, half in meshes:
        d = next(p["meshes"][of] for p in info.values() if of in p["meshes"] and "of" not in p["meshes"][of])
        out[name] = {**{k: v for k, v in d.items() if k != "triangles"}, "of": of, "size": size or d["size"], "center": centre if centre is not None else d["center"], **({"turn": True} if half else {})}
    info[prop] = dict(triangles=0, **ex, meshes=out)
if "car" in SETS:
    w = info.pop("Wheel"); own = w["meshes"]["Wheel_Tyre"]; info["Wheel"] = w
    again("CarWheels", [(f"Wheel{a}{b}", "Wheel_Tyre", [.86, 2.54, 2.54] if a == "F" else [1.06, 2.70, 2.70], [(-1 if b == "L" else 1) * (3.38 if a == "F" else 3.40), -.33 if a == "F" else -.25, -5.1 if a == "F" else 4.6], b == "R") for a in "FR" for b in "LR"], note="The four wheels, hub in the middle.")
if "truck" in SETS:
    t = info["TruckWheel"]["meshes"]["TruckWheel_Rubber"]; L = []
    for p in ("TruckBody", "TruckCab", "TruckDoorL", "TruckDoorR", "TruckTailgate"):
        for n in info[p]["meshes"]:
            if n not in ("TruckCab_Glow",): L.append((f"ArmyTruck_{n.split('_')[1]}#{p}", n, None, None, False))
    for i, (x, z) in enumerate((x, z) for x in (-3.2, 3.2) for z in (-5.7, 3.5, 6.9)): L.append((f"ArmyTruck_Rubber#{i}", "TruckWheel_Rubber", None, [x, 1.5, z], x > 0))
    again("ArmyTruck", L, game="src/server/Outside.luau truck, src/server/Convoy.luau", note="The parked one, and EON's: the pieces of the crew's truck, all shut. Nothing of its own to upload.")
total = sum(p["triangles"] for p in info.values()); real = [n for p in info.values() for n, m in p["meshes"].items() if "of" not in m]
print("TOTAL", total, "triangles in", len(real), "meshes")

# ================================================================ bake
from mathutils import Matrix
place = lambda prop: V((-STAGE[prop][0], STAGE[prop][2], STAGE[prop][1]))    # Blender's axes
prop_of = lambda n: n.split("_")[0]
for n, o in list(OBJ.items()) + [(n, h) for n, h in HI.items()]: o.location = place(prop_of(n))
if "bake" in ARGS:
    C = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    for a, sets in ATLAS.items():
        if not set(sets) & set(SETS): continue
        for n, o in {**OBJ, **{k + "_high": h for k, h in HI.items()}}.items(): o.hide_render = mine[prop_of(n)] not in sets
        group = [o for n, o in OBJ.items() if mine[prop_of(n)] in sets and not plain(prop_of(n), n.split("_")[-1])]
        words = [(t, Matrix.Translation(place(p)) @ C @ f, tall, col) for p, t, f, tall, col in WORDS if mine[p] in sets]
        looks = CARL if a == "Car" else TRUCKL
        weight = {}
        for o in group:
            p = prop_of(o.name); weight[o.name] = PROPS[p]["info"].get("room", {}).get(o.name.split("_")[-1], 1.)
        bake.atlas(group, looks, HERE, a, size=int(opt("size", ["2048"])[0]), highs={n: [h] for n, h in HI.items() if mine[prop_of(n)] in sets}, fine=2, reach=.07 if a == "Car" else .09, decals=words, samples=int(opt("bakespp", ["6"])[0]), margin=6, weight=weight)
        for o in group:                                              # one material, one piece in the file
            m = bpy.data.materials[a]; o.data.materials.clear(); o.data.materials.append(m); o.data.polygons.foreach_set("material_index", [0] * len(o.data.polygons)); o.data.update()
    for o in OBJ.values(): o.hide_render = False
    if set(SETS) == set(ALL):
        for o in OBJ.values(): o.location = (0, 0, 0)
        bpy.ops.object.select_all(action="DESELECT")
        for o in OBJ.values(): o.select_set(True)
        glb = os.path.join(HERE, "patrol.glb")
        for kind in ("AUTO", "JPEG"):                                # an upload may have 20 MB
            bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_tangents=False, export_image_format=kind)
            print("GLB", kind, round(os.path.getsize(glb) / 1e6, 1), "MB", flush=True)
            if os.path.getsize(glb) < 19e6: break
        json.dump(dict(convention="As assets/tower/parts.json: studs, Roblox axes, front -Z, a mesh goes at vehicleCFrame * CFrame.new(center). The car is in the space of its chassis centre (Car.luau), the rest in the space of the floor under the middle. Everything is where it sits when shut. hinge: CFrame.new(pivot) * CFrame.fromAxisAngle(axis, rad(degrees * t)) * CFrame.new(-pivot). `of`: that mesh again, in this size, half round about Y if `turn`; it is not in the GLB and needs no upload. `#` and what follows is not part of the name.",
                       atlas=list(ATLAS), totalTriangles=total, props=info), open(os.path.join(HERE, "parts.json"), "w"), indent=1)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "patrol.blend"))
for h in HI.values(): h.hide_render = "bake" in ARGS
for o in OBJ.values(): o.location = (0, 0, 0)
if "render" in ARGS or opt("views"):
    import patrol_views as views
    views.shoot(scene, info, OBJ, HI, mine, opt("views"), int(opt("spp", ["24"])[0]), int(opt("wide", ["900"])[0]), os.path.join(HERE, "renders"), "bake" in ARGS)
