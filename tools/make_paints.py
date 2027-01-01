#!/usr/bin/env python3
"""The surfaces that client/Paint.luau puts on, for the skins of shared/Skins.luau.

    python3 tools/make_paints.py pictures     draws assets/paints/*.png from the models' own pictures
    python3 tools/make_paints.py model        writes src/shared/Paints.model.json, once the pictures are uploaded

A surface of a skin is the model's own colour picture with the paint taken out: there it is clear,
with only the light and dark of it left, so that the Color of the part is seen through it. One
picture does for every colour. The three legendary guns have one of their own each.

`model` reads two files: assets/paints/ids.json, {"Packer": "rbxassetid://123", ...}, the pictures
after the upload, and assets/roblox_ids.json for the model's own normal, roughness and metalness.
What has no id yet is left out, and then the old surface is only tinted.
"""
import io
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = f"{ROOT}/assets/paints"
TEN = os.environ.get("TEN", f"{ROOT}/assets/ten-vehicles")  # where the ten new models are
VEHICLES = ["Packer", "Ridgeback", "Bulwark", "Longhaul", "Anvil", "Unit07", "Goliath", "Outrider", "Drover", "Bandit"]

# sheet -> the mesh that has its other three pictures, and the picture it is made from
SHEETS = {"Car": ("CarShell_Body", "Car"), "AirSidearm": ("AirSidearm_Body", "Air"), "AirShotgun": ("AirShotgun_Body", "Air"), "AirRifle": ("AirRifle_Body", "Rifle"),
          "LastWord": ("AirSidearm_Body", "LastWord"), "Thunderhead": ("AirShotgun_Body", "Thunderhead"), "Nightjar": ("AirRifle_Body", "Nightjar")}
for v in VEHICLES:
    for state in ("", "Dented", "Smashed"):
        SHEETS[v + state] = (f"{v}{state}Body_Body", v + state)


# THE MODEL FILE ---------------------------------------------------------------------

def write_model():
    ids = json.load(open(f"{OUT}/ids.json"))
    meshes = {}
    for group in json.load(open(f"{ROOT}/assets/roblox_ids.json")).values():
        if isinstance(group, dict):
            meshes.update({n: i for n, i in group.items() if isinstance(i, dict) and i.get("maps")})
    children, left_out = [], []
    for sheet, (mesh, picture) in sorted(SHEETS.items()):
        if picture not in ids or mesh not in meshes:
            left_out.append(f"{sheet} ({'no picture' if picture not in ids else 'no ' + mesh})")
            continue
        _, normal, rough, metal = meshes[mesh]["maps"]
        children.append({"Name": sheet, "ClassName": "SurfaceAppearance", "Properties": {
            "ColorMap": ids[picture], "NormalMap": normal, "RoughnessMap": rough, "MetalnessMap": metal}})
    json.dump({"ClassName": "Folder", "Children": children}, open(f"{ROOT}/src/shared/Paints.model.json", "w"), indent=1)
    print(f"{len(children)} surfaces written. Left out: {', '.join(left_out) or 'none'}")


# THE PICTURES -------------------------------------------------------------------------

def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + n]), b[28 + n:]


def view(j, data, index):
    v = j["bufferViews"][index]
    at = v.get("byteOffset", 0)
    return data[at:at + v["byteLength"]]


def picture(path, name):
    from PIL import Image
    j, data = read_glb(path)
    for im in j["images"]:
        if im["name"] == name:
            return Image.open(io.BytesIO(view(j, data, im["bufferView"]))).convert("RGB")
    raise SystemExit(f"{path} has no picture {name}")


def soft(np, x, low, high):
    return np.clip((x - low) / (high - low), 0, 1)


def band(np, x, a, b, c, d):
    return soft(np, x, a, b) * (1 - soft(np, x, c, d))


