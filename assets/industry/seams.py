"""No line where two bays of a wall meet: the ends of the bays (their sides, the worn bevels there and the
last bit of what lies along the wall) take the picture of the wall just beside them. The meshes and their
places on the atlas stay as they are.

    tools/blender.sh -b -P assets/industry/seams.py        mends textures/Town_*.png, then: build_industry.py -- join folder=town

build_industry.py does it by itself after a bake of the town."""
import bpy, os, math
import numpy as np
BAYS = {"BrickWindow": .2, "BrickBlind": .2, "StoneWindow": .3, "StoneBlind": .3, "StoneCracked": .3, "WallTop": .3}     # how far in the wall is clean
END, OVER = 3.5, 3.                                          # where a bay ends; how many pixels round an island are painted too

def _far(P, poly):
    """How far each point is from the polygon, 0 inside."""
    n = len(poly); best = np.full(len(P), 1e9); ins = np.zeros(len(P), bool)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]; e = b - a; t = np.clip(((P - a) @ e) / max(e @ e, 1e-12), 0, 1); best = np.minimum(best, np.linalg.norm(P - a - t[:, None] * e, axis=1))
        if abs(e[1]) > 1e-9: ins ^= ((a[1] > P[:, 1]) != (b[1] > P[:, 1])) & (P[:, 0] < e[0] * (P[:, 1] - a[1]) / e[1] + a[0])
    return np.where(ins, 0, best)

