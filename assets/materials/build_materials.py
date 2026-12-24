"""Seamless PBR texture sets for Rogue, made entirely from Blender procedural nodes and numpy.

  Blender -b --factory-startup -P build_materials.py -- [--only Name,Name] [--no-render]

How the tiling works: every noise field is a Blender 4D noise or Voronoi node sampled on a torus,
(cos u, sin u, cos v, sin v), so it wraps exactly in both directions. Everything drawn on top
(scratches, pores, bars) is written with wrapped indices, and blurs and slopes wrap as well.

Arrays are [row, column] with row 0 at the BOTTOM, so +row is up and normal maps are OpenGL.
Heights are in millimetres; each set knows how many millimetres a pixel covers.
"""
import bpy, numpy as np, os, sys, json, zlib, struct, hashlib, tempfile, math
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat  # Blender 3 to 5

HERE = os.path.dirname(os.path.abspath(__file__))
REND = os.path.join(HERE, "renders")
CACHE = os.path.join(tempfile.gettempdir(), "rogue_material_fields")
os.makedirs(CACHE, exist_ok=True)
os.makedirs(REND, exist_ok=True)
N = 1024
STUD_MM = 300.0
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
YY, XX = np.mgrid[0:N, 0:N].astype(np.float32)


# ---------------------------------------------------------------- Blender node fields
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    return s


def field(kind, fu, fv, seed, detail=4, rough=0.5, warp=0.0, smooth=0.0):
    """One tileable field rendered from nodes. fu, fv: cells across and up the tile."""
    key = hashlib.md5(repr((kind, fu, fv, seed, detail, rough, warp, smooth)).encode()).hexdigest()
    path = os.path.join(CACHE, key + ".npy")
    if os.path.exists(path):
        a = np.load(path)
    else:
        a = _render_field(kind, fu, fv, seed, detail, rough, warp, smooth)
        np.save(path, a)
    if kind == "noise":
        a = (a - a.mean()) / a.std()
    return a


def _render_field(kind, fu, fv, seed, detail, rough, warp, smooth):
    s = reset()
    s.cycles.samples = 1
    s.cycles.use_adaptive_sampling = False
    s.cycles.use_denoising = False
    s.cycles.pixel_filter_type = "BOX"
    s.cycles.filter_width = 0.01
    s.render.resolution_x = s.render.resolution_y = N
    s.render.image_settings.file_format = "OPEN_EXR"
    s.render.image_settings.color_depth = "32"
    s.render.image_settings.color_mode = "RGB"
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0.5, 0.5, 0))
    ob = bpy.context.object
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 1
    cam.location = (0.5, 0.5, 1)
    s.collection.objects.link(cam)
    s.camera = cam
    m = bpy.data.materials.new("f")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()
    ob.data.materials.append(m)

    def node(kind_, **kw):
        n = t.nodes.new(kind_)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def maths(op, a, b=None):
        n = node("ShaderNodeMath", operation=op)
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                t.links.new(v, n.inputs[i])
        return n.outputs[0]

    sep = node("ShaderNodeSeparateXYZ")
    t.links.new(node("ShaderNodeNewGeometry").outputs["Position"], sep.inputs[0])
    rng = np.random.RandomState(seed)
    off = rng.uniform(-40, 40, 4).tolist()
    au, av = (maths("MULTIPLY", sep.outputs[i], 2 * math.pi) for i in (0, 1))
    ru, rv = fu / (2 * math.pi), fv / (2 * math.pi)
    axes = [maths("ADD", maths("MULTIPLY", maths(op, a), r), o)
            for (op, a, r), o in zip((("COSINE", au, ru), ("SINE", au, ru), ("COSINE", av, rv), ("SINE", av, rv)), off)]
    if warp:
        for i in range(4):
            wn = node("ShaderNodeTexNoise", noise_dimensions="4D")
            c = node("ShaderNodeCombineXYZ")
            for j in range(3):
                t.links.new(axes[j] if j != i else axes[j], c.inputs[j])
            t.links.new(c.outputs[0], wn.inputs["Vector"])
            t.links.new(maths("ADD", axes[3], 7.3 * (i + 1)), wn.inputs["W"])
            wn.inputs["Scale"].default_value = 2.5
            wn.inputs["Detail"].default_value = 6
            axes.append(maths("ADD", axes[i], maths("MULTIPLY", maths("SUBTRACT", wn.outputs[0], 0.5), warp)))
        axes = axes[4:]
    c = node("ShaderNodeCombineXYZ")
    for j in range(3):
        t.links.new(axes[j], c.inputs[j])
    if kind == "noise":
        n = node("ShaderNodeTexNoise", noise_dimensions="4D")
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        out = n.outputs["Fac"]
    else:
        n = node("ShaderNodeTexVoronoi", voronoi_dimensions="4D",
                 feature={"edge": "DISTANCE_TO_EDGE", "cell": "SMOOTH_F1"}[kind])
        if kind == "cell":
            n.inputs["Smoothness"].default_value = smooth
        out = n.outputs["Distance"]
    n.inputs["Scale"].default_value = 1
    t.links.new(c.outputs[0], n.inputs["Vector"])
    t.links.new(axes[3], n.inputs["W"])
    em, mo = node("ShaderNodeEmission"), node("ShaderNodeOutputMaterial")
    t.links.new(out, em.inputs[0])
    t.links.new(em.outputs[0], mo.inputs[0])
    p = os.path.join(CACHE, "tmp.exr")
    s.render.filepath = p
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(p)
    im.colorspace_settings.is_data = True
    buf = np.empty(N * N * im.channels, np.float32)
    im.pixels.foreach_get(buf)
    return buf.reshape(N, N, -1)[:, :, 0].copy()


