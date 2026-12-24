"""The outside world from above, today and as planned (src/shared/MapPlan.luau).

    lune run tools/preview/map_plan /tmp/plan.json
    python tools/preview/map_plan.py /tmp/plan.json out.png
"""
import json, math, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
P = json.load(open(sys.argv[1])); S = 2            # drawn at twice the size
W, H = 2360, 905
BG = (15, 18, 22); TXT = (238, 242, 246); DIM = (160, 170, 180)
F = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf"
def font(size, bold=False): return ImageFont.truetype(F % ("-Bold" if bold else ""), int(size * S))
YEL, BLU, RED = (255, 190, 70), (105, 200, 255), (255, 78, 58)
im = Image.new("RGB", (W * S, H * S), BG); d = ImageDraw.Draw(im, "RGBA")

# THE NEW ONE ------------------------------------------------------------------
sc = 1.16; ox, oy = 790 + 690 * sc, 130 + 100 * sc
X = lambda x: (ox + x * sc) * S
Z = lambda z: (oy + z * sc) * S
vx0, vx1, vz0, vz1 = -690, 632, -100, 500
L = P["land"]; land = np.array(L["rows"], float)
xs = np.arange(int((vx1 - vx0) * sc * S)) / (sc * S) + vx0; zs = np.arange(int((vz1 - vz0) * sc * S)) / (sc * S) + vz0
gx, gz = (xs - L["x0"]) / L["step"], (zs - L["z0"]) / L["step"]
def bil(a):
    i, j = gz.astype(int), gx.astype(int); fi, fj = (gz - i)[:, None], (gx - j)[None]
    A = lambda p, q: a[np.ix_(p, q)]
    return (A(i, j) * (1 - fj) + A(i, j + 1) * fj) * (1 - fi) + (A(i + 1, j) * (1 - fj) + A(i + 1, j + 1) * fj) * fi
h = bil(land); h = np.asarray(Image.fromarray(np.clip(h * 2.5, 0, 255).astype('uint8')).filter(ImageFilter.GaussianBlur(9))).astype(float) / 2.5; gy, gxx = np.gradient(h, 1 / (sc * S))
light = np.clip(1 + (-gxx * .26 - gy * .26), .5, 1.4)
rng = np.random.default_rng(3); n = rng.normal(0, 1, h.shape)
n = np.asarray(Image.fromarray(np.clip(n * 40 + 128, 0, 255).astype("uint8")).filter(ImageFilter.BoxBlur(5))).astype(float) / 128 * 9 - 9
flat = np.array([66, 74, 70.]); hill = np.array([72, 88, 82.]); top = np.array([112, 118, 114.])
t = np.clip(h / 22, 0, 1)[..., None]; u = np.clip((h - 26) / 26, 0, 1)[..., None]
col = (flat * (1 - t) + hill * t) * (1 - u) + top * u
col = col * light[..., None] * (1 + n[..., None] * .05)
B = P["BOUNDS"]; out = (xs[None] < B["x0"]) | (xs[None] > B["x1"]) | (zs[:, None] < B["z0"]) | (zs[:, None] > B["z1"])
col[out] *= .52
im.paste(Image.fromarray(np.clip(col, 0, 255).astype("uint8")), (int(X(vx0)), int(Z(vz0))))
def rc(r, c, o=None, w=1): d.rectangle([X(r[0]), Z(r[2]), X(r[1]), Z(r[3])], fill=c, outline=o, width=w * S)
R = lambda r: (r["x0"], r["x1"], r["z0"], r["z1"])
for g in P["PITS"].values():
    for r in g:
        a = R(r); rc(a, (24, 62, 86))
for g in P["PITS"].values():
    for r in g:
        a = R(r)
        for k in range(int((a[1] - a[0]) * (a[3] - a[2]) / 260)):
            x, z = rng.uniform(a[0] + 4, a[1] - 14), rng.uniform(a[2] + 3, a[3] - 3); d.line([X(x), Z(z), X(x + 9), Z(z)], fill=(70, 125, 155, 150), width=S)
def road(pts, wide, c):
    q = [(X(p[0]), Z(p[1])) for p in pts]; w = int(wide * sc * S)
    d.line(q, fill=c, width=w, joint="curve")
    for a in (q[0], q[-1]): pass
