"""Blender 5.3: blender -b --python build.py -- /path/to/AsylumCart.glb /output/directory"""
import json
import math
import struct
import sys
import zlib
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Vector


donor, out = map(Path, sys.argv[sys.argv.index("--") + 1:])
out.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
roles = ["Porcelain", "Vinyl", "Linen", "Steel", "Rubber", "Accent"]
panels = {
    "Porcelain": (.012,.52,.402,.988), "Vinyl": (.418,.52,.708,.988),
    "Linen": (.012,.012,.402,.504), "Steel": (.418,.012,.708,.504),
    "Rubber": (.724,.012,.988,.231), "Accent": (.724,.246,.988,.490)
}
screen_region = (.732,.540,.981,.938)
models = {}
surfaces = {}
uv_fixed = {}


def select(items):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in items:
        obj.select_set(True)
    bpy.context.view_layer.objects.active=items[0]


def material_part(obj, name, role):
    obj.name=name
    surfaces[obj]=role
    models[current].append(obj)
    return obj


def modify(obj, mod):
    select([obj])
    bpy.ops.object.modifier_apply(modifier=mod.name)


def soften(obj, width, segments=2):
    if width:
        mod=obj.modifiers.new("Manufactured radius","BEVEL")
        mod.width=width
        mod.segments=segments
        mod.angle_limit=math.radians(62)
        mod.harden_normals=True
        modify(obj,mod)
    for face in obj.data.polygons: face.use_smooth=True
    mod=obj.modifiers.new("Weighted surface normals","WEIGHTED_NORMAL")
    mod.keep_sharp=True
    modify(obj,mod)


def box(name, pos, size, role, radius=.035, pitch=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    obj=bpy.context.object
    obj.dimensions=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    soften(obj,min(radius,min(size)*.4),3 if radius>.07 else (2 if radius>.032 else 1))
    obj.rotation_euler.x=pitch
    return material_part(obj,name,role)


def rod(name, a, b, radius, role, sides=12):
    a,b=Vector(a),Vector(b)
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides,radius=radius,depth=(a-b).length,location=(a+b)*.5)
    obj=bpy.context.object
    obj.rotation_euler=(b-a).to_track_quat("Z","Y").to_euler()
    soften(obj,min(.012,radius*.11),1)
    return material_part(obj,name,role)


def tube(name, path, radius, role, loop=False):
    cu=bpy.data.curves.new(name,"CURVE")
    cu.dimensions="3D"
    cu.bevel_depth=radius
    cu.bevel_resolution=0 if radius<.03 else 1
    cu.use_fill_caps=True
    sp=cu.splines.new("POLY")
    sp.use_cyclic_u=loop
    sp.points.add(len(path)-1)
    for v,p in zip(sp.points,path): v.co=(*p,1)
    obj=bpy.data.objects.new(name,cu)
    scene.collection.objects.link(obj)
    select([obj])
    bpy.ops.object.convert(target="MESH")
    return material_part(obj,name,role)


def mesh(name,points,quads,role):
    data=bpy.data.meshes.new(name)
    data.from_pydata(points,[],quads)
    data.update()
    obj=bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    return material_part(obj,name,role)


