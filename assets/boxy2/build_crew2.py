"""Builds the eight crew members: adult faces, hair or headgear and gear over the outfit of assets/boxy.

Run: Blender -b -P build_crew2.py -- <outdir> [norender] [only=shot,..] [parts=Head,..] [spp=24]

The clothes come from assets/boxy/build_boxy.py, which is only read: its shapes are meshed again
here with smaller budgets, so a full person stays under 6,000 triangles. Axes and joints are the same.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); SRC = open(os.path.join(HERE, "..", "boxy", "build_boxy.py")).read()
cut = lambda a, b: SRC[(SRC.index(a) if a else 0):SRC.index(b)]
exec(cut(None, "# ============================================================ head"))

# ============================================================ the same clothes, fewer triangles
LEAN = dict(UpperTorso_Jacket=600, UpperTorso_Shirt=96, UpperTorso_Card=12, UpperTorso_Gear=20, LowerTorso_Trousers=190, LowerTorso_Gear=330, UpperArm_Jacket=200, UpperArm_Trim=48, LowerArm_Jacket=190,
            LowerArm_Skin=36, Hand_Skin=56, UpperLeg_Trousers=236, LowerLeg_Trousers=206, LowerLeg_Boots=76, LowerLeg_Sole=60, Foot_Boots=116, Foot_Sole=96)
_part, _pair = part, pair
def part(name, f, lo, hi, h, tris, **kw): return _part(name, f, lo, hi, h, LEAN.get(name.replace("Right", ""), tris), **kw)
def pair(name, f, lo, hi, h, tris, **kw): 
    g = part("Right" + name, f, lo, hi, h, tris, **kw)
    if g: PIECES["Left" + name] = g.mirrored()
exec(cut("HC, HH = ", "def head("))
exec(cut("# ============================================================ torso", "# ============================================================ make the objects").replace('PIECES["UpperTorso_Jacket"].join(make(', 'PIECES["UpperTorso_Collar"] = (make(').replace(".0095, 540", ".0095, 150"))
exec(cut("def around(", "def hair_short("))
FZ = -HH[2]

# ============================================================ small sheets that lie on a surface
def depth(f, X, Y):
    """Front depth of a surface at many points."""
    zs = np.linspace(-.80, -.25, 700); X, Y = np.atleast_1d(X), np.atleast_1d(Y); F = f(*np.broadcast_arrays(X[:, None], Y[:, None], zs[None])); return zs[np.argmax(F < 0, axis=1)]
def lay(f, x, y, lift): x, y = np.array(x, float), np.array(y, float); return np.stack([x, y, depth(f, x, y) - lift], 1)
def facing(G):
    """Every triangle looks forward, normals follow the surface."""
    fs = []
    for t in G.f:
        n = np.cross(G.v[t[1]] - G.v[t[0]], G.v[t[2]] - G.v[t[0]]); fs.append(tuple(t) if n[2] < 0 else tuple(reversed(t)))
    G.f = fs; return G
def ribbon(f, pts, lift, edge=.001):
    """A strip through [(x, y, half width)], raised along its middle, pointed at the ends if the width is 0."""
    p = np.array(pts, float); d = np.gradient(p[:, :2], axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; n = np.stack([-d[:, 1], d[:, 0]], 1); G = Geo(); rows = []
    for s, l in ((1, edge), (0, lift), (-1, edge)): rows.append(lay(f, p[:, 0] + s*n[:, 0]*p[:, 2], p[:, 1] + s*n[:, 1]*p[:, 2], l))
    m = len(p); G.v = np.vstack(rows); N = np.zeros((3*m, 3)); N[:, 2] = -1
    for k, s in enumerate((1, 0, -1)): N[k*m:(k+1)*m, :2] = s*n*.75
    G.n = N / np.linalg.norm(N, axis=1)[:, None]
    for k in (0, 1):
        for i in range(m-1): a, b, c, e = k*m+i, k*m+i+1, (k+1)*m+i, (k+1)*m+i+1; G.f += [(a, b, e), (a, e, c)]
    G.f = [t for t in G.f if np.linalg.norm(np.cross(G.v[t[1]]-G.v[t[0]], G.v[t[2]]-G.v[t[0]])) > 1e-7]; return facing(G)
def sheet(f, xs, ys, lift):
    """A flat patch with this outline."""
    c = (np.mean(xs), np.mean(ys)); G = Geo(); G.v = lay(f, [c[0], *xs], [c[1], *ys], lift); G.n = np.tile([0., 0., -1.], (len(G.v), 1)); m = len(xs)
    G.f = [(0, 1 + i, 1 + (i+1) % m) for i in range(m)]; return facing(G)
def tube(pts, r, sides=4):
    p = np.array(pts, float); d = np.gradient(p, axis=0); G = Geo(); v, n = [], []
    for q, t in zip(p, d):
        t = t/np.linalg.norm(t); a = np.cross(t, [0, 0, 1] if abs(t[2]) < .8 else [0, 1, 0]); a /= np.linalg.norm(a); b = np.cross(t, a)
        for k in range(sides): w = 2*PI*(k+.5)/sides; e = a*math.cos(w) + b*math.sin(w); v.append(q + e*r); n.append(e)
    G.v, G.n = np.array(v), np.array(n)
    for i in range(len(p)-1):
        for k in range(sides): a, b = i*sides + k, i*sides + (k+1) % sides; G.f += [(a, b, b+sides), (a, b+sides, a+sides)]
    m = len(v) - sides; G.f += [tuple(reversed(range(sides))), tuple(range(m, m + sides))]
    t = G.f[0]; 
    if np.dot(np.cross(G.v[t[1]]-G.v[t[0]], G.v[t[2]]-G.v[t[0]]), G.n[t[0]]) < 0: G.f = [tuple(reversed(t)) for t in G.f]
    return G
def flip(G): return G.mirrored()
def twice(G): return Geo().join(G).join(flip(G))

# ============================================================ eight faces on the block head
EX, EY, EW = .198, .055, .088                                  # eye centre and half width
def face(P):
    """Block head with a brow ridge, nose, cheekbones and chin. P: jaw taper, nose width, cheek, chin."""
    def f(x, y, z):
        ax = np.abs(x)*(1 + P["taper"]*step(-y, .08, .52)); g = block(ax, y, z)
        g = smin(g, ell(ax, y, z, (.185, .150, -.545), (.180, .040, .052)), .05)                         # brow ridge
        g = smax(g, -ell(ax, y, z, (EX, EY-.004, -.625), (.135, .062, .082)), .035)                       # eye socket
        g = smin(g, ell(ax, y, z, (.365, -.045, -.520), (.130, .062, .062 + P["cheek"])), .06)            # cheekbone
        g = smax(g, -ell(ax, y, z, (.420, -.215, -.660), (.130, .130, .110 + P["cheek"])), .08)           # hollow under it
        g = smin(g, ell(x, y, z, (0, -.255, -.528), (.185, .085, .058)), .05)                             # round the mouth
        g = smin(g, ell(x, y, z, (0, -.425, -.500), (.190*P["chin"], .075, .092)), .06)                   # chin
        w = P["nose"]; n = cap(x, y, z, (0, .100, -.548), (0, -.085, -.622), .030*w, .043*w)
        n = smin(n, ell(ax, y, z, (.042*w, -.108, -.580), (.036*w, .028, .048)), .03); g = smin(g, n, .035)
        return smin(g, smax(np.sqrt(x*x + (z-.02)**2) - .275, np.maximum(-(y + .78), y), .02), .06)
    return f
def eye_edge(t, drop=0):
    """Outline of the eye: long, low, the outer corner a touch lower than the inner."""
    u = np.cos(t); v = np.sin(t); return EW*u, np.where(v > 0, .036, .027)*np.abs(v)**.85*np.sign(v) - .006*u - np.where(v > 0, drop*v, 0)
def eyes(f):
    W, I, B = Geo(), Geo(), Geo(); t = np.linspace(0, 2*PI, 13)[:-1]; u, v = eye_edge(t); W.join(twice(sheet(f, EX + u, EY + v, .004)))
    for G, r, l in ((I, .036, .0075), (B, .0165, .0110)):
        q = np.linspace(0, 2*PI, 13 if r > .02 else 9)[:-1]; a, b = r*np.cos(q) - .004, r*1.05*np.sin(q) + .003; G.join(twice(sheet(f, EX + a, EY + np.clip(b, -.026, .034), l)))
    return W, I, B
def beard_line(ax, z): return np.where(z < -.46, np.interp(ax, [0, .10, .20, .34, .46, .56], [-.150, -.165, -.215, -.215, -.140, -.05]), np.interp(z, [-.46, -.36, -.24], [-.06, .02, .09]))
def beard(f, t, lift, low, seed=1, bump=.0):
    def g(x, y, z):
        ax = np.abs(x); d = f(x, y, z); s = np.maximum(d - t - bump*np.sin(24*x + 9*y + 2*noise(x, y, z, seed, 1.4))*step(-y, .2, .3) - lift*step(-y, .30, .50), -(d + .03))
        s = smax(s, y - beard_line(ax, z), .012); s = smax(s, z + .17, .012)
        m = np.maximum(np.abs(y + .250) - .017, ax - .120); s = np.where(z < -.4, smax(s, -m, .010), s)
        return smax(s, -(y - low), .02)
    return g
WOMAN = dict(taper=.34, nose=.76, cheek=.0, chin=.62)
FACES = [
 dict(kind="stubble",     P=dict(taper=.03, nose=1.05, cheek=.008, chin=1.05), lid=.012, brow=(.020, .150, .160, .146), lines=2),
 dict(kind="scar",        P=dict(WOMAN, nose=.92), lid=.003, brow=(.0125, .150, .186, .158), lines=1, lips=1),
 dict(kind="eyeliner",    P=WOMAN, lid=.001, brow=(.0110, .154, .190, .162), lines=1, lips=1, liner=1),
 dict(kind="short beard", P=dict(taper=.02, nose=1.25, cheek=.006, chin=1.05), lid=.014, brow=(.0215, .146, .158, .144), lines=2),
 dict(kind="glasses",     P=dict(WOMAN, taper=.30, cheek=.006), lid=.006, brow=(.0115, .160, .190, .160), lines=2, lips=1),
 dict(kind="grey beard",  P=dict(taper=.0, nose=1.18, cheek=.012, chin=1.1), lid=.016, brow=(.0230, .146, .156, .136), lines=4),
 dict(kind="moustache",   P=dict(taper=.03, nose=1.2, cheek=.010, chin=1.0), lid=.014, brow=(.0215, .145, .158, .140), lines=3),
 dict(kind="plain, no facial hair", P=dict(WOMAN, taper=.32, nose=.84), lid=.004, brow=(.0120, .152, .186, .158), lines=1, lips=1),
]
if not WANT or any("Head" in w for w in WANT):
    f0 = face(FACES[0]["P"]); PIECES["Head_Eyes"], PIECES["Head_Iris"], PIECES["Head_Pupil"] = eyes(f0)
    PIECES["Head_Lips"] = ribbon(f0, [(-.100, -.252, .002), (-.062, -.249, .026), (-.018, -.250, .034), (.018, -.250, .034), (.062, -.249, .026), (.100, -.252, .002)], .013)
for i, F in enumerate(FACES, 1):
    if WANT and not any("Head" in w for w in WANT): break
    f = face(F["P"]); S = part(f"Head_Skin{i}", f, (-.64, -.82, -.72), (.64, .64, .62), .0135, 310, sym=True, soft=.010, flat=.45); lw, y0, y1, y2 = F["brow"]
    t = np.linspace(PI*.97, PI*.03, 7); u, v = eye_edge(t, F["lid"])
    top = [(EX + a, EY + b + .013, w) for a, b, w in zip(u, v, [.008, .014, .017, .018, .018, .016, .009])]; S.join(twice(ribbon(f, top, .026)))      # heavy upper lid
    S.join(twice(ribbon(f, [(EX + a, EY + b - .010, .008) for a, b in zip(*eye_edge(np.linspace(-PI*.92, -PI*.08, 5)))], .012)))                       # lower lid
    L = Geo(); k = .0110 if F.get("liner") else .0085 if F.get("lips") else .0040; e = .030 if F.get("liner") else .018 if F.get("lips") else .004
    lash = [(EX + a, EY + b - .002, k) for a, b in zip(u, v)]; lash[-1] = (lash[-1][0] + e, lash[-1][1] + e*.35, .0015); L.join(twice(ribbon(f, lash, .021, .008)))      # lash line
    L.join(ribbon(f, [(-.112, -.258, .001), (-.075, -.251, .0052), (0, -.250, .0060), (.075, -.251, .0052), (.112, -.258, .001)], .014, .010)); PIECES[f"Head_Line{i}"] = L          # level mouth
    D = Geo(); two = lambda p, l=.005: D.join(twice(ribbon(f, p, l)))
    two([(.118, -.004, .001), (.165, -.020, .008), (.225, -.022, .008), (.285, -.002, .001)])                                                          # under the eyes
    if F["lines"] == 1: two([(.090, -.128, .001), (.112, -.155, .0045), (.126, -.185, .001)])
    else: two([(.082, -.118, .001), (.118, -.160, .0065), (.142, -.215, .0065), (.150, -.262, .001)])                                                         # nose to mouth
    D.join(ribbon(f, [(-.070, -.298, .001), (0, -.304, .010), (.070, -.298, .001)], .005))                                                             # under the lip
    n = F["lines"]
    if n > 1: D.join(twice(ribbon(f, [(.028, .200, .001), (.032, .165, .0055), (.026, .130, .001)], .005)))                                             # frown
    if n > 2: two([(.318, .070, .001), (.345, .082, .0045), (.372, .092, .001)]); two([(.318, .040, .001), (.345, .038, .0045), (.374, .030, .001)])
    for q in range(max(0, n - 1)): D.join(ribbon(f, [(-.190 + .03*q, .238 + .042*q, .001), (-.08, .246 + .042*q, .0050), (.08, .246 + .042*q, .0050), (.190 - .03*q, .238 + .042*q, .001)], .005))
    PIECES[f"Head_Shade{i}"] = D
    pts = [(.078, y0, lw*.85), (.130, y0 + .008, lw), (.200, y1, lw), (.270, y1 - .004, lw*.8), (.325, y2, lw*.3)]; B = ribbon(f, pts, .020)
    if F["kind"] == "scar":
        G = Geo().join(flip(B)); G.join(ribbon(f, pts[:2] + [(.212, y1, lw)], .020)).join(ribbon(f, [(.248, y1 - .001, lw*.9), (.285, y1 - .006, lw*.7), (.325, y2, lw*.3)], .020)); B = G
        PIECES["Head_Scar"] = ribbon(f, [(.205, .245, .002), (.224, .200, .0085), (.236, .150, .0085), (.246, .112, .004)], .010).join(ribbon(f, [(.262, .010, .002), (.272, -.035, .008), (.290, -.095, .002)], .010))
    else: B = twice(B)
    PIECES[f"Head_Brow{i}"] = B
    if F["kind"] == "stubble": part("Head_Stubble", beard(f, .021, 0, -.62), (-.66, -.66, -.74), (.66, .12, -.12), .0120, 190, sym=True, keep=.01)
    if F["kind"] == "short beard": part("Head_BeardShort", beard(f, .030, .014, -.62, 5, .004), (-.68, -.66, -.74), (.68, .12, -.12), .0125, 230, sym=True, keep=.01)
    if F["kind"] == "grey beard": part("Head_BeardGrey", beard(f, .040, .050, -.70, 6, .015), (-.70, -.74, -.80), (.70, .12, -.12), .0130, 280, keep=.01)
    if F["kind"] == "moustache":
        part("Head_Moustache", lambda x, y, z: chain(np.abs(x), y, z*.9, [(0, -.178, -.560, .026), (.055, -.186, -.556, .031), (.110, -.212, -.538, .026), (.150, -.252, -.520, .013)], .01) + .004*np.sin(60*np.abs(x)), (-.19, -.29, -.70), (.19, -.12, -.50), .0065, 110, sym=True, soft=.006)
    if F["kind"] == "glasses":
        G = Geo(); q = np.linspace(0, 2*PI, 11)[:-1]
        for s in (1, -1):
            loop = [(s*(EX + .004) + .122*np.sign(math.cos(a))*abs(math.cos(a))**.6, EY - .004 + .078*np.sign(math.sin(a))*abs(math.sin(a))**.6, -.652) for a in q]; G.join(tube(loop + loop[:2], .0095, 3))
            G.join(tube([(s*.325, EY + .020, -.650), (s*.575, EY + .025, -.590), (s*.598, EY + .015, -.12)], .0105, 3))
        G.join(tube([(-.080, EY + .012, -.655), (0, EY + .024, -.668), (.080, EY + .012, -.655)], .0095, 3)); PIECES["Head_Glasses"] = G

# ============================================================ hair and headgear
def shell(x, y, z, g, line, soft=.04): return smax(block(x, y, z, g), (line - y)*.8, soft)
def side_line(x, z, front, temple, over, nape): return np.interp(around(x, z), [0, 28, 42, 48, 58, 70, 82, 104, 118, 140, 180], [front, front - .012, front - .03, temple + .08, temple, temple - .10, over - .02, over, nape + .14, nape + .03, nape])
def locks(u, x, y, z, sd): return np.abs(np.sin(u + .9*noise(x, y, z, sd, .9)))**.7 - .55
def crop(x, y, z):
    top = step(y, .36, .56); f = shell(x, y, z, .030, side_line(x, z, .385, .20, .03, -.28)); s = step(np.abs(x), .50, .60)
    return under_band(f - .034*top - .020*top*step(-z, .2, .55) + .016*top*locks(11*x + 5*z, x, y, z, 3) + .006*(1-top)*locks(14*(x*(1-s) + z*s), x, y, z, 4), x, y, z)
def side_part(x, y, z):                                        # chin length, parted on one side
    top = step(y, .30, .54); f = shell(x, y, z, .036, side_line(x, z, .345, -.30, -.40, -.50) + .10*np.clip(-(x + .25), -.7, .1)*step(-z, .35, .5)); s = step(np.abs(x), .50, .60)
    sw = top*(.060*step(x, -.27, -.18) + .018*(x < -.27)) + .030*step(-z, .2, .5)*step(x, -.27, .1)*step(y, .30, .42)                         # volume falls away from the part
    f = f - sw + .030*bell(x + .285, 0, .022)*top + .022*locks(9*(z*top + x*.8*top + (x*(1-s) + z*s)*(1-top)) + 1, x, y, z, 7)
    return under_band(f, x, y, z)
CURL2 = []; RS = np.random.RandomState(9)
for i in range(120):
    t = i + .5; ph = math.acos(1 - 2*t/120); az = PI*(1+5**.5)*t; d = np.array([math.sin(ph)*math.cos(az), math.cos(ph), math.sin(ph)*math.sin(az)]) + RS.normal(size=3)*.04
    d = d/np.linalg.norm(d); d = d/(np.abs(d)**5).sum()**(1/5); p = np.array(HC) + d*(np.array(HH) + .110)*RS.uniform(.98, 1.05); r = RS.uniform(.140, .185)
    if p[1] > float(side_line(p[0], p[2], .36, -.08, -.16, -.42)) + .05 and abs(p[2] - .03) > .15: CURL2.append((p, r))
def curly(x, y, z):
    f = shell(x, y, z, .050, side_line(x, z, .37, -.08, -.16, -.42))
    for p, r in CURL2: f = smin(f, np.sqrt((x-p[0])**2 + (y-p[1])**2 + (z-p[2])**2) - r, .035)
    return under_band(f, x, y, z)
TB = .22
def pulled(x, y, z, tie, g=.040, temple=.0):                    # loose hair frames the face
    f = shell(x, y, z, g, side_line(x, z, .365, temple, .02, -.27) + .05*np.clip(np.abs(x) - .12, -.12, .1)*step(-z, .4, .5)*-1 + .16*np.clip(x + .2, 0, .8)*step(-z, .4, .5)*(-1 if temple < -.2 else 0)) + .014*locks(9*np.arctan2(x, y - tie), x, y, z, 13)*step(np.sqrt(x*x + (y-tie)**2), .05, .3); return under_band(f, x, y, z)
def bun(x, y, z):
    b = ell(x, y, z, (0, .800, .330), (.300, .235, .270)); a = np.arctan2(x, z - .33); b = b + .018*np.sin(3*a + 14*np.sqrt(x*x + (z-.33)**2))
    return smin(pulled(x, y, z, .55, temple=-.06), b, .025)
def long_tied(x, y, z):
    f = pulled(x, y, z, -.05, temple=-.42); P = [(0, -.05, .58, .090), (0, -.08, .70, .125), (0, -.26, .755, .150), (.02, -.55, .760, .155), (.03, -.85, .745, .130), (.02, -1.06, .720, .055)]
    t = chain(x*.85, y, z, P, .08) + .020*locks(3*np.arctan2(x, z - .70) + 3*y, x, y, z, 8); r = np.abs(y + .115) - .030
    return smin(f, np.maximum(t, -9.), .03) - .0*r
def buzz(x, y, z): return under_band(shell(x, y, z, .014, side_line(x, z, .400, .24, .05, -.24) + .05*bell(np.abs(x), .34, .13)*step(-z, .3, .5), .02), x, y, z)
def low_hair(x, y, z): return np.maximum(shell(x, y, z, .020, np.where(z < -.36, 9, side_line(x, z, .5, .10, .02, -.30)), .02), y - .33)
def patrol(x, y, z):
    ax = np.abs(x); yb = .235 + .03*step(-z, .3, .5); c = smax(rect(x, z, .632 - .035*step(y, .40, .64), .618 - .035*step(y, .40, .64), .20), np.maximum(y - .680, yb - y), .035)
    c = c - .012*step(-np.abs(y - .315), -.062, -.050) + .010*bell(y, .640, .012); c = under_band(c, x, y, z)
    zz = z + .56; curve = .305 - .16*ax**2*1.2 + .12*np.minimum(zz, 0); bill = smax(np.sqrt((x/.50)**2 + (np.minimum(zz, 0)/.40)**2) - 1, zz - .06, .02)*.38; bill = smax(bill, np.abs(y - curve) - .020, .015)
    return smin(c, bill, .012)
def watch(x, y, z):
    yy = np.maximum(y - .40, 0); f = smax(rect(x, z, .628 - .55*yy**1.7, .612 - .55*yy**1.7, .24), y - .735, .16); s = step(np.abs(x), .50, .60); u = x*(1-s) + z*s
    yb = .245 - .16*step(z, -.45, .4); f = smax(f, yb - y, .02); f = f + .008*np.cos(30*u)*step(-y, -.62, -.5)
    f = smin(f, smax(rect(x, z, .662, .646, .25) - .006*np.cos(30*u), np.abs(y - yb - .085) - .085, .035), .008); return smax(f, block(x, y, z, .062) - .5*step(np.abs(z - .03), .05, .085), .015)
HB = ((-.80, -.60, -.76), (.80, .84, .76))
part("Head_HairCrop", crop, *HB, .0150, 420, soft=.012, flat=.2)
part("Head_HairSide", side_part, *HB, .0150, 480, soft=.012, flat=.2)
part("Head_HairCurly", curly, (-.98, -.62, -.94), (.98, 1.00, 1.00), .0180, 640, soft=.014, flat=0)
part("Head_HairBun", bun, (-.74, -.44, -.70), (.74, 1.08, .72), .0155, 480, soft=.012, flat=.2)
part("Head_HairLong", long_tied, (-.74, -1.16, -.72), (.74, .76, .98), .0165, 560, soft=.012, flat=.2)
part("Head_HairBuzz", buzz, *HB, .0150, 230, soft=.010, flat=.4)
part("Head_HairLow", low_hair, (-.68, -.40, -.68), (.68, .38, .68), .0140, 150, soft=.010, flat=.4, sym=True)
part("Head_PatrolCap", patrol, (-.74, .06, -1.02), (.74, .78, .72), .0140, 340, soft=.010, flat=.4)
part("Head_WatchCap", watch, (-.76, .0, -.74), (.76, .80, .74), .0140, 360, soft=.010, flat=.4)
exec(cut("def headset(", 'part("Head_Gear", headset')); part("Head_Gear", headset, (-.76, -.36, -.72), (.76, .74, .24), .0100, 276, soft=.008, keep=.01)

# ============================================================ what each one wears over the jacket
def rig(x, y, z):
    ax = np.abs(x); t = torso(x, y, z); web = lambda q: np.maximum(np.abs(t - .038) - .020, q)
    f = np.minimum(web(np.maximum(np.abs(ax - .47 + .10*step(z, 0, .4)) - .078, -(y + .20))), web(np.abs(y + .30) - .062))
    f = np.minimum(f, box(x, y, z, (0, -.270, -.530), (.640, .215, .036), .020))
    for cx in (-.415, 0, .415): f = np.minimum(f, np.minimum(box(x, y, z, (cx, -.300, -.590), (.170, .165, .060), .025), box(x, y, z, (cx, -.185, -.600), (.180, .062, .066), .020)))
    f = np.minimum(f, box(x, y, z, (0, .130, .565), (.300, .370, .080), .045)); return np.minimum(f, box(x, y, z, (0, .000, .640), (.215, .170, .040), .025))       # pack on the back
part("UpperTorso_Rig", rig, (-1.06, -.54, -.70), (1.06, .90, .72), .0150, 440, soft=.008)
def satchel(x, y, z):
    t = torso(x, y, z); q = (x*.745 - y*.667 + .10); f = np.maximum(np.abs(t - .038) - .022, np.abs(q) - .066); f = np.maximum(f, -(y + .60))
    f = np.minimum(f, box(x, y, z, (-.520, -.560, .600), (.360, .270, .115), .050)); f = np.minimum(f, box(x, y, z, (-.520, -.455, .620), (.375, .180, .120), .045))
    for cx in (-.70, -.34): f = np.minimum(f, box(x, y, z, (cx, -.590, .738), (.034, .110, .016), .008))
    return f
part("UpperTorso_Satchel", satchel, (-1.06, -.88, -.56), (1.06, .90, .80), .0150, 340, soft=.008)
def scarf(x, y, z):
    zz = z - .01; th = np.arctan2(x, -zz); q = rect(x, zz, .455, .455, .30); w = .020*np.sin(5*th + 14*y) + .012*np.sin(9*th - 10*y)
    f = np.sqrt(q*q + np.maximum(np.abs(y - .835) - .055, 0)**2) - .108 - w
    f = smin(f, box(x + .05*y, y, z + .03*y, (0, .56 + .0, -.500), (np.clip(.10 + .55*(y - .28), .02, .34), .29, .048), .035), .05)                       # drape in front
    f = smin(f, box(x - .20*(y - .7), y, z - .02, (.10, .44, .520), (.185, .36, .040), .030) - .014*np.sin(22*x), .05); return f                             # tail down the back
part("UpperTorso_Scarf", scarf, (-.72, .02, -.74), (.72, 1.06, .74), .0140, 420, soft=.012, flat=.3)
def pads(x, y, z):
    p = box(x, y, z, (0, .250, -.500), (.330, .270, .060), .055); p = smin(p, box(x, y, z, (0, .270, -.545), (.225, .165, .050), .045), .012); p = np.maximum(p, -box(x, y, z, (0, .25, -.605), (.4, .012, .022), .004))
    b = np.abs(rect(x, z, .500, .500, .13)) - .016; return np.minimum(p, np.maximum(b, np.minimum(np.abs(y - .345), np.abs(y - .085)) - .040))
part("LowerLeg_Pads", pads, (-.55, -.04, -.63), (.55, .54, .55), .0120, 180, soft=.007)
def tools(x, y, z):
    s = rect(x, z, .975, .490, .13); f = np.maximum(np.maximum(s, -(s + .05)), np.abs(y - .035) - .072); f = np.minimum(f, box(x, y, z, (0, .035, -.505), (.115, .085, .024), .012))
    for cx, cz, w, h, d in ((.60, -.555, .165, .150, .080), (-.60, -.555, .165, .150, .080), (-.02, .580, .200, .175, .100), (-.60, .575, .175, .150, .090)):
        f = np.minimum(f, np.minimum(box(x, y, z, (cx, -.045, cz), (w, h, d), .030), box(x, y, z, (cx, .055, cz*1.012), (w + .012, .060, d + .010), .022)))
    r = np.sqrt((x + .60)**2 + (y + .30)**2) - .0; return f
part("LowerTorso_GearTools", tools, (-1.02, -.25, -.68), (1.02, .16, .70), .0120, 400, soft=.007)
def spanners(x, y, z):                                         # a wrench and a hammer hung from the back of the belt
    w = box(x, y, z, (.42, -.180, .540), (.034, .250, .018), .012); r = np.sqrt((x-.42)**2 + (y-.115)**2); w = np.minimum(w, np.maximum(np.maximum(r - .085, .034 - r), np.abs(z - .540) - .022)); w = np.maximum(w, -box(x, y, z, (.42, .19, .54), (.030, .07, .1), .004))
    h = cap(x, y, z, (.70, .10, .545), (.70, -.42, .545), .027, .034); return np.minimum(w, np.minimum(h, box(x, y, z, (.70, .130, .545), (.135, .046, .046), .014)))
part("LowerTorso_Tools", spanners, (.30, -.48, .46), (.86, .24, .62), .0085, 170, soft=.006, keep=.01)
def tall(x, y, z, g=0):
    zz = z - .01; q = rect(x, zz, .600 + .10*np.clip(y - .70, 0, .5), .590 + .10*np.clip(y - .70, 0, .5), .27); th = np.arctan2(np.abs(x), -zz); return q, (.46 - th)*.55, .985 + .110*step(zz, -.35, .35)
def collar_high(x, y, z):
    q, op, top = tall(x, y, z); f = smax(np.abs(q) - .034, np.maximum(y - top, .640 - y), .02); base = smax(rect(x, z - .01, .63, .60, .27), np.abs(y - .70) - .075, .04); base = np.maximum(base, -rect(x, z - .01, .36, .36, .2))
    return smax(smin(f, base, .04), op, .02)
part("UpperTorso_CollarHigh", collar_high, (-.74, .58, -.72), (.74, 1.16, .74), .0140, 220, soft=.010)
def fleece(x, y, z):
    q, op, top = tall(x, y, z); a = np.sqrt((q + .012)**2 + np.maximum(np.abs(y - top + .035) - .035, 0)**2) - .074 - .007*np.sin(26*x + 3)*np.cos(26*z); return smax(a, op, .02)
part("UpperTorso_Fleece", fleece, (-.80, .84, -.78), (.80, 1.20, .80), .0140, 230, soft=.012, flat=.2)
def long_sleeve(x, y, z):
    f = rect(x, z, .468 - .020*step(-y, .1, .4), .468 - .020*step(-y, .1, .4), .12); f = knuckle(f, y, z, EL_F, .455, True); f = f - .034*crumple(x, y, z, 18, 1.4, 61)*(bell(y, .20, .16) + .7*bell(y, -.24, .12))
    cuff = smax(rect(x, z, .462, .462, .12), np.abs(y + .425) - .075, .02); f = smin(smax(f, -(y + .42), .02), cuff, .008); return smax(f, -np.maximum(rect(x, z, .425, .425, .09), y + .46), .01)
part("LowerArm_JacketLong", long_sleeve, (-.55, -.53, -.55), (.55, .76, .55), .0135, 200, soft=.012)
def tablet(x, y, z):                                           # on the outside of the left forearm
    f = box(x, y, z, (-.525, -.060, 0), (.036, .315, .260), .022); b = np.abs(rect(x, z, .492, .492, .13)) - .015; return np.minimum(f, np.maximum(b, np.minimum(np.abs(y - .105), np.abs(y + .225)) - .042))
part("LeftLowerArm_Tablet", tablet, (-.60, -.40, -.54), (.54, .28, .54), .0125, 170, soft=.007)
_p = part("LeftLowerArm_Screen", lambda x, y, z: box(x, y, z, (-.560, -.060, 0), (.0055, .262, .205), .004), (-.58, -.34, -.24), (-.54, .24, .24), .0040, 12)

# ============================================================ who wears what
G_ = [38, 38, 36]
COL = dict(Eyes=[206, 200, 190], Pupil=[14, 12, 12], Gear=G_, GearTools=[46, 42, 36], Jacket=[84, 88, 62], JacketLong=[84, 88, 62], Collar=[84, 88, 62], CollarHigh=[84, 88, 62], Shirt=[62, 62, 60], Trousers=[142, 126, 98], Boots=[156, 124, 86], Sole=[88, 70, 52],
           Trim=[176, 84, 48], Card=[214, 210, 198], Glasses=[30, 28, 28], PatrolCap=[142, 126, 98], WatchCap=[150, 98, 40], Rig=[58, 54, 46], Satchel=[118, 84, 52], Scarf=[140, 58, 44], Pads=[34, 34, 34], Tools=[150, 152, 150], Fleece=[206, 192, 162],
           Tablet=[34, 36, 38], Screen=[74, 122, 132], Iris=[84, 60, 42])
FABRIC = {"Jacket", "JacketLong", "Collar", "CollarHigh", "Shirt", "Trousers", "Boots", "Trim", "PatrolCap", "WatchCap", "Rig", "Satchel", "Scarf", "Fleece"}
mix = lambda a, b, t: [int(round(p + (q - p)*t)) for p, q in zip(a, b)]
BASE = ["Foot_Boots", "Foot_Sole", "LowerLeg_Boots", "LowerLeg_Sole", "LowerLeg_Trousers", "LeftUpperLeg_Trousers", "RightUpperLeg_Trousers", "LowerTorso_Trousers", "UpperTorso_Jacket", "UpperTorso_Shirt", "UpperTorso_Card", "UpperTorso_Gear",
        "LeftUpperArm_Jacket", "RightUpperArm_Jacket", "LeftUpperArm_Trim", "RightUpperArm_Trim", "LeftHand_Skin", "RightHand_Skin", "Head_Gear", "Head_Eyes", "Head_Iris", "Head_Pupil"]
BELT, ROLL, LONG, COLLAR = ["LowerTorso_Gear"], ["LowerArm_Jacket", "LowerArm_Skin"], ["LowerArm_JacketLong"], ["UpperTorso_Collar"]
# Head_Stubble is worn by nobody: it folds over the corner of the mouth and twists it.
WHO = [
 ("man, 38",   "short crop",    "chest rig",       [198, 148, 118], [52, 36, 27],    [84, 60, 42],  ["Head_HairCrop", "UpperTorso_Rig"] + BELT + LONG + COLLAR),
 ("woman, 36", "curly",         "scarf",           [122, 80, 56],   [26, 21, 20],    [48, 32, 24],  ["Head_Lips", "Head_Scar", "Head_HairCurly", "UpperTorso_Scarf"] + BELT + LONG),
 ("woman, 33", "long tied",     "knee pads",       [222, 176, 148], [122, 70, 38],   [84, 98, 74],  ["Head_Lips", "Head_HairLong", "LowerLeg_Pads"] + BELT + ROLL + COLLAR),
 ("man, 44",   "watch cap",     "forearm tablet",  [92, 60, 44],    [20, 18, 18],    [44, 28, 20],  ["Head_BeardShort", "Head_HairLow", "Head_WatchCap", "LeftLowerArm_Tablet", "LeftLowerArm_Screen"] + BELT + LONG + COLLAR),
 ("woman, 53", "tied back bun", "shoulder pouch",  [176, 126, 90],  [58, 52, 50],    [58, 40, 30],  ["Head_Lips", "Head_Glasses", "Head_HairBun", "UpperTorso_Satchel"] + BELT + LONG + COLLAR),
 ("man, 60",   "grey buzz",     "high collar",     [226, 184, 160], [134, 130, 124], [92, 108, 118], ["Head_BeardGrey", "Head_HairBuzz", "UpperTorso_CollarHigh", "UpperTorso_Fleece"] + BELT + LONG),
 ("man, 49",   "patrol cap",    "tool belt",       [122, 80, 56],   [32, 26, 24],    [50, 34, 26],  ["Head_Moustache", "Head_HairLow", "Head_PatrolCap", "LowerTorso_GearTools", "LowerTorso_Tools"] + ROLL + COLLAR),
 ("woman, 41", "side part, chin length",     "rolled sleeves",  [222, 176, 148], [150, 118, 76],  [96, 112, 116], ["Head_Lips", "Head_HairSide"] + BELT + ROLL + COLLAR),
]
layer = lambda n: n.split("_")[1]
def tones(i):
    """What colours a mesh: its own, or the wearer's skin or hair. Returns rule and colour for person i."""
    skin, hair, iris = WHO[i][3:6]
    def g(n):
        l = layer(n).rstrip("12345678")
        if l == "Skin": return "skin", skin
        if l == "Shade": return "skin", mix(skin, [70, 30, 22], .19)
        if l == "Line": return "skin", mix(skin, [22, 12, 10], .82)
        if l == "Lips": return "skin", mix(skin, [142, 44, 48], .60)
        if l == "Scar": return "skin", mix(skin, [236, 196, 180], .42)
        if l == "Stubble": return "skin", mix(skin, hair, .30)
        if l == "Iris": return "own", iris
        if l == "Brow": return "hair", hair if i != 4 else mix(hair, [30, 26, 24], .4)
        if l.startswith("Hair") or l.startswith("Beard") or l == "Moustache": return "hair", hair
        return "own", COL[l]
    return g
