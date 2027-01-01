#!/usr/bin/env python3
"""The surfaces for shared/MoreSkins.luau. Beside tools/make_paints.py, which it uses and leaves alone.

    python3 tools/make_more_paints.py pictures [name ...]   draws assets/paints_more/*.png
    python3 tools/make_more_paints.py model                 adds them to src/shared/Paints.model.json

Three legendary guns have a whole surface of their own: colour, normal, roughness and
metalness. The four patterns are drawn over the clear pictures of
make_paints.py (assets/paints), so every bolt, scratch and letter stays where it was.

AirGap_Glow and ZeroDay_Glow say where the gun shines by itself (SurfaceAppearance.EmissiveMaskContent).
They go in only with `model --glow`, because nobody has tried yet whether this Rojo can write that
property. Without them those lines are painted light, and do not shine in the dark.

`model` reads assets/paints_more/ids.json, {"AirGap": "rbxassetid://123", ...}, by file name
without .png. What has no id is left out. A legendary gun without its own _Normal, _Roughness
or _Metalness takes those of the plain gun. Run it after `make_paints.py model`, which writes
the file anew. Names of designs after the word `model` take only those: `model AirGap Splinter`.

Everything is drawn in studs on the model itself, not on the flat picture: y up, -z to the
muzzle or the front of a vehicle.
"""
import io
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_paints as old  # noqa: E402

ROOT = old.ROOT
CLEAR, OUT = f"{ROOT}/assets/paints", f"{ROOT}/assets/paints_more"
AIR, RIFLE, CARS = (f"{ROOT}/assets/{p}" for p in ("air/air.glb", "rifle/rifle.glb", "vehicles/vehicles.glb"))

# design -> the gun it is for
LEGENDS = {"AirGap": "Sidearm", "Reentry": "Rifle", "ZeroDay": "Rifle"}
MESHES = {"Sidearm": (AIR, "Air", ("AirSidearm_Body", "AirSidearm_Slide")), "Shotgun": (AIR, "Air", ("AirShotgun_Body", "AirShotgun_Pump")),
          "Rifle": (RIFLE, "Rifle", ("AirRifle_Body", "AirRifle_Bolt"))}
# What is printed on the plain guns. Not on the legendary ones.
PRINTED = {"Sidearm": ((1, 0.425, -0.55, 0.20), (-1, 0.47, -0.42, 0.16)), "Rifle": ((1, 0.600, 0.16, 0.20), (-1, 0.560, -0.30, 0.18), (-1, 0.490, -0.30, 0.10))}
GUN_PATTERNS = ("Splinter", "Contour", "Scrapyard", "Carbon")
CAR_PATTERNS = ("Splinter", "Contour", "Scrapyard")
MAPS = ("Normal", "Roughness", "Metalness")
STATES = ("", "Dented", "Smashed")


# THE MODEL FILE ---------------------------------------------------------------------

def write_model(only):
    has_glow, only = "--glow" in only, [n for n in only if n != "--glow"]
    ids = json.load(open(f"{OUT}/ids.json"))
    meshes = {}
    for group in json.load(open(f"{ROOT}/assets/roblox_ids.json")).values():
        if isinstance(group, dict):
            meshes.update({n: i for n, i in group.items() if isinstance(i, dict) and i.get("maps")})
    path = f"{ROOT}/src/shared/Paints.model.json"
    folder = json.load(open(path)) if os.path.exists(path) else {"ClassName": "Folder", "Children": []}
    new, left_out = {}, []

    def add(sheet, mesh, picture, own=None):
        if picture not in ids or mesh not in meshes:
            left_out.append(f"{sheet} ({'no picture' if picture not in ids else 'no ' + mesh})")
            return
        maps = dict(zip(MAPS, meshes[mesh]["maps"][1:]))
        for m in MAPS:
            maps[m] = ids.get(f"{own}_{m}", maps[m]) if own else maps[m]
        new[sheet] = {"Name": sheet, "ClassName": "SurfaceAppearance", "Properties": {"ColorMap": ids[picture], **{f"{m}Map": maps[m] for m in MAPS}}}
    for name, gun in LEGENDS.items():
        if not only or name in only:
            add(name, f"Air{gun}_Body", name, name)
            if has_glow and name in new and f"{name}_Glow" in ids:
                new[name]["Properties"].update(EmissiveMaskContent={"Content": {"Uri": ids[f"{name}_Glow"]}}, EmissiveStrength=3)
    for name in GUN_PATTERNS:
        if not only or name in only:
            for gun in ("Sidearm", "Shotgun", "Rifle"):
                add(f"{name}Air{gun}", f"Air{gun}_Body", f"{name}{'Rifle' if gun == 'Rifle' else 'Air'}")
    for name in CAR_PATTERNS:
        if not only or name in only:
            add(f"{name}Car", "CarShell_Body", f"{name}Car")
            for v in old.VEHICLES:
                for state in STATES:
                    add(f"{name}{v}{state}", f"{v}{state}Body_Body", f"{name}{v}{state}")
    folder["Children"] = [c for c in folder["Children"] if c["Name"] not in new] + [new[n] for n in sorted(new)]
    json.dump(folder, open(path, "w"), indent=1)
    print(f"{len(new)} surfaces added, {len(folder['Children'])} in all. Left out: {len(left_out)}" + "".join(f"\n  {n}" for n in left_out[:12]) + ("\n  ..." if len(left_out) > 12 else ""))


