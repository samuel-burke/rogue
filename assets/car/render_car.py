"""blender -b out/car.blend --python render.py -- <dir> <samples> [views]"""
import bpy, sys, math
from mathutils import Vector as V
import os, sys; sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__)))); import compat  # Blender 3 to 5
a = sys.argv[sys.argv.index("--")+1:]; D, N = a[0], int(a[1]); want = a[2].split(",") if len(a) > 2 else None
sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = N; sc.cycles.use_denoising = True
try:
    p = bpy.context.preferences.addons["cycles"].preferences; p.compute_device_type = "METAL"; p.get_devices()
    for d in p.devices: d.use = True
    sc.cycles.device = "GPU"
except Exception as e: print("cpu", e)
sc.render.resolution_x, sc.render.resolution_y = 1400, 760
compat.filmic(sc, sc.view_settings.exposure)
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; nt = w.node_tree; bg = nt.nodes["Background"]; bg.inputs[0].default_value = (.10,.105,.115,1)
b2 = nt.nodes.new("ShaderNodeBackground"); b2.inputs[0].default_value = (.012,.013,.015,1); lp = nt.nodes.new("ShaderNodeLightPath"); mx = nt.nodes.new("ShaderNodeMixShader")
nt.links.new(lp.outputs["Is Camera Ray"], mx.inputs[0]); nt.links.new(bg.outputs[0], mx.inputs[1]); nt.links.new(b2.outputs[0], mx.inputs[2]); nt.links.new(mx.outputs[0], nt.nodes["World Output"].inputs[0])
bpy.ops.mesh.primitive_plane_add(size=300, location=(0,0,-1.6)); fl = bpy.context.object
m = bpy.data.materials.new("floor"); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"].inputs
b["Base Color"].default_value = (.03,.031,.034,1); b["Roughness"].default_value = .28; fl.data.materials.append(m)
for mm in bpy.data.materials:   # hide back faces, as the game does
    if not mm.use_nodes or mm.name == "floor": continue
    nt2 = mm.node_tree; o = nt2.nodes["Material Output"]; b_ = nt2.nodes["Principled BSDF"]
    ge = nt2.nodes.new("ShaderNodeNewGeometry"); tr = nt2.nodes.new("ShaderNodeBsdfTransparent"); mi = nt2.nodes.new("ShaderNodeMixShader")
    nt2.links.new(ge.outputs["Backfacing"], mi.inputs[0]); nt2.links.new(b_.outputs[0], mi.inputs[1]); nt2.links.new(tr.outputs[0], mi.inputs[2]); nt2.links.new(mi.outputs[0], o.inputs[0])
if want and "avatar" in want:
    def cube(c, s_):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(c[0], -c[2], c[1])); bpy.context.object.scale = (s_[0], s_[2], s_[1])
        m = bpy.data.materials.get("av") or bpy.data.materials.new("av"); m.diffuse_color = (.9,.6,.1,1); m.use_nodes = True; m.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (.9,.5,.05,1); bpy.context.object.data.materials.append(m)
    for x in (-1.35, 1.35):   # seated blocky avatar, seat top at y = -0.95
        cube((x,.55,1.0),(2,2,1)); cube((x,2.1,1.0),(1.2,1.1,1.2))
        for k in (-.5,.5): cube((x+k,-.45,-.5),(1,1,2))
    bpy.data.objects["Glass"].hide_render = True
def area(loc, tgt, sx, sy, e):
    l = bpy.data.lights.new("a", "AREA"); l.shape = "RECTANGLE"; l.size, l.size_y, l.energy = sx, sy, e
    o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (V(tgt)-V(loc)).to_track_quat("-Z","Y").to_euler()
area((0,0,13),(0,0,0),7,22,1500); area((17,5,7),(0,0,0),16,4,1300); area((-17,3,7),(0,0,0),16,4,900)
area((5,24,8),(0,4,0),14,4,1300); area((-4,-24,8),(0,-4,0),14,4,1000)
c = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(c); sc.camera = c
def shot(n, loc, tgt, lens):
    if want and n not in want: return
    c.data.type = "PERSP"; c.location = loc; c.data.lens = lens; c.data.clip_end = 500
    q = (V(tgt)-V(loc)); c.rotation_euler = q.to_track_quat("-Z","Y").to_euler()
    if n == "top": c.rotation_euler = (0,0,-math.pi/2)
    sc.render.filepath = f"{D}/{n}.png"; bpy.ops.render.render(write_still=True)
shot("side", (-60,.3,1.2), (0,.3,.6), 118)
shot("front34", (15.5,22,4.6), (.2,.4,.1), 52)
shot("rear34", (-14.5,-22,5.2), (-.2,-.4,.2), 52)
shot("front", (0,34,1.8), (0,0,.4), 86)
shot("rear", (0,-34,1.8), (0,0,.4), 86)
shot("top", (0,0.3,60), (0,0.3,0), 118)
shot("nose", (6.5,17,3.6), (.9,6,.2), 50)
shot("wheel", (-14,8,1.5), (-3.8,3.6,-.1), 60)
shot("cabin", (-9,12,9), (0,0,.6), 60)
shot("dlo", (-8.5,-6.5,4.2), (-2.9,-2.9,2.0), 75)
shot("corner", (5.5,11.5,1.6), (2.55,7.5,.2), 75)
shot("tail", (-7,-14,3.2), (-1.6,-6.8,.4), 60)
shot("deck", (3,-11,7), (.8,-4,1.6), 45)
shot("avatar", (-9,12,9), (0,0,.6), 60)
shot("avside", (-60,.3,1.2), (0,.3,.6), 118)
shot("under", (6,12,-1.1), (0,2,-.4), 40)
