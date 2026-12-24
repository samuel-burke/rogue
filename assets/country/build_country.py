"""The country's own models (docs/MAP.md): trees, what was left at the kerb, and what is on the houses of Hollis.

python assets/country/build_country.py -- [norender | quick] [only=PineTree]
Tools, axes and layers: assets/kit/shapes.py. X to the viewer's right, Y up, front +Z; the game has it turned half round.
All of it stands many times on the map, so it is light. The game gives Body its colour.
"""
import os, sys, random
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "kit"))
from shapes import *
here(__file__)
COUNTRY = "src/server/Country.luau "

# ================================================================ trees
def spray(layer, long, wide, k, drop, hang, rnd):
    """A bough along +Z from the trunk: a spine that hangs down towards its end, and k pairs of ragged
    fingers folded down from it like a tent. Seen from both sides, so it is made twice."""
    P, N, F = [], [], []
    def tri(a, b, c, up):
        i = len(P); P.extend((a, b, c)); n = (b - a).cross(c - a).normalized()
        if n.y * up < 0: n = -n
        out = V((0, .45 * up, 0)); N.extend([(n + out).normalized()] * 3); F.append([i, i + 1, i + 2])
    def spine(t): return V((0, drop[0] * t - drop[1] * t * t, long * t))
    for j in range(k):
        a, c = spine(j / k * .94), spine((j + 1) / k * .94); t = (j + .7) / k
        reach = wide * (math.sin(PI * min(1, .22 + t * .72)) ** .8)
        for s in (-1, 1):
            r = reach * rnd.uniform(.72, 1.18)
            tip = c + V((s * r, -hang * r * rnd.uniform(.7, 1.3), long / k * rnd.uniform(.25, .95)))
            tri(a, tip, c, 1); tri(a, tip, c, -1)
    e = spine(1); a = spine(.8 if k > 2 else .6); w = wide * .2
    for u in (1, -1): tri(a + V((-w, -.1, 0)), e, a + V((w, -.1, 0)), u)
    emit(layer, P, N, F)

def taper(layer, path, r0, r1, n):
    """A limb that gets thinner towards its end."""
    P, N, F = [], [], []; path = [V(p) for p in path]
    for k, p in enumerate(path):
        d = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized(); u = d.orthogonal().normalized() if abs(d.y) < .9 else V((1, 0, 0)); u = (u - d * u.dot(d)).normalized(); w = d.cross(u)
        r = r0 + (r1 - r0) * k / (len(path) - 1)
        for i in range(n): a = 2 * PI * i / n; q = u * math.cos(a) + w * math.sin(a); P.append(p + q * r); N.append(q)
    for k in range(len(path) - 1):
        for i in range(n): F.append([k*n+i, k*n+(i+1) % n, (k+1)*n+(i+1) % n, (k+1)*n+i])
    emit(layer, P, N, F)

def core(layer, rows, n, rnd):
    """The dark inside of the crown, so nobody looks through it."""
    P, N, F = [], [], []
    for y, r in rows:
        for i in range(n): a = 2 * PI * i / n; q = r * rnd.uniform(.75, 1.2); P.append(V((q * math.sin(a), y + rnd.uniform(-.3, .3), q * math.cos(a)))); N.append(V((math.sin(a), .3, math.cos(a))))
    for i in range(len(rows) - 1):
        for j in range(n): F.append([i*n+j, i*n+(j+1) % n, (i+1)*n+(j+1) % n, (i+1)*n+j])
    emit(layer, P, N, F)

NEEDLES = dict(Body=("LeafyGrass", [36, 52, 42]), Dark=("Wood", [58, 48, 40]))
STUMP = "The game keeps its own unseen trunk to bump into, stretches it and turns each one."
# 26 high, as are all three trees. The game stretches them from 17 to 34.
start("PineTree", look=NEEDLES, views=["front", "flat"], game=COUNTRY + "buildWoods", replaces=["Trunk", "Pine"], place="CFrame.new(x, TOP + foot, z)",
      note="A mountain spruce for the woods: ragged boughs in fourteen rings that hang under their own weight, some gone, dead twigs underneath. " + STUMP)