# WHERE EACH POINT OF THE PICTURE IS ---------------------------------------------------

def read_meshes(np, path, wanted):
    """Corners, places on the picture, triangles, normals, and which separate piece each triangle is."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    j, data = old.read_glb(path)

    def read(index):
        a = j["accessors"][index]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        raw = np.frombuffer(old.view(j, data, a["bufferView"]), kind, a["count"] * wide, a.get("byteOffset", 0))
        return raw.reshape(-1, wide) if wide > 1 else raw
    found = []
    for node in j["nodes"]:
        if "mesh" not in node or node["name"] not in wanted:
            continue
        xyz, uv, tri, nor, first = [], [], [], [], 0
        for p in j["meshes"][node["mesh"]]["primitives"]:
            if "TEXCOORD_0" in p["attributes"]:
                xyz.append(read(p["attributes"]["POSITION"]) + np.array(node.get("translation", [0, 0, 0])))
                uv.append(read(p["attributes"]["TEXCOORD_0"]))
                nor.append(read(p["attributes"]["NORMAL"]))
                tri.append(read(p["indices"]).reshape(-1, 3).astype(int) + first)
                first += len(xyz[-1])
        xyz, uv, tri, nor = (np.vstack(a) for a in (xyz, uv, tri, nor))
        _, same = np.unique(np.round(xyz * 2000).astype(int), axis=0, return_inverse=True)
        corner = same.ravel()[tri]
        ends = np.r_[corner[:, :2], corner[:, 1:]]
        n = corner.max() + 1
        _, label = connected_components(coo_matrix((np.ones(len(ends)), (ends[:, 0], ends[:, 1])), (n, n)), directed=False)
        found.append((node["name"], xyz, uv, tri, nor, label[corner[:, 0]]))
    return found


class Place:
    """at: studs. nor: which way it looks. box: the box of its piece, low and high. on: is there anything."""

    def __init__(self, np, path, wanted, size):
        from scipy import ndimage
        self.size = size
        self.at, self.nor = np.zeros((size, size, 3)), np.zeros((size, size, 3))
        self.low, self.high = np.zeros((size, size, 3)), np.zeros((size, size, 3))
        self.mesh, on = np.zeros((size, size), int), np.zeros((size, size), bool)
        scale = []
        for name, xyz, uv, tri, nor, label in read_meshes(np, path, wanted):
            m, boxes = wanted.index(name), {}
            for c in np.unique(label):
                v = xyz[tri[label == c]].reshape(-1, 3)
                boxes[c] = (v.min(0), v.max(0))
            for t, c in zip(tri, label):
                q, w, n = uv[t] * size, xyz[t], nor[t]
                lo = np.maximum(np.floor(q.min(0)).astype(int) - 1, 0)
                hi = np.minimum(np.ceil(q.max(0)).astype(int) + 2, size)
                (x1, y1), (x2, y2), (x3, y3) = q
                d = (y2 - y3) * (x1 - x3) + (x3 - x2) * (y1 - y3)
                if (hi <= lo).any() or abs(d) < 1e-9:
                    continue
                gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
                a = ((y2 - y3) * (gx - x3) + (x3 - x2) * (gy - y3)) / d
                b = ((y3 - y1) * (gx - x3) + (x1 - x3) * (gy - y3)) / d
                isin = np.minimum(np.minimum(a, b), 1 - a - b) > -1e-3
                if not isin.any():
                    continue
                part = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
                k = np.stack([a, b, 1 - a - b], -1)[isin]
                self.at[part][isin] = k @ w
                self.nor[part][isin] = k @ n
                self.low[part][isin], self.high[part][isin] = boxes[c]
                self.mesh[part][isin] = m
                on[part][isin] = True
                area = np.linalg.norm(np.cross(w[1] - w[0], w[2] - w[0]))
                if area > 1e-6:
                    scale.append((area, abs(d) / area))
        scale = np.array(scale)
        self.density = float(np.sqrt(np.average(scale[:, 1], weights=scale[:, 0])))  # points to a stud
        # A few points past every edge: smaller copies of the picture mix them in.
        near = ndimage.distance_transform_edt(~on, return_distances=True, return_indices=True)
        reach = near[0] <= 5
        iy, ix = near[1][0][reach], near[1][1][reach]
        for a in (self.at, self.nor, self.low, self.high, self.mesh):
            a[reach] = a[iy, ix]
        self.on = reach
        self.nor /= np.maximum(np.linalg.norm(self.nor, axis=-1, keepdims=True), 1e-6)
        self.list = np.nonzero(self.on)

    def take(self):
        """Only the points that are on it, as plain lists. `put` brings them back."""
        return [a[self.list] for a in (self.at, self.nor, self.low, self.high, self.mesh)]

    def put(self, np, values, empty=0.0):
        full = np.full((self.size, self.size) + np.asarray(values).shape[1:], empty, float)
        full[self.list] = values
        return full


# DRAWING TOOLS --------------------------------------------------------------------------

def rgb(np, *c):
    return np.array(c, float)


def mix(np, a, b, much):
    m = np.asarray(much)
    return a * (1 - m[..., None]) + b * m[..., None] if np.ndim(a) > 0 and np.shape(a)[-1:] == (3,) else a * (1 - m) + b * m


def fbm(np, p, scale, seed, steps=4):
    total, much, size = 0, 0, 1.0
    for i in range(steps):
        total = total + old.noise(np, p, scale * 2 ** i, seed + i) * size
        much += size
        size *= 0.5
    return total / much


def unroll(np, at, nor, half):
    """The sides, with the top and the front folded out from their edges: along, and up."""
    side, top, front = np.abs(nor[:, 0]), np.abs(nor[:, 1]), np.abs(nor[:, 2])
    inward = np.maximum(half - np.abs(at[:, 0]), 0)
    is_top, is_front = (top > side) & (top >= front), (front > side) & (front > top)
    return at[:, 2] + np.where(is_front, np.sign(nor[:, 2]) * inward, 0), at[:, 1] + np.where(is_top, np.sign(nor[:, 1]) * inward, 0)


def cracks(np, p, cell, seed, wobble):
    """How far each point is from the nearest crack, in studs, and a number for its shard."""
    from scipy.spatial import cKDTree
    random = np.random.default_rng(seed)
    q = p + np.stack([fbm(np, p, 1.6 / cell, seed + 10 * i, 3) for i in range(3)], -1) * wobble
    low, high = q.min(0) - cell, q.max(0) + cell
    count = int(np.prod((high - low) / cell)) + 8
    seeds = random.uniform(low, high, (count, 3))
    _, index = cKDTree(seeds).query(q, k=3)
    a, best = seeds[index[:, 0]], np.full(len(q), 1e9)
    for k in (1, 2):
        b = seeds[index[:, k]]
        way = b - a
        best = np.minimum(best, np.abs(np.einsum("ij,ij->i", (a + b) / 2 - q, way)) / np.linalg.norm(way, axis=1))
    return best, random.uniform(0, 1, count)[index[:, 0]]


def hexes(np, u, v, size):
    """How far from the edge of its hexagon, in studs, and the middle of that hexagon."""
    w, h = size * 3 ** 0.5, size * 1.5
    best = np.full(u.shape, 1e9)
    cu, cv = np.zeros_like(u), np.zeros_like(u)
    row0 = np.round(v / h)
    for dr in (-1, 0, 1):
        row = row0 + dr
        shift = (row % 2) * w / 2
        x = np.round((u - shift) / w) * w + shift
        y = row * h
        d = (u - x) ** 2 + (v - y) ** 2
        less = d < best
        best, cu, cv = np.where(less, d, best), np.where(less, x, cu), np.where(less, y, cv)
    x, y = np.abs(u - cu), np.abs(v - cv)
    return size * 3 ** 0.5 / 2 - np.maximum(x, x * 0.5 + y * 3 ** 0.5 / 2), cu, cv


FINE = 200  # points to a stud on the picture that is being drawn


def sides(np, p, n, draw, scale, box):
    """What `draw(pen, px)` draws on a flat sheet, seen on the right and on the left side of the gun.
    px turns studs (z, y) into points. Gives 0 to 1 for each point of the list."""
    from PIL import Image, ImageDraw
    from scipy import ndimage
    (z0, y0), (z1, y1) = box
    wide, tall = int((z1 - z0) * scale), int((y1 - y0) * scale)
    result = np.zeros(len(p))
    for sign in (1, -1):
        sheet = Image.new("L", (wide, tall), 0)

        def px(z, y):
            return ((z1 - z) * scale if sign > 0 else (z - z0) * scale, (y1 - y) * scale)
        draw(ImageDraw.Draw(sheet), px, sign, sheet)
        a = ndimage.gaussian_filter(np.asarray(sheet).astype(float) / 255, 0.42 * scale / FINE)
        x, y = px(p[:, 2], p[:, 1])
        ok = (n[:, 0] * sign > 0.5) & (x >= 0) & (x < wide - 1) & (y >= 0) & (y < tall - 1)
        x, y = x[ok], y[ok]
        i, j = y.astype(int), x.astype(int)
        f, g = y - i, x - j
        result[ok] = (a[i, j] * (1 - f) + a[np.minimum(i + 1, tall - 1), j] * f) * (1 - g) + (a[i, np.minimum(j + 1, wide - 1)] * (1 - f) + a[np.minimum(i + 1, tall - 1), np.minimum(j + 1, wide - 1)] * f) * g
    return result


class Look:
    """What a surface is made of, point by point: colour, roughness, metal, height (studs)."""

    def __init__(self, np, count):
        self.color, self.rough, self.metal, self.height = np.zeros((count, 3)), np.full(count, 0.6), np.zeros(count), np.zeros(count)
        self.light = np.zeros(count)  # what shines by itself
        self.old = np.ones(count)  # how much is left of the old scratches and edges over it

    def lay(self, np, much, color=None, rough=None, metal=None, height=None):
        m = np.clip(np.asarray(much, float), 0, 1)
        if color is not None:
            self.color = self.color * (1 - m[:, None]) + np.asarray(color) * m[:, None]
        for name, value in (("rough", rough), ("metal", metal), ("height", height)):
            if value is not None:
                setattr(self, name, getattr(self, name) * (1 - m) + np.asarray(value) * m)


# THE THREE LEGENDARY GUNS ------------------------------------------------------------------
# Each takes the lists of `Place.take` and gives back a Look. `y1 < 0` and so on picks out the
# separate pieces of a gun by the box each of them has.

def air_gap(np, at, nor, low, high, mesh):
    """1. White ceramic shells over a graphite frame. Nothing touches: a black gap runs between
    them, with a hair of light in it. The one machine that EON can't reach."""
    x, y, z = at.T
    look = Look(np, len(at))
    grain = fbm(np, at, 60, 3, 2)
    look.lay(np, np.ones(len(at)), rgb(np, 30, 32, 35) + grain[:, None] * 3, 0.55, 0.1)
    slide, frame, grip = mesh == 1, (high[:, 1] > 0.3) & (low[:, 1] > 0.05) & (high[:, 2] > 0.3) & (mesh == 0), (low[:, 1] < -0.3) & (high[:, 1] > 0.1)
    u, v = unroll(np, at, nor, 0.1)
    px = 1 / 340
    # The shells of the slide, cut on the slant, with a step between them.
    slant = z + (v - 0.45) * 0.55
    cuts = [-0.645, -0.56]
    gap = np.min([np.abs(slant - c) for c in cuts], 0)
    low_edge = np.abs(v - 0.365)
    shell = slide * soft(np, gap, 0.017, 0.017 + px * 2) * soft(np, v - 0.372, 0, px * 2)
    tone = np.where(slant > cuts[1], 1.0, 0.0)
    white = rgb(np, 226, 228, 226) + (fbm(np, at, 7, 11, 3) * 4)[:, None] - tone[:, None] * 5
    look.lay(np, shell, white, 0.24, 0.0, 0.006)
    look.old = np.where(shell > 0.5, 0.22, 1.0)
    # One shell of the frame, and a plate let into each side of the grip.
    plate = frame * soft(np, np.abs(x) - 0.07, 0, 0.01) * soft(np, 0.30 - y, 0, px * 2) * soft(np, y - 0.135, 0, px * 2) * soft(np, slant + 0.86, 0, px * 2) * soft(np, 0.20 - slant, 0, px * 2)
    look.lay(np, plate, white - 4, 0.26, 0.0, 0.005)
    d, _, _ = hexes(np, z + 0.28 * y, y, 0.017)
    look.lay(np, grip * soft(np, d, 0.0025, 0.005), rgb(np, 44, 47, 51), 0.62, 0.05, 0.003)
    # The light: in the long gap, and in one of the cuts.
    line = slide * np.maximum(1 - soft(np, low_edge, 0.0035, 0.0035 + px * 1.5), (1 - soft(np, np.abs(slant - cuts[1]), 0.0035, 0.0035 + px * 1.5)) * (v > 0.365))
    look.lay(np, line, rgb(np, 98, 244, 222), 0.3, 0, 0.001)
    look.light = line * 0.8
    return look