def couch():
    # Sacrificial bumper feet, pressed enamel plinth and drawer fronts at the
    # access side. The extended tread remains inside the furniture footprint.
    for x in (-1.13,1.13):
        for y in (-1.68,1.68):
            box("Floor shoe",(x,y,.105),(.32,.45,.21),"Rubber",.055)
    box("Recessed toe kick",(0,.06,.32),(2.47,3.85,.36),"Rubber",.11)
    box("Formed cabinet",(0,.04,1.04),(2.76,4.35,1.40),"Porcelain",.13)
    box("Cabinet shoulder",(0,.04,1.77),(2.92,4.63,.18),"Steel",.065)
    for y,w in [(-1.0,1.75),(.99,1.89)]:
        box("Drawer gasket",(1.382,y,1.12),(.035,w,1.0),"Rubber",.032)
        box("Enamel drawer",(1.405,y,1.12),(.055,w-.05,.94),"Porcelain",.045)
        pts=[(1.44,y-.29,1.33),(1.51,y-.29,1.33),(1.56,y-.24,1.33),
             (1.56,y+.24,1.33),(1.51,y+.29,1.33),(1.44,y+.29,1.33)]
        tube("Chrome drawer pull",pts,.028,"Steel")
    for x in (-.79,.79):
        box("Tread runner",(x,-2.38,.45),(.13,1.2,.13),"Steel",.03)
    box("Slide-out step",(0,-2.81,.57),(2.30,.86,.16),"Porcelain",.07)
    box("Tread insert",(0,-2.81,.655),(2.13,.71,.045),"Rubber",.025)
    for y in np.linspace(-3.06,-2.56,6):
        box("Raised tread",(0,y,.684),(1.98,.027,.025),"Rubber",.009)
    box("Seat carrier",(0,-.88,1.945),(2.86,3.73,.2),"Porcelain",.07)
    box("Squared seat bolster",(0,-1.02,2.19),(3.10,3.83,.35),"Vinyl",.14)
    box("Foot bolstering",(0,-3.01,2.17),(3.03,.45,.31),"Vinyl",.11)
    pitch=math.radians(29)
    joint_y=.93; joint_z=2.17; length=2.77
    def onback(along,offset):
        return (joint_y+along*math.cos(pitch)-offset*math.sin(pitch),
                joint_z+along*math.sin(pitch)+offset*math.cos(pitch))
    y,z=onback(length/2,0)
    box("Raised back frame",(0,y,z),(2.89,length,.14),"Porcelain",.08,pitch)
    y,z=onback(length/2,.16)
    box("Upholstered back",(0,y,z),(3.07,length,.32),"Vinyl",.135,pitch)
    y,z=onback(length*.49,.327)
    box("Exam roll on back",(0,y,z),(2.15,length*.955,.028),"Linen",.013,pitch)
    box("Fresh paper on seat",(0,-.98,2.37),(2.15,3.74,.022),"Linen",.01)
    for x in (-1.25,1.25):
        y,z=onback(1.83,-.13)
        rod("Back support strut",(x,1.65,1.80),(x,y,z),.050,"Steel")
        rod("Hinge cover",(x-.055,.96,2.18),(x+.055,.96,2.18),.15,"Steel",16)
    y,z=onback(length-.20,-.22)
    rod("Paper feed roller",(-1.13,y,z),(1.13,y,z),.16,"Linen",24)
    rod("Feed roller shaft",(-1.43,y,z),(1.43,y,z),.048,"Steel")


