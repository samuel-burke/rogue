"""Realistic surfaces for a set of meshes: colour, bumps, roughness and metal, baked into one
picture set that all of them share. What Studio's importer makes a SurfaceAppearance of.

    import bake
    LOOK = {"Armor": bake.paint((.11, .12, .10), wear=.5, dirt=.6), "Steel": bake.steel(),
            "Pad": bake.concrete()}
    bake.atlas(objs, LOOK, OUT, "Silo", size=2048)      # before the GLB is written

objs       mesh objects in studs. Each material's name (up to a dot) is a key of LOOK. A material
           that is not in LOOK is left alone, and so is its mesh if it has no other: what glows
           stays plain, for the game lights it.
highs      {object name: [objects]}: finer shapes (bolts, seams, cables, raised letters) that are
           only baked onto that mesh and cost no triangles. Their materials are in LOOK too.
           reach is how far off the surface they may be, in studs.
decals     [(text, frame, tall, colour)]: stencilled words, thrown onto what is there. frame is a
           Matrix in Blender's axes: +X the way it reads, +Y up, seen from +Z.
tint       keys of LOOK whose paint the game colours (MeshPart.Color): that paint is left clear in
           the Color picture, and only the scratches, rust and dirt on it are painted.
           SurfaceAppearance shows it so by itself (AlphaMode Overlay). show() is the same here.
marks      [(function(nodes, links, at) -> socket 0..1, colour)]: any other painted shape.

Real edges come from here as well: every hard edge is rounded in the bump picture and its paint
is worn off, and dirt sits where things meet. So model the big shapes well and leave the rest.

Writes OUT/textures/<name>_{Color,Normal,Roughness,Metalness}.png, gives the objects a material
that shows them (so the renders are what the game gets), and returns the paths.
The bumps are OpenGL (+Y up), as Roblox wants them.
"""
import bpy, os, math
from mathutils import Matrix, Vector

def paint(col, wear=.45, dirt=.5, rough=.5, metal=.0, under=(.36, .35, .34), rust=.35, bump=.5, seams=0, edge=.045):
    """Painted plate. wear: how much bare metal shows at the edges. rust: of that, how much is brown.
    seams: studs between welded seams, 0 for none."""
    return dict(kind="paint", col=col, wear=wear, dirt=dirt, rough=rough, metal=metal, under=under, rust=rust, bump=bump, seams=seams, edge=edge)
def steel(col=(.46, .46, .47), rough=.34, dirt=.45, rust=.15, bump=.4, edge=.03):
    return dict(kind="steel", col=col, wear=.0, dirt=dirt, rough=rough, metal=1., under=(.6, .6, .6), rust=rust, bump=bump, seams=0, edge=edge)
def rusty(col=(.23, .10, .05), rough=.82, dirt=.5, bump=1.4, edge=.05):
    return dict(kind="rusty", col=col, wear=.1, dirt=dirt, rough=rough, metal=.25, under=(.4, .33, .28), rust=.6, bump=bump, seams=0, edge=edge)
def wet(look, much=1.):
    """The same thing with water on it: drops that stand on it, and runs where they went."""
    return dict(look, wet=much)
def concrete(col=(.40, .39, .37), rough=.88, dirt=.7, bump=1.6, edge=.09, seams=0):
    return dict(kind="concrete", col=col, wear=.35, dirt=dirt, rough=rough, metal=0., under=(.52, .50, .47), rust=0, bump=bump, seams=seams, edge=edge)
def rubber(col=(.022, .022, .024), rough=.72, dirt=.5, bump=.5, edge=.03):
    return dict(kind="rubber", col=col, wear=.15, dirt=dirt, rough=rough, metal=0., under=(.07, .07, .07), rust=0, bump=bump, seams=0, edge=edge)
def wood(col=(.23, .14, .08), rough=.7, dirt=.5, bump=1.2, edge=.04):
    return dict(kind="wood", col=col, wear=.35, dirt=dirt, rough=rough, metal=0., under=(.42, .30, .19), rust=0, bump=bump, seams=0, edge=edge)