def reentry(np, at, nor, low, high, mesh):
    """3. Stainless steel with black heat tiles on its belly, burnt blue at the muzzle. It came back down."""
    x, y, z = at.T
    look = Look(np, len(at))
    streak = old.noise(np, at * np.array([1, 1, 0.06]), 90, 2) * 0.6 + old.noise(np, at * np.array([1, 1, 0.1]), 31, 7) * 0.4
    steel = rgb(np, 176, 179, 182) + streak[:, None] * 13
    look.lay(np, np.ones(len(at)), steel, 0.30 + streak * 0.07, 1.0, streak * 0.0006)
    # Heat, from the muzzle back: straw, bronze, purple, blue.
    heat = np.clip((-z - 1.15) / 1.0 + fbm(np, at, 5, 9, 3) * 0.10, 0, 1)
    stops = [(0.0, (176, 179, 182)), (0.22, (206, 180, 120)), (0.42, (186, 120, 62)), (0.60, (120, 58, 104)), (0.78, (46, 66, 156)), (1.0, (64, 128, 172))]
    tint = np.stack([np.interp(heat, [s[0] for s in stops], [s[1][c] for s in stops]) for c in range(3)], -1)
    look.lay(np, soft(np, heat, 0.02, 0.2), tint + streak[:, None] * 9, 0.26)
    # The tiles. Up from below, further up towards the front, and always whole ones.
    u, v = unroll(np, at, nor, 0.1)
    size = 0.040
    d, cu, cv = hexes(np, u, v, size)
    random = np.abs(np.sin(cu * 311.7 + cv * 127.1) * 43758.5453) % 1
    grip, mag = (low[:, 1] < -0.3) & (high[:, 2] > 0.1), (low[:, 1] < -0.25) & (high[:, 2] < -0.3)
    stock = low[:, 2] > 0.3
    line = np.where(stock, 0.30, 0.475 + 0.05 * np.sin(cu * 3.1 + 0.6)) + (random - 0.5) * 0.075
    there = (cv < line) & ~((high[:, 2] < -1.6) & (low[:, 2] < -1.9)) & (np.abs(nor[:, 2]) < 0.8)
    there |= grip | mag
    gone = (random > 0.965) & ~grip  # two or three fell off on the way down
    tile = there & ~gone
    flat = soft(np, d, 0.0028, 0.0050)
    shade = rgb(np, 23, 24, 27) + ((random - 0.5) * 9)[:, None] + (fbm(np, at, 26, 15, 2) * 4)[:, None]
    ash = soft(np, fbm(np, at * np.array([1, 1, 0.35]), 6, 40, 3), 0.18, 0.55) * 0.5
    look.lay(np, tile, rgb(np, 8, 8, 9), 0.9, 0.0, 0.0)
    look.lay(np, tile * flat, mix(np, shade, np.broadcast_to(rgb(np, 96, 88, 82), shade.shape), ash), 0.72, 0.0, 0.006)
    look.lay(np, there & gone, rgb(np, 150, 138, 116), 0.85, 0.0, 0.0)
    return look


