# Blender -b rocket.blend --python render.py -- <folder> <name,name|all> [scale]
import bpy, sys, math, os
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))); import compat  # Blender 3 to 5
a = sys.argv[sys.argv.index('--') + 1:]
OUT, want = a[0], a[1].split(','); k = float(a[2]) if len(a) > 2 else 1
os.makedirs(OUT, exist_ok=True)
S = bpy.context.scene
S.render.engine = 'CYCLES'; S.cycles.samples = 48; S.cycles.use_denoising = True
try:
    p = bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type = 'METAL'; p.get_devices()
    for d in p.devices: d.use = True
    S.cycles.device = 'GPU'
except Exception as e: print('cpu', e)
compat.filmic(S, S.view_settings.exposure)
w = bpy.data.worlds.new('W'); S.world = w; w.use_nodes = True; nt = w.node_tree
sky = nt.nodes.new('ShaderNodeTexSky'); sky.sky_type = 'NISHITA'; sky.sun_disc = False; sky.sun_elevation = math.radians(35); sky.sun_rotation = math.radians(200)
nt.links.new(sky.outputs[0], nt.nodes['Background'].inputs[0]); nt.nodes['Background'].inputs[1].default_value = .22
sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun', 'SUN')); sun.data.energy = 3.2; sun.data.angle = .01; S.collection.objects.link(sun)
g = bpy.data.meshes.new('G'); s = 3000; g.from_pydata([(-s, -s, -8.1), (s, -s, -8.1), (s, s, -8.1), (-s, s, -8.1)], [], [(0, 1, 2, 3)])
go = bpy.data.objects.new('G', g); S.collection.objects.link(go); m = bpy.data.materials.new('G'); m.use_nodes = True
m.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.20, .19, .16, 1); g.materials.append(m)
cam = bpy.data.objects.new('C', bpy.data.cameras.new('C')); S.collection.objects.link(cam); S.camera = cam; cam.data.clip_end = 5000
R = lambda x, y, z: Vector((x, -z, y))
# name: eye, target, lens, (w,h), tower shown, sun azimuth offset
V = {
 'windward': ((0, 100, -420), (0, 96.5, 0), 60, (700, 1400), 0),
 'leeward': ((0, 100, 420), (0, 96.5, 0), 60, (700, 1400), 0),
 'side': ((420, 100, 0), (0, 96.5, 0), 60, (700, 1400), 0),
 'threequarter': ((210, 60, -300), (0, 97, 0), 55, (800, 1400), 0),
 'lee34': ((-160, 20, 260), (0, 100, 0), 45, (800, 1400), 0),
 'pad': ((230, 5, 210), (-8, 112, 0), 32, (1000, 1400), 1),
 'nose': ((26, 178, -52), (0, 178, 0), 50, (1100, 1000), 0),
 'noselee': ((-22, 168, 50), (0, 176, 0), 45, (1100, 1000), 0),
 'aftlee': ((-20, 112, 52), (0, 126, 0), 40, (1100, 1000), 0),
 'aftwind': ((-34, 128, -44), (0, 126, 0), 45, (1100, 1000), 0),
 'staging': ((34, 112, -48), (0, 108, 0), 45, (1100, 1000), 0),
 'finstop': ((16, 128, -34), (0, 104, -4), 40, (1100, 1000), 0),
 'engines': ((26, -5.5, -30), (0, 5, 0), 40, (1100, 1000), 0),
 'shipengines': ((9, 98, 14), (0, 116, 0), 32, (1100, 1000), 0),
 'door': ((-44, 166, 10), (0, 165, 0), 45, (1100, 1000), 0),
 'doorclosed': ((-44, 166, 10), (0, 165, 0), 45, (1100, 1000), 0),
 'tower': ((150, 60, 190), (-10, 150, 0), 40, (1000, 1200), 1),
 'boosteraft': ((-30, 14, 60), (0, 24, 0), 35, (900, 1200), 0),
 'arms': ((44, 192, 40), (-8, 166, 0), 35, (1200, 1000), 1),
}
names = list(V) if want == ['all'] else want
for n in names:
    e, t, lens, (rw, rh), tower = V[n]
    for o in S.objects:
        if o.name.startswith('Tower'): o.hide_render = not tower
        if o.name in ('BoosterSteel', 'BoosterEngines', 'StagingRing') or o.name.startswith('GridFin'): o.hide_render = n == 'shipengines'
        if o.name == 'ShipDoor': o.hide_render = n == 'door'
    e, t = R(*e), R(*t); cam.location = e; cam.rotation_euler = (t - e).to_track_quat('-Z', 'Y').to_euler(); cam.data.lens = lens
    v = (e - t).normalized(); az = math.atan2(v.y, v.x) + math.radians(48)
    sun.rotation_euler = Vector((math.cos(az), math.sin(az), .75)).to_track_quat('Z', 'Y').to_euler(); sky.sun_rotation = math.pi / 2 - az
    S.render.resolution_x, S.render.resolution_y = int(rw * k), int(rh * k); S.render.filepath = os.path.join(OUT, n + '.png'); bpy.ops.render.render(write_still=True)