ROAD, DIRT = (112, 118, 126), (118, 104, 86)
for r in sorted(P["smooth"], key=lambda r: not r["isDirt"]): road([(p["x"], p["z"]) for p in r["points"]], r["wide"], DIRT if r["isDirt"] else ROAD)
road([(-170, 175), (170, 175), (170, 405), (-170, 405), (-170, 164)], 22, ROAD); road([(0, 35), (0, 175)], 20, ROAD)
road([(9, 73), (148, 73)], 18, ROAD); road([(204, 73), (240, 73)], 18, ROAD); road([(231, 73), (231, 0), (260, 0)], 18, ROAD)
for b in P["BRIDGES"]: rc(R(b["lane"]), (146, 134, 118), (40, 40, 40), 1)
tn = P["TUNNEL"]["lane"]
def box(x, z, w, dp, tall, c, deg=0, sh=True):
    a = math.radians(-deg); pts = [(-w / 2, -dp / 2), (w / 2, -dp / 2), (w / 2, dp / 2), (-w / 2, dp / 2)]
    q = [(x + p * math.cos(a) - s * math.sin(a), z + p * math.sin(a) + s * math.cos(a)) for p, s in pts]
    if sh:
        k = tall * .45; d.polygon([(X(p + k), Z(s + k * .8)) for p, s in q], fill=(0, 0, 0, 85))
    d.polygon([(X(p), Z(s)) for p, s in q], fill=c, outline=(20, 24, 28))
def disc(x, z, r, c, tall=0, o=(20, 24, 28)):
    k = tall * .4
    if tall: d.ellipse([X(x - r + k), Z(z - r + k * .8), X(x + r + k), Z(z + r + k * .8)], fill=(0, 0, 0, 85))
    d.ellipse([X(x - r), Z(z - r), X(x + r), Z(z + r)], fill=c, outline=o, width=S)
for t_ in P["trees"]:
    r = t_["tall"] * .2; g = int(rng.integers(-9, 9)); disc(t_["x"], t_["z"], r, (40 + g, 74 + g, 58 + g), t_["tall"] * .4, None)
for h_ in P["HOUSES"]:
    c = {"Shop": (150, 132, 116), "Flats": (134, 128, 132), "Hotel": (160, 148, 140), "Hall": (122, 128, 130), "Mill": (146, 112, 96)}[h_["look"]]
    box(h_["x"], h_["z"], h_["wide"], h_["deep"], h_["tall"], c); box(h_["x"], h_["z"], h_["wide"] - 5, h_["deep"] - 5, 0, tuple(int(v * .86) for v in c), 0, False)
for t_ in P["TANKS"]: disc(t_["x"], t_["z"], t_["wide"] / 2, (176, 182, 186), t_["tall"]); disc(t_["x"], t_["z"], t_["wide"] / 5, (140, 146, 152))
T = P["TRAIN"]
for k in range(T["count"]): box(T["x"], T["from"] + k * (T["long"] + T["gap"]) + T["long"] / 2, T["wide"], T["long"], T["tall"], [(138, 88, 62), (88, 102, 80), (120, 128, 138)][k % 3])
for s in P["DISHES"]: disc(s["x"], s["z"], s["wide"] / 2, (206, 212, 218), s["tall"]); disc(s["x"] + 3, s["z"] - 3, s["wide"] / 3.2, (176, 184, 192)); disc(s["x"] + 5, s["z"] - 5, 2, (60, 66, 74))
s = P["STATION_HOUSE"]; box(s["x"], s["z"], s["wide"], s["deep"], s["tall"], (134, 140, 146))
for t_ in P["TOWERS"]: disc(t_["x"], t_["z"], t_["wide"] / 2, (186, 188, 188), t_["tall"] * .8); disc(t_["x"], t_["z"], t_["wide"] / 3.1, (52, 56, 60))
for y in P["YARDS"]: box(y["x"], y["z"], 9, 11, 8, (96, 106, 116))
for so in P["SOLAR"]:
    a = R(so["area"]); gap = (a[3] - a[2]) / so["rows"]
    for k in range(so["rows"]):
        z = a[2] + gap * (k + .5); x = a[0]
        while x + 16 <= a[1]: box(x + 8, z, 15, 8, 4, (34, 52, 92)); x += 18