rnd = random.Random(11)
taper("Dark", [(0, -.6, 0), (.12, 8, .05), (0, 17, 0), (0, 25.2, 0)], .55, .03, 6)
core("Body", [(6.0, 1.3), (10, 1.3), (15, .75), (19, .34), (23, .14), (26, .02)], 6, rnd)
n = 14
for k in range(n):
    t = k / (n - 1); y = 4.6 + 20 * t ** .95; reach = (5.0 * (1 - t) ** .85 + .6) * (.8 if k == 0 else 1)
    many = 7 if t < .4 else 6 if t < .85 else 5
    for i in range(many):
        if rnd.random() < .07: continue
        r = reach * rnd.uniform(.68, 1.16); turn = 360 * (i + .5 * (k % 2)) / many + rnd.uniform(-16, 16)
        with at(mv(0, y + rnd.uniform(-.45, .45), 0), ry(turn)):
            spray("Body", r, r * (.42 + .16 * t), 4 if t < .4 else 3 if t < .75 else 2, (.18 * r * (t * 2.0 - .5), (.3 + .12 * t) * r), .62 + .25 * t, rnd)
for i in range(4):
    a = 360 * i / 4 + 25
    with at(mv(0, 2.6 + i * .55, 0), ry(a)): bar("Dark", (0, 0, 0), (0, -.35, 1.5 + .3 * i), .06, 3)

start("PineB", look=NEEDLES, views=["front", "flat"], game=COUNTRY + "buildWoods", replaces=["Trunk", "Pine"], place="CFrame.new(x, TOP + foot, z)",
      note="A thinner, crooked pine that grew in the shade of others: a long bare trunk with dead snags, a crown that is all on one side. " + STUMP)
rnd = random.Random(23)
BEND = [(0, -.6, 0), (.1, 8, 0), (.45, 15, .2), (.2, 21, .3), (.35, 25.3, .3)]
def trunk(y):
    for a, b in zip(BEND, BEND[1:]):
        if y <= b[1]: s = (y - a[1]) / (b[1] - a[1]); return V(a).lerp(V(b), s)
    return V(BEND[-1])
taper("Dark", BEND, .46, .04, 6)
n = 13
for k in range(n):
    t = k / (n - 1); y = 8.6 + 16.2 * t; reach = (3.7 * (1 - t) ** .6 + .75) * rnd.uniform(.72, 1.12)
    many = 6 if t < .7 else 5
    for i in range(many):
        turn = 360 * (i + rnd.random() * .5) / many + k * 41; side = .5 + .5 * math.cos(D(turn - 60))
        if rnd.random() < .22 * (1 - side): continue
        r = reach * (.62 + .55 * side) * rnd.uniform(.8, 1.15)
        with at(M.Translation(trunk(y + rnd.uniform(-.5, .5))), ry(turn)):
            spray("Body", r, r * .5, 3 if t < .75 else 2, (.32 * r, .42 * r), .7, rnd)
with at(M.Translation(trunk(24))): core("Body", [(-7, .5), (-3, .6), (0, .35), (2.2, .03)], 5, rnd)
for i in range(9):
    y = 4 + i * .8
    with at(M.Translation(trunk(y)), ry(i * 137)): bar("Dark", (0, 0, 0), (0, rnd.uniform(-.7, .1), rnd.uniform(.9, 2.3)), .055, 3)

start("DeadTree", look=dict(Body=("Wood", [88, 82, 76]), Dark=("Wood", [88, 82, 76])), views=["front", "flat"], game=COUNTRY + "buildWoods", replaces=["Trunk", "DeadTrunk", "DeadBough"], place="CFrame.new(x, TOP + foot, z)",
      note="One that died standing: grey, no bark, the top broken off, bare boughs that fork. " + STUMP)
rnd = random.Random(7)
BEND = [(0, -.6, 0), (.15, 7, .1), (-.15, 14, .25), (.25, 20, 0), (.1, 23.4, -.1)]
taper("Dark", BEND, .62, .26, 7)
with at(M.Translation(V(BEND[-1]))): solid("Dark", [(.27, -.3, 0), (-.26, -.3, .1), (0, -.3, -.27), (.1, -.3, .27), (.16, .9, .05), (-.02, 1.4, .1), (-.15, .3, -.1)], 0)
for i in range(17):
    y = 6.5 + i * .98; long = (6.2 - i * .24) * rnd.uniform(.5, 1.1); lift = rnd.uniform(.0, .5)
    with at(M.Translation(trunk(y)), ry(i * 137.5 + rnd.uniform(-20, 20))):
        mid = V((rnd.uniform(-.25, .25), long * lift * .35, long * .5)); end = V((rnd.uniform(-.5, .5), long * lift, long))
        taper("Body", [(0, 0, 0), mid, end], .2, .04, 4)
        if long > 2.2:
            for s in (-1, 1): taper("Body", [mid.lerp(end, .15 + .3 * (s > 0)), end + V((s * long * .32, long * .12 * s, -long * .12))], .09, .02, 3)

