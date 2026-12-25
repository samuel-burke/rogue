"""The crew's white car. Its shape comes from assets/car/car.blend and stays. Its butterfly doors are
cut out of it here, and it gets a used cabin, wheels, and what lies in the skin."""
import os
from shapes import *
HERE = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.open_mainfile(filepath=os.path.normpath(os.path.join(HERE, "..", "car", "car.blend")))
game = lambda v: V((v.x, v.z, -v.y))
def islands(name):
    """Loose parts of a car mesh, each a list of faces [(point, normal), ...] in the car's space."""
    o = bpy.data.objects[name]; me = o.data; me.calc_normals_split(); use = defaultdict(list)
    for f in me.polygons:
        for v in f.vertices: use[v].append(f.index)
    left, out = set(range(len(me.polygons))), []
    while left:
        s = min(left); left.discard(s); L = [s]
        for i in L:
            for v in me.polygons[i].vertices:
                for j in use[v]:
                    if j in left: left.discard(j); L.append(j)
        out.append([[(game(me.vertices[me.loops[l].vertex_index].co + o.location), game(me.loops[l].normal)) for l in me.polygons[i].loop_indices] for i in L])
    return out
CP = {n: islands(n) for n in ("Body", "Glass", "Trim", "Interior", "InteriorSeats", "Nozzles", "LightsFront", "LightsRear")}
span = lambda isl, k: (min(p[k] for f in isl for p, _ in f), max(p[k] for f in isl for p, _ in f))
DOOR = {}
for s in (-1, 1):
    side_ = lambda i: (span(i, 0)[0] > 0) if s > 0 else (span(i, 0)[1] < 0)
    near = lambda i, lo, hi: side_(i) and all(abs(a - b) < .06 for a, b in zip(span(i, 2), (lo, hi)))
    DOOR[s] = {}
    for key, name, lo, hi, high in (("skin", "Body", -3.02, 1.22, 1), ("glass", "Glass", -3.01, 1.52, 2), ("skinrim", "Trim", -3.05, 1.25, 1), ("glassrim", "Trim", -3.05, 1.55, 2)):
        hit = [i for i in CP[name] if near(i, lo, hi) and (span(i, 1)[1] > 2.2) == (high == 2)]
        assert len(hit) == 1, (key, s, len(hit)); DOOR[s][key] = hit[0]; CP[name] = [i for i in CP[name] if i is not hit[0]]
walls_ = [i for i in CP["Interior"] if abs(span(i, 2)[0] + 4.6) < .01 and abs(span(i, 2)[1] - 2.35) < .01]
assert len(walls_) == 1; CP["Interior"] = [i for i in CP["Interior"] if i is not walls_[0]]

# the cabin wall of build_car.py, as a rule: the line from floor to window at any z
WALL = [(-4.6,3.0,3.15,1.0),(-3.05,3.2,3.40,1.22),(-1.1,3.3,3.38,1.36),(.65,3.3,3.34,1.55),(1.6,3.25,3.22,1.68),(2.35,3.2,3.0,1.78)]; FL = -1.14
def wall_at(z):
    z = min(max(z, -4.6), 2.35); i = next(i for i in range(5) if z <= WALL[i + 1][0]); a, b = WALL[i], WALL[i + 1]; t = (z - a[0]) / (b[0] - a[0])
    b_, c, y = (a[k] + (b[k] - a[k]) * t for k in (1, 2, 3))
    return [(2.75, FL), (b_ - .12, -.5), (b_ - .1, .35), (b_ - .32, .5), (b_ - .3, .75), (c - .08, y - .06), (c + .02, y - .03)]
def on(L, v, k):
    """Point of the line L where coordinate k is v."""
    if v <= L[0][k]: return V(L[0])
    for a, b in zip(L, L[1:]):
        if v <= b[k]: return V(a).lerp(V(b), (v - a[k]) / (b[k] - a[k]))
    return V(L[-1])
