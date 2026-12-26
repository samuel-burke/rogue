"""What has been hit: the crew's car and the garage door, each in two states, Hurt and Wreck.

    tools/blender.sh -b -P assets/damage/build_damage.py -- [look=out.png] [door=out.png]

The sheet metal is really pushed in: the same dents go through paint, trim and glass, so the
pieces stay together, and the UVs stay, so the car's own baked surface fits. The doors keep
their shape, because they open. On top: holes with bent rims, and glass that is cracked.
The door is the blast shutter (assets/props), beaten in from outside (+Z), then torn open.
Writes damage.glb and parts.json here.
"""
import json, math, os, random, sys
import bpy, bmesh
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
args = dict(a.split("=", 1) for a in sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else {}


def game(v):  # Blender to the game
    return Vector((v.x, v.z, -v.y))


def tool(v):
    return Vector((v.x, -v.z, v.y))


# Where, how wide, and how far it is pushed. In the car's own space, front -Z.
HURT = [
    ((3.2, 0.5, -7.3), 2.3, (-0.75, -0.1, 0.8)),
    ((-1.3, 1.1, -5.6), 1.9, (0.1, -0.42, 0)),
    ((-3.9, 0.9, 4.6), 1.9, (0.6, -0.05, 0)),
    ((0.9, 2.8, 1.6), 1.7, (0, -0.36, 0)),
    ((2.0, 0.9, 7.2), 1.9, (0, 0.1, -0.6)),
]
WRECK = HURT + [
    ((-2.6, 0.3, -7.8), 2.7, (0.5, 0.15, 1.35)),
    ((0.4, 0.6, -8.0), 2.2, (0, 0.35, 0.9)),
    ((1.4, 1.2, -5.0), 1.3, (0, 0.55, 0.1)),
    ((-1.2, 1.3, -3.9), 1.3, (0, 0.4, 0)),
    ((3.9, 1.0, 4.3), 2.1, (-0.75, 0, 0.1)),
    ((-1.3, 2.8, 0.4), 1.9, (0.1, -0.5, 0)),
    ((-2.4, 0.9, 7.2), 2.1, (0.2, 0.2, -0.85)),
    ((3.8, 0.6, -4.8), 1.5, (-0.4, 0.2, 0)),
]
STATES = {"CarHurt": (HURT, 0.035, 9, 2), "CarWreck": (WRECK, 0.085, 22, 5)}


def held(p):  # 0 where a door is
    dx = max(0.0, 2.2 - abs(p.x))
    dz = max(-3.05 - p.z, p.z - 1.6, 0.0)
    dy = max(-0.8 - p.y, p.y - 2.65, 0.0)
    far = math.sqrt(dx * dx + dy * dy + dz * dz)
    return min(1.0, far / 0.9)


def push(p, dents, rough):
    out = Vector()
    much = 0.0
    for at, wide, way in dents:
        far = (p - Vector(at)).length / wide
        if far < 1:
            fall = (1 - far * far) ** 1.4
            out += Vector(way) * fall
            much = max(much, fall)
    # Crumpled where it was hit, and a little everywhere.
    n = noise.noise_vector(p * 1.7) + noise.noise_vector(p * 4.1) * 0.5
    out += n * rough * (0.35 + 2.3 * much)
    return out * held(p)


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "..", "vehicles", "vehicles.glb"))
keep = {}
for o in list(bpy.data.objects):
    base = o.name.split(".")[0]
    if base.startswith("CarShell_") or base.startswith("CarDoor"):
        keep[base] = o
        o.data.transform(o.matrix_world)
        o.matrix_world.identity()
    else:
        bpy.data.objects.remove(o)

SOURCES = {layer: keep["CarShell_" + layer] for layer in ("Body", "Trim", "Glass", "LightsFront", "LightsRear")}
random.seed(7)
made = {}
flat = {}
for name, color in {"Hole": (0.012, 0.011, 0.01), "Crack": (0.75, 0.8, 0.82)}.items():
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*color, 1)
    flat[name] = m