def driven(look, low=0., high=2.4, much=.7):
    """The same thing after a drive: dust and dirt from the road, low down."""
    return dict(look, road=(low, high, much))
def hazard(wide=1.0, a=(.55, .33, .02), b=(.02, .02, .02), **kw):
    """Yellow and black stripes, wide studs each."""
    return dict(paint(a, **{**dict(wear=.6, dirt=.55), **kw}), stripes=(wide, b))

class N:
    """A few nodes in a row, written short."""
    def __init__(s, mat): s.t = mat.node_tree; s.n = s.t.nodes; s.l = s.t.links
    def add(s, kind, **kw):
        x = s.n.new(kind); inputs = kw.pop("i", {})
        for k, v in kw.items(): setattr(x, k, v)
        for k, v in inputs.items(): s.put(v, x.inputs[k])
        return x
    def put(s, v, socket):
        if isinstance(v, bpy.types.NodeSocket): s.l.new(v, socket)
        elif socket.type == "RGBA" and isinstance(v, (int, float)): socket.default_value = (v, v, v, 1)
        else: socket.default_value = (*v, 1) if isinstance(v, tuple) and len(v) == 3 and socket.type == "RGBA" else v
    def m(s, op, a, b=0., clamp=False): return s.add("ShaderNodeMath", operation=op, use_clamp=clamp, i={0: a, 1: b}).outputs[0]
    def ramp(s, v, lo, hi, a=0., b=1.): return s.add("ShaderNodeMapRange", clamp=True, interpolation_type="SMOOTHSTEP", i={0: v, 1: lo, 2: hi, 3: a, 4: b}).outputs[0]
    def mix(s, f, a, b):
        x = s.add("ShaderNodeMixRGB"); s.put(f, x.inputs[0]); s.put(a, x.inputs[1]); s.put(b, x.inputs[2]); return x.outputs[0]
    def noise(s, at, scale, detail=6., rough=.6): return s.add("ShaderNodeTexNoise", i={"Vector": at, "Scale": scale, "Detail": detail, "Roughness": rough}).outputs[0]
    def xyz(s, v): return s.add("ShaderNodeSeparateXYZ", i={0: v}).outputs

