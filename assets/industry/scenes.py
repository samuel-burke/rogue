"""Pictures of the pieces put together as the game does it, with ground, water and daylight."""
from forge import *
A = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))        # the game's axes to Blender's
Y = lambda d: M.Rotation(D(d), 4, "Y")

def shoot(done, wanted, look):
    sc = bpy.context.scene
    for o in list(sc.collection.objects): o.hide_render = True; o.hide_set(True)
    def flatmat(name, c, ro=.95):
        m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*c, 1); b.inputs["Roughness"].default_value = ro; return m
    def noisy(name, a, b_, scale):
        m = flatmat(name, a); g = bake.N(m); at = g.add("ShaderNodeNewGeometry").outputs["Position"]; b = m.node_tree.nodes["Principled BSDF"]
        g.l.new(g.mix(g.ramp(g.noise(at, scale), .35, .65), a, b_), b.inputs["Base Color"]); return m
    MAT = dict(grass=noisy("grass", (.045, .06, .03), (.085, .085, .05), .4), road=noisy("road", (.055, .057, .06), (.07, .072, .076), .5), earth=noisy("earth", (.13, .125, .12), (.075, .072, .066), .3), water=flatmat("water", (.012, .03, .035), .08), hill=noisy("hill", (.035, .05, .025), (.09, .085, .07), .1), line=flatmat("line", (.4, .4, .38)), white=flatmat("white", (.5, .5, .5)))
    live = []
    def put(name, at_, by=(1, 1, 1)):
        n = 0
        for kind in ("Body", "Glow"):
            s = done.get(f"{name}_{kind}")
            if not s: continue
            c = bpy.data.objects.new("i", s.data); sc.collection.objects.link(c); live.append(c); n += 1
            c.matrix_world = A @ at_ @ M.Diagonal(V((*by, 1))) @ A.inverted()
        return n
    def block(size, at_, kind):
        bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.matrix_world = A @ (at_ if isinstance(at_, M) else mv(*at_)) @ M.Diagonal(V((*size, 1))); o.data.materials.append(MAT[kind]); live.append(o); return o
    def bank(z0, z1, wide=60, road=18):
        """Ground from z0 to z1 with a road along Z."""
        block((wide * 2, 16, z1 - z0), (0, -8, (z0 + z1) / 2), "grass"); block((road, .1, z1 - z0), (0, .0, (z0 + z1) / 2), "road")
        for s in (-1, 1): block((.4, .1, z1 - z0), (s * (road / 2 - .8), .03, (z0 + z1) / 2), "line")
    def gap(up=True, gap_=56, tall=6):
        h = gap_ / 2; bank(-h - 120, -h); bank(h, h + 160); block((400, .1, gap_), (0, -7.9, 0), "water")
        for s, n in ((1, "BridgeTornA"), (-1, "BridgeTornB")):
            f = mv(0, 0, -s * h) @ (M.Identity(4) if s > 0 else Y(180))
            put("BridgeAbutment", f); put(n, f)
            rnd = random.Random(4 + s)
            for side in (-1, 1):
                x = 15.5
                while x < 44:
                    w = rnd.uniform(5, 9); put(("BankRockA", "BankRockB")[rnd.random() < .5], f @ mv(side * (x + w / 2), -1.6 + rnd.uniform(-.5, .6), .8) @ Y(rnd.uniform(-20, 20)), (w / 8,) * 3); x += w * .9
        put("BridgePierBroken", mv(0, -4.5, 1) @ rx(3) @ rz(1.5))
        for s in (-1, 1): put("BridgeSpanFallen", mv(s * 1.5, -7.4, s * gap_ * .25) @ rx(s * 20) @ ry(s * 5) @ rz(s * 4) @ (M.Identity(4) if s > 0 else Y(180)), (1, 1, gap_ * .36 / 20))
        if up: put("JumpRamp", mv(0, tall / 2, -h - 12), (1, tall / 6, 1))
    def far():
        rnd = random.Random(2)
        for k in range(14): bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=24, ring_count=12); o = bpy.context.object; o.scale = (rnd.uniform(60, 130), rnd.uniform(60, 130), rnd.uniform(22, 60)); a = k / 14 * 2 * PI; o.location = (330 * math.cos(a), 330 * math.sin(a), -8); o.data.materials.append(MAT["hill"]); live.append(o)
    def one(names, step=26):
        block((600, 1, 600), (0, -.5, 0), "earth")
        for i, n in enumerate(names): put(n, mv((i - (len(names) - 1) / 2) * step, 0, 0))
    S = {   # eye, looks at, lens, what stands there
        "gap": ((5, 6.5, -62), (0, 1.5, -20), 26, lambda: (gap(False), far())), "ramp": ((-15, 7, -58), (0, 1.5, -34), 30, lambda: (gap(), far())), "torn": ((13, 4, 6), (0, -1.5, -28), 30, lambda: (gap(), far())),
        "side": ((56, 9, -10), (0, -4, -4), 26, lambda: (gap(), far())), "rampend": ((13, 5, -18), (0, 1, -36), 30, lambda: (gap(True, 56, 6), far())), "down": ((9, 4, -48), (0, -1, -26), 24, lambda: (gap(False), far())),
        "span": ((26, 4, -44), (0, -3, 0), 26, lambda: (bank(-150, -28), bank(28, 180), block((400, .1, 56), (0, -7.9, 0), "water"), put("BridgeSpan", mv(0, 0, 0)), put("BridgePier", Y(90)), [put("BridgeAbutment", mv(0, 0, s * -28) @ (M.Identity(4) if s > 0 else Y(180))) for s in (-1, 1)], far())),
    }
    for m in ("plant", "town", "yard", "hides", "hidegates", "roadside", "city", "kite", "siege"):
        if m in sys.modules: sys.modules[m].shots(S, put, block, bank, far, mv, Y, MAT)
    w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes["Background"]; g = bake.N(w)
    d = g.xyz(g.add("ShaderNodeTexCoord").outputs["Generated"])[2]; bg.inputs[1].default_value = .75
    g.l.new(g.mix(g.ramp(d, -.02, .5), (.62, .66, .70), (.23, .34, .50)), bg.inputs[0])
    sun = bpy.data.lights.new("Sun", "SUN"); sun.energy = 3.4; sun.angle = .03; sun.color = (1, .87, .70); so = bpy.data.objects.new("Sun", sun); sc.collection.objects.link(so); so.rotation_euler = (D(56), 0, D(-38))
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.clip_end = 3000
    sc.render.engine = "CYCLES"; bake._gpu(sc); sc.cycles.samples = int((opt("spp") or [24])[0]); sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4
    R = sc.render; W = int((opt("wide") or [900])[0]); R.resolution_x, R.resolution_y = W, W * 9 // 16; compat.filmic(sc, .35); sc.render.film_transparent = False
    os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "renders"), exist_ok=True)
    for name in wanted or ["ramp", "torn"]:
        eye, to, lens, stage = S[name]; stage(); cam.data.lens = lens
        cam.location = A @ V(eye); cam.rotation_euler = (A @ V(to) - A @ V(eye)).to_track_quat("-Z", "Y").to_euler()
        R.filepath = os.path.join(os.path.dirname(os.path.abspath(__file__)), "renders", name + ".png"); bpy.ops.render.render(write_still=True); print("PICTURE", name, flush=True)
        for o in live: bpy.data.objects.remove(o)
        live.clear()
