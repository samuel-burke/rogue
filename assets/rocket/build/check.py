import bpy, sys, os, math, random
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import json
D=sys.argv[sys.argv.index('--')+1]
info=json.load(open(D+'/parts.json'))
random.seed(1)
def tree(obs):
    v=[];f=[]
    for o in obs:
        b=len(v); v+=[o.matrix_world@x.co for x in o.data.vertices]; f+=[[b+i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(v,f),v,f
def shoot(obs,n=60000,label=''):
    t,v,f=tree(obs); lo=Vector([min(p[i] for p in v) for i in range(3)]); hi=Vector([max(p[i] for p in v) for i in range(3)])
    hit=bad=0; where=[]; c=(lo+hi)/2; R=(hi-lo).length
    for _ in range(n):
        tgt=Vector([random.uniform(lo[i],hi[i]) for i in range(3)])
        d=Vector([random.gauss(0,1) for _ in range(3)]).normalized()
        p,nn,i,_d=t.ray_cast(tgt+d*R,-d)
        if p is None: continue
        hit+=1
        if nn.dot(d)<-1e-3: bad+=1; where.append(p)
    print(label,'hits',hit,'backfaces',bad,[tuple(round(x,1) for x in (w[0],w[2],-w[1])) for w in where[:14]])
O=bpy.data.objects
shoot([o for o in O if not o.name.startswith('Tower') and o.name!='G'],200000,'ROCKET')
for o in [o for o in O if o.name[:4] in ('Grid','Flap','Towe','Catc')]:
    m=o.data; n0=sum(1 for p in m.polygons if p.area<1e-6); shoot([o],20000,o.name+' zero-area %d'%n0+' xform '+str([round(x,3) for x in list(o.rotation_euler)+list(o.scale)]))
B=bpy.context
for ext in ('glb','fbx'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    (bpy.ops.import_scene.gltf if ext=='glb' else bpy.ops.import_scene.fbx)(filepath=D+'/rocket.'+ext)
    tot=0; worst=0
    for o in bpy.data.objects:
        if o.type!='MESH': continue
        tot+=sum(len(p.vertices)-2 for p in o.data.polygons)
        w=[o.matrix_world@Vector(c) for c in o.bound_box]; lo=[min(p[i] for p in w) for i in range(3)]; hi=[max(p[i] for p in w) for i in range(3)]
        c=[(a+b)/2 for a,b in zip(lo,hi)]; c=[c[0],c[2],-c[1]]; worst=max(worst,max(abs(a-b) for a,b in zip(c,info[o.name]['centre'])))
    print(ext,'tris',tot,'worst centre error',round(worst,4),'objects',len(bpy.data.objects))