def _surface(key, L, decals, marks, seed, letters, isTinted=False):
    """One material that can show any of its four sides: mat["pick"](side)."""
    mat = bpy.data.materials.new("bake_" + key); mat.use_nodes = True; g = N(mat); g.n.clear()
    geo = g.add("ShaderNodeNewGeometry"); at = geo.outputs["Position"]
    k = L["kind"]; edge = L["edge"]
    # Where the edges are: the rounded normal turns away from the flat one.
    round_ = g.add("ShaderNodeBevel", samples=8, i={"Radius": edge * 1.6}).outputs[0]
    dot = g.add("ShaderNodeVectorMath", operation="DOT_PRODUCT", i={0: round_, 1: geo.outputs["Normal"]}).outputs["Value"]
    rim = g.ramp(dot, .995, .80)
    near = g.add("ShaderNodeAmbientOcclusion", samples=8, i={"Distance": 1.6}).outputs["AO"]
    nook = g.ramp(near, .85, .30)
    big, mid, fine = g.noise(at, .16 + seed * .003), g.noise(at, 1.1), g.noise(at, 9., 5.)
    stretch = g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1.8, 1.8, .10)}).outputs[0]
    runs = g.noise(stretch, 2.2, 5.) # rain runs down
    x, y, z = g.xyz(at)
    up = g.xyz(geo.outputs["Normal"])[2]
    base = L["col"]
    if isTinted:                                        # white or black, whatever `pick` says: what is left of it is how clear it is
        clear = g.add("ShaderNodeValue"); clear.name = "PAINT"; clear.outputs[0].default_value = 1.
        col = g.mix(g.ramp(big, .32, .68), g.m("MULTIPLY", clear.outputs[0], .80), clear.outputs[0])
    else: col = g.mix(g.ramp(big, .32, .68), tuple(c * .80 for c in base), tuple(min(1, c * 1.16) for c in base))
    if L.get("stripes"):
        wide, other = L["stripes"]
        slant = g.m("ADD", g.m("ADD", x, y), z)
        col = g.mix(g.ramp(g.m("PINGPONG", slant, wide), wide * .49, wide * .51), col, other)
    rough, metal = L["rough"], L["metal"]
    height = g.m("ADD", g.m("MULTIPLY", mid, .25), g.m("MULTIPLY", fine, .10))
    if k == "concrete":
        spots = g.add("ShaderNodeTexVoronoi", i={"Vector": at, "Scale": 2.6}).outputs[0]
        holes = g.ramp(spots, .13, .04); keep = g.ramp(g.noise(at, .8), .5, .6); holes = g.m("MULTIPLY", holes, keep)
        height = g.m("SUBTRACT", height, g.m("MULTIPLY", holes, .7))
        col = g.mix(g.ramp(fine, .3, .75), g.mix(.22, col, (0, 0, 0)), col); col = g.mix(holes, col, (.10, .095, .09))
        if L.get("cracks", True):                          # not on what stands there by the dozen: the same crack in each reads as a stamp
            crack = g.add("ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE", i={"Vector": g.add("ShaderNodeVectorMath", operation="ADD", i={0: at, 1: g.add("ShaderNodeTexNoise", i={"Vector": at, "Scale": .7}).outputs[1]}).outputs[0], "Scale": .13}).outputs[0]
            crack = g.m("MULTIPLY", g.ramp(crack, .012, .002), g.ramp(big, .48, .56)); col = g.mix(g.m("MULTIPLY", crack, .8), col, (.06, .055, .05)); height = g.m("SUBTRACT", height, crack)
    if k == "wood":
        grain = g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (6., 6., .5)}).outputs[0], 2., 7.)
        col = g.mix(g.ramp(grain, .35, .7), g.mix(.5, col, (0, 0, 0)), col); height = g.m("ADD", height, g.m("MULTIPLY", grain, .5))
    if k == "rusty":
        col = g.mix(g.ramp(mid, .35, .65), (.10, .045, .028), g.mix(g.ramp(fine, .3, .7), base, (.36, .16, .06)))
        metal = g.ramp(mid, .62, .75, .0, .5)
    if L["seams"]:
        s = L["seams"]; lines = 0.
        for axis in (x, y, z):
            d = g.m("PINGPONG", g.m("ADD", axis, s * .37), s / 2)
            flat = g.m("ABSOLUTE", g.xyz(geo.outputs["Normal"])[(x, y, z).index(axis)])
            lines = g.m("MAXIMUM", lines, g.m("MULTIPLY", g.ramp(d, .035, .012), g.ramp(flat, .8, .5)))
        height = g.m("SUBTRACT", height, g.m("MULTIPLY", lines, 1.2)); col = g.mix(g.m("MULTIPLY", lines, .65), col, (.02, .02, .02))
    # Painted on: words and shapes, a little worn themselves.
    worn = g.ramp(g.noise(at, 3.2, 8., .7), .36, .46, .15, 1.)
    for inside, tint in [d for d in decals] + [m for m in marks]:
        f = inside(g, at, geo.outputs["Normal"], letters); col = g.mix(g.m("MULTIPLY", f, worn), col, tint)
    # The paint comes off at the edges, in flakes, and here and there on the flat.
    if L["wear"] > 0:
        flakes = g.m("ADD", g.m("MULTIPLY", rim, 1.0), g.m("SUBTRACT", g.m("MULTIPLY", g.noise(at, 2.4, 9., .72), 1.3), 1.25 - .5 * L["wear"]))
        gone = g.m("MULTIPLY", g.ramp(flakes, .30, .42), min(1., .55 + L["wear"]))
        gone = g.m("MAXIMUM", gone, g.m("MULTIPLY", g.ramp(g.noise(at, 5., 9., .75), .74 - .06 * L["wear"], .78 - .05 * L["wear"]), L["wear"]))
        bare = g.mix(g.m("MULTIPLY", g.ramp(mid, .42, .6), L["rust"]), L["under"], (.20, .085, .04)) if L["rust"] else L["under"]
        col = g.mix(gone, col, bare); height = g.m("SUBTRACT", height, g.m("MULTIPLY", gone, .22))
        if k == "paint": metal = g.m("ADD", g.m("MULTIPLY", gone, .75), metal); rough = g.m("SUBTRACT", rough, g.m("MULTIPLY", gone, .08))
    if L["rust"] and k in ("paint", "steel"):
        streak = g.m("MULTIPLY", g.m("MULTIPLY", g.ramp(runs, .58, .72), g.ramp(up, .6, .2)), L["rust"] * .75)
        col = g.mix(streak, col, (.17, .075, .035)); metal = g.m("MULTIPLY", metal, g.m("SUBTRACT", 1., streak)); rough = g.m("ADD", rough, g.m("MULTIPLY", streak, .3))
    # Road dirt: thrown up from below, thick at `low`, gone at `high` (studs over the ground, z).
    if L.get("road"):
        low, high, much = L["road"]
        thrown = g.m("MULTIPLY", g.ramp(g.m("ADD", z, g.m("MULTIPLY", g.m("SUBTRACT", mid, .5), (high - low) * .9)), high, low), g.ramp(g.noise(at, 3.4, 9., .7), .25, .62, .35, 1.))
        thrown = g.m("MULTIPLY", thrown, much); col = g.mix(thrown, col, (.150, .122, .090))
        rough = g.mix(thrown, rough if isinstance(rough, bpy.types.NodeSocket) else (rough,) * 3, (.92, .92, .92))
        if not (isinstance(metal, float) and metal == 0.): metal = g.m("MULTIPLY", metal, g.m("SUBTRACT", 1., thrown))
    # Dirt: in the corners, in streaks, and dust on top.
    d = L["dirt"]
    grime = g.m("MINIMUM", g.m("ADD", g.m("MULTIPLY", nook, .85), g.m("MULTIPLY", g.ramp(runs, .50, .75), .35)), 1.)
    grime = g.m("MULTIPLY", grime, d); col = g.mix(grime, col, (.035, .031, .026))
    dust = g.m("MULTIPLY", g.m("MULTIPLY", g.ramp(up, .55, .95), g.ramp(mid, .35, .7)), d * .30); col = g.mix(dust, col, (.23, .20, .16))
    rough = g.m("ADD", rough, g.m("ADD", g.m("MULTIPLY", grime, .22), g.m("MULTIPLY", g.m("SUBTRACT", fine, .5), .32))); rough = g.m("MINIMUM", g.m("MAXIMUM", rough, .08), 1.)
    if not isinstance(metal, float): metal = g.m("MULTIPLY", metal, g.m("SUBTRACT", 1., g.m("MULTIPLY", grime, .7)))
    if L.get("wet"):
        much = L["wet"]; drops = 0.
        for scale, big_ in ((9., .30), (19., .27)):
            d = g.add("ShaderNodeTexVoronoi", i={"Vector": g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (1., 1., .8)}).outputs[0], "Scale": scale})
            some = g.m("GREATER_THAN", g.xyz(d.outputs["Color"])[0], .45)            # not in every cell
            drops = g.m("MAXIMUM", drops, g.m("MULTIPLY", g.ramp(d.outputs["Distance"], big_, .04), some))
        runs2 = g.noise(g.add("ShaderNodeVectorMath", operation="MULTIPLY", i={0: at, 1: (3.4, 3.4, .16)}).outputs[0], 1.9, 3.)
        film = g.m("MULTIPLY", g.ramp(runs2, .52, .62), g.ramp(up, .9, .5)); water = g.m("MULTIPLY", g.m("MAXIMUM", g.ramp(drops, .02, .2), film), much)
        rough = g.mix(water, rough, .10); col = g.mix(g.m("MULTIPLY", film, .25 * much), col, (0, 0, 0)); height = g.m("ADD", height, g.m("MULTIPLY", drops, .9 * much))
    bump = g.add("ShaderNodeBump", i={"Strength": min(1., .35 * L["bump"]), "Distance": .035 * L["bump"], "Height": height, "Normal": round_})
    show = g.add("ShaderNodeEmission"); shade = g.add("ShaderNodeBsdfDiffuse", i={"Normal": bump.outputs[0]}); end = g.add("ShaderNodeOutputMaterial")
    def pick(side):
        if side in ("Clear", "Color") and isTinted: clear.outputs[0].default_value = 1. if side == "Clear" else 0.
        if side == "Clear": side = "Color"
        if side == "Normal": g.l.new(shade.outputs[0], end.inputs[0]); return
        for l in list(show.inputs[0].links): g.l.remove(l)
        v = dict(Color=col, Roughness=rough, Metalness=metal)[side]
        g.put(v if isinstance(v, (bpy.types.NodeSocket, tuple)) else (v, v, v), show.inputs[0]); g.l.new(show.outputs[0], end.inputs[0])
    return mat, pick