# ---------------------------------------------------------------- wrapped numpy helpers
def blur(a, sx, sy=None):
    sy = sx if sy is None else sy
    f = np.fft.fftfreq(N)
    g = np.exp(-2 * (math.pi ** 2) * ((f[None, :] * sx) ** 2 + (f[:, None] * sy) ** 2))
    return np.fft.ifft2(np.fft.fft2(a) * g).real.astype(np.float32)


def step(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def splat(x, y, w):
    """Add soft points to a wrapped canvas (bilinear)."""
    c = np.zeros(N * N, np.float32)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    for dx, dy, k in ((0, 0, (1 - fx) * (1 - fy)), (1, 0, fx * (1 - fy)), (0, 1, (1 - fx) * fy), (1, 1, fx * fy)):
        c += np.bincount(((y0 + dy) % N) * N + (x0 + dx) % N, (w * k).ravel(), N * N).astype(np.float32)
    return c.reshape(N, N)


def scratches(rng, count, length, width=0.0, angle=None, spread=math.pi, bend=0.4, fade=0.5):
    """Thin, slightly bent lines with uneven pressure. Lengths follow a long tail."""
    X, Y, W = [], [], []
    for _ in range(count):
        L = length * rng.uniform(0.15, 1) ** 2 * 1.6 + 6
        n = int(L * 2)
        t = np.linspace(0, 1, n)
        a = (rng.uniform(0, math.pi) if angle is None else angle + rng.normal(0, spread)) + bend * rng.normal() * (t - .5)
        x = rng.uniform(0, N) + np.cumsum(np.cos(a)) * .5
        y = rng.uniform(0, N) + np.cumsum(np.sin(a)) * .5
        p = np.sin(math.pi * t) ** fade * (0.65 + 0.35 * np.sin(t * rng.uniform(5, 30) + rng.uniform(0, 6)))
        p = p * rng.uniform(0.25, 1) ** 1.5 * .5
        lanes = max(1, int(round(width * rng.uniform(.3, 1) * 1.5)))
        for k in range(lanes):
            o = (k - (lanes - 1) / 2) / 1.5
            X.append(x - np.sin(a) * o); Y.append(y + np.cos(a) * o); W.append(p)
    return np.clip(splat(np.concatenate(X), np.concatenate(Y), np.concatenate(W)), 0, 1.2)


def pits(rng, count, rmin, rmax, power, accept=None):
    """Round-ish holes. Returns depth 0..1 (deeper where wider)."""
    out = np.zeros((N, N), np.float32)
    n = 0
    while n < count:
        x, y = rng.uniform(0, N, 2)
        if accept is not None and rng.uniform() > accept[int(y), int(x)]:
            continue
        n += 1
        r = rmin * (rmax / rmin) ** (rng.uniform() ** power)
        q = int(r * 1.6 + 2)
        ix, iy = np.arange(int(x) - q, int(x) + q + 1), np.arange(int(y) - q, int(y) + q + 1)
        dx, dy = np.meshgrid(ix - x, iy - y)
        th = rng.uniform(0, math.pi); e = rng.uniform(.65, 1)
        a, b = dx * math.cos(th) + dy * math.sin(th), (-dx * math.sin(th) + dy * math.cos(th)) / e
        ang = np.arctan2(b, a)
        d = np.hypot(a, b) / (r * (1 + .15 * np.sin(2 * ang + x) + .1 * np.sin(3 * ang + y)))
        v = np.clip(1.25 - d, 0, 1) ** .6 * min(1, .35 + r / rmax)
        sl = np.ix_(iy % N, ix % N)
        out[sl] = np.maximum(out[sl], v)
    return out


def normal_map(h, mm, strength=1.0):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * mm) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / (2 * mm) * strength
    n = np.stack([-dx, -dy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * .5 + .5


def tint(v, warm=0.0):
    """Grey with a hair of warmth (warm may be an array)."""
    w = np.broadcast_to(np.asarray(warm, np.float32), v.shape)
    return np.stack([v * (1 + w), v, v * (1 - w)], -1)


def even(a, keep=.35, reach=55):
    """Take most of the broad light and dark out, since that is what the eye catches repeating."""
    low = blur(a, reach)
    return a - (low - low.mean()) * (1 - keep)


def level(v, mean):
    v = even(v)
    return v * (mean / 255.0 / v.mean())


# ---------------------------------------------------------------- the sets
def concrete_parts():
    rng = np.random.RandomState(11)
    mm = 12 * STUD_MM / N
    count = 15
    w = rng.uniform(.75, 1.25, count)
    edges = np.concatenate([[0], np.cumsum(w / w.sum()) * N]).round().astype(int)
    grain = field("noise", 7, 330, 1, 5, .6) * .6 + field("noise", 24, 700, 2, 2, .6) * .5
    wood = field("noise", 5, 60, 3, 3, .5, warp=.6)
    lift, tone, g, wd = (np.zeros((N, N), np.float32) for _ in range(4))
    wob = field("noise", 9, 9, 4, 3)
    seam = np.zeros((N, N), np.float32)
    for i in range(count):
        a, b = edges[i], edges[i + 1]
        roll = rng.randint(N)
        g[a:b] = np.roll(grain[a:b], roll, 1) * rng.uniform(.5, 1.2)
        wd[a:b] = np.roll(wood[a:b], roll, 1)
        cuts = np.sort((rng.randint(N) + np.array([0, rng.randint(380, 640)])) % N)
        for (c0, c1) in ((cuts[0], cuts[1]), (cuts[1], cuts[0] + N)):
            ix = np.arange(c0, c1) % N
            lift[np.ix_(range(a, b), ix)] = rng.normal(0, .55)
            tone[np.ix_(range(a, b), ix)] = rng.normal(0, 1)
        for c in cuts:
            seam[a:b, c] = .8
        seam[a, :] = 1
    # wobble the seams a pixel or so, so no line is ruler straight
    sy = (YY + np.rint(wob * .8)).astype(int) % N
    lift, tone, seam = (q[sy, XX.astype(int)] for q in (lift, tone, seam))
    lift = blur(lift, .7)
    broken = step(field("noise", 26, 26, 5, 4), -.6, .9)
    fin = blur(seam, .75) * broken * 1.9
    groove = blur(seam, 1.1) * (1 - broken) * 1.9
    sand = field("noise", 420, 420, 6, 2, .7)
    lumps = field("noise", 90, 90, 7, 4, .55)
    big = field("noise", 5, 5, 8, 6, .55)
    mask = step(field("noise", 11, 11, 9, 3), -.8, 1.6)
    pore = np.maximum(pits(rng, 1500, .7, 3.1, 2.4, .2 + mask), pits(rng, 3800, .5, 1.1, 1, .3 + mask) * .5)
    edge = field("edge", 4, 4, 12, warp=.55)
    gap = step(field("noise", 6, 6, 13, 3), .35, 1.3)
    slope = np.hypot(np.roll(edge, -1, 1) - np.roll(edge, 1, 1), np.roll(edge, -1, 0) - np.roll(edge, 1, 0)) / 2
    crack = np.clip(1.15 - edge / np.maximum(blur(slope, 2), .0012), 0, 1) * gap   # one pixel wide everywhere
    crack = blur(crack, .4)
    h = lift + g * .16 + wd * .16 + sand * .13 + lumps * .22 + big * 1.6 + fin * .9 - groove * 1.0
    h = h - pore * 3.2 - crack * 1.3
    stain = field("noise", 6, 5, 14, 9, .62, warp=.5)
    streak = field("noise", 70, 4, 15, 4, .6) * step(field("noise", 7, 5, 16, 2), -.2, 1.4)
    v = 1 + tone * .007 + stain * .024 - np.clip(streak, 0, 3) * .009 + sand * .014 + lumps * .010 + g * .010 + wd * .007
    v = v + fin * .03 - groove * .10 - pore * .15 - crack * .14
    r = .80 + stain * .025 + sand * .02 + g * .012 - tone * .015 + pore * .08 + lumps * .012
    return dict(mm=mm, h=h, v=v, r=r, stain=stain, pore=pore, crack=crack, big=big, lumps=lumps, sand=sand)


def bunker_concrete():
    p = concrete_parts()
    return tint(level(p["v"], 184), .010), normal_map(p["h"], p["mm"], 1.0), p["r"], np.zeros((N, N))


def wet_concrete():
    p = concrete_parts()
    pool = field("noise", 9, 11, 21, 7, .58, warp=.5) - p["big"] * .5 - p["lumps"] * .10 + p["pore"] * .5
    damp = step(pool, -1.3, .2)
    film = step(pool, .2, 1.3)
    rim = np.exp(-((pool + .55) / .16) ** 2)
    # standing water hides the fine relief and leaves only slow ripples of level
    ripple = field("noise", 30, 30, 22, 2)
    h = p["h"] * (1 - film * .86) + film * (blur(p["h"], 9) * .8 + ripple * .10)
    v = p["v"] * (1 - .035 * damp - .025 * film) + rim * .006
    v = 1 + (v / v.mean() - 1) * .95
    r = p["r"] - .10 - damp * .26 - film * .30 + p["sand"] * .012 * (1 - film)
    return tint(level(v, 170), -.002), normal_map(h, p["mm"], .9), np.clip(r, .07, 1), np.zeros((N, N))


def bunker_floor():
    rng = np.random.RandomState(31)
    mm = 16 * STUD_MM / N
    sand = field("noise", 420, 420, 32, 2, .7)
    peel = field("noise", 120, 120, 33, 2, .5)
    big = field("noise", 6, 6, 34, 5, .5)
    mop = field("noise", 7, 7, 35, 8, .65, warp=.9)
    traffic = field("noise", 5, 5, 36, 4, .5)
    fine = field("noise", 60, 60, 37, 8, .68)
    # worn through to the concrete, only where feet and wheels pass
    worn = step(fine + traffic * .6, 2.35, 3.0)
    thin = step(fine * .8 + traffic * .9, .7, 2.6)
    # tyre marks: short curved passes that start and stop, two ribs of rubber each
    tyre = np.zeros((N, N), np.float32)
    for _ in range(7):
        n = 2600
        t = np.linspace(0, 1, n)
        a = rng.uniform(0, 2 * math.pi) + rng.normal(0, .9) * t
        x, y = rng.uniform(0, N) + np.cumsum(np.cos(a)) * .3, rng.uniform(0, N) + np.cumsum(np.sin(a)) * .3
        X, Y, W = [], [], []
        for o in np.arange(-17, 17.1, .5):
            rib = .25 if abs(abs(o) - 6) < 1.3 or abs(o) < .8 else 1.0
            press = np.sin(math.pi * t) ** .8 * rib * (.55 + .45 * (abs(o) / 17) ** 2) * (1 if abs(o) < 16 else .5)
            block = .7 + .3 * np.sign(np.sin(t * n * .3 * .9 + np.sign(o) * o * .35))
            X.append(x - np.sin(a) * o); Y.append(y + np.cos(a) * o); W.append(press * block * .15)
        tyre = np.maximum(tyre, splat(np.concatenate(X), np.concatenate(Y), np.concatenate(W)) * rng.uniform(.5, 1))
    tyre = np.clip(blur(tyre, .8), 0, 1) * step(fine, -1.2, 1.2)
    # boot marks: partial soles with bars, very faint, broken by noise
    boot = np.zeros((N, N), np.float32)
    for _ in range(26):
        cx, cy, th = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(0, 2 * math.pi)
        dx, dy = (XX - cx + N / 2) % N - N / 2, (YY - cy + N / 2) % N - N / 2
        a, b = dx * math.cos(th) + dy * math.sin(th), -dx * math.sin(th) + dy * math.cos(th)
        half = 10.5 + 1.5 * np.sin(a / 32 * 3.0 + .6)
        sole = step(half - np.abs(b), 0, 1.5) * step(32 - np.abs(a), 0, 5)
        bars = .35 + .65 * step(np.sin(a * 1.05 + np.abs(b) * .25), -.35, .25)
        gap = 1 - .8 * np.exp(-((a + 9) / 4) ** 2)
        fadeend = step(a * rng.choice([-1, 1]), -30, 22)
        boot = np.maximum(boot, sole * bars * gap * fadeend * rng.uniform(.35, 1))
    boot = boot * step(field("noise", 45, 45, 38, 6, .6), -.9, 1.1)
    fine_scr = scratches(rng, 1500, 90, 0, bend=.6)
    scuff = blur(scratches(rng, 150, 110, 7, bend=1.6), .7) * step(fine, -.8, 1.2)
    chips = pits(rng, 260, .6, 2.4, 2)
    coat = 1 - worn
    h = big * 1.1 + peel * .055 * coat + worn * (sand * .22 - .55) + sand * .02 - fine_scr * .12 - scuff * .06 - chips * .7
    v = 1 + mop * .012 + traffic * .008 + big * .006 + sand * .006 * (1 + worn) + worn * .025 + fine_scr * .025
    v = v + scuff * .02 - tyre * .075 - boot * .05 - chips * .10
    r = .33 + mop * .050 + thin * .13 + peel * .008 + sand * .008 + fine_scr * .16 + scuff * .20 + tyre * .15 + boot * .13
    r = r * coat + worn * (.62 + sand * .03) + chips * .2
    return tint(level(v, 182), .005), normal_map(h, mm, 1.0), np.clip(r, .16, .92), np.zeros((N, N))


def armor_paint():
    rng = np.random.RandomState(41)
    mm = 8 * STUD_MM / N
    peel = field("noise", 170, 170, 42, 2, .45)
    big = field("noise", 5, 5, 43, 4, .5)
    fine = field("noise", 70, 70, 44, 9, .66)
    where = field("noise", 7, 7, 45, 4, .55)
    grime = field("noise", 6, 6, 46, 9, .62, warp=.6)
    run = field("noise", 80, 5, 47, 4, .6)
    dust = field("noise", 380, 380, 48, 2, .7)
    field_c = fine + where * .45
    chip = step(field_c, 2.75, 2.85)
    primer = step(field_c, 2.6, 2.67) - chip
    knocks = pits(rng, 170, .8, 3.0, 2.4)
    chip = np.maximum(chip, step(knocks, .45, .6))
    primer = np.clip(np.maximum(primer, step(knocks, .12, .3)) - chip, 0, 1)
    deep = scratches(rng, 75, 150, 1.6, bend=.25)
    bare = np.maximum(chip, step(deep, .34, .6))
    light = scratches(rng, 1100, 80, 0, bend=.3)
    rub = step(where + fine * .35, .9, 2.6)
    coat = 1 - bare
    h = big * .5 + peel * .055 * coat - bare * .34 - primer * .14 - light * .06 - np.clip(deep, 0, 1) * .1 + bare * dust * .03
    h = blur(h, .45)
    dirt = np.clip(grime * .5 + np.clip(run, 0, 3) * .28 * step(grime, -.6, 1.4), -1, 2.4)
    halo = np.clip(blur(bare, 5) * 1.6, 0, 1) * coat
    v = 1 - dirt * .022 - halo * .05 + light * .035 + dust * .005 + peel * .003 - primer * .13 + rub * .015
    v = v * coat + bare * (1.04 + dust * .02 + fine * .015)
    r = .43 + dirt * .055 + peel * .012 + dust * .012 + light * .10 - rub * .09 + halo * .10 + primer * .22
    r = r * coat + bare * (.42 + dust * .03 + grime * .03)
    return tint(level(v, 202), .006), normal_map(h, mm, 1.0), np.clip(r, .18, .9), bare


def bare_steel():
    rng = np.random.RandomState(51)
    mm = 6 * STUD_MM / N
    b1 = field("noise", 5, 620, 52, 3, .6)
    b2 = field("noise", 22, 900, 53, 2, .6)
    b3 = field("noise", 4, 110, 54, 4, .6)
    brush = b1 * .55 + b2 * .55 + b3 * .3
    big = field("noise", 5, 5, 55, 4, .5)
    smear = field("noise", 5, 7, 56, 8, .62, warp=.8)
    mottling = field("noise", 40, 40, 57, 7, .62)
    dust = field("noise", 400, 400, 58, 2, .7)
    along = scratches(rng, 900, 200, 0, angle=0, spread=.05, bend=.04)
    cross = scratches(rng, 420, 110, 0, bend=.3)
    gouge = scratches(rng, 26, 130, 1.6, bend=.25)
    pit = pits(rng, 420, .6, 1.9, 2, step(smear, -.5, 1.5) + .1)
    ox = step(smear + mottling * .45, .7, 2.6)
    h = big * .45 + brush * .016 + mottling * .012 - along * .035 - cross * .06 - np.clip(gouge, 0, 1) * .15 - pit * .35
    v = 1 + brush * .012 + smear * .006 + mottling * .007 - ox * .03 + along * .02 + cross * .035 + gouge * .04 - pit * .13
    r = .39 + brush * .022 + smear * .013 + mottling * .011 + ox * .03 + dust * .008 + cross * .07 + pit * .2 - gouge * .08
    m = 1 - ox * .02 - pit * .2
    return tint(level(v, 200), -.006), normal_map(h, mm, 1.0), np.clip(r, .17, .85), np.clip(m, 0, 1)


def black_rubber():
    rng = np.random.RandomState(61)
    mm = 4 * STUD_MM / N
    cell = field("cell", 118, 118, 62, warp=.35, smooth=.35)
    cell = (cell - cell.mean()) / cell.std()
    pebble = -np.clip(cell, -2, 2.2)
    tiny = field("noise", 330, 330, 63, 3, .65)
    big = field("noise", 6, 6, 64, 5, .5)
    dustm = field("noise", 6, 6, 65, 9, .64, warp=.6)
    scr = scratches(rng, 260, 70, 0, bend=.6)
    scuff = blur(scratches(rng, 45, 90, 6, bend=1.0), .8) * step(tiny + pebble, -1, 1.5)
    h = pebble * .105 + tiny * .028 + big * .30 - scr * .08 - scuff * .03
    low = step(-pebble, .2, 1.8)
    v = 1 + pebble * .020 + tiny * .010 + dustm * .006 + low * step(dustm, 0, 2) * .02 + scr * .05 + scuff * .05
    r = .70 - pebble * .030 + tiny * .02 + dustm * .035 + scr * .05 + scuff * .08
    return tint(level(v, 200), .002), normal_map(h, mm, 1.0), np.clip(r, .45, .95), np.zeros((N, N))


def tread_plate():
    rng = np.random.RandomState(71)
    mm = 4 * STUD_MM / N
    cells = 24
    s = N / cells
    wx, wy = field("noise", 20, 20, 72, 2) * .35, field("noise", 20, 20, 73, 2) * .35
    X, Y = (XX + .5 + wx) / s, (YY + .5 + wy) / s
    cx, cy = np.floor(X).astype(int), np.floor(Y).astype(int)
    fx, fy = X - cx - .5, Y - cy - .5
    bar, ident = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
    var = rng.normal(0, 1, (cells, cells))
    for ox in (-1, 0, 1):
        for oy in (-1, 0, 1):
            ix, iy = cx + ox, cy + oy
            sg = np.where((ix + iy) % 2 == 0, 1.0, -1.0)
            dx, dy = fx - ox, fy - oy
            u, w = (dx * sg + dy) * .7071, (-dx * sg + dy) * .7071
            edge = .150 * np.clip(1 - (u / .50) ** 2, 0, 1) ** .75 - np.abs(w)   # lens outline
            q = step(edge, -.012, .062)
            ident = np.where(q > bar, var[iy % cells, ix % cells], ident)
            bar = np.maximum(bar, q)
    dust = field("noise", 380, 380, 74, 2, .7)
    fine = field("noise", 60, 60, 75, 8, .64)
    big = field("noise", 5, 5, 76, 4, .5)
    traffic = field("noise", 5, 5, 77, 5, .55, warp=.5)
    roll = field("noise", 10, 260, 78, 3, .6)
    top = step(bar, .8, 1.0)
    polish = top * step(traffic + fine * .55 + ident * .25, -1.2, 1.3)
    foot = np.clip(blur(bar, 4.5) * 2.2, 0, 1) * (1 - bar)          # dirt gathers against the bars
    grime = (1 - bar) * step(fine * .7 - traffic * .25 + foot * 1.5, -.3, 2.6)
    scr = scratches(rng, 700, 75, 0, bend=.3) * (.35 + .65 * bar)
    nick = pits(rng, 380, .6, 2.0, 2, bar * .9 + .08)
    h = bar * (1.75 + ident * .05 - polish * .12) + big * .45 + fine * .028 + dust * .016 - scr * .07 - nick * .3 + roll * .008
    v = 1 + fine * .010 + roll * .006 + dust * .006 - grime * .06 + polish * .055 + scr * .03 - nick * .07 - foot * .03
    r = .47 + fine * .025 + roll * .010 + dust * .012 + grime * .09 - polish * .17 + scr * .05 + traffic * -.012
    m = 1 - grime * .05
    return tint(level(v, 200), -.002), normal_map(h, mm, 1.0), np.clip(r, .2, .88), m


# name: builder, closest built-in material, studs per tile, preview part color
SETS = {
    "BunkerConcrete": (bunker_concrete, "Concrete", 12, (.62, .62, .60)),
    "BunkerFloor": (bunker_floor, "Concrete", 16, (.42, .44, .45)),
    "ArmorPaint": (armor_paint, "Metal", 8, (.30, .36, .33)),
    "BareSteel": (bare_steel, "Metal", 6, (.55, .57, .60)),
    "BlackRubber": (black_rubber, "Rubber", 4, (.09, .09, .095)),
    "WetConcrete": (wet_concrete, "Concrete", 12, (.45, .47, .47)),
    "TreadPlate": (tread_plate, "DiamondPlate", 4, (.52, .54, .56)),
}


# ---------------------------------------------------------------- files
def save_png(path, a):
    """8-bit PNG, grey or RGB, best of the per-row filters."""
    a = np.clip(np.rint(a * 255), 0, 255).astype(np.uint8)[::-1]
    if a.ndim == 2:
        a = a[:, :, None]
    hh, ww, ch = a.shape
    raw = a.reshape(hh, -1).astype(np.int16)
    left = np.pad(raw, ((0, 0), (ch, 0)))[:, :-ch]
    up = np.pad(raw, ((1, 0), (0, 0)))[:-1]
    ul = np.pad(up, ((0, 0), (ch, 0)))[:, :-ch]
    p = left + up - ul
    pa, pb, pc = abs(p - left), abs(p - up), abs(p - ul)
    paeth = np.where((pa <= pb) & (pa <= pc), left, np.where(pb <= pc, up, ul))
    opts = np.stack([raw, raw - left, raw - up, raw - (left + up) // 2, raw - paeth]).astype(np.uint8)
    cost = np.abs(opts.astype(np.int8).astype(np.int32)).sum(2)
    pick = cost.argmin(0)
    rows = b"".join(bytes([k]) + opts[k, i].tobytes() for i, k in enumerate(pick))

    def chunk(tag, d):
        return struct.pack(">I", len(d)) + tag + d + struct.pack(">I", zlib.crc32(tag + d))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", ww, hh, 8, {1: 0, 3: 2}[ch], 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


def load_png(path):
    im = bpy.data.images.load(path)
    im.colorspace_settings.name = "Non-Color"
    b = np.empty(im.size[0] * im.size[1] * im.channels, np.float32)
    im.pixels.foreach_get(b)
    b = b.reshape(im.size[1], im.size[0], -1)[:, :, :3].copy()
    bpy.data.images.remove(im)
    return b


def save_jpg(path, a):
    im = bpy.data.images.new("sheet", a.shape[1], a.shape[0])
    im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(np.concatenate([a, np.ones(a.shape[:2] + (1,))], -1).astype(np.float32).ravel())
    im.file_format = "JPEG"
    im.filepath_raw = path
    im.save()
    bpy.data.images.remove(im)


def seam_ratio(a):
    """Jump across the tile edge over the usual jump between neighbours. About 1 means no seam."""
    out = []
    for ax in (0, 1):
        d = np.abs(np.roll(a, -1, ax) - a).mean(axis=(1 - ax, 2)) * 255
        out.append((float(d[-1]), float(d[:-1].mean()), float((d[:-1] < d[-1]).mean())))
    return out


def sheet(name, m):
    """3 x 3 tiles: color map on the left, lit from the upper left on the right."""
    c, n, r = m["color"], m["normal"] * 2 - 1, m["roughness"][:, :, :1]
    L = np.array([-.55, .55, .63]); L /= np.linalg.norm(L)
    H = L + [0, 0, 1]; H /= np.linalg.norm(H)
    g = r ** 4 + 1e-4
    nh = np.clip((n * H).sum(-1, keepdims=True), 0, 1)
    spec = np.minimum(g / (math.pi * (nh ** 2 * (g - 1) + 1) ** 2), 4)
    lit = np.clip(c ** 2.2 * np.clip((n * L).sum(-1, keepdims=True), 0, 1) + spec * .05, 0, 1) ** (1 / 2.2)
    half = [np.tile(q.reshape(N // 4, 4, N // 4, 4, 3).mean((1, 3)), (3, 3, 1)) for q in (c, lit)]
    save_jpg(os.path.join(REND, name + "_tiled3x3.jpg"), np.concatenate(half, 1))


def scene_render(name, studs, color):
    """A wall, a floor and a bevelled box in the same material under a strip light. Units are studs."""
    s = reset()
    s.cycles.samples = 48
    s.cycles.use_denoising = True
    s.render.resolution_x, s.render.resolution_y = 1120, 700
    s.view_settings.view_transform = "Filmic"
    s.view_settings.look = "Medium High Contrast"
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    bs = t.nodes["Principled BSDF"]

    def tex(f, data):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(HERE, name, f + ".png"))
        n.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
        return n.outputs[0]
    mul = t.nodes.new("ShaderNodeMixRGB")
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1
    mul.inputs[2].default_value = tuple(q ** 2.2 for q in color) + (1,)
    t.links.new(tex("color", False), mul.inputs[1])
    t.links.new(mul.outputs[0], bs.inputs["Base Color"])
    t.links.new(tex("roughness", True), bs.inputs["Roughness"])
    t.links.new(tex("metalness", True), bs.inputs["Metallic"])
    nm = t.nodes.new("ShaderNodeNormalMap")
    t.links.new(tex("normal", True), nm.inputs["Color"])
    t.links.new(nm.outputs[0], bs.inputs["Normal"])

    def box(loc, size, rot=0, bevel=0):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
        o = bpy.context.object
        o.scale = size
        bpy.ops.object.transform_apply(scale=True)
        if bevel:
            b = o.modifiers.new("b", "BEVEL"); b.width, b.segments = bevel, 5
            bpy.ops.object.modifier_apply(modifier="b")
            bpy.ops.object.shade_smooth()
            compat.auto_smooth(o.data, math.radians(30))
        uv = o.data.uv_layers.active.data
        for p in o.data.polygons:            # projected from the sides, as the engine does
            k = int(np.argmax(np.abs(p.normal)))
            sg = 1 if p.normal[k] > 0 else -1
            for li in p.loop_indices:
                x, y, z = o.data.vertices[o.data.loops[li].vertex_index].co
                q = ((y * sg, z), (-x * sg, z), (x, y * sg))[k]
                uv[li].uv = (q[0] / studs + .31, q[1] / studs + .17)
        o.location, o.rotation_euler = loc, (0, 0, rot)
        o.data.materials.append(m)
        return o
    box((0, 6, 6), (44, 1, 16))
    box((0, -6, -.5), (44, 26, 1))
    box((3.4, .6, 2.25), (4.5, 4.5, 4.5), .5, .28)

    def strip(loc, rot, size, power, col):
        l = bpy.data.lights.new("l", "AREA")
        l.shape, l.size, l.size_y, l.energy, l.color = "RECTANGLE", size[0], size[1], power, col
        o = bpy.data.objects.new("l", l)
        o.location, o.rotation_euler = loc, rot
        s.collection.objects.link(o)
    strip((-1.5, 3.2, 11), (.35, 0, 0), (13, .35), 3200, (1, .95, .86))
    strip((-13, -6, 7), (0, -1.1, 0), (.4, 8), 1000, (.62, .78, 1))
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (.16, .17, .19, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    cam.data.lens = 30
    cam.location, cam.rotation_euler = (-3.5, -12.5, 5.4), (math.radians(82), 0, math.radians(-13))
    s.collection.objects.link(cam)
    s.camera = cam
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = 92
    s.render.filepath = os.path.join(REND, name + "_lit.jpg")
    bpy.ops.render.render(write_still=True)


def main():
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else list(SETS)
    jpath = os.path.join(HERE, "materials.json")
    info = {e["name"]: e for e in json.load(open(jpath))["materials"]} if os.path.exists(jpath) else {}
    for name in only:
        build, base, studs, color = SETS[name]
        maps = dict(zip(("color", "normal", "roughness", "metalness"), build()))
        os.makedirs(os.path.join(HERE, name), exist_ok=True)
        reset()
        back = {}
        for k, a in maps.items():
            p = os.path.join(HERE, name, k + ".png")
            save_png(p, a)
            back[k] = load_png(p)
            for ax, (edge, mid, rank) in zip(("vert", "horz"), seam_ratio(back[k])):
                print("CHECK %-15s %-9s %s edge %.2f interior %.2f rank %.2f" % (name, k, ax, edge, mid, rank))
            print("STAT  %-15s %-9s mean %s sd %.1f %d KB" % (name, k, (back[k].mean((0, 1)) * 255).round(1),
                  back[k][:, :, 0].std() * 255, os.path.getsize(p) // 1024))
        sheet(name, back)
        rgb = [int(round(q)) for q in back["color"].mean((0, 1)) * 255]
        info[name] = dict(name=name, baseMaterial=base, studsPerTile=studs, averageColor=rgb,
                          averageRoughness=round(float(back["roughness"].mean()), 3),
                          maps={k: "%s/%s.png" % (name, k) for k in maps})
        if "--no-render" not in argv:
            scene_render(name, studs, color)
    json.dump({"normalFormat": "OpenGL", "size": N, "materials": [info[n] for n in SETS if n in info]},
              open(jpath, "w"), indent=2)


main()