def tree(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


for state, (dents, rough, holes, stars) in STATES.items():
    for layer, source in SOURCES.items():
        o = bpy.data.objects.new(f"{state}_{layer}", source.data.copy())
        bpy.context.collection.objects.link(o)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
        if layer in ("Body", "Trim"):
            most = 1.0
            for _ in range(3):
                long = [e for e in bm.edges if e.calc_length() > most and held(game((e.verts[0].co + e.verts[1].co) / 2)) > 0.3]
                if not long or len(bm.faces) > 11000:
                    break
                bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=False)
                bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        for v in bm.verts:
            p = game(v.co)
            v.co = tool(p + push(p, dents, rough if layer != "Glass" else rough * 0.4))
        if layer == "Glass" and state == "CarWreck":
            # Half of the back window is gone.
            gone = [f for f in bm.faces if game(f.calc_center_median()).z > 2.6 and noise.noise(game(f.calc_center_median()) * 1.1) > -0.05]
            bmesh.ops.delete(bm, geom=gone, context="FACES")
        if layer.startswith("Lights"):
            # One lamp is broken, then only one is left.
            side = -1 if layer == "LightsFront" else 1
            gone = [f for f in bm.faces if game(f.calc_center_median()).x * side < -0.4]
            bmesh.ops.delete(bm, geom=gone, context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        me = o.data
        if me.has_custom_normals:
            bpy.context.view_layer.objects.active = o
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(34)
        made[o.name] = o

    # Bullet holes: a dark cup with petals bent out round it.
    skin = tree(made[state + "_Body"])
    bm = bmesh.new()
    put = 0
    while put < holes:
        side = random.choice(("top", "left", "right", "back", "front"))
        z = random.uniform(-6.6, 6.4)
        y = random.uniform(0.1, 1.5)
        x = random.uniform(-2.8, 2.8)
        start, way = {
            "top": ((x, 6, z), (0, -1, 0)), "left": ((-7, y, z), (1, 0, 0)), "right": ((7, y, z), (-1, 0, 0)),
            "back": ((x, y, 12), (0, 0, -1)), "front": ((x, y, -12), (0, 0, 1)),
        }[side]
        hit, normal, _, _ = skin.ray_cast(tool(Vector(start)), tool(Vector(way)), 14)
        if not hit or held(game(hit)) < 0.4:
            continue
        put += 1
        up = normal.normalized()
        a = up.orthogonal().normalized()
        b = up.cross(a)
        r = random.uniform(0.09, 0.17)
        n = 9
        middle = bm.verts.new(hit + up * 0.012)
        inner, outer = [], []
        for i in range(n):
            t = i / n * math.tau
            d = a * math.cos(t) + b * math.sin(t)
            inner.append(bm.verts.new(hit + d * r * random.uniform(0.7, 1) + up * 0.02))
            outer.append(bm.verts.new(hit + d * r * random.uniform(1.4, 2.4) + up * random.uniform(0.02, 0.1)))
        for i in range(n):
            k = (i + 1) % n
            bm.faces.new((middle, inner[i], inner[k]))
            if i % 2 == 0:
                bm.faces.new((inner[i], outer[i], inner[k]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    for f in bm.faces:
        f.normal_update()
    me = bpy.data.meshes.new(state + "_Holes")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(flat["Hole"])
    o = bpy.data.objects.new(state + "_Holes", me)
    bpy.context.collection.objects.link(o)
    made[o.name] = o

    # Cracks: stars of thin strips that lie on the glass.
    pane = tree(made[state + "_Glass"])
    bm = bmesh.new()

    def onto(p):
        hit, normal, _, _ = pane.ray_cast(tool(p + Vector((0, 4, 0))), tool(Vector((0, -1, 0))), 9)
        return (hit + normal.normalized() * 0.018, normal) if hit and normal.z > 0.1 else (None, None)

    spots = [(-1.1, -2.6), (1.3, -2.1), (0.1, -3.0), (0.4, 3.4), (-1.0, 0.4)][:stars]
    for sx, sz in spots:
        rays = 13
        ring = {}
        for ray in range(rays):
            t = ray / rays * math.tau + random.uniform(-0.15, 0.15)
            last = None
            p = Vector((sx, 2.6, sz))
            for step in range(random.randint(4, 8)):
                t += random.uniform(-0.28, 0.28)
                p = p + Vector((math.cos(t), 0, math.sin(t))) * random.uniform(0.13, 0.26)
                at, normal = onto(p)
                if at is None:
                    break
                ring[ray, step] = at
                if last is not None:
                    side = (at - last).cross(normal)
                    if side.length > 1e-5:
                        w = side.normalized() * (0.014 if step < 3 else 0.008)
                        quad = [bm.verts.new(c) for c in (last - w, at - w, at + w, last + w)]
                        bm.faces.new(quad)
                last = at
        for step in (0, 1, 3):
            for ray in range(rays):
                p, q = ring.get((ray, step)), ring.get(((ray + 1) % rays, step))
                if p and q and random.random() < 0.75:
                    side = (q - p).cross(Vector((0, 0, 1)))
                    if side.length > 1e-5:
                        w = side.normalized() * 0.009
                        bm.faces.new([bm.verts.new(c) for c in (p - w, q - w, q + w, p + w)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(state + "_Cracks")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(flat["Crack"])
    o = bpy.data.objects.new(state + "_Cracks", me)
    bpy.context.collection.objects.link(o)
    made[o.name] = o

cars = json.load(open(os.path.join(HERE, "..", "vehicles", "parts.json")))["props"]
was = cars["CarShell"]["meshes"]
parts = {"convention": "Studs, Roblox axes, front -Z. A mesh goes at the car's or the door's frame * CFrame.new(center).", "props": {}}
for state in STATES:
    meshes = {}
    for name, o in made.items():
        if not name.startswith(state + "_"):
            continue
        layer = name.split("_")[1]
        at = [game(v.co) for v in o.data.vertices]
        low = Vector([min(p[i] for p in at) for i in range(3)])
        high = Vector([max(p[i] for p in at) for i in range(3)])
        info = dict(was["CarShell_" + layer]) if "CarShell_" + layer in was else {
            "material": "Metal" if layer == "Holes" else "SmoothPlastic", "color": [16, 15, 14] if layer == "Holes" else [205, 214, 216], "plain": True}
        for key in ("id", "ids", "mesh"):
            info.pop(key, None)
        o.data.calc_loop_triangles()
        info.update(triangles=len(o.data.loop_triangles), size=[round(v, 4) for v in high - low], center=[round(v, 4) for v in (high + low) / 2])
        meshes[name] = info
        print(name, info["triangles"], info["size"])
    parts["props"][state] = {"triangles": sum(m["triangles"] for m in meshes.values()), "note": "The shell of the car, damaged (hurt_car.py). At the car's own frame.", "meshes": meshes}
# THE GARAGE DOOR ------------------------------------------------------------------------
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, "..", "props", "props.glb"))
door = {}
for o in list(bpy.context.selected_objects):
    base = o.name.split(".")[0]
    if base.startswith("BlastShutter_"):
        o.data.transform(o.matrix_world)
        o.matrix_world.identity()
        door[base.split("_")[1]] = o
    else:
        bpy.data.objects.remove(o)
BEATEN = [((-2.6, 3.4, 0), 2.7, 0.75), ((2.2, 4.6, 0), 2.4, 0.6), ((3.6, 1.8, 0), 1.9, 0.5), ((-0.4, 5.8, 0), 1.8, 0.4)]
TORN = BEATEN + [((0.3, 3.0, 0), 3.4, 1.15), ((-3.6, 5.6, 0), 1.9, 0.6), ((3.2, 6.6, 0), 2.0, 0.55)]
door_was = json.load(open(os.path.join(HERE, "..", "props", "parts.json")))["props"]["BlastShutter"]["meshes"]
for state, dents in {"DoorHurt": BEATEN, "DoorWreck": TORN}.items():
    meshes = {}
    for layer, source in door.items():
        o = bpy.data.objects.new(f"{state}_{layer}", source.data.copy())
        bpy.context.collection.objects.link(o)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
        # The same cuts through every layer, or one comes through the other where it bends.
        if layer in ("Dark", "Body", "Metal", "Accent"):
            for normal, start, stop, step in (((1, 0, 0), -5.4, 5.5, 1.2), ((0, 0, 1), 0.8, 9.8, 1.2)):
                at = start
                while at < stop:
                    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=Vector(normal) * at, plane_no=normal)
                    at += step
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])

        def torn(p):  # how far inside the hole, in studs
            r = 1.75 + 0.75 * noise.noise(Vector((p.x * 0.9, p.y * 0.9, 3))) + 0.35 * noise.noise(Vector((p.x * 3, p.y * 3, 1)))
            return r - math.hypot(p.x - 0.3, (p.y - 3.1) * 0.8)

        if state == "DoorWreck":
            gone = [f for f in bm.faces if torn(game(f.calc_center_median())) > 0]
            bmesh.ops.delete(bm, geom=gone, context="FACES")
        for v in bm.verts:
            p = game(v.co)
            edge = min(1.0, max(0.0, min(5.9 - abs(p.x), 9.9 - p.y)) / 1.2)  # held by the rails
            deep = 0.0
            for at, wide, much in dents:
                far = math.hypot(p.x - at[0], p.y - at[1]) / wide
                if far < 1:
                    deep = max(deep, much * (1 - far * far) ** 1.3)
            q = Vector(p)
            q.z -= deep * edge
            if state == "DoorWreck":
                rim = max(0.0, 1 - max(0.0, -torn(p)) / 0.9)
                q.z -= rim * (0.55 + 0.7 * noise.noise(Vector((p.x, p.y, 0)) * 1.3)) * edge
            q += noise.noise_vector(Vector((p.x, p.y, 0)) * 2.1) * 0.05 * edge * (1 + deep)
            v.co = tool(q)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        if not bm.faces:
            bm.free()
            continue
        bm.to_mesh(o.data)
        bm.free()
        me = o.data
        if me.has_custom_normals:
            bpy.context.view_layer.objects.active = o
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(30)
        made[o.name] = o
        at = [game(v.co) for v in me.vertices]
        low = Vector([min(p[i] for p in at) for i in range(3)])
        high = Vector([max(p[i] for p in at) for i in range(3)])
        info = {k: v for k, v in door_was["BlastShutter_" + layer].items() if k in ("material", "color", "transparency", "reflectance")}
        info["material"] = info["material"].split(" ")[0]
        info.update(plain=True, triangles=len(me.polygons), size=[round(v, 4) for v in high - low], center=[round(v, 4) for v in (high + low) / 2])
        meshes[o.name] = info
        print(o.name, info["triangles"], info["size"])
    parts["props"][state] = {"triangles": sum(m["triangles"] for m in meshes.values()), "note": "The garage door from the blast shutter, beaten in from +Z. Its foot is at y 0.", "meshes": meshes}

