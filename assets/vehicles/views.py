"""Pictures of the vehicles, as the game would show them: no back faces, wheels on, doors as asked.
After a bake the finished file can be looked at again:  tools/blender.sh -b assets/vehicles/vehicles.blend -P assets/vehicles/views.py -- views=car_front"""
import bpy, json, math, os, sys
from mathutils import Matrix as M, Vector as V
SHOTS = dict(
    car=dict(front=((-15.5, 5.0, -17), (-.2, .2, -.6), 50, 0), rear=((-16, 5.2, 15.5), (-.2, .3, .2), 50, 0), open=((-13.5, 4.6, -13.5), (-.6, 1.4, -.8), 44, 1), side=((-24, 1.2, -1.5), (0, .5, -.3), 58, 0),
             cabin=((-7.6, 3.4, 2.2), (-.9, -.1, -1.4), 34, 1), seat=((-6.2, 2.6, -3.6), (-.9, .0, .9), 36, 1), wheel=((-9.5, .4, -8), (-3.4, -.3, -5), 60, 0), under=((-9, -.9, -11), (0, -1.0, -2), 34, 0), nose=((5, 2.6, -14.5), (.9, .1, -6.5), 50, 0), deck=((4, 7, 13), (0, 1, 4.5), 45, 0)),
    truck=dict(front=((-19, 8, -20), (0, 3.5, -.6), 44, 0), rear=((-17, 8.5, 23), (0, 3.4, 1), 46, .6), open=((-10, 7, -13), (-1.6, 4.6, -5.6), 38, 1), bed=((-2.4, 7.6, 20), (0, 4.6, 4), 55, 1), side=((-34, 4.5, 0), (0, 3.6, 0), 55, 0), wheel=((-9.5, 2.4, -10), (-3.2, 1.6, -5.7), 50, 0), nose=((3, 4.6, -19), (.6, 4.2, -8.5), 55, 0), cab=((-5.6, 6.6, -2.7), (.2, 4.7, -7.2), 24, 1)),
    convoy=dict(front=((-24, 11, -34), (0, 6, -4), 34, 0), side=((-42, 8, 4), (0, 6, -1), 40, 0), open=((-30, 14, -8), (0, 6, 2), 34, 1), rear=((20, 9, 32), (0, 6, 4), 36, 0), mast=((-12, 13, -18), (0, 6, -3), 45, 0)),
    parked=dict(front=((-15, 7.5, -21), (0, 2.2, 0), 32, 0), rear=((15, 7, 21), (0, 2.2, 0), 32, 0), sedan=((-11, 4.2, -13), (0, 2.2, -.4), 44, 0), pickup=((-13, 6.5, 13), (0, 2.4, 0), 44, 0), van=((-11, 4.6, -14), (0, 3, -.4), 42, 0)))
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
        if kind not in set(mine.values()): continue
        for vn, (eye, aim, lens, t) in views.items():
            key = f"{kind}_{vn}"
            if want and key not in want: continue
            for o in twins: bpy.data.objects.remove(o)
            twins.clear(); show.clear()
            for o in list(OBJ.values()) + list(HI.values()): o.hide_render = True
            T = M.Translation
            if kind == "car":
                for p in ("CarShell", "CarWheels", "CarDoorL", "CarDoorR"): put(p, t=t)
            elif kind == "truck":
                for p in ("TruckBody", "TruckCab", "TruckBenches", "TruckDoorL", "TruckDoorR", "TruckTailgate"): put(p, t=t)
                for x in (-3.2, 3.2):
                    for z in (-5.7, 3.5, 6.9): twin("w", dict(of="TruckWheel_Rubber", size=info["TruckWheel"]["meshes"]["TruckWheel_Rubber"]["size"], center=[x, 1.5, z], turn=x > 0), M.Identity(4))
            elif kind == "convoy":
                if vn == "mast": put("ArmyTruck"); put("SensorMast")
                else:
                    put("TrailerBody"); put("TrailerRoof") if t == 0 else None; put("TrailerSide", t=t)
                    for z in (9.6, -4.6):
                        for x in (-1, 1):
                            for q in (-1.9, 1.9): twin("w", dict(of="TruckWheel_Rubber", size=[1.5, 3.4, 3.4], center=[x * 3.9 + .5, 1.7, z + q], turn=x > 0), M.Identity(4))
                    if "truck" in mine.values() and t == 0: put("ArmyTruck", T(V((.5, 0, -15.5))))
            else:
                L = ("ParkedSedan", "ParkedPickup", "ParkedVan")
                if vn in ("front", "rear"): [put(p, T(V(((i - 1) * 8.5, 0, 0)))) for i, p in enumerate(L)]
                else: put(dict(sedan=L[0], pickup=L[1], van=L[2])[vn])
            ground.location.z = -1.6 if kind == "car" else 0
            cam.location = back(eye); cam.data.lens = lens; cam.rotation_euler = (back(aim) - back(eye)).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = os.path.join(out, key + ".png"); bpy.ops.render.render(write_still=True); print("PICTURE", scene.render.filepath, flush=True)
if __name__ == "__main__":
    A = sys.argv[sys.argv.index("--") + 1:]; opt = lambda k, d=None: next((a[len(k) + 1:].split(",") for a in A if a.startswith(k + "=")), d)
    here = os.path.dirname(os.path.abspath(__file__)); info = json.load(open(os.path.join(here, "parts.json")))["props"]
    OBJ = {n: bpy.data.objects[n] for p in info.values() for n, m in p["meshes"].items() if "of" not in m}
    mine = {p: "car" if p.startswith(("Car", "Wheel")) else "truck" if p.startswith(("Truck", "Army")) else "parked" if p.startswith("Parked") else "convoy" for p in info}
    shoot(bpy.context.scene, info, OBJ, {}, mine, opt("views"), int(opt("spp", ["32"])[0]), int(opt("wide", ["1200"])[0]), os.path.join(here, "renders"), True)
