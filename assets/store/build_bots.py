"""The machines' own icon, and the game's name over screenshots (Samuel, Dec 25: military bots
instead of the crew, and keep the glitchy ROGUE).

  tools/blender.sh -b -P assets/store/build_bots.py -- icon [scale=.4] [spp=48] out=<dir> raw=<dir>
  tools/blender.sh -b -P assets/store/build_bots.py -- logo to=<picture> out=<dir>   the name alone, on nothing
  tools/blender.sh -b -P assets/store/build_bots.py -- title from=<picture> to=<picture> out=<dir> [up=0..1: which part of a tall one] [plain: no name]

The light, the lens and the grade are build_store.py's; the machine and the helicopter are the
game's models with the game's surfaces.
"""
import os, sys, math
HERE = os.path.dirname(os.path.abspath(__file__))
ARGV = sys.argv[sys.argv.index("--") + 1:]; WHAT = ARGV[0]
source = open(os.path.join(HERE, "build_store.py")).read()
head, rest = source.split("# ================================================================ scenes. Each returns its grade"); tail = rest.split("# ================================================================ grade")[1]
__file__ = os.path.join(HERE, "build_store.py")
if WHAT in ("title", "logo"): sys.argv[sys.argv.index("--") + 1] = "hero"
exec(head)

FRAMES = {}
def figure(which):
    import json
    folder = os.path.join(ASSETS, which); old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=os.path.join(folder, which + ".glb"))
    d = {o.name: o.data for o in set(bpy.data.objects) - old if o.type == "MESH"}
    for o in set(bpy.data.objects) - old: bpy.data.objects.remove(o)
    FRAMES[which] = (json.load(open(os.path.join(folder, "parts.json")))["frame"], d)
def tinted(m, col):
    """The model's own surface over its colour in the game."""
    n = m.copy(); nt = n.node_tree; b = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED"); link = b.inputs["Base Color"].links[0]; t = link.from_node
    while t.type != "TEX_IMAGE": t = next(l.from_node for i in t.inputs for l in i.links)
    mx = nt.nodes.new("ShaderNodeMixRGB"); mx.inputs[1].default_value = (*srgb(col), 1); nt.links.new(t.outputs[1], mx.inputs[0]); nt.links.new(t.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], b.inputs["Base Color"])
    for l in list(b.inputs["Alpha"].links): nt.links.remove(l)
    b.inputs["Alpha"].default_value = 1; n.blend_method = "OPAQUE"; return n
S_ = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
def stand(which, mw, turns={}, tints={}, glows=None, skip=()):
    frame, meshes = FRAMES[which]; B = {}; cache = {}
    for f in frame:
        r = Euler([D(a) for a in turns.get(f["name"], (0, 0, 0))], "XYZ").to_matrix().to_4x4(); B[f["name"]] = (B[f["parent"]] if f["parent"] else M()) @ M.Translation(f["at"]) @ r
    for name, me in meshes.items():
        bone, kind = name.split("_")[:2]
        if bone in skip or name in skip: continue
        o = bpy.data.objects.new(name, me); scene.collection.objects.link(o); o.matrix_world = mw @ S_ @ B[bone] @ S_.inverted()
        own = me.materials[0]; new = None
        if kind == "Glow": new = glows
        elif kind in tints: new = cache.get(kind) or tinted(own, tints[kind]); cache[kind] = new
        if new: o.material_slots[0].link = "OBJECT"; o.material_slots[0].material = new
    return B
EON = dict(Armor=(74, 80, 72), Frame=(40, 42, 45))
WALK = dict(Turret=(4, -14, 0), UpperTorso=(-7, 5, 0), Head=(4, -6, 0), RightUpperArm=(-22, 0, 5), LeftUpperArm=(26, 0, -5), RightLowerArm=(20, 0, 0), LeftLowerArm=(34, 0, 0), RightUpperLeg=(24, 0, 0), RightLowerLeg=(-14, 0, 0), LeftUpperLeg=(-20, 0, 0), LeftLowerLeg=(-18, 0, 0))
turned = lambda x, y, z, yaw=0, s=1: M.Translation((x, y, z)) @ M.Rotation(D(180 + yaw), 4, "Z") @ M.Scale(s, 4)