def traces(np, seed, box, pitch, count, near):
    """The ways of a circuit board: along, then at 45 degrees, then along again, and a pad at the end."""
    random = np.random.default_rng(seed)
    (z0, y0), (z1, y1) = box
    ways, used = [], set()
    for _ in range(count):
        r, c = int(random.integers(0, int((y1 - y0) / pitch))), int((near - z0) / pitch + random.normal(0, 3))
        way, step = [(c, r)], int(random.choice([-1, 1], p=[0.72, 0.28]))
        if (c, r) in used:
            continue
        used.add((c, r))
        for _ in range(int(random.integers(3, 8))):
            turn = int(random.choice([0, 0, 1, -1]))
            for _ in range(int(random.integers(2, 11)) if turn == 0 else int(random.integers(1, 4))):
                c, r = c + step, r + turn
                if (c, r) in used or (c, r - turn) in used and turn:
                    break
                used.add((c, r))
                way.append((c, r))
            else:
                continue
            break
        if len(way) > 5:
            ways.append([(z0 + c * pitch, y0 + r * pitch) for c, r in way])
    return ways


def zero_day(np, at, nor, low, high, mesh):
    """4. Cut from EON's own shell. Black glass, and its thoughts still run in it, red."""
    x, y, z = at.T
    look = Look(np, len(at))
    swirl = fbm(np, at, 4, 51, 4)
    look.lay(np, np.ones(len(at)), rgb(np, 17, 17, 21) + swirl[:, None] * rgb(np, 7, 6, 9), 0.16, 0.35)
    # Plates of two blacks, one dull, one like glass.
    u, v = unroll(np, at, nor, 0.1)
    d, plate = cracks(np, np.stack([np.zeros_like(u), np.floor((v + 0.35 * u) / 0.17) * 0.17, np.floor((u - 0.5 * v) / 0.36) * 0.36], -1), 0.3, 8, 0.0)
    look.lay(np, plate > 0.55, rgb(np, 27, 27, 31), 0.46, 0.2)
    box = ((-2.3, -0.45), (0.9, 1.05))
    ways = [traces(np, s, box, 0.019, 240, -0.55) for s in (3, 4)]

    def lines(wide, pads):
        def draw(pen, px, sign, sheet):
            for way in ways[0 if sign > 0 else 1]:
                points = [px(*p) for p in way]
                pen.line(points, fill=255, width=max(1, round(wide * 900)), joint="curve")
                for (a, b), isit in ((points[0], True), (points[-1], True)):
                    r = pads * 900
                    pen.ellipse((a - r, b - r, a + r, b + r), fill=255)
        return draw
    red, core = sides(np, at, nor, lines(0.0068, 0.0085), 900, box), sides(np, at, nor, lines(0.0028, 0.0045), 900, box)
    far = np.exp(-((z + 0.55) / 0.85) ** 2)  # brightest over the magazine, and dying away
    skip = (low[:, 1] < -0.3) & (high[:, 2] > 0.1)  # not on the grip
    look.lay(np, red * (0.35 + 0.65 * far) * ~skip, rgb(np, 176, 16, 10), 0.35, 0.0, 0.0015)
    look.lay(np, core * far * ~skip, rgb(np, 255, 92, 64), 0.35, 0.0, 0.0015)
    look.light = np.maximum(red * 0.45, core) * far * ~skip
    # Its eye, on the magazine well.
    for cz, cy, r in ((-0.57, 0.285, 0.085),):
        q = np.hypot(z - cz, y - cy)
        is_side = np.abs(nor[:, 0]) > 0.5
        look.lay(np, is_side * soft(np, r + 0.012 - q, 0, 0.004), rgb(np, 6, 6, 8), 0.12, 0.3, -0.002)
        look.lay(np, is_side * soft(np, r - q, 0, 0.004) * soft(np, q - r + 0.011, 0, 0.004), rgb(np, 214, 26, 14), 0.3, 0.0)
        ticks = np.cos(np.arctan2(y - cy, z - cz) * 24) > 0.1
        look.lay(np, is_side * ticks * soft(np, r - 0.022 - q, 0, 0.003) * soft(np, q - r + 0.036, 0, 0.003), rgb(np, 150, 16, 10), 0.3, 0.0)
        look.lay(np, is_side * (1 - soft(np, q, 0.006, r * 0.5)), rgb(np, 255, 58, 34), 0.3, 0.0)
        look.light = np.where(is_side & (q < r + 0.012), np.maximum(1 - soft(np, q, 0.006, r * 0.5), 0.6 * soft(np, r - q, 0, 0.004) * soft(np, q - r + 0.011, 0, 0.004)), look.light)
        look.lay(np, is_side * (1 - soft(np, q, 0.008, 0.014)), rgb(np, 255, 214, 190), 0.3, 0.0)
    return look


