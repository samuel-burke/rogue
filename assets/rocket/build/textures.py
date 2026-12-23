# Paints every texture with numpy: colour, roughness, metalness, normal (OpenGL).
import os
import numpy as np
import bpy

N = 1024
rng = np.random.default_rng(7)

def noise(h, w, cells_v, cells_u, seed):
    """Smooth value noise that repeats in both directions."""
    r = np.random.default_rng(seed).random((cells_v, cells_u))
    v = np.arange(h) / h * cells_v
    u = np.arange(w) / w * cells_u
    v0, u0 = v.astype(int), u.astype(int)
    fv, fu = v - v0, u - u0
    fv, fu = fv * fv * (3 - 2 * fv), fu * fu * (3 - 2 * fu)
    v1, u1 = (v0 + 1) % cells_v, (u0 + 1) % cells_u
    a = r[np.ix_(v0, u0)] * (1 - fu) + r[np.ix_(v0, u1)] * fu
    b = r[np.ix_(v1, u0)] * (1 - fu) + r[np.ix_(v1, u1)] * fu
    return a * (1 - fv)[:, None] + b * fv[:, None]

def normal_from(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, -dy, np.ones_like(height)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5

def save(out, name, arr):
    if arr.ndim == 2:
        arr = np.repeat(arr[:, :, None], 3, 2)
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = 'sRGB' if name.endswith('Color') else 'Non-Color'
    rgba = np.ones((h, w, 4), np.float32)
    rgba[:, :, :3] = np.clip(arr, 0, 1)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = os.path.join(out, name + '.png')
    img.file_format = 'PNG'
    img.save()
    return img

def save_set(out, name, col, rough, metal, height, strength):
    maps = dict(Color=col, Roughness=rough, Metalness=metal, Normal=normal_from(height, strength))
    for k, v in maps.items():
        save(out, name + '_' + k, v)
    return maps

# ------------------------------------------------------------------ steel
# A trim sheet. Eight strips, 128 px high; every strip but the last repeats
# sideways, one repeat = half the hull's circumference (22 studs).
STRIP = 128
def steel():
    base = np.array([0.735, 0.735, 0.735])
    lum = np.ones((N, N)); rough = np.full((N, N), 0.30); height = np.zeros((N, N)); metal = np.full((N, N), 0.78)   # not 1: a night sky gives full metal nothing to reflect
    warm = np.zeros((N, N))
    U = np.arange(N)
    for s in range(7):
        a, b = s * STRIP, (s + 1) * STRIP
        r = np.random.default_rng(100 + s)
        # the grain runs round the ring; big soft patches where sheets differ
        grain = np.repeat(r.random((STRIP, 1)), N, 1) * 0.35 + noise(STRIP, N, 64, 24, 200 + s) * 0.65
        cloud = noise(STRIP, N, 2, 7, 300 + s)
        streak = noise(STRIP, N, 1, 60, 400)
        L = 0.94 + (grain - .5) * 0.05 + (cloud - .5) * 0.045 + (streak - .5) * 0.10
        R = 0.25 + (cloud - .5) * 0.07 + (grain - .5) * 0.05
        # sheets: vertical welds, each sheet a slightly different tone
        cuts = np.sort((np.array([0, 512]) + r.integers(0, 500)) % N)
        tone = np.zeros(N)
        for i in range(2):
            c0, c1 = cuts[i], cuts[(i + 1) % 2]
            m = ((U - c0) % N) < ((c1 - c0) % N)
            tone[m] = r.uniform(-0.014, 0.010)
        L += tone[None, :]
        H = np.zeros((STRIP, N))
        for c in cuts:
            d = np.abs((U - c + N // 2) % N - N // 2)
            L -= 0.07 * np.exp(-(d / 1.6) ** 2)[None, :]
            H += 0.25 * np.exp(-(d / 1.8) ** 2)[None, :]
        # rows of spot welds over the stringers inside
        if s < 5:
            for k in range(0, N, 32):
                for y in range(10, STRIP - 6, 9):
                    L[y:y + 2, k + 8:k + 10] -= 0.05
                    H[y:y + 2, k + 8:k + 10] -= 0.14
            if s in (1, 3):      # short bright stiffener plates
                for k in range(120, N, 512):
                    L[18:110, k:k + 9] -= 0.10; H[18:110, k:k + 9] += 0.5
        if s == 5:               # ribbed stringer band
            p = 16
            rib = (np.cos(U / p * 2 * np.pi) > -0.1).astype(float)
            soft = np.clip(np.cos(U / p * 2 * np.pi) * 1.6 + .5, 0, 1)
            mask = np.zeros(STRIP); mask[8:120] = 1
            L = L * (1 - mask[:, None] * (1 - soft[None, :]) * 0.42)
            H += mask[:, None] * soft[None, :] * 2.2
            R += mask[:, None] * (1 - rib[None, :]) * 0.2
        if s == 6:               # aft bay: dense panels, small hatches
            for k in range(0, N, 16):
                for y in range(6, STRIP - 4, 8):
                    L[y:y + 2, k + 6:k + 8] -= 0.16; H[y:y + 2, k + 6:k + 8] -= 0.4
            for y in (42, 84):
                L[y:y + 2] -= 0.18; H[y:y + 2] -= 0.7
            for k in range(30, N, 128):
                L[54:76, k:k + 14] = 0.16; H[54:76, k:k + 14] -= 0.8
            L *= 0.95; R += 0.08
        # the ring weld, split between this strip's top and the next one's foot
        y = np.arange(STRIP)[:, None]
        e = np.minimum(y, STRIP - 1 - y)
        weld = np.exp(-(e / 1.5) ** 2)
        L = L - 0.17 * weld + 0.05 * np.exp(-((e - 5) / 2.0) ** 2)
        H = H + 0.6 * weld
        R = R + 0.12 * weld
        warm[a:b] = np.exp(-(e / 5.0) ** 2) * 0.5 + (noise(STRIP, N, 2, 14, 500 + s) - .5) * 0.25
        lum[a:b], rough[a:b], height[a:b] = L, R, H
    col = base[None, None] * lum[:, :, None]
    col *= 1 + warm[:, :, None] * np.array([0.035, 0.008, -0.04])
    # strip 7: eight 128 px swatches, no repeat
    a = 7 * STRIP
    yy, xx = np.mgrid[0:STRIP, 0:STRIP]
    d = np.hypot(xx - 63.5, yy - 63.5)
    def swatch(i, c, r_, m_, h_=None):
        s = slice(i * STRIP, (i + 1) * STRIP)
        col[a:, s] = c; rough[a:, s] = r_; metal[a:, s] = m_
        height[a:, s] = 0 if h_ is None else h_
    port = np.ones((STRIP, STRIP, 3)) * base * 0.86
    ring = (d < 58); port[ring] = base * 0.66
    bolts = (np.abs(d - 50) < 3) & (np.cos(np.arctan2(yy - 63.5, xx - 63.5) * 20) > .3)
    port[bolts] = base * 0.30
    port[d < 40] = base * 0.95; port[d < 32] = 0.030
    swatch(0, port, np.where(d < 32, .7, .4), np.where(d < 32, 0., .8), (d < 40) * 1.0 - (d < 32) * 2.0)
    swatch(1, np.array([.045, .047, .052]), 0.65, 0.2)
    swatch(2, base * (0.94 + 0.05 * noise(STRIP, STRIP, 32, 4, 9))[:, :, None], 0.34, 0.85)
    swatch(3, np.array([.60, .60, .585]) * (0.93 + 0.1 * noise(STRIP, STRIP, 8, 8, 10))[:, :, None], 0.55, 0.35)
    swatch(4, np.array([.16, .165, .18]), 0.5, 0.6)
    swatch(5, base * 0.45, 0.45, 0.8); swatch(6, base * 0.6, 0.4, .85); swatch(7, base, .3, .85)
    return col, np.clip(rough, .16, .9), metal, height

# ------------------------------------------------------------------ tiles
COLS, ROWS = 12, 14     # hexagons in one repeat; 96 round the hull
def hexes(u, v, cols=COLS, rows=ROWS):
    """For points in repeat units, give edge distance (0 at a gap) and tile id."""
    x = u * cols; y = v * rows
    j0 = np.floor(y)
    best = np.full(x.shape, 1e9); second = best.copy()
    ident = np.zeros(x.shape, int)
    for dj in (-1, 0, 1, 2):
        j = j0 + dj
        off = (j % 2) * 0.5
        for di in (-1, 0, 1):
            i = np.floor(x - off + .5) + di
            dd = np.hypot(x - (i + off), (y - j) * 0.8660254)
            idn = ((i % cols) + (j % rows) * cols).astype(int)
            closer = dd < best
            second = np.where(closer, best, np.minimum(second, dd))
            ident = np.where(closer, idn, ident)
            best = np.where(closer, dd, best)
    return (second - best), ident

def tile_maps(u, v):
    edge, ident = hexes(u, v)
    r = np.random.default_rng(3)
    tone = r.normal(0, 1, COLS * ROWS)[ident]
    tone2 = r.random(COLS * ROWS)[ident]
    line = np.clip(1 - edge / 0.075, 0, 1) ** 0.8
    bevel = np.clip(edge / 0.22, 0, 1)
    L = 0.080 * (1 + tone * 0.10)
    col = L[..., None] * np.array([0.94, 0.98, 1.12])
    gap = np.array([0.27, 0.28, 0.30])
    col = col * (1 - line[..., None]) + gap * line[..., None]
    rough = 0.58 + tone2 * 0.07 + line * 0.2
    return col, rough, np.zeros_like(L), bevel * .5

def tiles():
    u, v = np.meshgrid((np.arange(N) + .5) / N, (np.arange(N) + .5) / N)
    return tile_maps(u, v)

# ------------------------------------------------------------------ structure
# Eight upright swatches, 128 px wide, repeating along v.
def structure():
    cols = [(.60, .615, .635), (.050, .050, .054), (.50, .505, .50), (.075, .080, .090),
            (.62, .63, .64), (.33, .34, .355), (.21, .15, .115), (.40, .405, .40)]
    R = [.33, .52, .60, .55, .55, .6, .75, .65]
    M = [.85, .55, .25, .45, .1, .4, .3, .3]
    col = np.zeros((N, N, 3)); rough = np.zeros((N, N)); metal = np.zeros((N, N)); h = np.zeros((N, N))
    for i in range(8):
        s = slice(i * 128, (i + 1) * 128)
        n1 = noise(N, 128, 16, 2, 700 + i); n2 = noise(N, 128, 128, 16, 720 + i)
        L = 1 + (n1 - .5) * .28 + (n2 - .5) * .12
        H = np.zeros((N, 128))
        if i in (4, 7):
            for y in range(0, N, 128):
                L[y:y + 3] *= .55; H[y:y + 3] -= 1
            L[:, :2] *= .6
        if i == 2:
            for y in range(0, N, 256):
                L[y:y + 3] *= .72; H[y:y + 3] += .6
        col[:, s] = np.array(cols[i]) * L[:, :, None]
        rough[:, s] = R[i] + (n1 - .5) * .15; metal[:, s] = M[i]; h[:, s] = H + n2 * .12
    return col, np.clip(rough, .15, .95), metal, h

# ------------------------------------------------------------------ engines
def engines():
    n = 512
    v = (np.arange(n) + .5) / n
    col = np.zeros((n, n, 3)); rough = np.full((n, n), .45); metal = np.full((n, n), .7); h = np.zeros((n, n))
    U = np.arange(n)[None, :]
    g = noise(n, n, 40, 8, 901)
    for j, y in enumerate(v):
        if y < .5:                       # bell, exit to throat
            t = y / .5
            c = np.array([.060, .066, .082]) * (1.0 + .5 * t)
            if t < .05: c = np.array([.30, .30, .31]); rough[j] = .35
            if any(abs(t - k) < .010 for k in (.30, .52, .70, .84)): c = c * 1.7; h[j] += 1
        elif y < .7:                     # inside of the bell
            t = (y - .5) / .2
            c = np.array([.115, .095, .085]) * (1 - .75 * t); rough[j] = .7; metal[j] = .3
        else:                            # powerhead
            c = np.array([.20, .205, .22]); rough[j] = .4
            if int((y - .7) * 40) % 3 == 0: c = c * .45; h[j] -= 1
        col[j] = c
    ribs = np.cos(U / n * 2 * np.pi * 36)
    m = (v < .5)[:, None]
    col *= (1 + m * ribs * .05 + (g - .5) * .25)[:, :, None]
    pw = (v >= .7)[:, None]
    pipes = np.clip(np.cos(U / n * 2 * np.pi * 6) * 2, 0, 1)
    col *= (1 - pw * (1 - pipes) * .55)[:, :, None]; h += pw * pipes * 1.5
    return col, rough, metal, h

def sample(maps, u, v):
    h, w = maps[1].shape
    i = (np.floor(v * h).astype(int)) % h; j = (np.floor(u * w).astype(int)) % w
    return [m[i, j] for m in maps]

def blend(a, b, mask):
    out = []
    for x, y in zip(a, b):
        out.append(np.where(mask[..., None] if x.ndim == 3 else mask, x, y))
    return out