def mend(objs, folder):
    pics = {}
    for side in ("Color", "Normal", "Roughness", "Metalness"):
        im = bpy.data.images.load(os.path.join(folder, f"Town_{side}.png")); im.colorspace_settings.name = "Non-Color"      # the numbers as they are
        a = np.empty(im.size[0] * im.size[1] * 4, np.float32); im.pixels.foreach_get(a); pics[side] = (im, a.reshape(im.size[1], im.size[0], 4))
    size = pics["Color"][0].size[0]; polys = []
    for o in objs:
        me = o.data; me.calc_normals_split(); uv = me.uv_layers[0].data; name = o.name.rsplit("_", 1)[0]
        for p in me.polygons:
            U = np.array([uv[l].uv[:] for l in p.loop_indices]) * size
            q = dict(uv=U, lo=U.min(0), hi=U.max(0), name=name, kind=None); polys.append(q)
            if name not in BAYS: continue
            X = np.array([me.vertices[i].co[:] for i in p.vertices]); ax = np.abs(X[:, 0]); n = np.mean([me.loops[l].normal[:] for l in p.loop_indices], 0); n /= np.linalg.norm(n)
            if ax.max() < END - .1 or p.area < 1e-8: continue
            q.update(X=X, n=n, face=np.array(p.normal[:]), s=1. if X[ax.argmax(), 0] > 0 else -1.)
            q["to"] = np.linalg.lstsq(np.c_[U, np.ones(len(U))], X, rcond=None)[0]                    # pixel -> place
            c = X.mean(0); q["c"] = c; q["back"] = np.linalg.lstsq(X - c, U - U.mean(0), rcond=1e-5)[0]; q["mid"] = U.mean(0)
            both = X[:, 0].max() > END - .1 and X[:, 0].min() < -END + .1
            # Along the wall, or the very end of it.
            if abs(p.normal[0]) < .2 and ax.max() - (0 if both else ax.min()) > .1: q["kind"] = "along"; q["both"] = both; q["inner"] = END - min(BAYS[name], (END if both else ax.max() - ax.min()) / 2 + END - ax.max())
            else: q["kind"] = "end"
    LO, HI = np.array([p["lo"] for p in polys]), np.array([p["hi"] for p in polys]); jobs = []
    pixel = lambda q, at: (at - q["c"]) @ q["back"] + q["mid"]
    for i, q in enumerate(polys):
        if not q["kind"]: continue
        a, b = np.floor(q["lo"] - OVER).astype(int), np.ceil(q["hi"] + OVER).astype(int); xs, ys = np.meshgrid(np.arange(max(a[0], 0), min(b[0], size)), np.arange(max(a[1], 0), min(b[1], size)))
        T = np.c_[xs.ravel(), ys.ravel()]; P = T + .5; mine = _far(P, q["uv"]); keep = mine <= OVER
        for k in np.nonzero(((LO < q["hi"] + 2 * OVER) & (HI > q["lo"] - 2 * OVER)).all(1))[0]:
            if k != i: d = _far(P, polys[k]["uv"]); keep &= (mine < d) | ((mine == d) & (i < k))
        T, P = T[keep], P[keep]
        if not len(T): continue
        W = np.c_[P, np.ones(len(P))] @ q["to"]; lo, hi = q["X"].min(0), q["X"].max(0)
        if q["kind"] == "along":
            s = np.where(W[:, 0] > 0, 1., -1.) if q["both"] else np.full(len(W), q["s"]); k = np.abs(W[:, 0]) > q["inner"]
            if not k.any(): continue
            T, W, s = T[k], np.clip(W[k], lo, hi), s[k]; W[:, 0] = s * q["inner"]
            jobs.append((T, pixel(q, W), None, None)); continue
        W = np.clip(W, lo, hi); best = np.full(len(W), 1e9); S_ = np.zeros((len(W), 2)); Nw = np.zeros((len(W), 3))
        for r in polys:                                      # what lies along the wall nearest to it
            if r["name"] != q["name"] or r["kind"] != "along" or not (r["both"] or r["s"] == q["s"]): continue
            x = q["s"] * r["inner"]; C = r["X"]; cut = []
            for j in range(len(C)):
                u, v = C[j], C[(j + 1) % len(C)]
                if (u[0] - x) * (v[0] - x) <= 0 and abs(u[0] - v[0]) > 1e-9: cut.append(u + (v - u) * (x - u[0]) / (v[0] - u[0]))
            if len(cut) < 2: continue
            u, v = cut[0], cut[-1]; e = v - u; t = np.clip(((W - u)[:, 1:] @ e[1:]) / max(e[1:] @ e[1:], 1e-12), .02, .98); at = u + t[:, None] * e
            d = np.linalg.norm((W - at)[:, 1:], axis=1) + (0 if r["face"][1] > .9 else .02)            # the wall's face first (it looks along +Y here)
            k = d < best; best[k] = d[k]; S_[k] = pixel(r, at)[k]; Nw[k] = r["n"]
        if best.max() > 1e8: print("nothing beside", q["name"]); continue
        # The side stays a side. A bevel is lit as if the wall went on.
        n = q["n"]
        if abs(q["face"][0]) > .95: tn = np.tile([0., 0., 1.], (len(T), 1))
        else:
            t = q["to"][0]; t = t - n * (t @ n); t = t / max(np.linalg.norm(t), 1e-12); b_ = np.cross(n, t); b_ *= 1. if b_ @ q["to"][1] >= 0 else -1.
            tn = np.c_[Nw @ t, Nw @ b_, np.maximum(Nw @ n, .05)]; tn /= np.linalg.norm(tn, axis=1)[:, None]
        jobs.append((T, S_, tn, None))
    n = 0
    for side, (im, a) in pics.items():
        was = a.copy()
        for T, src, tn, _ in jobs:
            c = np.clip(np.floor(src).astype(int), 0, size - 1); v = was[c[:, 1], c[:, 0], :3]
            if side == "Normal" and tn is not None: v = tn * .5 + .5
            a[T[:, 1], T[:, 0], :3] = v
        if side == "Color": n = int((np.abs(was - a).max(2) > .004).sum())
        im.pixels.foreach_set(a.ravel()); im.update(); im.filepath_raw = os.path.join(folder, f"Town_{side}.png"); im.file_format = "PNG"; im.save(); bpy.data.images.remove(im)
    for im in bpy.data.images:
        if im.name.startswith("Town_") and im.filepath: im.reload()
    print("MENDED", len(jobs), "pieces,", n, "pixels")

if __name__ == "__main__":
    HERE = os.path.dirname(os.path.abspath(__file__)); bpy.ops.wm.read_factory_settings(use_empty=True)
    with bpy.data.libraries.load(os.path.join(HERE, "town.blend")) as (a, b): b.objects = list(a.objects)
    mend(b.objects, os.path.join(HERE, "textures"))
