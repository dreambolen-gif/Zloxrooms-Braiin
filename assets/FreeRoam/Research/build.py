"""Blender 5.3: blender -b -t 4 --python build.py. Dimensions in metres, controls face glTF -Z."""
from pathlib import Path
import math
import struct
import zlib

import bpy
import numpy as np
from mathutils import Vector


OUT = Path(__file__).resolve().parent
TILE = 256
SLOTS = ["enamel", "olive", "laminate", "graphite", "steel", "rubber", "ivory", "brass",
         "amber", "teal", "scope", "paper", "label", "meter", "glass", "red"]
COLORS = [(164,162,140),(87,101,89),(124,98,69),(66,69,65),(157,161,149),(45,47,43),
          (199,198,173),(157,137,84),(213,153,72),(59,85,78),(31,61,54),(209,204,175),
          (52,62,58),(205,197,158),(131,169,165),(130,64,52)]
LABELS = ["SITE 0 / OBSERVATION", "ACOUSTIC SURVEY", "CHANNEL 09", "PAPER FEED"]
GLYPHS = {
    "A":"0e11111f111111","B":"1e11111e11111e","C":"0f10101010100f","D":"1e11111111111e",
    "E":"1f10101e10101f","F":"1f10101e101010","G":"0f10101311110f","H":"1111111f111111",
    "I":"0e04040404040e","J":"0702020212120c","K":"11121418141211","L":"1010101010101f",
    "M":"111b1515111111","N":"11191915131311","O":"0e11111111110e","P":"1e11111e101010",
    "Q":"0e11111115120d","R":"1e11111e141211","S":"0f10100e01011e","T":"1f040404040404",
    "U":"1111111111110e","V":"11111111110a04","W":"11111115151b11","X":"11110a040a1111",
    "Y":"11110a04040404","Z":"1f01020408101f","0":"0e11131519110e","9":"0e11110f01010e",
    "/":"01010204081010"," ":"00000000000000",
}


def png(path, image):
    data = np.ascontiguousarray(np.uint8(np.clip(image, 0, 255)))
    h,w,channels = data.shape
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag+payload))
    rows = b"".join(b"\0"+r.tobytes() for r in data)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR",struct.pack(">2I5B",w,h,8,6 if channels==4 else 2,0,0,0))
                     + chunk(b"IDAT",zlib.compress(rows,8)) + chunk(b"IEND",b""))


def lettering(pixels, text, x, y, size=1, color=(210,209,181)):
    for ch in text:
        glyph = bytes.fromhex(GLYPHS[ch])
        for r, bits in enumerate(glyph):
            for c in range(5):
                if bits & (16 >> c):
                    pixels[y+r*size:y+(r+1)*size,x+c*size:x+(c+1)*size,:3] = color
        x += 6*size