# ================================================================ left at the kerb
PAINT = dict(Body=("Metal", [96, 100, 102]), Dark=("SmoothPlastic", [24, 25, 27]), Glass=("Glass", [22, 27, 32]), Metal=("Metal", [112, 114, 114]), Accent=("SmoothPlastic", [66, 24, 20]))
def arc(z, y, r, n=7):
    """A wheel arch, along the bottom of a side from +z to -z."""
    return [(z + r * math.cos(PI * i / n), y + r * math.sin(PI * i / n)) for i in range(n + 1)]
def wheel(z, flat, half=2.88, r=1.1):
    """Both wheels of an axle. `flat` lets them down on the rim."""
    low = .16 if flat else .05
    for _ in both():
        T = []
        for i in range(14):
            a = 2 * PI * i / 14; T.append((math.cos(a) * r, max(math.sin(a) * r, -r + low * 1.4)))
        deep = .74 + (.06 if flat else 0)
        with at(mv(half - .02 - deep, r - low * 1.4, z), ry(90)):
            prism("Dark", Round(T), deep, .09, 0)
            with at(mv(0, 0, deep - .005)):
                prism("Metal", ngon(r * .6, 10), .03, .012)
                for i in range(5):
                    with at(rz(72 * i)): prism("Dark", rect(-.1, r * .2, .1, r * .48), .045, 0)
                prism("Metal", ngon(r * .16, 6), .07, .015)
def under(z0, z1, low=.7):
    box("Dark", (0, 1.52, (z0 + z1) / 2), (4.3, 1.45, z1 - z0), 0)
def seams(zs, y0, y1, x=2.95, handle=None):
    """The gaps round the doors, and the handles."""
    for _ in both():
        for z in zs: pl("Dark", "r", x - .02, (-z - .025, y0, -z + .025, y1), .035, 0)
        for z in handle or []: pl("Dark", "r", x, (-z - .3, y1 - .42, -z + .3, y1 - .26), .07, .02)
def lamps(z, y, w=1.15, h=.5, x=2.75):
    """Dead lamps left and right, a grille and a plate. z is the face of the front."""
    for _ in both():
        pl("Dark", "f", z - .01, (x - w - .05, y - h/2 - .05, x + .03, y + h/2 + .05), .03, 0)
        pl("Metal", "f", z + .02, (x - w, y - h/2, x - .28, y + h/2), .05, .02)
        pl("Accent", "f", z + .02, (x - .24, y - h/2, x, y + h/2), .05, .02)
def tails(z, y, w=1.0, h=.5, x=2.75):
    for _ in both():
        pl("Dark", "b", z + .01, (x - w - .04, y - h/2 - .04, x + .03, y + h/2 + .04), .03, 0)
        pl("Accent", "b", z - .02, (x - w, y - h/2, x, y + h/2), .05, .02)
def bumper(z, way, y=1.35, h=.62, half=2.98):
    """`way` 1 at the front, -1 at the back."""
    solid("Dark", [(s * half, y + d, z - way * .7) for s in (-1, 1) for d in (-h/2, h/2)] + [(s * (half - .5), y + d, z + way * .28) for s in (-1, 1) for d in (-h/2, h/2)] + [(s * half, y + d, z) for s in (-1, 1) for d in (-h/2, h/2)], .05)
def post(a, b, w, deep, x0, x1):
    """A pillar of a cabin from a at the belt to b at the roof, both (z, y), on both sides. x0 and x1 are half widths there."""
    for s in (-1, 1):
        solid("Body", [(s * (x0 + .045), a[1], a[0] + d) for d in (-w/2, w/2)] + [(s * (x0 - deep), a[1], a[0] + d) for d in (-w/2, w/2)] + [(s * (x1 + .045), b[1], b[0] + d) for d in (-w/2, w/2)] + [(s * (x1 - deep), b[1], b[0] + d) for d in (-w/2, w/2)], 0)
