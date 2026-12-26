"""What stands around the base and over the river, made of steel and concrete (docs/MAP.md, "Built in Blender").

    tools/blender.sh -b -P assets/industry/build_industry.py -- [set=bridges] [only=JumpRamp] [shape | bake] [shots=gap,ramp] [spp=24] [wide=900]
    tools/blender.sh -b -P assets/industry/build_industry.py -- join [folder=town]

shape   nothing is baked, the surfaces are worked out as the picture is taken. For making the shapes.
bake    writes textures/ and <set>.blend, one atlas for each set (SETS).
join    puts the sets together, what the game gets: industry.glb, industry2.glb and parts.json here, and assets/town.
"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from forge import *
import shapes
here(__file__); HERE = os.path.dirname(os.path.abspath(__file__))
SETS = {"bridges": ("Industry", 2048), "plant": ("Industry2", 2048), "town": ("Town", 2048), "yard": ("Yard", 2048), "hides": ("Hides", 2048), "hidegates": ("HideGates", 2048), "roadside": ("Roadside", 2048), "city": ("City", 2048), "kite": ("Kite", 1024), "siege": ("Siege", 2048)}
# The town is a set of its own for the game (assets/town, RogueTown): a set has 40 meshes at most.
SENT = {"industry": ("bridges", "plant"), "town": ("town",), "yard": ("yard",), "hides": ("hides",), "hidegates": ("hidegates",), "roadside": ("roadside",), "city": ("city",), "kite": ("kite",), "siege": ("siege",)}
CHOSEN = (opt("set") or ["bridges"])[0]
P_ = bake.paint; C_ = bake.concrete
LOOK = {
    "Conc": C_((.215, .203, .182), dirt=1., bump=1.4, edge=.07), "Break": dict(C_((.25, .23, .195), rough=.95, dirt=.9, bump=3.2, edge=.03), wear=.1),
    "Asph": dict(C_((.060, .062, .066), rough=.93, dirt=.35, bump=1.6, edge=.05), under=(.13, .13, .13), wear=.35), "AsphBreak": dict(C_((.040, .041, .043), rough=.96, dirt=.4, bump=3, edge=.02), under=(.09, .09, .09), wear=.1),
    "Girder": P_((.145, .185, .165), wear=1.1, dirt=.8, rough=.65, rust=1., under=(.17, .08, .045), bump=1.), "Rail": bake.steel((.22, .23, .23), rough=.62, dirt=.95, rust=1.1),
    "Rust": bake.rusty((.095, .055, .038)), "Pipe": P_((.085, .095, .092), wear=.7, dirt=.8, rough=.65, rust=.6, under=(.10, .06, .042)), "Steel": bake.steel((.40, .40, .40), rough=.42, rust=.35), "Rock": C_((.115, .108, .094), rough=.95, dirt=.7, bump=2.6, edge=.12),
    "Olive": P_((.085, .098, .062), wear=.75, dirt=.75, rough=.65, rust=.7), "Deck": P_((.075, .080, .070), wear=.75, dirt=.6, rough=.55, rust=.6, bump=.8), "DeckBar": P_((.11, .11, .10), wear=1., dirt=.5, rough=.5, rust=.3, metal=.2),
    "Haz": bake.hazard(.8, a=(.40, .235, .03), b=(.028, .028, .028), rust=.8, wear=.85, dirt=.75),
    "TankPaint": P_((.33, .32, .28), wear=.5, dirt=.8, rough=.55, rust=1., bump=.5, seams=4.6), "TowerPaint": P_((.30, .325, .31), wear=.45, dirt=.65, rough=.55, rust=1.), "Tile": C_((.42, .43, .38), rough=.45, dirt=.9, bump=.4, edge=.02),
    "Dark": P_((.030, .032, .035), wear=.35, rough=.6), "Red": P_((.36, .045, .025), wear=.5, dirt=.6, rough=.5), "Yellow": P_((.50, .30, .03), wear=.5, dirt=.55),
    "Truss": P_((.205, .085, .055), wear=.85, dirt=.75, rough=.7, rust=1., under=(.15, .065, .035)), "Gate": P_((.10, .14, .125), wear=1., dirt=.8, rough=.65, rust=1., under=(.16, .07, .04)),
    "Form": C_((.27, .258, .235), dirt=.95, bump=1.4, edge=.07, seams=6), "Lift": C_((.30, .29, .27), dirt=.8, bump=1.2, edge=.1, seams=5),
    # The town: brick by brick, cast panels, sheet steel, old paint on wood.
    "Mortar": C_((.20, .185, .165), dirt=.8, bump=1.2, edge=.02), "BrickA": C_((.165, .066, .042), rough=.9, dirt=.75, bump=1.2, edge=.02), "BrickB": C_((.125, .052, .036), rough=.9, dirt=.75, bump=1.2, edge=.02),
    "BrickC": C_((.20, .092, .058), rough=.9, dirt=.75, bump=1.2, edge=.02), "BrickD": C_((.085, .042, .034), rough=.9, dirt=.75, bump=1.2, edge=.02),
    "Stone": C_((.27, .25, .21), dirt=.95, bump=1., edge=.05), "Panel": C_((.235, .23, .215), dirt=.95, bump=1.2, edge=.05), "PanelB": C_((.17, .185, .18), dirt=.9, bump=1.5, edge=.04),
    "Timber": P_((.085, .115, .095), wear=.9, dirt=.75, rough=.6, rust=0, under=(.20, .16, .115), metal=0.), "Glass": P_((.010, .016, .020), wear=0, dirt=.55, rough=.10, rust=0, bump=.15),
    "Sheet": P_((.165, .20, .205), wear=.6, dirt=.8, rough=.55, rust=1., under=(.17, .08, .045)), "Shutter": P_((.13, .155, .15), wear=.8, dirt=.8, rough=.55, rust=1., under=(.18, .10, .06)), "Rubber": bake.rubber(),
    "Wood": C_((.10, .072, .050), rough=.9, dirt=.7, bump=2.2, edge=.04), "Porcelain": P_((.17, .085, .055), wear=.1, dirt=.5, rough=.25, rust=0), "Grey": P_((.21, .23, .23), wear=.6, dirt=.8, rough=.6, rust=1.), "White": P_((.44, .43, .39), wear=.7, dirt=.8, rough=.6, rust=1.),
    "Solar": P_((.012, .020, .045), wear=0, dirt=.35, rough=.14, rust=0, bump=.1), "Crane": P_((.34, .20, .035), wear=.9, dirt=.85, rough=.65, rust=1.2, under=(.17, .08, .045)),
    "WagonRed": P_((.185, .055, .035), wear=.9, dirt=.9, rough=.7, rust=1.2, under=(.15, .07, .04)), "WagonGreen": P_((.085, .105, .080), wear=.9, dirt=.9, rough=.7, rust=1.2, under=(.17, .08, .045)), "RoofTin": P_((.13, .13, .125), wear=.8, dirt=.9, rough=.7, rust=1.2, under=(.15, .07, .04)),
    "PanelC": C_((.17, .185, .18), dirt=.9, bump=1.5, edge=.04), "Slats": P_((.30, .275, .22), wear=.1, dirt=.7, rough=.8, rust=0, metal=0.), "Cloth": P_((.15, .085, .070), wear=.1, dirt=.7, rough=.95, rust=0, metal=0.),
    "Board": C_((.21, .16, .105), rough=.9, dirt=.8, bump=2.2, edge=.04), "CrateWood": C_((.15, .112, .072), rough=.9, dirt=.8, bump=2.2, edge=.04),
    "SlateTile": C_((.075, .082, .092), rough=.8, dirt=.8, bump=1.6, edge=.05), "Lens": P_((.30, .30, .26), wear=.1, dirt=.4, rough=.15, rust=0, metal=0.),
    "Orange": P_((.46, .16, .03), wear=.5, dirt=.5, rough=.5),
    "Hull": P_((.040, .043, .048), wear=.8, dirt=.7, rough=.5, rust=.5), "Armour": P_((.075, .080, .086), wear=1., dirt=.7, rough=.45, rust=.5, seams=3.1),
    "Hollow": P_((.012, .012, .013), wear=0, dirt=.3, rough=.95, rust=0),
}
for k in ("Mortar", "BrickA", "BrickB", "BrickC", "BrickD", "Stone", "Panel", "PanelB", "Wood", "Board", "CrateWood", "SlateTile"): LOOK[k]["cracks"] = False
__import__(CHOSEN)
WHAT = [n for n in ORDER if not ONLY or n in ONLY]

def marks(place):
    """Painted and grown on: lines of the road, cracks, what the water left. In the game's axes, from the prop."""
    L = []
    def mark(name, tint, f):
        if name not in place: return
        o = place[name]
        def inside(g, at, nrm, _):
            x, y, z = g.xyz(at); nx, ny, nz = g.xyz(nrm)
            gx, gz = g.m("SUBTRACT", x, o.x), g.m("SUBTRACT", o.y, y)
            near = g.m("MULTIPLY", g.m("LESS_THAN", g.m("ABSOLUTE", gx), 44), g.m("LESS_THAN", g.m("ABSOLUTE", gz), 44))
            return g.m("MULTIPLY", near, f(g, at, gx, z, gz, nz))
        L.append((inside, tint))
    def band(g, v, a, b, soft=.05): return g.m("MULTIPLY", g.ramp(v, a - soft, a + soft), g.ramp(v, b + soft, b - soft))
    def broken(g, at, x, y, z, up):
        c = g.add("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE", i={"Vector": at, "Scale": .75}).outputs[0]
        return g.m("MULTIPLY", g.m("MULTIPLY", g.ramp(c, .035, .008), g.ramp(up, .7, .9)), g.ramp(g.noise(at, .5), .38, .52))
    def slime(g, at, x, y, z, up): return g.m("MULTIPLY", g.ramp(g.m("ADD", y, g.m("MULTIPLY", g.noise(at, .8), 3.)), -3.2, -5.6), .92)
    for n in ("BridgeTornA", "BridgeTornB", "BridgeSpanFallen"): mark(n, (.012, .012, .012), broken)
    for n in ("BridgeAbutment", "BridgePier", "DamBay"): mark(n, (.045, .052, .028), slime)
    mark("BridgePierBroken", (.045, .052, .028), lambda g, at, x, y, z, up: slime(g, at, x, g.m("SUBTRACT", y, 4.5), z, up))
    lines = lambda half, dash: lambda g, at, x, y, z, up: g.m("MULTIPLY", g.ramp(up, .8, .95), g.m("MULTIPLY", g.m("MAXIMUM", band(g, g.m("ABSOLUTE", x), half - .2, half + .2), g.m("MULTIPLY", band(g, g.m("ABSOLUTE", x), -1, .2), band(g, z, -dash, dash))), g.m("GREATER_THAN", y, -.3)))
    mark("BridgeSpan", (.42, .40, .34), lines(8.1, 4)); mark("BridgeSpanFallen", (.42, .30, .10), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.m("MULTIPLY", band(g, x, -.2, .2), g.ramp(up, .8, .95)), band(g, z, -5, 3)))
    mark("JumpRamp", (.20, .19, .17), lambda g, at, x, y, z, up: g.m("MULTIPLY", g.m("MULTIPLY", g.ramp(up, .8, .95), g.ramp(g.m("ABSOLUTE", g.m("SUBTRACT", g.m("ABSOLUTE", x), 3.3)), 1.9, .7)), g.ramp(g.noise(at, 1.6, 8.), .44, .58)))
    extra = sys.modules[CHOSEN]
    if hasattr(extra, "marks"): extra.marks(mark, band, slime)
    return L