def cart():
    bpy.ops.import_scene.gltf(filepath=str(donor))
    src=bpy.context.selected_objects[0]
    select([src]);bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=.0001)
    bpy.ops.mesh.dissolve_limited(angle_limit=math.radians(.1))
    bpy.ops.mesh.separate(type="LOOSE");bpy.ops.object.mode_set(mode="OBJECT")
    for obj in list(bpy.context.selected_objects):
        coords=np.array([v.co[:] for v in obj.data.vertices])
        lo,hi=coords.min(0),coords.max(0)
        if lo[2]>=3.075:  # The upper tray needs to receive the monitor.
            bpy.data.objects.remove(obj,do_unlink=True)
            continue
        for v in obj.data.vertices: v.co=Vector((v.co.x-3.2,v.co.y+.6,(v.co.z-.02)*.88))
        role="Rubber" if hi[2]<.3 else "Porcelain" if hi[0]-lo[0]>.6 else "Steel"
        obj.data.materials.clear()
        material_part(obj,"Ward trolley "+role,role)
    box("Monitor pedestal",(0,.04,2.88),(.98,.71,.34),"Rubber",.09)
    box("Monitor cabinet",(0,.03,3.62),(1.71,.65,1.39),"Porcelain",.12)
    box("Monitor surround",(-.09,-.307,3.70),(1.39,.050,.95),"Rubber",.047)
    points=[(-.73,-.335,3.29),(.55,-.335,3.29),(.55,-.335,4.12),(-.73,-.335,4.12)]
    display=mesh("Standby phosphor glass",points,[(0,1,2,3)],"Display")
    uv_fixed[display]=screen_region
    for x in (-.53,-.27,-.01):
        box("Rubber key",(x,-.31,3.08),(.155,.052,.063),"Rubber",.018)
    rod("Encoder",(.65,-.35,3.13),(.65,-.4,3.13),.091,"Steel",16)
    for x in (.63,.72):
        rod("Signal jack",(x,-.307,3.91),(x,-.328,3.91),.031,"Accent")
    tube("Carry handle",[(-.50,.05,4.29),(-.50,.05,4.43),(-.44,.05,4.49),
                         (.44,.05,4.49),(.50,.05,4.43),(.50,.05,4.29)],.044,"Steel")
    for z in (3.40,3.48,3.56,3.64,3.72):
        box("Air intake",(.855,.035,z),(.014,.36,.026),"Rubber",.008)
    path=[]
    controls=[(.80,-.10,3.13),(1.035,-.13,2.96),(1.057,-.12,2.81),(1.03,-.01,1.36),
              (1.02,.23,1.14),(.99,.38,1.35),(.97,.38,2.35)]
    for p,q in zip(controls,controls[1:]):
        for t in np.linspace(0,1,5,endpoint=False): path.append(tuple((1-t)*np.array(p)+t*np.array(q)))
    path.append(controls[-1]);tube("Sensor lead",path,.022,"Rubber")
    box("Rolled pressure cuff",(0,0,1.370),(1.10,.68,.31),"Vinyl",.12)
    box("Cuff binding",(0,0,1.375),(.22,.69,.32),"Linen",.051)


def screen():
    # A shallow articulated zig-zag reads as a portable screen from both sides.
    joints=[(-2.93,-.39),(-1.03,.33),(1.03,.33),(2.93,-.39)]
    for i,(x,y) in enumerate(joints):
        rod("Pole ferrule",(x,y,.27),(x,y,.52),.082,"Rubber")
        rod("Chromed upright",(x,y,.27),(x,y,5.71),.056,"Steel")
        if i in (0,3):
            rod("Foot stabilizer",(x,y-.40,.25),(x,y+.40,.25),.063,"Steel")
            for yy in (y-.40,y+.40):
                rod("Caster stem",(x,yy,.13),(x,yy,.28),.039,"Steel")
                rod("Rubber caster",(x-.054,yy,.105),(x+.054,yy,.105),.105,"Rubber",14)
        else:
            rod("Hinge collar",(x,y,5.31),(x,y,5.53),.080,"Porcelain")
    for i,((ax,ay),(bx,by)) in enumerate(zip(joints,joints[1:])):
        rod("Top hanging rail",(ax,ay,5.66),(bx,by,5.66),.052,"Steel")
        rod("Lower stretcher",(ax,ay,.66),(bx,by,.66),.035,"Steel")
        dx,dy=bx-ax,by-ay
        length=math.hypot(dx,dy);nx,ny=-dy/length,dx/length
        def pt(t,h):
            t=.055+.89*t
            amp=.072+.039*(1-h)
            ripple=amp*math.sin(t*math.tau*5.5+.14*(1-h))
            z=.91+4.48*h+.039*(1-h)*math.cos(t*math.tau*5.5)
            return (ax+dx*t+nx*ripple,ay+dy*t+ny*ripple,z)
        for h0,h1,role in [(0,.035,"Accent"),(.035,.095,"Linen"),(.095,.115,"Accent"),
                            (.115,.84,"Linen"),(.84,.86,"Accent"),(.86,.976,"Linen"),(.976,1,"Accent")]:
            verts=[pt(k/36,h) for h in (h0,h1) for k in range(37)]
            quads=[(k,k+1,k+38,k+37) for k in range(36)]
            cloth=mesh("Woven panel" if role=="Linen" else "Woven border",verts,quads,role)
            for face in cloth.data.polygons: face.use_smooth=True
        for k in range(6):
            px,py,pz=pt((k+.5)/6,1)
            near=.055+.89*(k+.5)/6
            mx,my=ax+dx*near,ay+dy*near
            ring=[(mx+nx*.068*math.cos(t),my+ny*.068*math.cos(t),5.536+.161*math.sin(t))
                  for t in np.linspace(0,math.tau,10,endpoint=False)]
            tube("Curtain ring",ring,.014,"Steel",True)