def icon():
    figure("machine"); figure("helicopter")
    camera((-1.6, -10.4, 5.6), (.25, 0, 7.15), 56, (0, -1.2, 7.0), 14, roll=-3, mist=(12, 90)); world((.10, .03, .035), .5)
    eye = glow("eye", (1, .05, .02), 26)
    # one that has seen you, two more behind it, the helicopter over them
    stand("machine", turned(0, 0, 4.6, -10), dict(WALK, Head=(2, 14, 0), UpperTorso=(-9, 8, 0)), EON, eye, ("Ally",))
    stand("machine", turned(-8.6, 12, 4.4, 14), WALK, EON, eye, ("Ally",)); stand("machine", turned(8.6, 13, 4.4, -16), dict(WALK, Head=(0, 10, 0)), EON, eye, ("Ally",))
    B = stand("helicopter", turned(9.5, 44, 25.5, -26) @ M.Rotation(D(-12), 4, "X"), dict(Lamp=(-30, 0, 0)), {}, glow("heli", (1, .06, .02), 30))
    # a burning sky
    sky = obj("sky", [(-140, 120, -40), (140, 120, -40), (140, 120, 110), (-140, 120, 110)], [(0, 1, 2, 3)], mat("sky", (0, 0, 0)))
    m = sky.data.materials[0]; nt = m.node_tree; nt.nodes.clear(); g = nt.nodes.new
    tc, sp, mr, cr, no, mx, em, out = g("ShaderNodeTexCoord"), g("ShaderNodeSeparateXYZ"), g("ShaderNodeMapRange"), g("ShaderNodeValToRGB"), g("ShaderNodeTexNoise"), g("ShaderNodeMath"), g("ShaderNodeEmission"), g("ShaderNodeOutputMaterial"); L = nt.links.new
    L(tc.outputs["Object"], sp.inputs[0]); L(sp.outputs[2], mr.inputs[0]); mr.inputs[1].default_value = -5; mr.inputs[2].default_value = 58; no.inputs["Scale"].default_value = .035; no.inputs["Detail"].default_value = 9; L(tc.outputs["Object"], no.inputs[0])
    mx.operation = "MULTIPLY_ADD"; mx.inputs[1].default_value = .7; L(no.outputs[0], mx.inputs[0]); ad = g("ShaderNodeMath"); ad.inputs[1].default_value = -.35; L(mr.outputs[0], ad.inputs[0]); L(ad.outputs[0], mx.inputs[2]); L(mx.outputs[0], cr.inputs[0])
    e = cr.color_ramp.elements; e[0].position, e[0].color = 0, (1.25, .30, .07, 1); e[1].position, e[1].color = .95, (.03, .008, .016, 1); q = e.new(.38); q.color = (.42, .05, .025, 1)
    L(cr.outputs[0], em.inputs[0]); em.inputs[1].default_value = 1.3; L(em.outputs[0], out.inputs[0])
    area((6, 6, 11), (0, 0, 7), 2600, (1, .16, .05), 3); area((-7, 4, 9), (0, 0, 7), 1500, (1, .10, .04), 3)
    area((-5, -8, 10), (0, 0, 7), 620, (.62, .80, 1), 4); area((3, -9, 5), (0, 0, 6.5), 170, (1, .75, .6), 4); point((-.1, -2.6, 7.2), 26, (1, .06, .03), .3)
    sm = glow("spark", (1, .30, .06), 40); sparks((2.6, -1.2, 5.0), 90, 6, sm, (-.3, -.1, 1), .6, (.05, .8), .016, 6, .05, 3); sparks((-3, 2, 5), 70, 7, sm, (.2, -.1, 1), .7, (.05, .8), .02, 6, .05, 8)
    return dict(exp=1.15, bloom=.09, haze=(.24, .05, .03), fog=.4, vig=.35, sat=1.1, title="ROGUE", tsize=4.5, ty=-6.75)

