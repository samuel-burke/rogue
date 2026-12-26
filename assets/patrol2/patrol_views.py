"""Pictures of the vehicles, as the game would show them: no back faces, wheels on, doors as asked.
After a bake the finished file can be looked at again:  tools/blender.sh -b assets/vehicles/vehicles.blend -P assets/vehicles/views.py -- views=car_front"""
import bpy, json, math, os, sys
from mathutils import Matrix as M, Vector as V
SHOTS = dict(interceptor=dict(pillar=((-7.5,6.5,-11),(-.8,3.6,-1.2),30,0), nose=((-3.5,3.2,-15),(0,2,0),58,0), ahead=((0,2.6,-22),(0,2.4,0),70,0), front=((-13,5.6,-16.25),(0,2.352,0),46,0), rear=((-12.35,6.16,16.25),(0,2.352,0),46,0), open=((-13,5.319999999999999,-11.700000000000001),(0,2.8,0),46,1), back=((-9.1,5.88,16.900000000000002),(0,2.8,0),46,1), side=((-26,3.2,0),(0,2.8,0),58,0)), scout=dict(front=((-14,7.2,-17.5),(0,3.024,0),46,0), rear=((-13.299999999999999,7.920000000000001,17.5),(0,3.024,0),46,0), open=((-14,6.84,-12.6),(0,3.6,0),46,1), back=((-9.799999999999999,7.5600000000000005,18.2),(0,3.6,0),46,1), side=((-26,3.2,0),(0,2.8,0),58,0)), carrier=dict(front=((-14.5,7.6,-18.125),(0,3.1919999999999997,0),46,0), rear=((-13.774999999999999,8.36,18.125),(0,3.1919999999999997,0),46,0), open=((-14.5,7.22,-13.05),(0,3.8,0),46,1), back=((-10.149999999999999,7.9799999999999995,18.85),(0,3.8,0),46,1), side=((-26,3.2,0),(0,2.8,0),58,0)), rover=dict(front=((-12,6,-15.0),(0,2.52,0),46,0), rear=((-11.399999999999999,6.6000000000000005,15.0),(0,2.52,0),46,0), open=((-12,5.699999999999999,-10.8),(0,3.0,0),46,1), back=((-8.399999999999999,6.300000000000001,15.600000000000001),(0,3.0,0),46,1), side=((-26,3.2,0),(0,2.8,0),58,0)), warden=dict(pillar=((-8.5,7.5,-11.5),(-.8,4.4,-1.4),30,0), front=((-13.5,6.4,-17),(0,3,0),46,0), rear=((-13,7.2,17),(0,3,0),46,0), open=((-14,6.8,-10.5),(0,3.2,0),46,1), ahead=((0,3,-22),(0,2.9,0),66,0)), all=dict(front=((-21,13,-30),(0,2,0),40,0)))
R2B = M(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))      # Roblox to Blender
def shoot(scene, info, OBJ, HI, mine, want, spp, wide, out, isBaked):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    scene.render.engine = "CYCLES"; scene.cycles.samples = spp; scene.cycles.use_denoising = True
    try:
        pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
        for d in pr.devices: d.use = True
        scene.cycles.device = "GPU"
    except Exception as e: print("cpu", e)
    scene.view_settings.view_transform = "Filmic"; scene.view_settings.look = "Medium High Contrast"; scene.view_settings.exposure = .35
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = wide, int(wide * .62), 100
    for m in bpy.data.materials:                              # the game draws no back faces
        if not m.use_nodes or m.name.startswith("bake_") or m.get("cut"): continue
        nt = m.node_tree; o = nt.nodes.get("Material Output"); b = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if not o or not b: continue
        ge, tr, mi = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader"); m["cut"] = 1
        nt.links.new(ge.outputs["Backfacing"], mi.inputs[0]); nt.links.new(b.outputs[0], mi.inputs[1]); nt.links.new(tr.outputs[0], mi.inputs[2]); nt.links.new(mi.outputs[0], o.inputs[0])
    back = lambda p: V((p[0], -p[2], p[1]))
    g = bpy.data.materials.new("Ground"); g.use_nodes = True; nt = g.node_tree; b = nt.nodes["Principled BSDF"].inputs
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 60; n.inputs["Detail"].default_value = 9; c = nt.nodes.new("ShaderNodeValToRGB"); c.color_ramp.elements[0].color = (.045, .045, .046, 1); c.color_ramp.elements[1].color = (.105, .10, .095, 1); c.color_ramp.elements[0].position, c.color_ramp.elements[1].position = .35, .7
    co = nt.nodes.new("ShaderNodeNewGeometry"); n.inputs["Scale"].default_value = 1.4; nt.links.new(co.outputs["Position"], n.inputs["Vector"]); nt.links.new(n.outputs[0], c.inputs[0]); nt.links.new(c.outputs[0], b["Base Color"]); b["Roughness"].default_value = .85
    bpy.ops.mesh.primitive_plane_add(size=1000); ground = bpy.context.object; ground.data.materials.append(g)
    w = bpy.data.worlds.new("Sky"); scene.world = w; w.use_nodes = True; nt = w.node_tree; sky = nt.nodes.new("ShaderNodeTexSky"); sky.sky_type = "NISHITA"; sky.sun_elevation = math.radians(28); sky.sun_rotation = math.radians(-125); sky.sun_size = math.radians(3); sky.sun_intensity = .55
    nt.links.new(sky.outputs[0], nt.nodes["Background"].inputs[0]); nt.nodes["Background"].inputs[1].default_value = .16
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam")); scene.collection.objects.link(cam); scene.camera = cam; cam.data.clip_end = 2000
    twins = []
    def twin(mesh, d, at):
        s = d["size"]; own = next(p["meshes"][d["of"]] for p in info.values() if d["of"] in p["meshes"] and "of" not in p["meshes"][d["of"]]); t = OBJ[d["of"]].copy(); scene.collection.objects.link(t)
        k = [a / b for a, b in zip(s, own["size"])]
        t.matrix_world = R2B @ at @ M.Translation(V(d["center"])) @ (M.Rotation(math.pi, 4, "Y") if d.get("turn") else M.Identity(4)) @ M.Diagonal(V((*k, 1))) @ M.Translation(-V(own["center"])) @ R2B.inverted(); twins.append(t); t.hide_render = False
    show = {}
    def put(prop, at=M.Identity(4), t=0):
        d = info[prop]
        if "hinge" in d:
            h = d["hinge"]; p = V(h["pivot"]); at = at @ M.Translation(p) @ M.Rotation(math.radians(h["degrees"] * t), 4, V(h["axis"]).normalized()) @ M.Translation(-p)
        for n, m in d["meshes"].items():
            if "of" in m: twin(n, m, at); continue
            for o in [OBJ[n]] + ([HI[n]] if n in HI and not isBaked else []):
                if o.name in show: o = o.copy(); scene.collection.objects.link(o); twins.append(o)
                o.matrix_world = R2B @ at @ R2B.inverted(); o.hide_render = False; show[o.name] = 1
    for kind, views in SHOTS.items():
        if kind != "all" and kind.capitalize() + "Body" not in info: continue
        for vn, (eye, aim, lens, t) in views.items():
            key = f"{kind}_{vn}"
            if want and key not in want: continue
            for o in twins: bpy.data.objects.remove(o)
            twins.clear(); show.clear()
            for o in list(OBJ.values()) + list(HI.values()): o.hide_render = True
            T = M.Translation
            def whole(n, base):
                for p in info:
                    if p.startswith(n) and not p.endswith("Wheel"): put(p, base, t)
                w = info[n + "Body"]["wheels"]; m = info[w["of"]]["meshes"][w["of"] + "_Rubber"]
                for x in (-1, 1):
                    for z in w["z"]: twin("w", dict(of=w["of"] + "_Rubber", size=m["size"], center=[x * w["x"], w["y"], z], turn=x > 0), base)
            if kind == "all":
                for i, n in enumerate(q for q in ("Interceptor", "Scout", "Carrier", "Warden") if q + "Body" in info): whole(n, T(V(((i - 1.5) * 8.6, 0, 0))))
            else: whole(kind.capitalize(), M.Identity(4))
            ground.location.z = 0
            cam.location = back(eye); cam.data.lens = lens; cam.rotation_euler = (back(aim) - back(eye)).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(out, key + ".png"); bpy.ops.render.render(write_still=True); print("PICTURE", scene.render.filepath, flush=True)
if __name__ == "__main__":
    A = sys.argv[sys.argv.index("--") + 1:]; opt = lambda k, d=None: next((a[len(k) + 1:].split(",") for a in A if a.startswith(k + "=")), d)
    here = os.path.dirname(os.path.abspath(__file__)); info = json.load(open(os.path.join(here, "parts.json")))["props"]
    OBJ = {n: bpy.data.objects[n] for p in info.values() for n, m in p["meshes"].items() if "of" not in m}
    mine = {p: "car" if p.startswith(("Car", "Wheel")) else "truck" if p.startswith(("Truck", "Army")) else "parked" if p.startswith("Parked") else "convoy" for p in info}
    shoot(bpy.context.scene, info, OBJ, {}, mine, opt("views"), int(opt("spp", ["32"])[0]), int(opt("wide", ["1200"])[0]), os.path.join(here, "renders"), True)