DRAWN = {"AirGap": air_gap, "Reentry": reentry, "ZeroDay": zero_day}
soft = old.soft


# THE FOUR PATTERNS --------------------------------------------------------------------------
# `unit` is how big things are: 1 on a gun, about 9 on a vehicle. Each gives back a colour.

def splinter(np, at, nor, unit, half, seed=5):
    """7. Long broken shapes, hard edges, four greys and one of them orange."""
    random = np.random.default_rng(seed)
    u, v = unroll(np, at, nor, half)
    u, v = u / unit, v / unit
    color = np.broadcast_to(rgb(np, 104, 109, 110), at.shape).copy()
    tones = [rgb(np, 47, 51, 55), rgb(np, 158, 161, 156), rgb(np, 47, 51, 55), rgb(np, 74, 80, 84), rgb(np, 158, 161, 156), rgb(np, 30, 32, 35)]
    lo, hi = (u.min(), v.min()), (u.max(), v.max())
    count = int((hi[0] - lo[0]) * (hi[1] - lo[1]) / 0.030)
    for i in range(count):
        cx, cy = random.uniform(lo[0], hi[0]), random.uniform(lo[1], hi[1])
        lean = random.choice([0.62, -0.5, 2.5]) + random.normal(0, 0.16)
        long, thin = random.uniform(0.16, 0.40), random.uniform(0.035, 0.085)
        corners = np.array([[-long, -thin * random.uniform(0.0, 0.5)], [random.uniform(-0.3, 0.3) * long, -thin], [long, random.uniform(-0.3, 0.3) * thin], [random.uniform(-0.4, 0.4) * long, thin]])
        orange = i % 17 == 9
        if orange:
            corners *= 0.55
        c, s = np.cos(lean), np.sin(lean)
        corners = corners @ np.array([[c, s], [-s, c]]) + (cx, cy)
        near = (np.abs(u - cx) < long * 1.1) & (np.abs(v - cy) < long * 1.1)
        if not near.any():
            continue
        p, q = u[near], v[near]
        inside = np.full(p.shape, 1e9)
        for k in range(4):
            a, b = corners[k], corners[(k + 1) % 4]
            edge = b - a
            inside = np.minimum(inside, ((p - a[0]) * -edge[1] + (q - a[1]) * edge[0]) / max(np.hypot(*edge), 1e-6))
        m = soft(np, inside, -0.0012, 0.0012)[:, None]
        tone = rgb(np, 206, 88, 26) if orange else tones[i % len(tones)]
        color[near] = color[near] * (1 - m) + tone * m
    return color