REPLACES = {"Head_Skin": "Head_Skin", "Head_Brow": "Head_Brow", "Head_Line": "Head_Brow (lash line and mouth)", "Head_Shade": "new", "Head_Hair": "Head_HairShort/HairLong/HairCurly", "Head_PatrolCap": "Head_HairShort/HairLong/HairCurly", "Head_WatchCap": "Head_HairShort/HairLong/HairCurly",
            "LowerArm_JacketLong": "LowerArm_Jacket and LowerArm_Skin", "UpperTorso_Collar": "collar of UpperTorso_Jacket", "UpperTorso_Scarf": "collar of UpperTorso_Jacket", "LowerTorso_GearTools": "LowerTorso_Gear"}
OLD = set(__import__("json").load(open(os.path.join(HERE, "..", "boxy", "parts.json")))["pieces"])
def replaces(n): return n if n in OLD and "Hair" not in n else next((v for k, v in REPLACES.items() if n.startswith(k)), "new")

# ============================================================ objects, parts.json, glb
to_bl = lambda p: V((p[0], -p[2], p[1])); scene = bpy.context.scene; srgb = lambda c: tuple(((v/255+.055)/1.055)**2.4 for v in c); MATS = {}
def material(c, rough):
    k = (tuple(c), rough)
    if k not in MATS:
        m = bpy.data.materials.new(str(k)); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value = (*srgb(c), 1); b.inputs["Roughness"].default_value = rough; b.inputs["Specular"].default_value = .3; MATS[k] = m
    return MATS[k]