def decals(place):
    """[(text, frame, tall, colour)]. A frame in the game's axes: right, up, where."""
    L = []
    def word(name, text, where, right, up, tall, tint):
        if name not in place: return
        o = place[name]; b = lambda p: V((p[0], -p[2], p[1])); r, u = b(right).normalized(), b(up).normalized(); m = M((r, u, r.cross(u))).transposed().to_4x4()
        m.translation = b(where) + o; L.append((text, m, tall, tint))
    extra = sys.modules[CHOSEN]
    if hasattr(extra, "words"): extra.words(word)
    return L

def studio(done):
    """Pictures of the pieces as the game puts them together. Places in the game's axes."""
    import scenes; scenes.shoot(done, opt("shots"), LOOK)

if "join" in ARGS:
    for folder, sets in SENT.items():
        if opt("folder") and folder not in opt("folder"): continue
        bpy.ops.wm.read_factory_settings(use_empty=True); allp, atlases = {}, []; out = os.path.join(HERE, "..", folder)
        for s in sets:
            path = os.path.join(HERE, s + ".blend"); data = os.path.join(HERE, "textures", s + ".json")
            if not os.path.exists(path): print("not baked yet:", s); continue
            with bpy.data.libraries.load(path) as (a, b): b.objects = [n for n in a.objects]
            for o in b.objects: bpy.context.scene.collection.objects.link(o)
            mine = json.load(open(data)); atlases.append(SETS[s][0]); glb = folder + (str(len(atlases)) if len(atlases) > 1 else "") + ".glb"
            for p in mine.values(): p["file"] = glb
            allp.update(mine)
            # A file for each atlas: with its pictures it has to stay under 20 MB.
            bpy.ops.object.select_all(action="DESELECT")
            for o in b.objects: o.select_set(True)
            os.makedirs(out, exist_ok=True); bpy.ops.export_scene.gltf(filepath=os.path.join(out, glb), export_format="GLB", use_selection=True, export_yup=True)
            print("FILE", glb, round(os.path.getsize(os.path.join(out, glb)) / 1e6, 1), "MB")
        if not allp: continue
        total = sum(p["triangles"] for p in allp.values())
        json.dump(dict(convention="Studs, the game's axes: a mesh goes at propCFrame * CFrame.new(center). Origins are said in 'place'. Body is on an atlas ('atlas' of the prop, the first one unless it says otherwise), Glow is plain and the game lights it. Studio's importer turns a GLB half round about Y: turn each part back with [[-1,0,0],[0,1,0],[0,0,-1]].",
                       atlas=atlases[0], atlases=atlases, totalTriangles=total, props=allp), open(os.path.join(out, "parts.json"), "w"), indent=1)
        print("JOINED", folder, len(allp), "props", sum(len(p["meshes"]) for p in allp.values()), "meshes", total, "triangles")
    sys.exit()