def car_hinge(s): return dict(pivot=[s * 3.42, 1.37, -3.04], axis=[-.874, s * .483, s * -.054], degrees=70)
# which of its meshes a layer goes into
PARTS = dict(White="Body", Sill="Body", Gap="Body", Black="Trim", Under="Trim", Titan="Trim", Cabin="Interior", Seat="Interior", Belt="Interior", Alloy="Interior", Screen="Interior")

start("CarShell", stage=(0, 1.6, 0), mesh=PARTS, note="All of the car but doors and wheels.")
with at(ry(180)):
    raw("White", [f for i in CP["Body"] for f in i]); raw("Glass", [f for i in CP["Glass"] for f in i])
    raw("Black", [f for i in CP["Trim"] for f in i]); raw("Titan", [f for i in CP["Nozzles"] for f in i])
    raw("Cabin", [f for i in CP["Interior"] for f in i]); raw("Seat", [f for i in CP["InteriorSeats"] for f in i])
    raw("LightsFront", [f for i in CP["LightsFront"] for f in i]); raw("LightsRear", [f for i in CP["LightsRear"] for f in i])
    # In the skin of the car: what opens, what is screwed on.
    B, T = Skin("CarShell", ["White"]), Skin("CarShell", ["Black"])
    with baked():
        for s in (-1, 1):
            out, down = (-s, 0, 0), (0, -1, 0)
            # charging flap on the haunch, tail corner reflector, wing seams, marker, jacking points
            flap = [(s * 5, 1.42 + .24 * math.sin(a), 3.2 + .30 * math.cos(a)) for a in (PI / 4 + PI / 2 * i for i in range(4))]
            ribbon("Gap", B, flap, out, .022, .008, .08, True)
            ribbon("Gap", B, [(s * 5, .70, -7.05), (s * 5, .02, -6.86), (s * 5, -.42, -6.52)], out, .026, .008, .1)     # nose from wing
            ribbon("Gap", B, [(s * 5, .72, 6.02), (s * 5, -.5, 5.9)], out, .026, .008, .1)                             # tail from haunch
            spot("Gap", B, (s * 5, .38, -3.72), out, [(-.15, -.045), (.15, -.045), (.12, .045), (-.15, .045)], .008)
            spot("Amber", B, (s * 5, .38, -3.72), out, [(-.13, -.03), (.13, -.03), (.10, .03), (-.13, .03)], .018)
            for z in (-6.95, 6.35): spot("Gap", B, (s * 5, .1, z), out, .075, .008); spot("Black", B, (s * 5, .1, z), out, .058, .016)  # parking eyes
            for z in (-2.1, .1): spot("Alloy", T, (s * 5, -1.0, z), out, .07, .01, 6)
            # bonnet: two shut lines, a catch, washers
            ribbon("Gap", B, [(s * 1.05, 5, -5.92), (s * .86, 5, -7.8)], down, .02, .006, .12)
            for x in (.55,): spot("Black", B, (s * x, 5, -5.72), down, [(-.08, -.03), (.08, -.03), (.06, .035), (-.06, .035)], .014, up=(0, 0, 1))
            # louvres on the engine lid
            for i in range(5): ribbon("Gap", B, [(s * .5, 6, 6.35 + i * .13), (s * 1.6, 6, 6.35 + i * .13)], down, .05, .008, .1)
        ribbon("Gap", B, [(-2.9, 6, 6.28), (2.9, 6, 6.28)], (0, -1, 0), .024, .008, .15)
        spot("Gap", B, (1.05, .95, 9), (0, 0, -1), .09, .008); spot("White", B, (1.05, .95, 9), (0, 0, -1), .076, .012)     # towing eye's cap
        # number plate behind, blank: only its frame and screws
        spot("Gap", B, (0, .80, 9), (0, 0, -1), [(-.72, -.19), (.72, -.19), (.72, .19), (-.72, .19)], .01)
        spot("Plate", B, (0, .80, 9), (0, 0, -1), [(-.68, -.155), (.68, -.155), (.68, .155), (-.68, .155)], .022)
        # underneath: trays, ribs, bolts, a brake line
        for x0, z0, x1, z1 in ((-2.3, -6.4, 2.3, -4.0), (-3.3, -3.4, -.2, .2), (.2, -3.4, 3.3, .2), (-3.3, .4, -.2, 2.9), (.2, .4, 3.3, 2.9), (-2.3, 3.5, 2.3, 6.0)):
            pl("Under", "d", -1.262, (x0, z0, x1, z1), .03, .01, .15)
            for i in range(7): z = z0 + .3 + (z1 - z0 - .6) * i / 6; pl("Under", "d", -1.29, (x0 + .25, z - .035, x1 - .25, z + .035), .03, .012)
            for x in (x0 + .12, x1 - .12):
                for i in range(5): cyl("Alloy", "d", (x, -1.29, z0 + .15 + (z1 - z0 - .3) * i / 4), .045, .02, 6, .005)
        tube("Alloy", [(-.08, -1.29, -4), (-.08, -1.29, 6)], .025, 6); tube("Under", [(.08, -1.29, -4), (.08, -1.29, 6)], .035, 6)
    # what the doors leave behind
    for s in (-1, 1):
        fl = lambda p: V((p[0] * s, p[1], p[2]))      # always worked on the right, then put on its side
        J = [fl(p) for p in max(rims(DOOR[s]["skinrim"]), key=lambda L: sum((a - b).length for a, b in zip(L, L[1:] + L[:1])))]
        def cut(a, b):
            i, j = (min(range(len(J)), key=lambda q: (J[q] - V(c)).length) for c in (a, b)); n = len(J)
            A = [J[(i + k) % n] for k in range((j - i) % n + 1)]; B_ = [J[(i - k) % n] for k in range((i - j) % n + 1)]
            return A if len(A) < len(B_) else B_
        FB, RB = (3.727, -.756, -2.862), (3.714, -.557, .601)
        front, rear = cut(FB, (3.45, 1.264, -3.049)), cut(RB, (3.349, 1.687, 1.25))
        J = [fl(p) for p in rims(DOOR[s]["skin"])[0]]; foot = [V((p.x, p.y - .014, p.z)) for p in cut(FB, RB)]; foot[0], foot[-1] = front[0], rear[0]
        ends = []
        for line, zf in ((front, lambda p: -3.05), (rear, lambda p: p.z + .02)):
            ys = sorted({round(p.y, 4) for p in line} | {y for y in (-.5, .35, .5, .75, 1.2) if line[0].y < y < line[-1].y})
            A = [on(line, y, 1) for y in ys]; B = []
            for p in A: z = zf(p); q = on(wall_at(z), p.y, 1); B.append(V((q[0], p.y, z)))
            ends.append(B); to = V((0, 0, 1 if line is front else -1))
            patch("Black", [[fl(p) for p in A], [fl(p) for p in B]], to)
        # sill: a flat tread at the foot of the opening, a bright scuff plate on it, then down to the floor
        inn = [V((on(wall_at(p.z), p.y, 1)[0], p.y + .0, p.z)) for p in foot]; inn[0] = ends[0][0]; inn[-1] = ends[1][0]
        patch("Black", [[fl(p) for p in foot], [fl(p) for p in inn]], (0, 1, 0))
        up = V((0, .012, 0)); pick = foot[1:-1], inn[1:-1]
        patch("Alloy", [[fl(a.lerp(b, .22) + up) for a, b in zip(*pick)], [fl(a.lerp(b, .72) + up) for a, b in zip(*pick)]], (0, 1, 0))
        patch("Cabin", [[fl(p) for p in inn], [fl((2.75, FL, p.z)) for p in inn]], (-s, 0, 0))
        # floor in one piece, walls before and behind the opening
        patch("Cabin", [[(0, FL, -4.6), (0, FL, 2.35)], [fl((2.75, FL, -4.6)), fl((2.75, FL, 2.35))]], (0, 1, 0))
        patch("Cabin", [[fl((x, y, -4.6)) for x, y in wall_at(-4.6)], [fl((x, y, -3.05)) for x, y in wall_at(-3.05)]], (-s, .4, 0))
        cols = []
        for i in range(7):
            y = wall_at(1.2)[i][1]; z = (on(rear, y, 1).z if y > -.5 else rear[0].z) + .02
            col = [z, 1.6, 2.35]; cols.append([fl((*wall_at(c)[i], c)) for c in col])
        patch("Cabin", cols, (-s, .4, 0))

    # ---- the cabin, used
    C, S = Skin("CarShell", ["Cabin"]), Skin("CarShell", ["Seat"])
    for s in (-1, 1):
        X = s * 1.35
        # belt: from the shoulder across the back to the buckle, and over the lap
        ribbon("Belt", S, [(X + s * .40, 1.55, 1.7), (X + s * .32, 1.2, 1.7), (X - s * .50, -.55, 1.6)], (0, 0, 1), .17, .03, .4, far=1.8)
        ribbon("Belt", S, [(X + s * .60, 0, 1.35), (X - s * .60, 0, 1.30)], (0, -1, 0), .17, .035, .4, far=1.6)
        box("Black", (X - s * .66, -.72, 1.34), (.10, .34, .16), .02); box("Red", (X - s * .66, -.54, 1.34), (.06, .03, .09), 0)
        box("Black", (X + s * .42, 1.62, 1.86), (.3, .10, .34), .02)
    for x, w in ((-1.72, .16), (-1.36, .16), (-1.02, .22)):
        solid("Alloy", [(x + a, y, z) for a in (-w / 2, w / 2) for y, z in ((-.86, -3.34), (-.50, -3.20), (-.83, -3.40), (-.47, -3.26))], .012)
        bar("Black", (x, -.55, -3.26), (x, -.1, -3.42), .03, 4)
    with baked():
        dn, fw, bk = (0, -1, 0), (0, 0, -1), (0, 0, 1)
        for s in (-1, 1):
            X = s * 1.35
            # seats: darker middle, pleats, seams, piping
            spot("SeatDark", S, (X, .35, 1.7), bk, [(-.42, -1.0), (.42, -1.0), (.36, 1.0), (-.36, 1.0)], .01, far=1.8)
            spot("SeatDark", S, (X, -.9, .25), dn, [(-.46, -.95), (.46, -.95), (.46, .85), (-.46, .85)], .01, up=bk, far=1.2)
            for i in range(9): y = -.55 + i * .22; ribbon("Stitch", S, [(X - .4, y, 1.7), (X + .4, y, 1.7)], bk, .022, .016, .2, far=1.8)
            for i in range(8): z = -.55 + i * .22; ribbon("Stitch", S, [(X - .44, -.9, z), (X + .44, -.9, z)], dn, .022, .016, .2, far=1.2)
            for q in (-1, 1):
                ribbon("Stitch", S, [(X + q * .44, -.65, 1.7), (X + q * .38, 1.32, 1.7)], bk, .02, .018, .2, far=1.8)
                ribbon("Stitch", S, [(X + q * .48, -.9, -.7), (X + q * .48, -.9, 1.1)], dn, .02, .018, .2, far=1.2)
            spot("SeatDark", S, (X, 1.93, 1.8), bk, [(-.27, -.2), (.27, -.2), (.24, .2), (-.24, .2)], .012, far=1.8)
            # rubber mats with ribs, trodden
            pl("Mat", "t", FL, (X - .78, -2.9, X + .78, -.9), .03, .01, .12)
            for i in range(11): pl("Mat", "t", FL + .03, (X - .66, -2.75 + i * .17, X + .66, -2.67 + i * .17), .02, .006)
            # dash: vents, trim line, lid of the glove box
            for i in range(4): ribbon("Gap", C, [(X + s * .55, .845 - i * .035, -2.7), (X + s * 1.15, .845 - i * .035, -2.7)], fw, .018, .01, .1, far=1.2)
        ribbon("Alloy", C, [(-2.7, .70, -2.8), (-.75, .70, -2.8)], fw, .03, .012, .2, far=1.2); ribbon("Alloy", C, [(.75, .70, -2.8), (2.7, .70, -2.8)], fw, .03, .012, .2, far=1.2)
        ribbon("Gap", C, [(.7, .52, -3.1), (2.2, .52, -3.1), (2.1, .16, -3.2), (.8, .16, -3.2)], fw, .022, .008, .15, True, far=1.4)
        ribbon("Gap", C, [(-2.6, 3, -3.35), (2.6, 3, -3.35)], dn, .025, .008, .2, far=2.4); ribbon("Gap", C, [(-1.9, 3, -4.35), (1.9, 3, -4.35)], dn, .12, .008, .2, far=2.4)
        # the screen: a map, a speed, a warning. Only drawn
        with at(mv(0, .92, -2.52), rx(-10.3)):
            pl("Screen", "f", .035, (-.60, -.34, .60, .34), .008, 0)
            for a, b_, c, e in ((-.54, .22, -.1, .28), (-.54, .10, -.2, .14), (-.54, .0, -.28, .04), (-.54, -.28, .54, -.265), (.04, -.2, .05, .28)): pl("Pixel", "f", .043, (a, b_, c, e), .004, 0)
            tube("Pixel", [(.12, -.15, .045), (.22, .02, .045), (.36, -.02, .045), (.5, .22, .045)], .012, 4, .05, 2); cyl("Red", "f", (.5, .22, .043), .025, .01, 8, 0)
        # console: lid, cup rings, gear plate, switches
        T2 = -.41
        pl("Gap", "t", T2, (-.27, -1.05, .27, .55), .006, 0); pl("Cabin", "t", T2 + .004, (-.25, -1.03, .25, .53), .03, .012, .04)
        for z in (-1.35, -1.75): lathe_ = [cyl("Alloy", "t", (0, T2, z), .16, .014, 16, 0), cyl("Gap", "t", (0, T2 + .014, z), .135, .004, 16, 0)]
        for i in range(5): box("Black", (-.18 + i * .09, T2 + .015, -2.15), (.07, .03, .13), .008)
        spot("Alloy", C, (-1.35, .62, -1.1), fw, .07, .012, 10, far=1)