for current,fn in [("MedicalExamCouch",couch),("MedicalVitalsCart",cart),("MedicalPrivacyScreen",screen)]:
    models[current]=[]
    fn()


def join(items,name):
    select(items)
    if len(items)>1: bpy.ops.object.join()
    obj=bpy.context.active_object
    obj.name=name
    return obj


# Allocate a single physically based atlas shared by the three props. Each asset
# uses nonoverlapping islands inside its material panels. The monitor gets one
# rectangular display island for its custom standby markings.
finished={}
origins={}
for model,parts in models.items():
    meshes=[]
    by_role={role:[q for q in parts if surfaces[q]==role] for role in roles+["Display"]}
    for role in roles+["Display"]:
        chosen=by_role[role]
        if not chosen:continue
        obj=join(chosen,model+" "+role)
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        bm=bmesh.new();bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.000002)
        bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=.000002)
        bm.to_mesh(obj.data);bm.free()
        obj.data.materials.clear()
        while obj.data.uv_layers:obj.data.uv_layers.remove(obj.data.uv_layers[0])
        uv=obj.data.uv_layers.new(name="MedicalAtlas")
        if role=="Display":
            x0,y0,x1,y1=screen_region
            for it,p in zip(uv.data,[(x0,y0),(x1,y0),(x1,y1),(x0,y1)]):it.uv=p
        else:
            select([obj]);bpy.ops.object.mode_set(mode="EDIT");bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(67),island_margin=.008,scale_to_bounds=True)
            bpy.ops.object.mode_set(mode="OBJECT")
            x0,y0,x1,y1=panels[role]
            for it in obj.data.uv_layers.active.data:it.uv=(x0+it.uv.x*(x1-x0),y0+it.uv.y*(y1-y0))
        vg=obj.vertex_groups.new(name=role)
        vg.add(list(range(len(obj.data.vertices))),1.0,"REPLACE")
        meshes.append(obj)
    obj=join(meshes,model)
    m=obj.modifiers.new("Stable export triangulation","TRIANGULATE");m.keep_custom_normals=True;modify(obj,m)
    verts=np.array([v.co[:] for v in obj.data.vertices])
    lo,hi=verts.min(0),verts.max(0)
    offset=Vector(((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]))
    origins[model]=offset
    for v in obj.data.vertices:v.co-=offset
    obj.data.name=model
    finished[model]=obj


N=1024
yy,xx=np.mgrid[:N,:N];rng=np.random.default_rng(313)
noise=rng.normal(0,1,(N,N))
def field(n):
    vals=rng.normal(0,1,(n+1,n+1));x=xx*n/N;y=yy*n/N
    i=x.astype(int);j=y.astype(int);a=x-i;b=y-j
    a=a*a*(3-2*a);b=b*b*(3-2*b)
    return (1-a)*(1-b)*vals[j,i]+a*(1-b)*vals[j,i+1]+(1-a)*b*vals[j+1,i]+a*b*vals[j+1,i+1]