rough = lambda l: .9 if l in FABRIC or l.startswith("Beard") else .3 if l in ("Eyes", "Iris", "Pupil") else .6
pieces = bpy.data.collections.new("Pieces"); scene.collection.children.link(pieces); info = {}
wearers = {n: [i + 1 for i, w in enumerate(WHO) if n in BASE or n in w[6] or n in [f"Head_{k}{i+1}" for k in ("Skin", "Brow", "Line", "Shade")]] for n in PIECES}
for name in sorted(PIECES):
    G = PIECES[name]; me = bpy.data.meshes.new(name); q = [t if len(t) == 3 else None for t in G.f]; tri = []
    for t in G.f: tri += [(t[0], t[k], t[k+1]) for k in range(1, len(t)-1)]
    tri = [t for t in tri if np.linalg.norm(np.cross(G.v[t[1]] - G.v[t[0]], G.v[t[2]] - G.v[t[0]])) > 1e-8]
    me.from_pydata([to_bl(p) for p in G.v], [], tri); me.update(); me.polygons.foreach_set("use_smooth", [True]*len(tri)); me.use_auto_smooth = True; me.auto_smooth_angle = PI; me.normals_split_custom_set_from_vertices([to_bl(n).normalized() for n in G.n])
    bad = sum(1 for f in me.polygons if f.normal.dot(sum((to_bl(G.n[i]) for i in f.vertices), V())) < -.6)
    used = np.unique(np.array(tri)); lo, hi = G.v[used].min(0), G.v[used].max(0); w = (wearers[name] or [1])[0] - 1; rule, c = tones(w)(name); l = layer(name)
    me.materials.append(material(c, rough(l))); pieces.objects.link(bpy.data.objects.new(name, me))
    info[name] = dict(part=name.split("_")[0], triangles=len(tri), size=[round(float(v), 4) for v in hi - lo], center=[round(float(v), 4) for v in (lo + hi)/2], material="Fabric" if l in FABRIC else "SmoothPlastic", color=c, reflectance=0, tone=rule, replaces=replaces(name), wornBy=wearers[name])
    print(f"{name:26s} tris {len(tri):5d} flipped {bad} wornBy {wearers[name]}")