def _word(text, frame, tall, tint, deep=.6):
    """The word as a picture, thrown along the frame's -Z onto whatever is within `deep`."""
    import numpy as np
    sc = bpy.data.scenes.new("word"); cu = bpy.data.curves.new("word", "FONT"); cu.body = text; cu.align_x = "CENTER"; cu.align_y = "CENTER"
    for f in ("/System/Library/Fonts/Supplemental/DIN Condensed Bold.ttf", "/System/Library/Fonts/Supplemental/Arial Narrow Bold.ttf"):
        if os.path.exists(f): cu.font = bpy.data.fonts.load(f, check_existing=True); break
    o = bpy.data.objects.new("word", cu); sc.collection.objects.link(o); m = bpy.data.materials.new("w"); m.use_nodes = True; g = N(m); g.n.clear()
    g.l.new(g.add("ShaderNodeEmission", i={0: (1., 1., 1.)}).outputs[0], g.add("ShaderNodeOutputMaterial").inputs[0]); cu.materials.append(m)
    sc.view_layers[0].update(); w, h = max(o.dimensions.x, .01), max(o.dimensions.y, .01); side = max(w, h) * 1.1
    ca = bpy.data.cameras.new("w"); ca.type = "ORTHO"; ca.ortho_scale = side; c = bpy.data.objects.new("w", ca); sc.collection.objects.link(c); sc.camera = c
    mid = sum((Vector(p) for p in o.bound_box), Vector()) / 8; c.location = (mid.x, mid.y, 5)
    sc.render.engine = "CYCLES"; sc.cycles.samples = 8; sc.render.resolution_x = sc.render.resolution_y = 512; sc.view_settings.view_transform = "Standard"; w0 = bpy.data.worlds.new("b"); w0.color = (0, 0, 0); sc.world = w0
    path = os.path.join(bpy.app.tempdir, f"word{len(bpy.data.images)}.png"); sc.render.filepath = path; bpy.ops.render.render(write_still=True, scene=sc.name)
    im = bpy.data.images.load(path); im.colorspace_settings.name = "Non-Color"; im.pack(); bpy.data.scenes.remove(sc)
    studs = tall * side / h; back = Matrix(frame).inverted()
    def inside(g, at, nrm, _):
        def through(v, kind):
            out = []
            for r in range(3): out.append(g.add("ShaderNodeVectorMath", operation="DOT_PRODUCT", i={0: v, 1: tuple(back[r][:3])}).outputs["Value"])
            return [g.m("ADD", out[r], back[r][3]) for r in range(3)] if kind else out
        x, y, z = through(at, True); nz = through(nrm, False)[2]
        uv = g.add("ShaderNodeCombineXYZ", i={0: g.m("ADD", g.m("DIVIDE", x, studs), .5), 1: g.m("ADD", g.m("DIVIDE", y, studs), .5)}).outputs[0]
        t = g.add("ShaderNodeTexImage", image=im, extension="CLIP", i={0: uv}).outputs[0]
        return g.m("MULTIPLY", g.m("MULTIPLY", t, g.m("LESS_THAN", g.m("ABSOLUTE", z), deep)), g.m("GREATER_THAN", nz, .35))
    return inside, tint