bpy.ops.wm.read_factory_settings(use_empty=True)
made, highs, place = make(WHAT)
for n in WHAT: print(f"{n:20s}", " ".join(f"{o.name.split('_')[1]}:{count(o)}x{len(s)}" for o, s in made[n]), "=", sum(count(o) * len(s) for o, s in made[n]))
low = [o for L in made.values() for o, _ in L]
if "bake" in ARGS:
    name, size = SETS[CHOSEN]; size = int((opt("size") or [size])[0])
    weight = {o.name: INFO[n].get("weight", 1.) for n in WHAT for o, _ in made[n]}
    bake.atlas(low, LOOK, HERE, name, size, highs, .3, decals(place), marks(place), samples=int((opt("samples") or [16])[0]), margin=6, weight=weight)
elif "nothing" not in ARGS: preview([*low, *(h for L in highs.values() for h in L)], LOOK, marks(place), highs)
glow = bpy.data.materials.get("Glow")
if glow:
    glow.use_nodes = True; b = glow.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (1, .4, .08, 1); compat.plug(b, "Emission").default_value = (1, .38, .07, 1); b.inputs["Emission Strength"].default_value = 6
fine_ = {h for L in highs.values() for h in L}
if "bake" in ARGS:
    for h in fine_: bpy.data.objects.remove(h)