twin = lambda n: n[:4] not in ("Left", "Righ") and any(k in n.split("_")[0] for k in ("Arm", "Leg", "Foot")); PEOPLE = []
for i, (who, hair, kit, skin, tint, iris, extra) in enumerate(WHO, 1):
    ms = [n for n in sorted(PIECES) if i in wearers[n]]; n = sum(info[m]["triangles"]*(2 if twin(m) else 1) for m in ms); g = tones(i-1)
    PEOPLE.append(dict(slot=i, who=who, face=FACES[i-1]["kind"], hair=hair, gear=kit, skin=skin, hairColor=tint, triangles=n, meshes={m: g(m)[1] for m in ms})); print("PERSON", i, who, n, "triangles", len(ms), "meshes")
if not WANT:
    old = json.load(open(os.path.join(HERE, "..", "boxy", "parts.json")))
    json.dump(dict(totalTriangles=sum(d["triangles"] for d in info.values()), wornTriangles=max(p["triangles"] for p in PEOPLE), hair="each person wears exactly the meshes in people[n].meshes", joints=old["joints"], people=PEOPLE, pieces=info), open(os.path.join(OUT, "parts.json"), "w"), indent=1)
    bpy.ops.object.select_all(action="SELECT"); bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "crew2.glb"), export_format="GLB", use_selection=True, export_yup=True, export_apply=True)

