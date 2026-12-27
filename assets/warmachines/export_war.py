"""The war machines for the game: one mesh for each bone, with the panels, screws and stencils only baked on.

Run: tools/blender.sh -b -P assets/warmachines/export_war.py -- [only=breacher,tracker] [size=2048] [quick]
Writes assets/warmachines/<name>.glb, textures/ and <name>.json (frame: the bones, parts: the meshes, each from its joint).
quick: counts triangles only."""
import bpy, json, math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(os.path.dirname(HERE), "kit"))
import war_kit, build_war; from war_kit import *; import bake
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = next((a[5:].split(",") for a in ARGS if a.startswith("only=")), None); SIZE = next((int(a[5:]) for a in ARGS if a.startswith("size=")), 2048)
LOOK = dict(Armor=bake.paint((.050, .057, .042), wear=.85, dirt=.7, rough=.5, rust=.35, edge=.03, bump=.8), Frame=bake.paint((.020, .022, .025), wear=.6, dirt=.55, rough=.44, rust=.2, edge=.025, metal=.35), Steel=bake.steel((.36, .36, .37), rough=.28, dirt=.55, edge=.02), Rubber=bake.rubber(edge=.02),
            Brass=bake.steel((.45, .29, .10), rough=.3, dirt=.4, edge=.02), Warn=bake.paint((.42, .25, .03), wear=.8, dirt=.6, edge=.03), Mark=bake.paint((.36, .33, .24), wear=.5, dirt=.5, edge=.01))
LIT = dict(Glow=(255, 40, 26), Lamp=(255, 232, 196), Hot=(255, 150, 60))
for make in build_war.ALL:
    if ONLY and make.__name__ not in ONLY: continue
    bpy.ops.wm.read_factory_settings(use_empty=True); war_kit.LEAN[0] = True; parts, frame = walker_parts(); h, p, v = make(parts); name = make.__name__
    M = {}
    def mat(n):
        if n not in M: M[n] = bpy.data.materials.new(n); M[n].use_nodes = True
        return M[n]
    def mesh(title, bits):
        me = bpy.data.meshes.new(title); bm = bmesh.new()
        for i, (n, b) in enumerate(bits):
            t = bpy.data.meshes.new("t"); b.to_mesh(t); at = len(bm.faces); bm.from_mesh(t); bpy.data.meshes.remove(t); bm.faces.ensure_lookup_table(); me.materials.append(mat(n))
            for f in bm.faces[at:]: f.material_index = i; f.smooth = True
        bm.to_mesh(me); bm.free(); compat.auto_smooth(me, math.radians(38)); o = bpy.data.objects.new(title, me); bpy.context.scene.collection.objects.link(o); return o
    objs, highs, total = [], {}, 0
    for bone in h.bones:
        bits = [(m, b) for (n, m), b in sorted(h.geo.items()) if n == bone and m not in LIT and m != "Laser"]; fine = [(m, b) for (n, m), b in sorted(h.fine.items()) if n == bone]
        if bits:
            o = mesh(f"{bone}_Body", bits); objs.append((bone, o))
            if fine: f = mesh(f"{bone}_fine", fine); highs[o.name] = [f]; f["bone"] = bone
        for m in LIT:
            if (bone, m) in h.geo: objs.append((bone, mesh(f"{bone}_{m}", [(m, h.geo[bone, m])])))
    info = {}
    for bone, o in objs:
        o.data.calc_loop_triangles(); n = len(o.data.loop_triangles); total += n; lo = [min(c.co[i] for c in o.data.vertices) for i in range(3)]; hi = [max(c.co[i] for c in o.data.vertices) for i in range(3)]; m = o.name.split("_")[1]
        info[o.name] = dict(bone=bone, material=m, size=[round(b - a, 4) for a, b in zip(lo, hi)], center=[round((a + b)/2, 4) for a, b in zip(lo, hi)], triangles=n, color=LIT.get(m, (255, 255, 255)))
    print("WAR", name, "triangles", total, "meshes", len(objs), "most", max(info.items(), key=lambda i: i[1]["triangles"])[0], flush=True)
    json.dump(dict(convention="Studs, Roblox axes, each mesh from its joint. Studio's importer turns a GLB half round about Y.", atlas=name, frame=[dict(name=n, parent=q or "", at=[round(x, 4) for x in a], rot=list(r)) for n, (q, a, r) in h.bones.items()], pose={b: [round(x, 3) for x in r] for b, r in p.items()}, parts=info), open(os.path.join(HERE, name + ".json"), "w"), indent=1)
    if "quick" in ARGS: continue
    F = frames(h, p)                                     # as it stands: dirt gathers where one piece meets the next
    for bone, o in objs + [(o[0]["bone"], o[0]) for o in highs.values()]: o.matrix_world = Matrix.Translation((0, 0, 12)) @ S @ F[bone]
    bpy.context.view_layer.update(); bake.atlas([o for _, o in objs], LOOK, HERE, "War" + name.capitalize(), SIZE, highs=highs, reach=.12, samples=16)
    for _, o in objs: o.matrix_world = S.copy()
    bpy.context.view_layer.update(); bpy.ops.object.select_all(action="DESELECT")
    for _, o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0][1]; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True); print("EXPORTED", name, flush=True)