cloud=field(12)*.70+field(49)*.30
weave=np.cos(xx*1.66)*np.sin(yy*.71)+np.cos(yy*1.49)*np.sin(xx*.77)
colors=np.ones((N,N,3))*70
orm=np.zeros_like(colors);orm[:,:,0]=255
height=np.zeros((N,N))
spec=[
    ("Porcelain",[199,197,168],.48,.14,noise*.08+cloud*.045),
    ("Vinyl",[59,96,91],.58,.0,noise*.055+field(150)*.035),
    ("Linen",[203,201,173],.90,.0,weave*.16+noise*.065),
    ("Steel",[153,158,148],.39,.86,noise*.06+np.sin(yy*2.3)*.15),
    ("Rubber",[47,52,48],.79,.0,noise*.12),
    ("Accent",[106,141,123],.76,.01,weave*.29+noise*.10)]
for role,base,rough,metal,texture in spec:
    x0,y0,x1,y1=panels[role]
    mask=(xx/N>x0-.008)&(xx/N<x1+.008)&(yy/N>y0-.008)&(yy/N<y1+.008)
    h=4.0*cloud+1.8*noise+3*texture
    colors[mask]=(np.array(base)+h[:,:,None])[mask]
    height[mask]=texture[mask]
    orm[:,:,1][mask]=(rough*255+cloud*5)[mask];orm[:,:,2][mask]=metal*255
dy,dx=np.gradient(height);nrm=np.stack((-dx,-dy,np.ones_like(dx)),axis=-1);nrm/=np.linalg.norm(nrm,axis=-1)[:,:,None]
u0,v0,u1,v1=screen_region
xc,yc=int(u0*N),int(v0*N);w,h=int(u1*N)-xc,int(v1*N)-yc
colors[yc-4:yc+h+5,xc-4:xc+w+5]=[24,40,38]
orm[yc-4:yc+h+5,xc-4:xc+w+5]=[255,64,10]
def rect(x,y,wid,hei,ink):
    colors[yc+h-y-hei:yc+h-y,xc+x:xc+x+wid]=ink
for x in range(12,w-12,14):rect(x,115,1,135,[43,67,58])
for y in range(115,250,20):rect(12,y,w-24,1,[43,67,58])
for x in range(16,w-18,13):rect(x,181,7,3,[150,190,147])
glyph={"A":["01110","10001","10001","11111","10001","10001","10001"],
       "D":["11110","10001","10001","10001","10001","10001","11110"],
       "E":["11111","10000","10000","11110","10000","10000","11111"],
       "F":["11111","10000","10000","11110","10000","10000","10000"],
       "L":["10000","10000","10000","10000","10000","10000","11111"],
       "O":["01110","10001","10001","10001","10001","10001","01110"],
       "S":["01111","10000","10000","01110","00001","00001","11110"]}
def lettering(label,x,y,scale,ink):
    for c in label:
        for j,row in enumerate(glyph.get(c,[])):
            for i,bit in enumerate(row):
                if bit=="1":rect(x+i*scale,y+j*scale*2,scale,scale*2,ink)
        x+=6*scale
lettering("LEADS OFF",19,46,4,[171,196,148])
rect(15,279,223,2,[76,99,82]);rect(15,311,23,9,[162,181,135]);rect(47,311,80,9,[73,98,81])


def png(name,data):
    data=np.clip(data+.5,0,255).astype("u1")[::-1].copy()
    def chunk(k,b):return struct.pack(">I",len(b))+k+b+struct.pack(">I",zlib.crc32(k+b))
    rows=b"".join(b"\0"+row.tobytes() for row in data)
    file=out/(name+".png")
    file.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">2I5B",N,N,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(rows,9))+chunk(b"IEND",b""))
    return file