# ============================================================ line-up
exec(cut("def rot(x=0", "def pose("))
def pose(i, origin, P):
    col = bpy.data.collections.new(f"P{i}"); scene.collection.children.link(col); Tm = lambda p: M.Translation(V(p)); W = {"LowerTorso": Tm(origin)}; g = tones(i-1)
    def j(par, child, a, b, key): W[child] = W[par] @ Tm(a) @ rot(*[D(k) for k in P.get(key, (0, 0, 0))]) @ Tm([-c for c in b])
    j("LowerTorso", "UpperTorso", (0, .2, 0), (0, -.8, 0), "Waist"); j("UpperTorso", "Head", (0, .8, 0), (0, -.6, 0), "Neck")
    for s, x in (("Left", -1), ("Right", 1)):
        j("UpperTorso", s+"UpperArm", (x, SH_T, 0), (-.5*x, SH_A, 0), s+"Shoulder"); j(s+"UpperArm", s+"LowerArm", (0, EL_A, 0), (0, EL_F, 0), s+"Elbow"); j(s+"LowerArm", s+"Hand", (0, WR_F, 0), (0, WR_H, 0), s+"Wrist")
        j("LowerTorso", s+"UpperLeg", (.5*x, HP_T, 0), (0, HP_L, 0), s+"Hip"); j(s+"UpperLeg", s+"LowerLeg", (0, KN_L, 0), (0, KN_S, 0), s+"Knee"); j(s+"LowerLeg", s+"Foot", (0, AN_S, 0), (0, AN_F, 0), s+"Ankle")
    for pt, w in W.items():
        for n in PIECES:
            pn = n.split("_")[0]
            if i not in wearers[n] or not (pn == pt or (pt[:4] in ("Left", "Righ") and pn == pt.replace("Left", "").replace("Right", ""))): continue
            o = bpy.data.objects.new(f"{i}:{pt}:{n}", bpy.data.objects[n].data); col.objects.link(o); o.matrix_world = G2B @ w @ G2B.inverted(); o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = material(g(n)[1], rough(layer(n)))