box(316, 0, 48, 48, 14, (92, 96, 98)); disc(348, -16, 6, (150, 150, 150), 20); disc(348, 16, 6, (150, 150, 150), 20); box(270, 0, 20, 20, 0, (120, 110, 90))
disc(0, 340, 19, (58, 64, 72)); disc(0, 340, 6, (226, 230, 234), 120); box(25, 340, 13, 13, 100, (120, 128, 138)); disc(90, 370, 17, (92, 98, 106)); box(115, 370, 13, 13, 70, (120, 128, 138))
box(0, 0, 84, 68, 26, (98, 110, 126)); box(65, 0, 42, 48, 14, (80, 90, 104)); 
d.rectangle([X(-72), Z(-54), X(104), Z(38)], outline=(150, 160, 170, 160), width=S)
# the tunnel, seen through the hill
for z in (tn["z0"], tn["z1"]):
    for x in range(int(tn["x0"]), int(tn["x1"]), 10): d.line([X(x), Z(z), X(x + 5), Z(z)], fill=(230, 235, 240), width=2 * S)
for name, pl in P["PLACES"].items():
    for c in pl["covers"]: box(c["x"], c["z"], c["wide"], 2.6, 3, (214, 214, 204), c["degrees"])
    a = math.radians(pl["degrees"]); w, dp = (16, 5) if pl["degrees"] % 180 == 0 else (5, 16)
    d.ellipse([X(pl["x"] - 16), Z(pl["z"] - 16), X(pl["x"] + 16), Z(pl["z"] + 16)], fill=(255, 78, 58, 60)); box(pl["x"], pl["z"], w, dp, 6, RED)
def dash(pts, c, off=0, w=3.2):
    q = [(X(p["x"]) , Z(p["z"])) for p in pts]; left, on = 0, True
    for a, b in zip(q, q[1:]):
        n_ = math.dist(a, b); s_ = 0
        while s_ < n_:
            e = min(n_, s_ + 9 * S - left); f = lambda k: (a[0] + (b[0] - a[0]) * k / n_, a[1] + (b[1] - a[1]) * k / n_)
            if on: d.line([f(s_), f(e)], fill=c, width=int(w * S))
            left += e - s_; s_ = e
            if left >= 9 * S - .01: left, on = 0, not on
for name, two in P["routes"].items():
    dash(two[1]["points"], BLU, w=3.4)
for name, two in P["routes"].items():
    q = [(X(p["x"]), Z(p["z"])) for p in two[0]["points"]]; d.line(q, fill=YEL, width=int(3.4 * S), joint="curve")
# the ends of the map, neatly
fx, fz = X(vx0), Z(vz0); d.rectangle([fx, fz, X(vx1), Z(vz1)], outline=(60, 68, 76), width=S)
def tag(x, z, text, size=15, c=TXT, sub=None, bold=True, anchor="mm", box_=True):
    f = font(size, bold); lines_ = [(text, f, c)] + ([(sub, font(size * .72), (206, 212, 218))] if sub else [])
    ws = [d.textlength(t, font=ff) for t, ff, _ in lines_]; tw = max(ws); th = sum(ff.size * 1.25 for _, ff, _ in lines_)
    x0 = X(x) - tw / 2; y0 = Z(z) - th / 2; p = 6 * S
    if box_: d.rounded_rectangle([x0 - p, y0 - p * .6, x0 + tw + p, y0 + th + p * .5], 5 * S, fill=(12, 15, 19, 205))
    for (t, ff, cc), w_ in zip(lines_, ws): d.text((X(x), y0), t, font=ff, fill=cc, anchor="ma"); y0 += ff.size * 1.25
tag(0, 0, "YOUR BASE", 15); tag(-206, -46, "HOLLIS", 17, sub="empty town"); tag(-468, -78, "DEPOT", 19, RED, "tank farm and freight train")
tag(-500, 486, "STATION", 19, RED, "three big dishes"); tag(470, -78, "PLANT", 19, RED, "cooling towers, switchyard")
tag(20, 286, "LAUNCH SITE", 15); tag(-268, 398, "FOREST", 15); tag(298, 262, "TUNNEL", 13); tag(462, 158, "LAKE", 13, sub=None); tag(-370, 246, "MILL BRIDGE", 12); tag(560, 178, "DAM ROAD", 12)
tag(464, 376, "SOLAR FIELD", 13); tag(-370, 420, "RIVER", 12)
for part, j in P["JUMPS"].items():
    x, z = (j["near"]["x"] + j["far"]["x"]) / 2, j["near"]["z"]; tag(x, z - 17, "JUMP", 12, YEL)