done = finish(made); info = {}
if "bake" in ARGS and CHOSEN == "town" and not ONLY: import seams; seams.mend(done.values(), os.path.join(HERE, "textures"))
for n in WHAT:
    ms = {}
    for k, o in done.items():
        if o.name.rsplit("_", 1)[0] != n: continue
        size, mid = measure(o); isGlow = k.endswith("_Glow"); t = count(o)
        ms[k] = dict(triangles=t, size=size, center=mid, material="Neon" if isGlow else "SmoothPlastic", color=[255, 170, 70] if isGlow else [255, 255, 255], **({"plain": True} if isGlow else {}))
        if t >= 10000: print("TOO MANY", k, t)
    info[n] = dict(file="industry.glb", atlas=SETS[CHOSEN][0], triangles=sum(m["triangles"] for m in ms.values()), place=INFO[n].get("place", ""), meshes=ms)
if "bake" in ARGS and not ONLY:
    json.dump(info, open(os.path.join(HERE, "textures", CHOSEN + ".json"), "w"), indent=1)
    bpy.data.libraries.write(os.path.join(HERE, CHOSEN + ".blend"), set(done.values()), fake_user=True, compress=True)
print("TOTAL", sum(p["triangles"] for p in info.values()), "triangles", len(done), "meshes")
if "norender" not in ARGS: studio(done)