Y0 = .15 + AN_F - AN_S + KN_S - KN_L + HP_L - HP_T; exec(cut("STAND = dict", "RUN = dict")); RUN = eval(cut("RUN = dict", "B_ = dict")[6:])
SP = 5.0; SX = lambda i: (i - 4.5)*SP
for i in range(1, 9): pose(i, (SX(i), Y0, 0), STAND)
if opt("only") is None or "run" in opt("only"):
    for i in range(1, 9): pose_i = i; pose(i, (SX(i), Y0 + 40.1, 0), RUN)
pieces.hide_render = True
bpy.ops.mesh.primitive_plane_add(size=300); fl = bpy.context.object; fl.data.materials.append(material((112, 108, 102), .8))
w = bpy.data.worlds.new("W"); scene.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (.36, .37, .38, 1); w.node_tree.nodes["Background"].inputs[1].default_value = .75
def light(loc, size, power, col, at):
    l = bpy.data.lights.new("L", "AREA"); l.shape = "RECTANGLE"; l.size = size[0]; l.size_y = size[1]; l.energy = power; l.color = col; o = bpy.data.objects.new("L", l); scene.collection.objects.link(o); o.location = to_bl(loc); o.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler()
for yy in (0, 40):
    for sg in (1, -1): light((6, 11 + yy, -9*sg), (44, 3), 3000, (1, .95, .88), (0, 3 + yy, 0))
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam; cam.data.clip_end = 500
def view(loc, at, lens=85, ortho=None):
    cam.location = to_bl(loc); cam.rotation_euler = (to_bl(at) - to_bl(loc)).to_track_quat("-Z", "Y").to_euler(); cam.data.lens = lens; cam.data.type = "ORTHO" if ortho else "PERSP"; cam.data.ortho_scale = ortho or 1