def paint_of(np, name, rgb):
    """0 to 1: how much of each point is paint."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    high, low = rgb.max(-1), rgb.min(-1)
    light, gray = rgb.mean(-1), (high - low) / np.maximum(high, 1)
    name = name.replace("Dented", "").replace("Smashed", "")
    if name in ("Longhaul", "Anvil", "Unit07", "Car"):  # white
        return soft(np, light, 112, 140) * (1 - soft(np, gray, 0.12, 0.2))
    if name == "Packer":  # light gray, a little blue. Bare metal is a little brown
        return band(np, light, 84, 96, 170, 190) * soft(np, b - r, -3, 0)
    if name == "Goliath":  # nearly black, a little blue
        return band(np, light, 26, 32, 74, 90) * soft(np, b - r, 0.5, 3)
    if name == "Ridgeback":
        return soft(np, g - b, 14, 22) * soft(np, g - r, 0, 4)
    if name == "Bulwark":  # olive, and white over it
        return np.maximum(soft(np, g - b, 14, 22) * soft(np, g - r, -1, 3), soft(np, light, 128, 142) * (1 - soft(np, gray, 0.1, 0.16)))
    if name == "Outrider":
        return soft(np, b - r, 16, 30)
    if name == "Drover":  # red. The small signs on it are orange
        return soft(np, r - g, 26, 42) * (1 - soft(np, g - b, 38, 52))
    if name == "Bandit":  # yellow. Those are orange
        return soft(np, g - b, 30, 50) * (1 - soft(np, r - g, 62, 76))
    # the guns: steel and polymer, without the bright edges and the colored marks
    return band(np, light, 22, 32, 96, 124) * (1 - soft(np, gray, 0.16, 0.26))


def clear_paint(np, name, rgb):
    """Gives back the picture with the paint clear. Seen through it, a color comes out as
    color * shade, where shade is how light the old paint was there."""
    from scipy import ndimage
    mask = paint_of(np, name, rgb)
    light = rgb.mean(-1)
    solid = mask > 0.9
    # Against the paint of its own neighborhood: two paints, or a faded one, both come out at 1.
    near = ndimage.gaussian_filter(light * solid, 24) / np.maximum(ndimage.gaussian_filter(solid.astype(float), 24), 1e-3)
    usual = np.median(light[solid])
    base = np.where(ndimage.gaussian_filter(solid.astype(float), 24) > 0.02, near * 0.7 + usual * 0.3, usual)
    shade = np.clip(light / np.maximum(base, 1), 0.25, 1.6)
    over = np.where(shade < 1, 1 - shade, (shade - 1) * 0.6)  # black over it, or white
    top = np.where(shade[..., None] < 1, 0.0, 255.0)
    alpha = mask * over + (1 - mask)
    color = (top * (mask * over)[..., None] + rgb * (1 - mask)[..., None]) / np.maximum(alpha, 1e-3)[..., None]
    return np.dstack([color, alpha * 255])


def places(np, path, wanted, size):
    """For each point of the picture, where on the model it is, in studs, and if it is on it."""
    j, data = read_glb(path)
    at, on = np.zeros((size, size, 3)), np.zeros((size, size), bool)

    def read(index):
        a = j["accessors"][index]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        raw = np.frombuffer(view(j, data, a["bufferView"]), kind, a["count"] * wide, a.get("byteOffset", 0))
        return raw.reshape(-1, wide) if wide > 1 else raw
    for node in j["nodes"]:
        if "mesh" not in node or node["name"] not in wanted:
            continue
        for p in j["meshes"][node["mesh"]]["primitives"]:
            if "TEXCOORD_0" not in p["attributes"]:
                continue
            xyz = read(p["attributes"]["POSITION"]) + np.array(node.get("translation", [0, 0, 0]))
            uv = read(p["attributes"]["TEXCOORD_0"]) * size
            for tri in read(p["indices"]).reshape(-1, 3):
                q, w = uv[tri], xyz[tri]
                lo, hi = np.floor(q.min(0)).astype(int) - 1, np.ceil(q.max(0)).astype(int) + 2
                lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
                if (hi <= lo).any():
                    continue
                gx, gy = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
                (x1, y1), (x2, y2), (x3, y3) = q
                d = (y2 - y3) * (x1 - x3) + (x3 - x2) * (y1 - y3)
                if abs(d) < 1e-9:
                    continue
                a = ((y2 - y3) * (gx - x3) + (x3 - x2) * (gy - y3)) / d
                b = ((y3 - y1) * (gx - x3) + (x1 - x3) * (gy - y3)) / d
                # One point over the edge as well: smaller copies of the picture mix them.
                isin = (np.minimum(np.minimum(a, b), 1 - a - b) > -1.5 / max(1.5, np.ptp(q, axis=0).max()))
                spot = a[..., None] * w[0] + b[..., None] * w[1] + (1 - a - b)[..., None] * w[2]
                at[lo[1]:hi[1], lo[0]:hi[0]][isin] = spot[isin]
                on[lo[1]:hi[1], lo[0]:hi[0]] |= isin
    return at, on


def noise(np, p, scale, seed):
    """Smooth, from -1 to 1, in space."""
    random = np.random.default_rng(seed)
    grid = random.uniform(-1, 1, (32, 32, 32))
    q = p * scale + 100
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    total = 0
    for c in range(8):
        o = np.array([c & 1, c >> 1 & 1, c >> 2 & 1])
        k = (i + o) % 32
        total = total + grid[k[..., 0], k[..., 1], k[..., 2]] * np.prod(np.where(o == 1, f, 1 - f), -1)
    return total


def legend(np, name, rgb, at, on):
    """A whole surface of its own. `at` is glTF space: y up, the barrel along z."""
    mask = (paint_of(np, "gun", rgb) * on)[..., None]
    shade = np.clip(rgb.mean(-1) / 56, 0.45, 1.8)[..., None]
    x, y, z = at[..., 0], at[..., 1], at[..., 2]
    low, high = at[on].min(0), at[on].max(0)
    if name == "LastWord":
        # Brass, cut with fine crossed lines along the slide. The grip stays black.
        brass, dark = np.array([196, 148, 66.0]), np.array([70, 44, 18.0])
        cut = np.maximum(soft(np, np.sin((y + z) * 95), 0.72, 0.95), soft(np, np.sin((y - z) * 95), 0.72, 0.95))
        field = soft(np, np.sin(z * 9 + 0.6), 0.1, 0.3)[..., None]
        color = brass * (1 - field * cut[..., None] * 0.75) + dark * field * cut[..., None] * 0.75
        is_grip = (1 - soft(np, y, low[1] + (high[1] - low[1]) * 0.52, low[1] + (high[1] - low[1]) * 0.6))[..., None]
        color = color * (1 - is_grip) + np.array([30, 27, 25.0]) * is_grip
    elif name == "Nightjar":
        # The bird: bars of ash and rust on charcoal, like feathers laid over each other.
        wave = z * 26 + 1.1 * np.abs(np.sin(y * 24 + x * 10)) + noise(np, at, 9, 5) * 0.9
        bar = soft(np, np.sin(wave), 0.35, 0.7)[..., None]
        edge = (soft(np, np.sin(wave + 0.75), 0.86, 0.97))[..., None]
        color = np.array([33, 37, 44.0]) * (1 - bar) + np.array([92, 90, 88.0]) * bar
        color = color * (1 - edge) + np.array([122, 68, 36.0]) * edge
    else:
        # A storm: dark at the stock, paler to the muzzle, with lightning in it.
        along = soft(np, z, low[2], high[2])[..., None]
        cloud = (noise(np, at, 5, 9) * 0.6 + noise(np, at, 12, 10) * 0.4)[..., None]
        color = np.array([34, 42, 60.0]) + np.array([34, 42, 50.0]) * np.clip(1 - along + cloud * 0.5, 0, 1)
        bolt = noise(np, at, 4.2, 21) + noise(np, at, 11, 22) * 0.45 + noise(np, at, 27, 23) * 0.18
        core = (1 - soft(np, np.abs(bolt), 0.008, 0.03))[..., None]
        halo = (1 - soft(np, np.abs(bolt), 0.02, 0.16))[..., None] * 0.35
        color = color * (1 - halo) + np.array([96, 136, 214.0]) * halo
        color = color * (1 - core) + np.array([222, 234, 255.0]) * core
    full = np.clip(color * (0.55 + 0.45 * shade), 0, 255)
    return np.dstack([(full * mask + rgb * (1 - mask)) * on[..., None], np.full(mask.shape[:2], 255.0)])


def draw():
    import numpy as np
    from PIL import Image
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[2:]

    def load(path, name, size):
        return np.asarray(picture(path, name).resize((size, size), Image.LANCZOS)).astype(float)

    def save(name, a):
        a = np.round(a / 5) * 5  # no eye sees it, and the file is half as big
        Image.fromarray(np.clip(a + 0.5, 0, 255).astype("uint8"), "RGBA").save(f"{OUT}/{name}.png", optimize=True)
        print(name, os.path.getsize(f"{OUT}/{name}.png") // 1024, "KB", flush=True)
    air, rifle = f"{ROOT}/assets/air/air.glb", f"{ROOT}/assets/rifle/rifle.glb"
    jobs = {v + s: (f"{TEN}/{v.lower()}/{v}{s}.glb", f"{v}{s}Out_Color", 1024) for v in VEHICLES for s in ("", "Dented", "Smashed")}
    jobs.update(Car=(f"{ROOT}/assets/vehicles/vehicles.glb", "Car_Color", 1024), Air=(air, "Air_Color", 2048), Rifle=(rifle, "Rifle_Color", 2048))
    # The guns share their pictures with a hundred other things. Those are left black here.
    guns = {"Air": ("AirSidearm_Body", "AirSidearm_Slide", "AirShotgun_Body", "AirShotgun_Pump"), "Rifle": ("AirRifle_Body", "AirRifle_Bolt")}
    for name, (path, source, size) in jobs.items():
        if not only or name in only:
            a = clear_paint(np, name, load(path, source, size))
            if name in guns:
                a[~places(np, path, guns[name], size)[1]] = (0, 0, 0, 255)
            save(name, a)
    for name, path, source, meshes in (
        ("LastWord", air, "Air_Color", ("AirSidearm_Body", "AirSidearm_Slide")),
        ("Thunderhead", air, "Air_Color", ("AirShotgun_Body", "AirShotgun_Pump")),
        ("Nightjar", rifle, "Rifle_Color", ("AirRifle_Body", "AirRifle_Bolt")),
    ):
        if not only or name in only:
            at, on = places(np, path, meshes, 2048)
            save(name, legend(np, name, load(path, source, 2048), at, on))


if __name__ == "__main__":
    {"pictures": draw, "model": write_model}[sys.argv[1]]()
