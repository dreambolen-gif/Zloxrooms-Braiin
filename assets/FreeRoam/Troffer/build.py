"""Build the acrylic revision of the Free Run paired troffer in Blender.
Run: blender -b --python build.py -- output-directory
Dimensions match the existing B3 ceiling kit in metres (0.28 m/stud).
"""
import bpy
import math
import numpy as np
from pathlib import Path
import struct
import sys
import tempfile
import zlib
from mathutils import Vector

OUT = Path(sys.argv[sys.argv.index("--") + 1]).resolve()
OUT.mkdir(parents=True, exist_ok=True)
N = 1024
bpy.ops.wm.read_factory_settings(use_empty=True)


def png(path, pixels):
    def chunk(kind, payload):
        return struct.pack(">I",len(payload)) + kind + payload + struct.pack(">I",zlib.crc32(kind + payload))
    pixels = np.ascontiguousarray(np.clip(pixels,0,255).astype(np.uint8))
    rows = b"".join(b"\0" + row.tobytes() for row in pixels)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB",N,N,8,2,0,0,0))
                     + chunk(b"IDAT",zlib.compress(rows,9)) + chunk(b"IEND",b""))


def texture_set(folder):
    # Shared trim sheet. One half carries the full diffuser. Three vertical
    # strips beside it carry enamel, gasket and plated steel respectively.
    rng = np.random.default_rng(314)
    y,x = np.mgrid[0:N,0:N].astype(float)
    u = (x+.5)/N
    v = 1-(y+.5)/N
    lu = np.clip((u-.01)/.48,0,1)
    lv = np.clip((v-.01)/.98,0,1)
    color = np.empty((N,N,3))
    rough = np.full((N,N),.48)
    metal = np.full((N,N),.09)
    noise = rng.normal(0,1.6,(N,N))
    color[:] = [180,180,169]
    color += noise[:,:,None]
    gasket=(u>=.72)&(u<.84)
    color[gasket]=[56,54,47]; rough[gasket]=.74; metal[gasket]=0
    latch=u>=.84
    color[latch]=[165,165,151]; rough[latch]=.34; metal[latch]=.79
    lens=u<.50
    # Light diffusion, a mild brown edge seal and a shallow two-tube pattern.
    edge = np.minimum.reduce((lu,1-lu,lv*.53,(1-lv)*.53))
    age = np.exp(-np.maximum(edge,0)/.024)*(1.0+.15*np.sin(23*lu))
    tube = np.exp(-((lv-.26)/.15)**2) + np.exp(-((lv-.74)/.15)**2)
    for i,(base,wear) in enumerate(zip((213,211,193),(26,28,34))):
        values = base + 12*tube - wear*age + noise*.56
        color[:,:,i][lens]=values[lens]
    rough[lens]=(.38+.07*age)[lens]; metal[lens]=0
    tanx=np.zeros((N,N)); tany=np.zeros((N,N))
    tri1=np.sin(2*np.pi*(lu*64+lv*32))
    tri2=np.sin(2*np.pi*(lu*64-lv*32))
    tanx[lens]=(.18*(tri1+tri2))[lens]
    tany[lens]=(.18*(tri1-tri2))[lens]
    norm=np.sqrt(1+tanx*tanx+tany*tany)
    normal=(np.stack((tanx/norm,tany/norm,1/norm),axis=2)+1)*127.5
    orm=np.stack((np.where(lens,1-.07*age,1),rough,metal),axis=2)*255
    for name,data in (("Color",color),("Normal",normal),("ORM",orm)):
        png(folder/(name+".png"), data)


def material(name, folder):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    graph=m.node_tree
    p=graph.nodes.get("Principled BSDF")
    def tex(key, colorspace):
        im=bpy.data.images.get(key+".png") or bpy.data.images.load(str(folder/(key+".png")))
        im.colorspace_settings.name=colorspace
        im.pack()
        node=graph.nodes.new("ShaderNodeTexImage"); node.image=im; node.label=key
        return node.outputs["Color"]
    graph.links.new(tex("Color","sRGB"),p.inputs["Base Color"])
    normal=graph.nodes.new("ShaderNodeNormalMap")
    graph.links.new(tex("Normal","Non-Color"),normal.inputs["Color"])
    graph.links.new(normal.outputs[0],p.inputs["Normal"])
    rgb=graph.nodes.new("ShaderNodeSeparateColor")
    graph.links.new(tex("ORM","Non-Color"),rgb.inputs[0])
    graph.links.new(rgb.outputs["Green"],p.inputs["Roughness"])
    graph.links.new(rgb.outputs["Blue"],p.inputs["Metallic"])
    group=bpy.data.node_groups.get("glTF Material Output")
    if not group:
        group=bpy.data.node_groups.new("glTF Material Output","ShaderNodeTree")
        group.interface.new_socket(name="Occlusion",in_out="INPUT",socket_type="NodeSocketFloat")
    gltf=graph.nodes.new("ShaderNodeGroup"); gltf.node_tree=group
    graph.links.new(rgb.outputs["Red"],gltf.inputs["Occlusion"])
    return m