def maps():
    rng = np.random.default_rng(314)
    color = np.full((1024,1024,4),255.0)
    normal, orm = np.zeros((1024,1024,3)), np.zeros((1024,1024,3))
    yy,xx = np.mgrid[:TILE,:TILE]
    for i, name in enumerate(SLOTS):
        row,col=divmod(i,4)
        sl=np.s_[row*TILE:(row+1)*TILE,col*TILE:(col+1)*TILE]
        c=color[sl]
        grit = rng.normal(size=xx.shape)
        mottled = np.sin(xx*.043+np.sin(yy*.038))*1.1+np.sin(yy*.073-xx*.019)*.8
        grain=grit*2+mottled
        if name=="laminate":
            grain += 3*np.sin(yy*.8 + .8*np.sin(xx*.05)) + 2*np.sin(yy*.2+xx*.012)
        if name=="steel":
            grain += rng.normal(0,2,size=(256,1))
        if name in {"enamel","olive","graphite"}:
            edge=np.minimum.reduce([xx,yy,255-xx,255-yy])
            grain-=np.maximum(0,.95-edge/19)*np.maximum(0,grit-.65)*6
            for _ in range(13):
                start=rng.integers(4,242)
                stop=min(253,start+rng.integers(2,15))
                y=rng.integers(5,250)
                grain[y,start:stop]-=rng.uniform(3,9)
        c[:,:,:3] = np.array(COLORS[i])+grain[:,:,None]
        rough={"steel":.38,"brass":.44,"scope":.28,"glass":.36,"rubber":.84,"paper":.9}.get(name,.63)
        metal={"steel":.86,"brass":.76}.get(name,.035)
        h=grit*(.045 if name in {"enamel","olive","rubber"} else .022)
        gy,gx=np.gradient(h)
        n=np.stack([-gx,gy,np.ones_like(gx)],axis=-1)
        n/=np.linalg.norm(n,axis=-1,keepdims=True)
        normal[sl]=(n*.5+.5)*255
        orm[sl]=np.stack([np.full_like(grit,255),np.clip(rough+grit*.019,0,1)*255,np.full_like(grit,metal*255)],axis=-1)
        if name in {"scope","paper"}:
            grid=((xx%24==0)|(yy%24==0))
            c[grid,:3] = (56,92,75) if name=="scope" else (173,134,112)
            if name=="paper":
                c[(xx%6==0)|(yy%6==0),:3] -= 4
            envelope=np.exp(-((xx-134)/21)**2)
            trace=137+np.sin(xx*.104)*5+(42*envelope+6)*np.sin(xx*.44)
            c[np.abs(yy-trace)<1.8,:3]=(151,203,142) if name=="scope" else (75,75,64)
            if name=="scope":
                c[(yy%3)==0,:3]*=.97
                lettering(c,"CHANNEL 09",12,17,1,(156,192,149))
            else:
                lettering(c,"ACOUSTIC SURVEY",9,15,1,(104,91,69))
        if name=="label":
            for idx,txt in enumerate(LABELS):
                top=idx*64
                c[top+3:top+5,4:-4,:3]=(154,158,139)
                c[top+59:top+61,4:-4,:3]=(154,158,139)
                lettering(c,txt,max(9,(256-len(txt)*12)//2),top+25,2)
        if name=="meter":
            dx,dy=xx-128,218-yy
            angle=np.arctan2(dy,dx)
            rad=np.hypot(dx,dy)
            for tick in np.linspace(.60,2.54,21):
                mask=(np.abs(angle-tick)<.008)&(rad>135)&(rad<153)
                c[mask,:3]=(70,70,57)
            c[(abs(angle-1.32)<.013)&(rad<140)&(rad>14),:3]=(135,62,48)
            c[(rad<15),:3]=(63,67,60)
        if name=="glass":
            wire=((xx+yy)%35<1)|((xx-yy)%35<1)
            c[:,:,3]=49
            c[wire]=[104,132,127,145]
    for filename,data in (("Color",color),("Normal",normal),("ORM",orm)):
        png(OUT/f"Research_{filename}.png",data)


def finish(glass=False):
    mat=bpy.data.materials.new("Wired observation glazing" if glass else "Research equipment atlas")
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    link=mat.node_tree.links.new
    shader=nodes.get("Principled BSDF")
    def tex(kind):
        n=nodes.new("ShaderNodeTexImage")
        n.image=bpy.data.images.load(str(OUT/f"Research_{kind}.png"),check_existing=True)
        if kind!="Color":
            n.image.colorspace_settings.name="Non-Color"
        n.image.alpha_mode="STRAIGHT"
        return n
    col=tex("Color")
    link(col.outputs["Color"],shader.inputs["Base Color"])
    if glass:
        link(col.outputs["Alpha"],shader.inputs["Alpha"])
        mat.surface_render_method="DITHERED"
    norm=nodes.new("ShaderNodeNormalMap")
    link(tex("Normal").outputs[0],norm.inputs[1])
    link(norm.outputs[0],shader.inputs["Normal"])
    sep=nodes.new("ShaderNodeSeparateColor")
    link(tex("ORM").outputs[0],sep.inputs[0])
    link(sep.outputs[1],shader.inputs["Roughness"])
    link(sep.outputs[2],shader.inputs["Metallic"])
    a=bpy.data.node_groups.get("glTF Material Output")
    if not a:
        a=bpy.data.node_groups.new("glTF Material Output","ShaderNodeTree")
        a.interface.new_socket(name="Occlusion",in_out="INPUT",socket_type="NodeSocketFloat")
    out=nodes.new("ShaderNodeGroup")
    out.node_tree=a
    link(sep.outputs[0],out.inputs[0])
    return mat


groups={}
active_group=""


def stash(obj,slot,bevel=0):
    if bevel:
        b=obj.modifiers.new("Tool radius","BEVEL")
        b.width=bevel
        b.segments=2
        b.harden_normals=True
    groups.setdefault(active_group,[]).append((obj,slot))
    return obj


def box(name,pos,dims,slot,bevel=.004,rot=None):
    bpy.ops.mesh.primitive_cube_add(size=1,location=pos)
    o=bpy.context.object
    o.name=name
    o.scale=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    if rot:
        o.rotation_euler=rot
    return stash(o,slot,min(bevel,min(dims)/4))


def cyl(name,a,b,r,slot,segments=12,bevel=0):
    a,b=Vector(a),Vector(b)
    delta=b-a
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments,radius=r,depth=delta.length,location=(a+b)/2)
    o=bpy.context.object
    o.name=name
    o.rotation_euler=delta.to_track_quat("Z","Y").to_euler()
    return stash(o,slot,bevel)


def ferrule(name,x,y,z,r,slot):
    return cyl(name,(x,y,z),(x,y+.017,z),r,slot,16,.001)


def plate(x,y,z,w,h,slot):
    # Dedicated face towards the operator; texture reads left-to-right from local +Y.
    v=[(x+w/2,y,z-h/2),(x-w/2,y,z-h/2),(x-w/2,y,z+h/2),(x+w/2,y,z+h/2)]
    m=bpy.data.meshes.new("Printed insert")
    m.from_pydata(v,[],[(0,1,2,3)])
    m.update()
    ob=bpy.data.objects.new("Printed insert",m)
    bpy.context.collection.objects.link(ob)
    stash(ob,slot)


def console():
    global active_group
    active_group="ResearchConsole"
    box("Equipment bench edge",(-.46,.02,.812),(1.75,.77,.065),"graphite",.015)
    box("Brown HPL worktop",(-.46,.02,.845),(1.755,.775,.03),"laminate",.009)
    box("Instrument pedestal",(-1.043,.025,.394),(.5,.62,.722),"olive",.015)
    box("Pedestal plinth",(-1.043,.01,.043),(.45,.54,.074),"graphite",.005)
    for z,ht in ((.244,.29),(.494,.176),(.666,.146)):
        box("Drawer reveal",(-1.043,.342,z),(.457,.012,ht),"rubber",.005)
        box("Drawer front",(-1.043,.353,z),(.443,.016,ht-.012),"enamel",.006)
        for x in (-1.108,-.978):
            cyl("Handle stem",(x,.358,z+.03),(x,.387,z+.03),.006,"steel",10)
        cyl("Wire pull",(-1.108,.387,z+.03),(-.978,.387,z+.03),.006,"steel",10)
    for y in (-.255,.288):
        box("Adjustable end post",(.32,y,.416),(.036,.036,.756),"graphite")
        box("Levelling glide",(.32,y,.026),(.071,.071,.052),"rubber")
    box("Bench stretcher",(.32,.017,.18),(.03,.576,.031),"graphite")
    box("Rear cable chase",(-.29,-.272,.735),(1.25,.075,.114),"olive")
    # Hooded oscilloscope with bezel, inset raster, etched key and dual knobs.
    box("Rubber scope feet",(-.914,.033,.878),(.53,.34,.037),"rubber")
    box("Scope chassis",(-.914,.018,1.085),(.633,.402,.39),"enamel",.035)
    box("Recessed bezel",(-.963,.227,1.10),(.456,.041,.291),"graphite",.021)
    box("Phosphor glass lip",(-.963,.250,1.10),(.414,.019,.253),"teal",.014)
    plate(-.963,.2602,1.10,.398,.233,"scope")
    box("Scope hood",(-.963,.238,1.262),(.48,.12,.017),"olive",.004)
    for z in (.984,1.123):
        ferrule("Selector collar",-.649,.216,z,.035,"steel")
        cyl("Bakelite dial",(-.649,.231,z),(-.649,.259,z),.025,"graphite",16,.002)
        box("Pointer",(-.649,.260,z+.012),(.003,.002,.014),"ivory",.0004)
    for idx in range(7):
        box("Cooling lip",(-1.232,-.105+idx*.038,1.11),(.004,.013,.105),"graphite",.001)
    # Chart instrument: printed chart trapped below feed rollers and tear bar.
    box("Chart recorder body",(-.140,.048,.963),(.663,.458,.207),"olive",.018)
    box("Chart bed",(-.18,.044,1.075),(.461,.328,.018),"graphite",.006)
    box("Moving paper chart",(-.18,.040,1.087),(.394,.269,.006),"paper",.001)
    for y in (-.11,.19):
        cyl("Recorder axle",(-.404,y,1.111),(.046,y,1.111),.023,"steel",20)
        cyl("Paper roll",(-.38,y,1.111),(.022,y,1.111),.029,"ivory",20,.002)
    box("Pen bridge",(-.18,.000,1.128),(.46,.015,.014),"steel",.001)
    cyl("Pen",(-.128,.001,1.13),(-.17,.040,1.094),.005,"graphite",8)
    for y in (-.062,.074):
        cyl("Feed knob",(.127,y,1.057),(.127,y,1.087),.031,"graphite",16,.002)
    plate(-.14,.279, .986,.266,.048,"label3")
    for x,style in ((-.399,"amber"),(.115,"red")):
        ferrule("Indicator",x,.277,.993,.013,style)
    # Four-quarter cable loop hangs from the rear shelf, well inside the footprint.
    path=[(-.51,-.245,.735),(-.48,-.324,.58),(-.37,-.334,.545),(-.28,-.326,.59),(-.25,-.26,.737)]
    for a,b in zip(path,path[1:]):
        cyl("Cable loop",a,b,.008,"rubber",8)


def reel(x,y,z):
    cyl("Tape pack",(x,y,z),(x,y+.025,z),.111,"graphite",28)
    # Ring flange and spokes expose the darker wound tape underneath.
    bpy.ops.mesh.primitive_torus_add(major_segments=28,minor_segments=5,location=(x,y+.028,z),
                                     rotation=(math.pi/2,0,0),major_radius=.108,minor_radius=.007)
    stash(bpy.context.object,"steel")
    for a in range(3):
        phi=a*math.tau/3+.3
        cyl("Reel spoke",(x,y+.03,z),(x+.102*math.cos(phi),y+.03,z+.102*math.sin(phi)),.009,"ivory",8)
    ferrule("Spindle",x,y+.026,z,.022,"brass")


def recorder():
    global active_group
    active_group="ResearchRecorder"
    cx=.923
    for x in (cx-.22,cx+.22):
        for y in (-.176,.186):
            cyl("Caster wheel",(x-.014,y,.051),(x+.014,y,.051),.051,"rubber",16)
            box("Caster fork",(x,y,.108),(.055,.052,.063),"steel",.004)
    box("Cart tray",(cx,.005,.165),(.591,.508,.044),"olive",.01)
    for x in (cx-.255,cx+.255):
        for y in (-.19,.191):
            box("Rack stay",(x,y,.48),(.028,.028,.616),"steel",.003)
    box("Lower archive case",(cx,.003,.308),(.475,.37,.225),"graphite",.01)
    for k in range(3):
        box("Tape archive",(cx-.15+k*.153,.196,.309),(.136,.021,.181),"enamel",.004)
    box("Rack top",(cx,-.003,.787),(.625,.516,.047),"olive",.009)
    box("Recorder chassis",(cx,-.014,1.052),(.591,.39,.492),"enamel",.022)
    box("Deck face",(cx,.188,1.064),(.551,.019,.459),"graphite",.008)
    for x in (cx-.136,cx+.136):
        reel(x,.202,1.161)
    for x,z in ((cx-.14,.989),(cx+.13,.99),(cx+.049,.969)):
        ferrule("Drive guide",x,.205,z,.02,"steel")
    for a,b in [((cx-.228,.222,1.09),(cx-.14,.222,.984)),((cx-.14,.222,.984),(cx+.13,.222,.981)),
                ((cx+.13,.222,.981),(cx+.23,.222,1.09))]:cyl("Exposed tape",a,b,.004,"rubber",6)
    for k in range(5):
        box("Transport key",(cx-.107+k*.051,.215,.873),(.043,.041,.029),"red" if k==4 else "ivory",.003)
    box("Meter bevel",(cx-.122,.206,.926),(.151,.017,.056),"enamel",.003)
    plate(cx-.122,.215,.926,.142,.049,"meter")
    plate(cx+.108,.205,.927,.152,.04,"label2")
    for x in (cx-.255,cx+.255):
        for z in (.862,1.268):
            ferrule("Rack fastener",x,.195,z,.008,"steel")


def partition():
    global active_group
    active_group="ObservationFrame"
    for x in (-1.43,1.43):
        box("Foot plate",(x,-.364,.025),(.111,.398,.05),"graphite",.006)
        box("Extruded jamb",(x,-.432,.989),(.051,.057,1.926),"olive",.005)
        for y in (-.50,-.225):
            cyl("Leveling bolt",(x,y,.049),(x,y,.058),.012,"steel",6)
    for z in (.724,1.929):
        box("Window rail",(0,-.432,z),(2.87,.057,.054),"olive",.004)
    box("Glazing mullion",(.49,-.431,1.321),(.033,.046,1.156),"graphite",.003)
    box("Glazing rail gasket",(0,-.428,1.889),(2.82,.026,.018),"rubber",.002)
    box("Upper header",(0,-.432,2.004),(2.908,.082,.112),"enamel",.012)
    box("Identification plate",(-.63,-.383,2.004),(1.15,.021,.086),"graphite",.005)
    plate(-.63,-.3709,2.004,1.112,.074,"label0")
    for x in (-1.18,-.081):
        ferrule("Tag rivet",x,-.38,2.003,.006,"steel")
    for x in (.73,.96,1.19):
        cyl("Signal well",(x,-.391,2.004),(x,-.366,2.004),.026,"graphite",18)
        cyl("Pilot lens",(x,-.365,2.004),(x,-.351,2.004),.019,"amber" if x==.73 else "teal",16,.002)
    active_group="ObservationGlazing"
    box("Laminated wired pane",(0,-.435,1.326),(2.811,.012,1.159),"glass",.002)


def atlas_uv(slot,u,v):
    label=None
    if slot.startswith("label"):
        label=int(slot[-1])
        slot="label"
    row,col=divmod(SLOTS.index(slot),4)
    px=4+248*u
    py=(label*64+4+56*(1-v)) if label is not None else (4+248*(1-v))
    return ((col*256+px)/1024,1-(row*256+py)/1024)


def assemble(name,items,mat):
    verts,faces,uv=[],[],[]
    dep=bpy.context.evaluated_depsgraph_get()
    for ob,slot in items:
        ev=ob.evaluated_get(dep)
        mesh=ev.to_mesh()
        pts=[v.co.copy() for v in mesh.vertices]
        low=[min(p[i] for p in pts) for i in range(3)]
        delta=[max(p[i] for p in pts)-low[i] for i in range(3)]
        base=len(verts)
        verts.extend(tuple(ob.matrix_world@p) for p in pts)
        for face in mesh.polygons:
            face_indices=list(face.vertices)
            faces.append(tuple(base+i for i in face_indices))
            dominant=max(range(3),key=lambda i:abs(face.normal[i]))
            for i in face_indices:
                p=pts[i]
                q=[(p[k]-low[k])/delta[k] if delta[k]>1e-7 else .5 for k in range(3)]
                u,v=((q[1],q[2]) if dominant==0 else (1-q[0],q[2]) if dominant==1 else (q[0],q[1]))
                uv.append(atlas_uv(slot,u,v))
        ev.to_mesh_clear()
    for ob,_ in items:
        bpy.data.objects.remove(ob,do_unlink=True)
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata(verts,[],faces)
    mesh.update()
    mesh.uv_layers.new(name="Equipment atlas").data.foreach_set("uv",np.asarray(uv,dtype="f").ravel())
    obj=bpy.data.objects.new(name,mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    # glTF tangents require triangulated screw caps, reel rims and bevel end faces.
    bpy.context.view_layer.objects.active=obj
    tri=obj.modifiers.new("Export triangles","TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=tri.name)
    triangles=sum(len(f.vertices)-2 for f in mesh.polygons)
    print(f"{name}: {triangles} triangles")
    assert triangles<10000
    return obj


def proof():
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=24
    scene.cycles.use_denoising=True
    scene.render.resolution_x,scene.render.resolution_y=1152,790
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="JPEG"
    scene.render.image_settings.quality=93
    world=bpy.data.worlds.new("Inspection room")
    world.use_nodes=True
    scene.world=world
    world.node_tree.nodes["Background"].inputs["Color"].default_value=(.21,.23,.22,1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value=.31
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,.002))
    floor=bpy.context.object
    floor.name="Inspection sweep"
    m=bpy.data.materials.new("Backdrop")
    m.use_nodes=True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value=(.055,.068,.060,1)
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value=.83
    floor.data.materials.append(m)
    cam=bpy.data.cameras.new("Bench camera")
    co=bpy.data.objects.new("Bench camera",cam)
    scene.collection.objects.link(co)
    scene.camera=co
    def aim(ob,target):
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat("-Z","Y").to_euler()
    for n,p,power,size,hue in [("Warm softbox",(-2,2,4),255,2.5,(1,.84,.65)),("Neutral bounce",(2,2,2.6),95,2.1,(.8,.93,1)),("Frame rim",(.4,-2,3.4),210,2,(.73,1,.90))]:
        d=bpy.data.lights.new(n,"AREA")
        d.energy,d.size,d.color=power,size,hue
        ob=bpy.data.objects.new(n,d)
        scene.collection.objects.link(ob)
        ob.location=p
        aim(ob,(0,0,.94))
    co.location=(-2.45,4.65,2.36)
    cam.lens=46
    aim(co,(0,0,.93))
    scene.render.filepath=str(OUT/"ResearchObservationBay.jpg")
    bpy.ops.render.render(write_still=True)
    co.location=(.90,2.5,1.78)
    cam.lens=57
    aim(co,(-.41,.035,1.09))
    scene.render.filepath=str(OUT/"ResearchInstruments.jpg")
    bpy.ops.render.render(write_still=True)
    co.location=(-2.45,4.65,2.36)
    cam.lens=46
    aim(co,(0,0,.93))
    scene.render.filepath=str(OUT/"ResearchObservationBay.jpg")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    maps()
    opaque=finish()
    glazing=finish(True)
    console()
    recorder()
    partition()
    items=[assemble(name,ls,glazing if name=="ObservationGlazing" else opaque) for name,ls in groups.items()]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in items:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/"ResearchObservationBay.glb"),export_format="GLB",
                              use_selection=True,export_tangents=True)
    bpy.ops.file.pack_all()
    proof()
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"ResearchObservationBay.blend"))


if __name__=="__main__":
    main()