if WHAT == "title":
    lib = tail.split("fn = dict(")[0]; exec(lib)
    pick = lambda k: next(a[len(k) + 1:] for a in ARGV if a.startswith(k + "="))
    start(); a = pixels(pick("from"))[..., :3]
    # crop to 16:9
    h, w = a.shape[:2]; nh = int(w*9/16); up = int((h-nh)*float(next((x[3:] for x in ARGV if x.startswith("up=")), .5))); a = a[up:up+nh] if nh <= h else a[:, (w-int(h*16/9))//2:][:, :int(h*16/9)]
    h, w = a.shape[:2]; u = h/1080; side = float(next((x[2:] for x in ARGV if x.startswith("k=")), 1))
    a = np.clip((a - .5)*1.10 + .5 + (a - blur(a.astype(np.float32), 1.6*u))*.4, 0, 1); lum = a.mean(2, keepdims=True); a = np.clip(lum + (a-lum)*1.12, 0, 1)
    if "plain" not in ARGV:
        t = title_mask("ROGUE", w, h, 3.1*side, -4.1)
        for y0, y1, dx in ((.105, .122, .011), (.148, .160, -.009)): t[int(y0*h):int(y1*h)] = np.roll(t[int(y0*h):int(y1*h)], int(dx*w), 1)
        rows = np.where(t.max(1) > .5)[0]; v = np.clip((np.arange(h)-rows[0])/(rows[-1]-rows[0]), 0, 1)[:, None, None]
        a *= (1 - .62*np.clip(blur(t, 34*u)*1.8, 0, 1))[..., None]; edge = np.clip(blur(t, 5*u)*3.2, 0, 1)[..., None]; a = a*(1-edge) + edge*np.array([.08, .01, .015])
        a = np.clip(a + (np.clip(blur(t, 16*u)-t*.5, 0, 1)*.9 + blur(t, 46*u)*.45)[..., None]*np.array([1, .06, .03]), 0, 1)
        face_ = np.array([1, .30, .22])*(1-v)**1.2 + np.array([1, .97, .95])*(1-(1-v)**1.2); a = a*(1-t[..., None]) + face_*t[..., None]
    save(pick("to"), a)
elif WHAT == "logo":
    lib = tail.split("fn = dict(")[0]; exec(lib)
    to = next(a[3:] for a in ARGV if a.startswith("to=")); w, h = 1600, 900; u = h/1080
    t = title_mask("ROGUE", w, h, 3.1, -1.1); up = np.where(t.max(1) > .5)[0]; lo, hi = up[0], up[-1]; tall = hi-lo
    # the same two cuts as over the pictures
    for a0, a1, dx in ((.36, .45, .011), (.59, .66, -.009)): y0, y1 = int(lo+a0*tall), int(lo+a1*tall); t[y0:y1] = np.roll(t[y0:y1], int(dx*w), 1)
    v = np.clip((np.arange(h)-lo)/tall, 0, 1)[:, None, None]; edge = np.clip(blur(t, 5*u)*3.2, 0, 1); halo = np.clip(np.clip(blur(t, 16*u)-t*.5, 0, 1)*.9 + blur(t, 40*u)*.35, 0, 1)
    face_ = np.array([1, .30, .22])*(1-v)**1.2 + np.array([1, .97, .95])*(1-(1-v)**1.2)
    rgb = np.ones((h, w, 3))*np.array([1, .06, .03]); al = halo.copy()
    e = (edge*(1-halo*.75)*.9)[..., None]; oa = e[..., 0] + al*(1-e[..., 0]); rgb = (np.array([.08, .01, .015])*e + rgb*al[..., None]*(1-e))/np.maximum(oa, 1e-4)[..., None]; al = oa
    T = t[..., None]; oa = t + al*(1-t); rgb = (face_*T + rgb*al[..., None]*(1-T))/np.maximum(oa, 1e-4)[..., None]
    cols = np.where(t.max(0) > .5)[0]; mid = (cols[0]+cols[-1])//2; my = (lo+hi)//2; hw, hh = 512, 160
    out = np.concatenate([np.clip(rgb, 0, 1), np.clip(oa, 0, 1)[..., None]], 2)[my-hh:my+hh, mid-hw:mid+hw].astype(np.float32); out[..., 3] *= np.clip(np.minimum(np.minimum(np.arange(1024), 1023-np.arange(1024))[None, :], np.minimum(np.arange(320), 319-np.arange(320))[:, None])/14, 0, 1)
    im = bpy.data.images.new("logo", 1024, 320, alpha=True); im.pixels.foreach_set(out.ravel()); im.filepath_raw = to; im.file_format = "PNG"; im.save(); print("LOGO", cols[0]-mid, cols[-1]-mid, tall)
else:
    globals()["hero"] = globals()["bomb"] = globals()["flood"] = globals()["fire_"] = globals()["core"] = None; exec(tail)