if not WANT:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "crew2.blend"), compress=True)
    if os.path.exists(os.path.join(OUT, "crew2.blend1")): os.remove(os.path.join(OUT, "crew2.blend1"))
sys.stdout.flush()
if "norender" in ARGS: sys.exit()
scene.render.engine = "CYCLES"; scene.cycles.samples = int((opt("spp") or ["24"])[0]); scene.cycles.use_denoising = True; scene.render.threads_mode = "FIXED"; scene.render.threads = max(1, os.cpu_count()//2)
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for dv in pr.devices: dv.use = dv.type == "METAL"
    scene.cycles.device = "GPU"
except Exception as e: print("cpu render", e)
scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .35; R = scene.render
SHOTS = {"front": ((0, 4.2, -80), (0, 2.7, 0), 0, 41, (2000, 420)), "behind": ((0, 5, 80), (0, 2.7, 0), 0, 41, (2000, 420)), "behind_40_studs": ((0, 8, 40), (0, 2.6, 0), 32, None, (1920, 1080)),
         "run": ((22, 44, -70), (0, 42.7, 0), 0, 40, (2000, 560))}
for a in (1, 5):
    c = (SX(a) + SX(a+3))/2; SHOTS[f"front_{a}"] = ((c + 5, 4.4, -30), (c, 2.75, 0), 0, 20.5, (1800, 620)); SHOTS[f"back_{a}"] = ((c - 6, 6, 30), (c, 2.75, 0), 0, 20.5, (1800, 620))
for i in range(1, 9): SHOTS[f"turn_{i}"] = ((SX(i) - 8, 7.5, 12), (SX(i), 3.3, 0), 0, 5.4, (480, 560))
for i in range(1, 9): SHOTS[f"face_{i}"] = ((SX(i) + 2.0, 4.95, -7), (SX(i), 4.42, 0), 0, 1.75, (480, 480))
for n, (l, a, f, o, r) in SHOTS.items():
    if opt("only") and not any(n.startswith(k) for k in opt("only")): continue
    view(l, a, f or 50, o); R.resolution_x, R.resolution_y = r; R.filepath = os.path.join(OUT, "renders", n + ".png"); bpy.ops.render.render(write_still=True)
def sheet_of(kind, out):
    fs = [os.path.join(OUT, "renders", f"{kind}_{i}.png") for i in range(1, 9)]
    if not all(os.path.exists(p) for p in fs): return
    im = [];
    for p in fs: g = bpy.data.images.load(p); im.append(np.array(g.pixels[:], np.float32).reshape(g.size[1], g.size[0], 4))
    A = np.concatenate([np.concatenate(im[4:], 1), np.concatenate(im[:4], 1)], 0); g = bpy.data.images.new(out, A.shape[1], A.shape[0]); g.pixels = A.ravel().tolist(); g.filepath_raw = os.path.join(OUT, "renders", out + ".png"); g.file_format = "PNG"; g.save()
    for p in fs: os.remove(p)
sheet_of("face", "faces"); sheet_of("turn", "from_behind_close")