def contour(np, at, nor, unit, half, seed=9):
    """8. The lines of a map, over forest green. Every fifth one is the heavy one."""
    p = at / unit
    p = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], -1)

    def land(q):
        return (fbm(np, q * np.array([1, 1, 0.8]), 2.0, seed, 3) + 1) * 13
    h, e = land(p), 0.004
    slope = np.sqrt(sum(((land(p + e * d) - h) / e) ** 2 for d in np.eye(3)))
    level = np.round(h)
    far = np.abs(h - level) / np.maximum(slope, np.median(slope) * 0.6)  # on the flat a line would be a lake
    heavy = level % 5 == 0
    wide = np.where(heavy, 0.0046, 0.0019)
    line = 1 - soft(np, far, wide, wide + 0.0026)
    ground = mix(np, np.broadcast_to(rgb(np, 32, 44, 38), at.shape), np.broadcast_to(rgb(np, 58, 74, 60), at.shape), np.clip((h - 9) / 9, 0, 1))
    ink = np.where(heavy[:, None], rgb(np, 222, 196, 138), rgb(np, 160, 152, 112))
    return mix(np, ground, ink, line * np.where(heavy, 1.0, 0.8))


def scrapyard(np, at, nor, unit, half, seed=13):
    """9. Old turquoise paint, gone chalky in the sun, with the rust coming through."""
    p = at / unit
    p = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], -1)
    chalk = fbm(np, p, 3.2, seed, 4)
    up = np.clip(nor[:, 1], 0, 1)
    deep, pale = ((52, 76, 80), (112, 134, 130)) if unit == 1 else ((74, 122, 120), (152, 180, 170))  # a gun is darker
    color = mix(np, np.broadcast_to(rgb(np, *deep), at.shape), np.broadcast_to(rgb(np, *pale), at.shape), np.clip(0.42 + chalk * 0.7 + up * 0.35, 0, 1))
    drip = np.stack([p[:, 0], p[:, 1] * 0.22, p[:, 2]], -1)
    eaten = fbm(np, p, 4.4, seed + 20, 5) * 0.72 + fbm(np, drip, 12, seed + 30, 3) * 0.42 + up * 0.05 + (0.03 if unit == 1 else 0)
    color = mix(np, color, np.broadcast_to(rgb(np, 134, 134, 126), at.shape), soft(np, eaten, 0.155, 0.17) * 0.9)  # primer
    rust = mix(np, np.broadcast_to(rgb(np, 88, 42, 22), at.shape), np.broadcast_to(rgb(np, 156, 82, 36), at.shape), np.clip(0.5 + fbm(np, p, 24, seed + 40, 3) * 1.1, 0, 1))
    color = mix(np, color, rust, soft(np, eaten, 0.20, 0.225))
    color = mix(np, color, np.broadcast_to(rgb(np, 52, 29, 20), at.shape), soft(np, eaten, 0.34, 0.5) * 0.8)
    stain = soft(np, fbm(np, drip * np.array([1, 0.6, 1]), 15, seed + 50, 2), 0.12, 0.6) * soft(np, eaten, -0.05, 0.2)
    return mix(np, color, np.broadcast_to(rgb(np, 122, 70, 38), at.shape), stain * 0.38)