json.dump(parts, open(os.path.join(HERE, "parts.json"), "w"), indent=1)

bpy.ops.object.select_all(action="DESELECT")
for o in made.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "damage.glb"), use_selection=True, export_format="GLB", export_image_format="NONE", export_yup=True)

s = bpy.context.scene
if args:
    s.render.engine = "CYCLES"
    s.cycles.samples = 24
    s.cycles.use_denoising = False
    s.render.resolution_x, s.render.resolution_y = 1300, 640
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.62, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 3; sun.rotation_euler = (0.7, 0.3, 0.4)
    bpy.context.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); bpy.context.collection.objects.link(cam)
    cam.data.lens = 38
    s.camera = cam
    for o in door.values():
        o.hide_render = True


def shoot(path, at, target):
    cam.location = at
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    s.render.filepath = path
    bpy.ops.render.render(write_still=True)


if "door" in args:
    for name, o in made.items():
        o.hide_render = not name.startswith("Door")
        o.location.x = 14 if name.startswith("DoorWreck") else 0
    for o in keep.values():
        o.hide_render = True
    shoot(args["door"], (4, -27, 9), (7, 0, 5))  # from outside
    for o in made.values():
        o.location.x = 0
        o.hide_render = o.name.startswith("Door")
    for o in keep.values():
        o.hide_render = False
if "look" in args:
    for o in keep.values():
        if o.name.startswith("CarShell"):
            o.hide_render = True
    soot = {"CarHurt": 0.8, "CarWreck": 0.45}
    for k, state in enumerate(STATES):
        for name, o in made.items():
            if name.startswith(state):
                o.location.x += k * 10.5
        for name in ("CarDoorL_Body", "CarDoorL_Glass", "CarDoorR_Body", "CarDoorR_Glass", "CarShell_Interior"):
            c = keep[name].copy()
            c.hide_render = False
            c.location.x += k * 10.5
            bpy.context.collection.objects.link(c)
    for n in ("CarDoorL_Body", "CarDoorL_Glass", "CarDoorR_Body", "CarDoorR_Glass"):
        keep[n].hide_render = True
    shoot(args["look"], (12, 21, 11), (5.2, 0.5, 0.4))