def _gpu(sc):
    try:
        p = bpy.context.preferences.addons["cycles"].preferences; p.compute_device_type = "METAL"; p.get_devices()
        for d in p.devices: d.use = True
        sc.cycles.device = "GPU"
    except Exception as err: print("no GPU:", err)

def _pack(gap):
    try: bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=gap)
    except TypeError: bpy.ops.uv.pack_islands(rotate=True, margin=gap)     # before Blender 3.6

def _clear(black, white, name):
    """What is the same over black paint and over white is on top of it. The rest is clear."""
    import numpy as np
    n = black.size[0]; a, b = (np.empty(n * n * 4, np.float32) for _ in "ab"); black.pixels.foreach_get(a); white.pixels.foreach_get(b); a, b = a.reshape(-1, 4), b.reshape(-1, 4)
    cover = np.clip(1 - (b[:, :3] - a[:, :3]).mean(1), 0, 1); rgb = np.clip(a[:, :3] / np.maximum(cover, 1e-3)[:, None], 0, 1)
    rgb = np.where(rgb <= .0031308, rgb * 12.92, 1.055 * np.power(np.maximum(rgb, 1e-6), 1 / 2.4) - .055)
    cover[cover > .985] = 1                                                         # a baker's rounding
    for i in (black, white): bpy.data.images.remove(i)
    im = bpy.data.images.new(name, n, n, alpha=True); im.colorspace_settings.name = "sRGB"; im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.concatenate([rgb, cover[:, None]], 1).astype(np.float32).ravel()); im.update(); return im