for s, n in ((-1, "L"), (1, "R")):
    start("CarDoor" + n, stage=(0, 1.6, 0), mesh={}, hinge=car_hinge(s), seat=[s * 1.35, -1.15, 1.0], note=("Left, the driver's" if s < 0 else "Right") + " butterfly door: up, forward and a little out.")
    with at(ry(180)):
        d = DOOR[s]; raw("White", d["skin"]); raw("Black", d["skinrim"] + d["glassrim"]); raw("Glass", d["glass"])
        # the pane's inner face
        big = [f for f in d["glass"] if (f[0][0] - f[2][0]).cross(f[1][0] - f[-1][0]).length > .02]; m = sum((f[0][1] for f in big), V()).normalized()
        raw("Glass", [[(p - k * .06, -k) for p, k in f] for f in big if f[0][1].dot(m) > .8])
        L = rims(d["skin"])[0]; mid = sum(L, V()) / len(L); XI = s * 3.27
        R1 = [V((p.x + (XI - p.x) * .35, p.y, p.z)) .lerp(V((p.x + (XI - p.x) * .35, mid.y, mid.z)), .008) for p in L]
        R2 = [V((XI + s * .05, *(p.lerp(mid, .03))[1:])) for p in L]; R3 = [V((XI, *(p.lerp(mid, .055))[1:])) for p in L]
        out = lambda q: V((0, q.y - mid.y, (q.z - mid.z)))
        for a, b in ((L, R1), (R1, R2), (R2, R3)): patch("Black", [a + a[:1], b + b[:1]], lambda q: out(q) + (V((-s * .9, 0, 0)) if b is R3 else V()))
        with at(M.Identity(4) if s < 0 else MX):            # drawn once as the left door, its inner face towards +X
            inner = [V((p.x if s < 0 else -p.x, p.y, p.z)) for p in R3]
            # moulded opening for the pocket, sunk into the panel
            pk = [(-2.45, -.56), (-.35, -.46), (-.05, -.12), (-2.35, -.12)]
            holed("Cabin", [inner, [(-3.27, y, z) for z, y in pk]], (1, 0, 0))
            pin = [(z * .97 - .03, y * .94 - .02) for z, y in pk]; patch("Black", [[(-3.27, y, z) for z, y in pk + pk[:1]], [(-3.38, y, z) for z, y in pin + pin[:1]]], lambda q: V((0, -.33 - q.y, -1.3 - q.z)))
            holed("Black", [[(-3.38, y, z) for z, y in pin]], (1, 0, 0))
            # upholstered field, upper roll and armrest
            pl("Seat", "r", -3.27, [(-2.5, .42), (.55, .52), (.78, .98), (-2.55, .86)], .035, .02)
            pl("Cabin", "r", -3.27, [(-2.62, .98), (.86, 1.12), (.95, 1.3), (-2.66, 1.1)], .06, .03)
            solid("Cabin", [(-3.29, .3, -1.75), (-3.29, .3, .55), (-3.29, .06, -1.6), (-3.29, .06, .5), (-3.03, .3, -1.6), (-3.03, .34, .45), (-3.06, .16, -1.5), (-3.06, .16, .4)], .035)
            pl("Seat", "t", .3, [(-3.25, -.5), (-3.06, -.5), (-3.06, .42), (-3.25, .42)], .055, .025)
            # pull, release lever, switches, speaker
            tube("Alloy", [(-3.27, .5, -1.95), (-3.1, .5, -1.9), (-3.1, .5, -1.25), (-3.27, .5, -1.2)], .035, 6, .06, 2)
            pl("Alloy", "r", -3.235, [(-2.4, .6), (-2.02, .62), (-2.06, .74), (-2.4, .72)], .04, .012)
            for i in range(3): box("Black", (-3.14, .315, -1.42 + i * .2), (.12, .05, .14), .012)
            pl("Black", "r", -3.27, Round((-2.47 + .3 * math.cos(PI * i / 7), .1 + .3 * math.sin(PI * i / 7)) for i in range(14)), .02, .01)
            for i in range(3): y = -.03 + i * .12; pl("Alloy", "r", -3.25, (-2.62, y, -2.32, y + .025), .012, 0)
            # latch on the rear edge, guide pins
            box("Alloy", (-3.45, .1, .72), (.16, .3, .07), .015)

        # in its skin: a flush handle, a mirror camera's foot, a scraped lower edge
        with baked():
            K = Skin("CarDoor" + n, ["White"]); o_ = (-s, 0, 0)
            hd = [(-.34, -.055), (.34, -.055), (.30, .055), (-.34, .055)]
            spot("Gap", K, (s * 5, .98, .50), o_, [(a * 1.08, b * 1.35) for a, b in hd], .006); spot("White", K, (s * 5, .985, .50), o_, [(a * .94, b * .8) for a, b in hd], .02)
            spot("Black", K, (s * 5, 1.0, -.1), o_, .035, .01, 10)
            ribbon("Gap", K, [(s * 5, -.42, -2.7), (s * 5, -.30, .55)], o_, .03, .006, .2)