def carbon(np, at, nor, unit, half, seed=0):
    """10. Woven carbon under clear varnish."""
    u, v = unroll(np, at, nor, half)
    u, v = u / unit, v / unit
    size = 0.0165
    i, j = np.floor(u / size), np.floor(v / size)
    f, g = u / size - i, v / size - j
    over = (i + j) % 4 < 2  # two over, two under
    across = np.where(over, f, g)
    bulge = np.sin(np.pi * across) ** 0.7
    thread = 0.5 + 0.5 * np.sin(np.where(over, g, f) * np.pi * 2 * 4)
    tone = np.where(over, 26 + 40 * bulge, 15 + 21 * bulge) * (0.9 + 0.1 * thread)
    return tone[:, None] * rgb(np, 0.96, 1.0, 1.06)


PATTERNS = {"Splinter": splinter, "Contour": contour, "Scrapyard": scrapyard, "Carbon": carbon}


# DRAWING THEM ---------------------------------------------------------------------------------

def over(np, color, clear):
    """What make_paints.py left over the paint, the dark and the light of it and whatever is not paint."""
    a = clear[..., 3:] / 255
    return color * (1 - a) + clear[..., :3] * a


def draw(only):
    import numpy as np
    from PIL import Image
    from scipy import ndimage
    os.makedirs(OUT, exist_ok=True)

    def open_(path):
        return np.asarray(Image.open(path).convert("RGBA")).astype(float)

    def save(name, a, kind="RGB"):
        a = np.clip(np.round(a / 3) * 3 if kind == "RGB" and not name.endswith("Normal") else a, 0, 255)
        Image.fromarray((a + 0.5).clip(0, 255).astype("uint8"), kind).save(f"{OUT}/{name}.png", optimize=True)
        print(name, os.path.getsize(f"{OUT}/{name}.png") // 1024, "KB", flush=True)
    places = {}

    def place(path, wanted, size):
        key = (path, wanted)
        if key not in places:
            places.clear()
            places[key] = Place(np, path, wanted, size)
        return places[key]
    for name, gun in sorted(LEGENDS.items(), key=lambda i: i[1]):
        if only and name not in only:
            continue
        path, atlas, wanted = MESHES[gun]
        p = place(path, wanted, 2048)
        print(gun, round(p.density), 'points to a stud', flush=True)
        global FINE
        FINE = p.density
        look = DRAWN[name](np, *p.take())
        plain = np.asarray(old.picture(path, f"{atlas}_Color")).astype(float)
        mask = old.paint_of(np, "gun", plain)
        both = np.asarray(old.picture(path, f"{atlas}_Metalness-{atlas}_Roughness")).astype(float)
        bumps = np.asarray(old.picture(path, f"{atlas}_Normal")).astype(float) / 127.5 - 1
        clear = open_(f"{CLEAR}/{atlas}.png")
        bare = ndimage.binary_dilation(ndimage.binary_opening(mask < 0.5, iterations=3), iterations=4)  # the chamber, a shell: not paint at all
        for side, y, z, wide in PRINTED[gun]:
            word = (p.nor[..., 0] * side > 0.5) & (np.abs(p.at[..., 1] - y) < 0.024) & (np.abs(p.at[..., 2] - z) < wide) & p.on & ~bare
            clear[word & (mask < 0.9), 3], mask[word] = 0, 1
        clear[..., 3] *= np.where(bare, 1, p.put(np, look.old, 1))
        on = p.on[..., None]
        save(name, over(np, p.put(np, look.color), clear) * on)
        save(f"{name}_Roughness", (p.put(np, look.rough) * 255 * mask + both[..., 1] * (1 - mask)) * p.on, "L")
        save(f"{name}_Metalness", (p.put(np, look.metal) * 255 * mask + both[..., 2] * (1 - mask)) * p.on, "L")
        if look.light.any():
            save(f"{name}_Glow", p.put(np, look.light) * 255 * p.on, "L")
        high = ndimage.gaussian_filter(p.put(np, look.height), 0.6) * p.density
        down, right = np.gradient(high)
        bumps = np.dstack([bumps[..., 0] - right * p.on * mask, bumps[..., 1] + down * p.on * mask, bumps[..., 2]])
        bumps /= np.maximum(np.linalg.norm(bumps, axis=-1, keepdims=True), 1e-6)
        save(f"{name}_Normal", np.where(on, bumps * 127.5 + 127.5, np.array([128, 128, 255.0])))
    jobs = []
    for name in GUN_PATTERNS:
        jobs += [(name, "Air", AIR, MESHES["Sidearm"][2] + MESHES["Shotgun"][2], 2048, 1, 0.1), (name, "Rifle", RIFLE, MESHES["Rifle"][2], 2048, 1, 0.1)]
    for name in CAR_PATTERNS:
        jobs.append((name, "Car", CARS, ("CarShell_Body", "CarDoorL_Body", "CarDoorR_Body"), 1024, 9, 3.4))
        for v in old.VEHICLES:
            for state in STATES:
                jobs.append((name, v + state, f"{old.TEN}/{v.lower()}/{v}{state}.glb", v, 1024, 9, 3.2))
    for name, target, path, wanted, size, unit, half in sorted(jobs, key=lambda i: (i[1], i[0])):
        if only and name not in only and name + target not in only and target not in only:
            continue
        if isinstance(wanted, str):
            j, _ = old.read_glb(path)
            state = target[len(wanted):]
            wanted = tuple(n["name"] for n in j["nodes"] if "mesh" in n and n["name"].endswith("_Body") and "Wheel" not in n["name"] and "Steer" not in n["name"])
        p = place(path, wanted, size)
        at, nor, *_ = p.take()
        save(f"{name}{target}", over(np, p.put(np, PATTERNS[name](np, at, nor, unit, half)), open_(f"{CLEAR}/{target}.png")) * p.on[..., None])


if __name__ == "__main__":
    {"pictures": draw, "model": write_model}[sys.argv[1]](sys.argv[2:])