def show(objs, name, colours):
    """For the pictures: each mesh over its colour in the game. colours: {object name: sRGB 0..255}"""
    m = bpy.data.materials[name].copy(); m.name = name + "_shown"; g = N(m); b = next(n for n in g.n if n.type == "BSDF_PRINCIPLED")
    t = next(n for n in g.n if n.type == "TEX_IMAGE" and n.image.name.endswith("_Color")); own = g.add("ShaderNodeObjectInfo").outputs["Color"]
    g.l.new(g.mix(t.outputs[1], own, t.outputs[0]), b.inputs["Base Color"])
    for o in objs:
        if o.name in colours:
            o.color = (*[(c / 255 / 12.92 if c < 10.3 else ((c / 255 + .055) / 1.055) ** 2.4) for c in colours[o.name]], 1)
            for s in o.material_slots:
                if s.material and s.material.name == name: s.material = m

def atlas(objs, look, out, name, size=2048, highs=None, reach=.25, decals=(), marks=(), samples=24, margin=8, angle=50, weight=None, cage=False, tint=(), fine=1):
    """weight: {object name: 1.0}, how much room in the picture one gets for its size.
    cage: look at the highs along smoothed normals, so that a line on a bent skin does not step at each edge.
    fine: 2 bakes at twice the size and halves it, so thin lines come out even."""
    last = size; size *= fine; margin *= fine
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; _gpu(sc); sc.cycles.samples = samples; sc.cycles.use_denoising = False
    highs = highs or {}; key = lambda m: m.name.split(".")[0] if m else None
    objs = [o for o in objs if any(key(s.material) in look for s in o.material_slots)]
    os.makedirs(os.path.join(out, "textures"), exist_ok=True)
    words = [_word(*d) for d in decals]; made = {}
    every = objs + [h for hs in highs.values() for h in hs]
    for o in every:
        for s in o.material_slots:
            k = key(s.material)
            if k in look and k not in made: made[k] = _surface(k, look[k], words, list(marks), len(made), None, k in tint)
    # UNFOLD, all of them on one sheet.
    if bpy.context.object and bpy.context.object.mode != "OBJECT": bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        me = o.data
        while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
        me.uv_layers.new(name="UVMap"); o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]; bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=0, area_weight=.3); bpy.ops.uv.select_all(action="SELECT"); bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        w = (weight or {}).get(o.name, 1.)
        if w != 1.:
            for d in o.data.uv_layers[0].data: d.uv *= w
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.select_all(action="SELECT")
    _pack(margin * .55 / size); bpy.ops.object.mode_set(mode="OBJECT")
    # BAKE
    was = {o.name: [s.material for s in o.material_slots] for o in every}; paths = {}
    for o in every:
        for s in o.material_slots:
            if key(s.material) in made: s.material = made[key(s.material)][0]
    lows_plain = [o for o in objs if o.name not in highs]
    for side in (("Clear",) if tint else ()) + ("Color", "Normal", "Roughness", "Metalness"):
        isLinear = bool(tint) and side in ("Clear", "Color")
        im = bpy.data.images.new(f"{name}_{side}", size, size, alpha=False, float_buffer=isLinear); im.colorspace_settings.name = "sRGB" if side == "Color" and not isLinear else "Non-Color"
        if side == "Normal": im.generated_color = (.5, .5, 1, 1)
        for mat, pick in made.values():
            pick(side); t = mat.node_tree.nodes.get("TARGET") or mat.node_tree.nodes.new("ShaderNodeTexImage"); t.name = "TARGET"; t.image = im; mat.node_tree.nodes.active = t
        kind = "NORMAL" if side == "Normal" else "EMIT"; first = True
        def go(chosen, active, **kw):
            nonlocal first
            bpy.ops.object.select_all(action="DESELECT")
            for o in chosen: o.select_set(True)
            bpy.context.view_layer.objects.active = active
            bpy.ops.object.bake(type=kind, margin=margin, use_clear=False, **kw)
        # All of them by themselves, then what lies on them. Where no fine part and no plate is
        # met within `reach` (between fins, under a lip), the first of the two stays.
        import numpy as np
        go(objs if highs else lows_plain, objs[0])
        if highs:
            own = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(own); im.pixels.foreach_set(np.tile(np.float32([0, 0, 0, 1]), size * size)); im.update()
        for n, hs in highs.items():
            low = bpy.data.objects[n]
            if low not in objs: continue
            twin = low.copy(); twin.data = low.data.copy(); sc.collection.objects.link(twin)   # the plate itself is part of what is seen
            go([*hs, twin, low], low, use_selected_to_active=True, use_cage=cage, cage_extrusion=reach, max_ray_distance=reach * 2)
            bpy.data.objects.remove(twin)
        if highs:
            laid = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(laid); own, laid = own.reshape(-1, 4), laid.reshape(-1, 4)
            missed = laid[:, :3].max(1) < 1e-4; laid[missed] = own[missed]; im.pixels.foreach_set(laid.ravel()); im.update()
        if side == "Clear": continue
        if isLinear: im = _clear(im, bpy.data.images[f"{name}_Clear"], f"{name}_{side}")
        p = os.path.join(out, "textures", f"{name}_{side}.png"); im.filepath_raw = p
        if fine > 1: im.scale(last, last)
        im.file_format = "PNG"; im.save(); paths[side] = p; print("BAKED", p, flush=True)
    # WEAR IT
    m = bpy.data.materials.new(name); m.use_nodes = True; g = N(m); b = next(n for n in g.n if n.type == "BSDF_PRINCIPLED")
    tex = {s: g.add("ShaderNodeTexImage", image=bpy.data.images[f"{name}_{s}"]) for s in paths}
    g.l.new(tex["Color"].outputs[0], b.inputs["Base Color"]); g.l.new(tex["Roughness"].outputs[0], b.inputs["Roughness"]); g.l.new(tex["Metalness"].outputs[0], b.inputs["Metallic"])
    g.l.new(g.add("ShaderNodeNormalMap", i={"Color": tex["Normal"].outputs[0]}).outputs[0], b.inputs["Normal"])
    for o in objs:
        for s, old in zip(o.material_slots, was[o.name]): s.material = m if key(old) in look else old
    for hs in highs.values():
        for h in hs: h.hide_render = True; h.hide_set(True)
    return paths