def mirrors(z, y, x=2.75):
    for s in (-1, 1): solid("Dark", [(s * (x + a), y + b, z + c) for a in (0, .5) for b in (0, .36) for c in (-.12, .12)], .05)
ROT = "Its colour is the game's. Two flat tyres, dust, no lamp that shines. The game keeps two unseen blocks to bump into."

start("ParkedSedan", look=PAINT, views=["front", "back"], game=COUNTRY + "leftCar", replaces=["Car*"], place="CFrame.new(x, TOP, z), front along the car", note="A saloon of no make, twenty years old. " + ROT)
W = 2.95
side = [(-6.35, 1.0), (-6.4, 2.45), (-6.1, 2.95), (-3.5, 3.12), (2.9, 3.08), (6.0, 2.72), (6.3, 2.4), (6.35, 1.0)] + arc(4.05, 1.0, 1.42) + arc(-3.95, 1.0, 1.42)
xp("Body", side, -W, W, .13)
under(-5.9, 5.9)
wheel(4.05, True); wheel(-3.95, False)
Z0, Z1 = (-4.6, 3.05), (3.35, 3.0)                    # foot of the rear and of the front screen
R0, R1, TOPY = -2.5, 1.15, 4.72
solid("Glass", [(s * 2.62, 2.96, Z0[0] + .2) for s in (-1, 1)] + [(s * 2.62, 2.96, Z1[0] - .1) for s in (-1, 1)] + [(s * 2.1, TOPY + .02, R0) for s in (-1, 1)] + [(s * 2.1, TOPY + .02, R1) for s in (-1, 1)], 0)
solid("Body", [(s * 2.16, TOPY - .06, R0 - .12) for s in (-1, 1)] + [(s * 2.16, TOPY - .06, R1 + .12) for s in (-1, 1)] + [(s * 1.8, TOPY + .16, R0 + .3) for s in (-1, 1)] + [(s * 1.8, TOPY + .16, R1 - .3) for s in (-1, 1)], .04)
post((Z1[0] - .15, 3.0), (R1 + .02, TOPY), .24, .3, 2.62, 2.1); post((-.55, 3.0), (-.6, TOPY), .3, .12, 2.62, 2.1); post((Z0[0] + .55, 3.0), (R0 + .15, TOPY), .62, .3, 2.62, 2.1)
seams([2.45, -.55, -2.45], 1.25, 3.0, handle=[.0, -2.0])
for _ in both(): pl("Dark", "r", W - .01, (-2.5, 1.95, 2.45, 2.12), .05, .015)
pl("Dark", "t", 3.02, (-2.45, -3.6, 2.45, -3.5), .06, 0)
lamps(6.32, 2.2); tails(-6.4, 2.35, 1.35, .5); bumper(6.3, 1); bumper(-6.35, -1)
pl("Dark", "f", 6.31, (-1.5, 1.95, 1.5, 2.45), .05, .015); louvre("Metal", "f", 6.37, (-1.4, 2.0, 1.4, 2.4), 3, .03)
pl("Metal", "b", -6.38, (-.75, 1.95, .75, 2.35), .05, .01)
mirrors(2.6, 3.1)
for s in (-1, 1): bar("Dark", (s * .3 - .9, 3.14, 3.3), (s * .3 + .6, 3.55, 2.72), .035, 3)