mat=bpy.data.materials.new("Medical wing | enamel, linen and vinyl");mat.use_nodes=True
nt=mat.node_tree;bs=nt.nodes.get("Principled BSDF")
def tex(name,data,space,loc):
    im=bpy.data.images.load(str(png(name,data)));im.colorspace_settings.name=space;im.pack()
    node=nt.nodes.new("ShaderNodeTexImage");node.image=im;node.location=loc
    return node
color=tex("Medical_Color",colors,"sRGB",(-670,300))
normal=tex("Medical_Normal",(nrm*.5+.5)*255,"Non-Color",(-670,0))
packed=tex("Medical_ORM",orm,"Non-Color",(-670,-320))
norm=nt.nodes.new("ShaderNodeNormalMap");norm.location=(-350,0)
sep=nt.nodes.new("ShaderNodeSeparateColor");sep.location=(-350,-320)
group=bpy.data.node_groups.new("glTF Material Output","ShaderNodeTree");group.interface.new_socket(name="Occlusion",in_out="INPUT",socket_type="NodeSocketFloat")
occ=nt.nodes.new("ShaderNodeGroup");occ.node_tree=group;occ.location=(-120,-420)
for start,end in [(color.outputs[0],bs.inputs["Base Color"]),(normal.outputs[0],norm.inputs["Color"]),
                  (norm.outputs[0],bs.inputs["Normal"]),(packed.outputs[0],sep.inputs[0]),
                  (sep.outputs[0],occ.inputs[0]),(sep.outputs[1],bs.inputs["Roughness"]),(sep.outputs[2],bs.inputs["Metallic"])]:
    nt.links.new(start,end)
collision={
 "MedicalExamCouch":[([0,1.09,.04],[2.76,2.18,4.35]),([0,2.17,1.10],[3.10,.38,3.90]),([0,2.88,-2.03],[3.07,1.22,2.44])],
 "MedicalVitalsCart":[([0,1.34,0],[2.05,2.68,1.43]),([0,3.54,0],[1.71,1.55,.68])],
 "MedicalPrivacyScreen":[([0,3.1,-.33],[2.06,5.10,.16])]
}
placements={}
for name,obj in finished.items():
    select([obj]);obj.data.materials.append(mat)
    for f in obj.data.polygons:f.material_index=0
    obj.data.calc_loop_triangles()
    dx,dy,dz=obj.dimensions[:]
    placements[name]={"sizeXYZ":[round(dx,4),round(dz,4),round(dy,4)],
                      "pivot":"floor center", "triangles":len(obj.data.loop_triangles),
                      "boxes":[{"center":c,"size":s} for c,s in collision[name]]}
    if name=="MedicalPrivacyScreen":
        for sign in (-1,1):
            placements[name]["boxes"].append({"center":[1.98*sign,3.10,.03],"size":[2.03,5.10,.16],"yawDegrees":-20.75*sign})
    for col in placements[name]["boxes"]:
        c=col["center"];o=origins[name]
        col["center"]=[round(c[0]-o.x,4),round(c[1]-o.z,4),round(c[2]+o.y,4)]
    bpy.ops.export_scene.gltf(filepath=str(out/(name+".glb")),export_format="GLB",use_selection=True,export_yup=True,export_tangents=True)
out.joinpath("placement.json").write_text(json.dumps(placements,indent=2)+"\n")
# Open the editable source on a laid-out group. Each exported GLB keeps its own centered floor pivot.
finished["MedicalExamCouch"].location=(-1.8,0,0)
finished["MedicalVitalsCart"].location=(1.55,1.45,0)
finished["MedicalPrivacyScreen"].location=(-.67,4.6,0)
for area in bpy.context.screen.areas:
    if area.type=="VIEW_3D":
        area.spaces.active.region_3d.view_distance=16;area.spaces.active.region_3d.view_location=(0,0,2.1)
for o in scene.objects:o.select_set(False)
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/"MedicalExamRoom.blend"),compress=True)
print("MEDICAL",json.dumps(placements))