class Surface:
    def __init__(self):
        self.verts=[]; self.faces=[]; self.uvs=[]
    def loop(self,cx,cy,width,depth,radius,z):
        points=[]
        for x,y,a in ((1,1,0),(-1,1,90),(-1,-1,180),(1,-1,270)):
            for step in range(4):
                t=math.radians(a+step*30)
                points.append((cx+x*(width/2-radius)+radius*math.cos(t),
                               cy+y*(depth/2-radius)+radius*math.sin(t),z))
        ids=list(range(len(self.verts),len(self.verts)+len(points)))
        self.verts.extend(points); return ids
    def face(self,ids,uv):
        self.faces.append(ids); self.uvs.append(uv)
    def strip(self,a,b,zone):
        # Distance along the perimeter sets repeat density and avoids stretching
        # tiny corner bevels to the width of an entire flat.
        bounds={"enamel":(.52,.70),"seal":(.735,.825),"steel":(.86,.98),"acrylic":(.04,.46)}
        lo,hi=bounds[zone]
        def dist(i,j): return (Vector(self.verts[i])-Vector(self.verts[j])).length
        lengths=[dist(a[i],a[(i+1)%len(a)]) for i in range(len(a))]
        total=sum(lengths); s=0
        for i,length in enumerate(lengths):
            j=(i+1)%len(a); t=s+length/total*.94
            self.face((a[i],a[j],b[j],b[i]),((lo,.03+s),(lo,.03+t),(hi,.03+t),(hi,.03+s)))
            s=t
    def cap(self,ring,cx,cy,w,d,zone,up):
        ids=ring if up else ring[::-1]
        lo,span={"acrylic":(.01,.48),"enamel":(.52,.18),"steel":(.86,.12)}[zone]
        uv=[(lo+span*((self.verts[i][0]-cx)/w+.5),.01+.98*((self.verts[i][1]-cy)/d+.5)) for i in ids]
        self.face(ids,uv)
    def object(self,name,mat,parent):
        mesh=bpy.data.meshes.new(name); mesh.from_pydata(self.verts,[],self.faces); mesh.update()
        layer=mesh.uv_layers.new(name="UVMap")
        for face,uv in zip(mesh.polygons,self.uvs):
            for idx,pair in zip(face.loop_indices,uv): layer.data[idx].uv=pair
        obj=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(obj)
        obj.parent=parent; obj.data.materials.append(mat)
        return obj


def build():
    body,lamp=Surface(),Surface()
    for cx in (-.728,.728):
        # Enamel tray, rolled perimeter, gasket seat and folded inside return.
        profiles=[(1.207,.604,-.004),(1.218,.614,-.009),(1.244,.638,-.097),
                  (1.251,.642,-.102),(1.251,.642,-.109),(1.244,.635,-.113),
                  (1.189,.582,-.113),(1.181,.574,-.110),(1.174,.567,-.104),
                  (1.174,.567,-.094)]
        rings=[body.loop(cx,0,w,d,.010,z) for w,d,z in profiles]
        for k,(a,b) in enumerate(zip(rings,rings[1:])):
            body.strip(b,a,"seal" if k in (6,7,8) else "enamel")
        body.cap(rings[0],cx,0,1.207,.604,"enamel",True)
        # Clip hardware sits on the frame, clear of the lens and its seal.
        for sign in (-1,1):
            for pos in (-.40,.40):
                a=body.loop(cx+pos,sign*.302,.048,.014,.003,-.113)
                b=body.loop(cx+pos,sign*.302,.044,.011,.0025,-.117)
                body.strip(b,a,"steel"); body.cap(b,cx+pos,sign*.302,.044,.011,"steel",False)
        edge=lamp.loop(cx,0,1.173,.566,.008,-.095)
        bevel=lamp.loop(cx,0,1.170,.563,.008,-.103)
        face=lamp.loop(cx,0,1.164,.557,.008,-.105)
        lamp.strip(bevel,edge,"acrylic"); lamp.strip(face,bevel,"acrylic")
        lamp.cap(face,cx,0,1.164,.557,"acrylic",False)
    return body,lamp


with tempfile.TemporaryDirectory() as tmp:
    folder=Path(tmp)
    texture_set(folder)
    root=bpy.data.objects.new("L0TrofferPair",None); bpy.context.collection.objects.link(root)
    housing,diffuser=build()
    housing.object("Body",material("Site0 Enamel",folder),root)
    diffuser.object("Lamp",material("Site0 Prismatic Acrylic",folder),root)
    bpy.ops.export_scene.gltf(filepath=str(OUT/"L0TrofferPair.glb"),export_format="GLB",
                              export_yup=True,export_texcoords=True,export_normals=True,
                              export_image_format="AUTO",export_materials="EXPORT")
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"L0TrofferPair.blend"), compress=True)