start("ParkedPickup", look=PAINT, views=["front", "back"], game=COUNTRY + "leftCar", replaces=["Car*"], place="CFrame.new(x, TOP, z), front along the car", note="A working pickup with an empty bed and its tailgate shut. " + ROT)
side = [(-6.35, 1.3), (-6.4, 3.2), (-1.6, 3.2), (-1.6, 3.24), (2.7, 3.24), (6.0, 3.02), (6.3, 2.7), (6.35, 1.28)] + arc(4.15, 1.25, 1.5) + arc(-4.0, 1.25, 1.5)
for s in (-1, 1): xp("Body", side, *((2.42, W) if s > 0 else (-W, -2.42)), .1)                   # two sides, with the bed between
box("Body", (0, 2.24, 2.25), (4.9, 1.96, 8.0), .1)                                                 # front end and the cabin's lower half
box("Dark", (0, 1.97, -3.95), (4.84, .3, 4.36), 0)
box("Body", (0, 2.24, -6.24), (4.86, 1.84, .26), .04)
for i in range(6): box("Dark", (-2 + i * .8, 2.14, -3.95), (.28, .1, 4.3), 0)
under(-5.9, 5.9)
for _ in both(): box("Dark", (2.14, 2.45, -4.0), (.62, .7, 2.6), .1)
wheel(4.15, False, r=1.2); wheel(-4.0, True, r=1.2)
R0, R1, TOPY = -1.35, 1.0, 5.0
solid("Glass", [(s * 2.68, 3.16, -1.6) for s in (-1, 1)] + [(s * 2.68, 3.16, 2.6) for s in (-1, 1)] + [(s * 2.2, TOPY + .02, R0) for s in (-1, 1)] + [(s * 2.2, TOPY + .02, R1) for s in (-1, 1)], 0)
solid("Body", [(s * 2.26, TOPY - .06, R0 - .1) for s in (-1, 1)] + [(s * 2.26, TOPY - .06, R1 + .12) for s in (-1, 1)] + [(s * 1.95, TOPY + .15, R0 + .2) for s in (-1, 1)] + [(s * 1.95, TOPY + .15, R1 - .3) for s in (-1, 1)], .04)
post((2.42, 3.2), (R1 - .08, TOPY), .26, .3, 2.68, 2.2); post((-1.42, 3.2), (R0 + .12, TOPY), .42, .5, 2.68, 2.2)
seams([2.3, -1.45], 1.45, 3.2, handle=[-.85])
for _ in both(): pl("Dark", "r", W - .01, (-2.6, 1.5, 2.5, 1.7), .05, .015)
lamps(6.32, 2.6, .95, .62); tails(-6.4, 2.6, .42, 1.0, 2.88); bumper(6.32, 1, 1.6, .7); bumper(-6.35, -1, 1.55, .5)
pl("Dark", "f", 6.27, (-1.75, 2.15, 1.75, 3.0), .08, .02); louvre("Metal", "f", 6.35, (-1.65, 2.22, 1.65, 2.92), 4, .04)
pl("Dark", "b", -6.36, (-.5, 2.75, .5, 2.95), .05, .01); pl("Metal", "b", -6.36, (-.7, 2.0, .7, 2.38), .05, .01)
mirrors(2.0, 3.3, 2.75)

start("ParkedVan", look=PAINT, views=["front", "back"], game=COUNTRY + "leftCar", replaces=["Car*"], place="CFrame.new(x, TOP, z), front along the car", note="A tradesman's panel van, the side door still shut. " + ROT)
side = [(-6.4, 1.12), (-6.45, 3.2), (3.7, 3.2), (6.0, 2.86), (6.3, 2.5), (6.35, 1.12)] + arc(4.35, 1.15, 1.45) + arc(-3.9, 1.15, 1.45)
xp("Body", side, -W, W, .1)
under(-5.9, 5.9)
wheel(4.35, True, r=1.15); wheel(-3.9, True, r=1.15)
TOPY = 6.5
solid("Body", [(s * 2.93, 3.1, z) for s in (-1, 1) for z in (-6.43, 1.55)] + [(s * 2.6, 6.2, z) for s in (-1, 1) for z in (-6.3, 1.0)] + [(s * 2.3, TOPY, z) for s in (-1, 1) for z in (-6.0, .8)], .06)
solid("Glass", [(s * 2.8, 3.12, z) for s in (-1, 1) for z in (1.3, 4.1)] + [(s * 2.44, 5.74, z) for s in (-1, 1) for z in (.9, 2.1)], 0)
solid("Body", [(s * 2.52, 5.62, z) for s in (-1, 1) for z in (.7, 2.3)] + [(s * 2.3, TOPY - .02, z) for s in (-1, 1) for z in (.5, 1.1)] + [(s * 2.45, 6.1, z) for s in (-1, 1) for z in (.6, 1.85)], .04)
post((3.86, 3.16), (2.0, 5.7), .28, .3, 2.8, 2.44)
seams([3.5, 1.35, -2.1], 1.4, 3.15, handle=[1.9, .9])
for _ in both():
    pl("Dark", "r", W - .01, (-3.4, 1.7, 2.4, 1.92), .05, .015); pl("Dark", "r", W - .02, (-3.6, 3.0, 6.2, 3.08), .05, .01)