# ---- one wheel, drawn as the left one about its own hub, as big as the front ones. The game sizes it.
TR, HW = 1.27, .43
start("Wheel", mesh={}, stage=(-14, 1.27, 0), room=dict(Tyre=1.7), default="Tyre", note="Used four times: front 0.86 by 2.54, rear 1.06 by 2.70.")
with at(AX):
    r, h = TR, HW
    lathe("Tyre", [(.79*r, -.80*h), (.80*r, -.93*h), (.86*r, -1.0*h), (.93*r, -.97*h), (.985*r, -.80*h), (r, -.62*h), (r, .62*h), (.985*r, .80*h), (.93*r, .97*h), (.86*r, h), (.80*r, .93*h), (.79*r, .80*h)], 36, 0)
    lathe("Rim", [(.80*r, .90*h), (.785*r, .97*h), (.765*r, .92*h), (.735*r, .55*h), (.70*r, -.45*h)], 36, 0)
    lathe("Rim", [(.70*r, -.45*h), (0, -.45*h)], 18, 0); lathe("Under", [(0, -.62*h), (.60*r, -.62*h), (.80*r, -.80*h)], 18, 0)
    lathe("Disc", [(.585*r, .02*h), (.585*r, .10*h), (.27*r, .10*h)], 28, 0); lathe("Rim", [(.27*r, .10*h), (.26*r, .30*h), (.0, .30*h)], 14, 0)
    lathe("Rim", [(.20*r, .30*h), (.19*r, .76*h), (.15*r, .84*h), (.0, .85*h)], 16, 0)
    st = [(.13, .085, .80), (.33, .070, .79), (.56, .085, .83), (.745, .135, .89)]
    for k in range(6):
        with at(ry(60 * k)):
            P, N, F = [], [], []
            for rr, wd, tp in st:
                for q, y in ((-1, .45), (-1, tp - .10), (-.72, tp), (-.16, tp), (0, tp - .13), (.16, tp), (.72, tp), (1, tp - .10), (1, .45)):
                    P.append((q * wd * r, y * h, rr * r)); N.append((q, .9 if abs(q) < .9 else .15, 0))
            for a in range(3):
                for b in range(8): i = a * 9 + b; F.append([i, i + 1, i + 10, i + 9])
            emit("Rim", P, N, F)
    with baked():
        # tread: four rows of blocks and a rib. Side: letters, rings
        for row, (y, w, turn) in enumerate(((-.47, .21, 14), (-.16, .24, -10), (.16, .24, 10), (.47, .21, -14))):
            for i in range(40):
                with at(ry(9 * i + (4.5 if row % 2 else 0)), mv(0, y * h, r), rz(turn)): prism("Tyre", rect(-.082, -w * h / 2 * 1.1, .082, w * h / 2 * 1.1), .022, .004)
        for i in range(60):
            for y in (-.72, .72):
                with at(ry(6 * i), mv(0, y * h, .992 * r), rx(-28 if y > 0 else 28)): prism("Tyre", rect(-.04, -.05, .04, .05), .02, .004)
        for rr, w in ((.945, .010), (.835, .012)): lathe("Letter", [(rr*r + w, .985*h), (rr*r + w, 1.018*h), (rr*r - w, 1.018*h), (rr*r - w, .985*h)], 60, 0)
        ring_text("Letter", "ROADGRIP", .888*r, h, .10, 90, 62, .014); ring_text("Letter", "255/45 R21", .888*r, h, .075, -90, 62, .014)
        for i in range(5):
            with at(ry(72 * i + 36)): cyl("Alloy", "t", (0, .84*h, .115*r), .032, .025, 6, .006)
        for ring_ in (.33, .42, .51):
            for i in range(24):
                with at(ry(15 * i + ring_ * 60)): cyl("Gap", "t", (0, .10*h, ring_ * r), .017, .006, 6, 0)