# TODAY, at the same scale --------------------------------------------------------------------------
X2 = lambda x: (40 + (x + 230) * sc) * S
r2 = lambda a, c, o=None: d.rectangle([X2(a[0]), Z(a[2]), X2(a[1]), Z(a[3])], fill=c, outline=o, width=S)
G = (84, 94, 90); PIT = (10, 12, 15)
r2((-220, 380, -60, 110), G); r2((-220, 220, 110, 430), G)
for a in ((-168, 240, 64, 82), (222, 240, -9, 64), (240, 260, -9, 9), (-9, 9, 35, 164), (-181, 181, 164, 186), (-181, 181, 394, 416), (-181, -159, 164, 416), (159, 181, 164, 416)): r2(a, ROAD)
for a in ((-124, -80, -60, 120), (-220, -124, 104, 120), (-220, -120, 256, 320), (-120, -96, 256, 430), (148, 204, -60, 114), (204, 220, 98, 114)): r2(a, PIT)
r2((-42, 42, -34, 34), (98, 110, 126), (20, 24, 28)); r2((44, 86, -24, 24), (80, 90, 104), (20, 24, 28)); r2((292, 340, -24, 24), (120, 124, 126), (20, 24, 28)); r2((-7, 7, 333, 347), (226, 230, 234)); r2((19, 31, 334, 346), (120, 128, 138)); r2((109, 121, 364, 376), (120, 128, 138))
for a in ((-177, -161, 18, 23), (-149, -133, 383, 388), (249, 254, 7, 23)): r2(a, RED)
for q in ([(0, 50), (0, 73), (-185, 73)], [(0, 73), (0, 175), (-170, 175), (-170, 380)], [(0, 73), (231, 73)]): d.line([(X2(a), Z(b)) for a, b in q], fill=YEL, width=int(3.4 * S))
def tag2(x, z, text, c=TXT, size=14):
    f = font(size, True); w_ = d.textlength(text, font=f); x0 = X2(x) - w_ / 2; y0 = Z(z) - f.size * .6
    d.rounded_rectangle([x0 - 6 * S, y0 - 3 * S, x0 + w_ + 6 * S, y0 + f.size * 1.3], 5 * S, fill=(12, 15, 19, 205)); d.text((x0, y0), text, font=f, fill=c)
tag2(0, 0, "YOUR BASE"); tag2(-172, -6, "DEPOT", RED); tag2(-160, 408, "STATION", RED); tag2(300, 40, "PLANT", RED); tag2(20, 286, "LAUNCH SITE")
d.text((X2(-220), 37 * S), "Today", font=font(30, True), fill=TXT); d.text((X2(-220), 77 * S), "Flat and open, with one way in to each hideout.", font=font(16), fill=DIM)
d.text((X(vx0), 37 * S), "The new map, same scale", font=font(30, True), fill=TXT); d.text((X(vx0), 77 * S), "Every hideout has a fast way in and a long way round.", font=font(16), fill=DIM)
y = (vz1 * sc + oy + 34) * S; x = X(vx0)
for c, name, what, isDash in ((YEL, "The jump", "short, loud, lands in front of the guards", False), (BLU, "The way round", "longer, ends behind them", True), (RED, "EON's machine", "at one of the three, with walls to hide behind", None)):
    if isDash is None: d.rectangle([x, y - 6 * S, x + 26 * S, y + 6 * S], fill=c)
    else:
        for k in range(0, 40, 14 if isDash else 40): d.line([x + k * S, y, x + (k + (9 if isDash else 40)) * S, y], fill=c, width=5 * S)
    d.text((x + 50 * S, y - 12 * S), name, font=font(17, True), fill=TXT); w_ = d.textlength(name, font=font(17, True)); d.text((x + (58 * S) + w_, y - 11 * S), what, font=font(16), fill=DIM)
    x += 58 * S + w_ + d.textlength(what, font=font(16)) + 34 * S
im.resize((int(W * 1.3), int(H * 1.3)), Image.LANCZOS).save(sys.argv[2])