for s in (-1, 1): pl("Glass", "b", -6.36, (s * 1.25 - .85, 3.7, s * 1.25 + .85, 5.2), .09, .02)
pl("Dark", "b", -6.44, (-.03, 1.4, .03, 5.9), .05, 0); pl("Metal", "b", -6.44, (-1.0, 2.1, -.15, 2.5), .06, .01)
lamps(6.32, 2.3, 1.0, .62); tails(-6.44, 2.75, .36, 1.3, 2.86); bumper(6.32, 1, 1.45, .7); bumper(-6.4, -1, 1.4, .5)
pl("Dark", "f", 6.29, (-1.6, 1.95, 1.6, 2.5), .07, .015); louvre("Metal", "f", 6.36, (-1.5, 2.0, 1.5, 2.45), 3, .03)
mirrors(3.1, 3.4, 2.8)
for s in (-1, 1): bar("Dark", (s * .9 - .7, 3.3, 4.05), (s * .9 + .6, 4.1, 3.3), .035, 3)
for z in (-4.6, -1.6): box("Dark", (0, TOPY + .12, z), (4.4, .12, .16), 0)

# ================================================================ on the houses
WOOD = dict(Body=("Wood", [134, 130, 118]), Dark=("Wood", [50, 48, 46]), Glass=("Glass", [20, 26, 32]), Metal=("Metal", [104, 102, 96]))
start("HouseWindow", wall=True, look=WOOD, views=["front"], game=COUNTRY + "window", replaces=["WindowFrame", "HousePane"], place="wall * CFrame.new(x, y - tall / 2, 0)",
      note="A sash window, glass 3.2 wide and 4 high from y 0, its back on the wall. The upper sash lies in front of the lower. There are hundreds: the game stretches them.")
ring("Body", "f", 0, (-1.86, -.12, 1.86, 4.3), (-1.55, .06, 1.55, 3.98), .34, 0, depth=0, bi=0)
box("Body", (0, -.3, .3), (4.1, .26, .6), .04)
box("Body", (0, 4.42, .24), (4.0, .24, .48), .04)
for y0, y1, z in ((2.0, 3.98, .16), (.06, 2.12, .05)):
    ring("Body", "f", z - .05, (-1.55, y0, 1.55, y1), (-1.36, y0 + .16, 1.36, y1 - .16), .14, 0, depth=.02, bi=0)
    for x in (-.45, .45): pl("Body", "f", z - .02, (x - .045, y0 + .16, x + .045, y1 - .16), .08, 0)
    pl("Glass", "f", z - .06, (-1.4, y0 + .1, 1.4, y1 - .1), .05, 0)

start("ShopWindow", wall=True, look=WOOD, views=["front"], game=COUNTRY + "shopFront", replaces=["ShopWall", "ShopPost", "ShopBar", "ShopRail"], place="wall * CFrame.new(bay, 0.4, 0)",
      note="One bay of a shop front, 5.6 wide and 7.2 high, bays stand side by side: a panelled low wall, a big pane in two halves, three small lights above.")
for _ in both(): box("Body", (2.68, 3.6, .24), (.24, 7.2, .48), .03)
box("Body", (0, .78, .16), (5.14, 1.56, .32), 0); box("Body", (0, 1.62, .28), (5.2, .16, .56), .03); box("Body", (0, .14, .22), (5.16, .28, .44), .03)
for _ in both(): ring("Body", "f", .31, (.14, .4, 2.44, 1.42), (.32, .58, 2.26, 1.24), .1, .02, depth=.01)
box("Body", (0, 5.5, .22), (5.14, .26, .44), .03); box("Body", (0, 7.08, .22), (5.14, .24, .44), .03)
box("Body", (0, 3.56, .16), (.14, 3.7, .3), 0)
for x in (-.88, .88): box("Body", (x, 6.3, .14), (.12, 1.4, .26), 0)
pl("Glass", "f", .02, (-2.58, 1.66, 2.58, 6.98), .06, 0)

start("HouseDoor", wall=True, look=WOOD, views=["front"], game=COUNTRY + "buildHouse", replaces=["DoorFrame", "Door", "DoorGlass"], place="wall * CFrame.new(x, 0, 0)",
      note="A front door in its frame, 4.4 wide and 8.2 high: a light over it, two panes, a panelled foot, a letter slot.")
ring("Body", "f", 0, (-2.2, 0, 2.2, 8.2), (-1.72, .02, 1.72, 7.84), .4, .04, depth=0)
box("Body", (0, 6.8, .18), (3.44, .3, .36), .03); pl("Glass", "f", .02, (-1.7, 6.9, 1.7, 7.82), .05, 0)
box("Dark", (0, 3.38, .1), (3.4, 6.56, .16), 0)
for x in (-.76, .76):
    ring("Dark", "f", .17, (x - .66, 2.9, x + .66, 6.3), (x - .52, 3.04, x + .52, 6.16), .08, .015, depth=.01); pl("Glass", "f", .165, (x - .54, 3.0, x + .54, 6.2), .03, 0)
    ring("Dark", "f", .17, (x - .66, .55, x + .66, 2.3), (x - .5, .71, x + .5, 2.14), .08, .02, depth=.005)
pl("Metal", "f", .18, (-.42, 2.5, .42, 2.72), .05, .015); pl("Metal", "f", .18, (1.42, 2.75, 1.62, 3.6), .05, .015)
with at(mv(1.52, 3.2, .22)): prism("Metal", ngon(.13, 8), .22, .04)
box("Metal", (0, .11, .26), (3.42, .18, .5), .03)

start("RoofUnit", look=dict(Body=("Metal", [104, 108, 106]), Dark=("Metal", [36, 38, 41]), Metal=("Metal", [118, 120, 118])), views=["front", "back"], game=COUNTRY + "roofUnit", replaces=["RoofBox", "RoofFan"], place="roof * CFrame.new(x, 0, z)",
      note="An air conditioner on a flat roof, 5 by 3.1 by 3.6: two fans under wire guards, fins all round, a duct that goes down behind.")
for x in (-1.8, 1.8): box("Dark", (x, .15, 0), (.4, .3, 3.5), 0)
box("Body", (0, 1.65, 0), (4.8, 2.7, 3.3), .06)
box("Body", (0, 3.0, 0), (5.0, .18, 3.5), .04)
for k, a, b in (("f", -2.1, 2.1), ("b", -2.1, 2.1)): vent(k, 1.65 * (1 if k == "f" else -1), (a, .75, b, 2.7), 7, .1, .06, "Body", "Dark")
for x in (-1.2, 1.2):
    with at(mv(x, 3.08, 0)):
        lathe("Body", [(1.08, 0), (1.08, .3), (.94, .3), (.94, .02)], 14, .02)
        cyl("Dark", "t", (0, 0, 0), .95, .04, 14, 0)
        for i in range(4):
            with at(ry(45 * i)): box("Metal", (0, .27, 0), (2.02, .03, .05), 0)
        with at(mv(0, .06, 0)):
            for i in range(4):
                with at(ry(90 * i + 20), rx(18)): box("Metal", (0, .05, .5), (.36, .03, .72), 0)
tube("Metal", [(2.2, 1.6, -1.6), (2.2, 1.6, -2.1), (2.2, 0, -2.1)], .22, 8, .25, 2)
pl("Dark", "r", 2.4, (-.9, .6, .7, 2.6), .05, .015); pl("Metal", "r", 2.45, (.35, 1.5, .5, 1.8), .05, .01)

start("Boulder", look=dict(Body=("Slate", [80, 82, 84])), views=["front"], game="src/server/World.luau buildPinesAndRocks", replaces=["Rock"], place="middle * CFrame.new(0, -size.Y / 2, 0)",
      note="A rock that broke off the ridge, 6 by 4 by 5, with a smaller one against it. The game stretches and turns it.")
rnd = random.Random(31)
def rock(c, s, many, b):
    pts = []
    for i in range(many):
        u, a = 1 - 2 * (i + .5) / many, i * 2.39996 + rnd.uniform(-.3, .3); q = math.sqrt(1 - u * u); k = rnd.uniform(.8, 1.05)
        p = V((q * math.cos(a), u, q * math.sin(a))) * k
        # cut off along its beds, so it is a broken block and no egg
        p.x = max(-.78, min(.8, p.x)); p.y = max(-.8, min(.74, p.y + p.x * .16)); p.z = max(-.8, min(.76, p.z))
        pts.append((c[0] + p.x * s[0] / 1.58, c[1] + p.y * s[1] / 1.54, c[2] + p.z * s[2] / 1.56))
    solid("Body", pts, b)
rock((.2, 1.95, 0), (5.6, 4.0, 4.8), 26, .05)
rock((-2.1, .75, 1.3), (2.0, 1.7, 2.2), 14, .04)

build("country")
