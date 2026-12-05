"""Build one Galleria storefront. Run in Blender 5.3 with --python build.py.
Geometry is authored in studs and exported in metres (0.28 m/stud).
The rear plane is Blender Y=0; the storefront projects toward -Y."""
from pathlib import Path
import math
import struct
import zlib
import bpy
import numpy as np
from mathutils import Vector

OUT=Path(__file__).resolve().parent
S=.28
N=1024
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene

# Trim atlas uses a continuous facade-space rectangle for the shutter (all
# flutes share a single continuous weathering field), and one for the fascia.
regions={
 'shutter':(0,0,.62,.60), 'sign':(0,.60,.62,1),
 'glass':(.62,.62,1,1), 'brass':(.62,.41,.77,.62),
 'frame':(.77,.41,1,.62), 'cream':(.62,.24,.79,.41),
 'rubber':(.79,.24,1,.41), 'blind':(.62,0,.77,.24),
 'threshold':(.77,0,1,.24),
}

def write_png(path,a):
    a=np.clip(a,0,255).astype(np.uint8)
    def chunk(k,v):
        return struct.pack('>I',len(v))+k+v+struct.pack('>I',zlib.crc32(k+v))
    rows=b''.join(b'\0'+row.tobytes() for row in a)
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',N,N,8,2,0,0,0))
        +chunk(b'IDAT',zlib.compress(rows,9))+chunk(b'IEND',b''))

def atlas():
    rng=np.random.default_rng(1408)
    color=np.zeros((N,N,3))
    bump=np.zeros((N,N))
    rough=np.zeros((N,N))
    metal=np.zeros((N,N))
    ao=np.full((N,N),.99)
    tones={
      'shutter':((129,138,133),.65,.58), 'sign':((37,77,74),.47,.24),
      'brass':((185,149,88),.42,.77), 'frame':((83,91,83),.38,.78),
      'cream':((230,215,177),.52,.07), 'rubber':((38,42,39),.82,.01),
      'glass':((123,162,153),.24,.01), 'blind':((160,137,112),.79,.03),
      'threshold':((152,149,134),.59,.54),
    }
    for k,(u0,v0,u1,v1) in regions.items():
        x0,x1=round(N*u0),round(N*u1)
        y0,y1=N-round(N*v1),N-round(N*v0)
        h,w=y1-y0,x1-x0
        y,x=np.mgrid[:h,:w]
        u=x/max(w-1,1); v=1-y/max(h-1,1)
        tone,r,m=tones[k]
        grain=rng.normal(0,1,(h,w))
        # Layered metal brushing, broad mottling and fine vertical rain marks.
        mottled=(np.sin(11*u+3*v+np.sin(17*v))+.53*np.cos(21*v-7*u)+.3*np.sin(59*u+8*v))
        brush=rng.normal(0,.7,(h,1))
        rain=np.zeros((h,w))
        for _ in range(32 if k in ('sign','shutter','glass') else 8):
            cx=rng.uniform(.01,.99); width=rng.uniform(.001,.007)
            top=rng.uniform(.31,1.03); span=rng.uniform(.045,.47)
            trail=np.clip(1-(top-v)/span,0,1)*np.clip((top-v)*80,0,1)
            rain+=np.exp(-((u-cx-.0015*np.sin(v*13))/width)**2)*trail*rng.uniform(.18,1.)
        edge=np.exp(-np.minimum.reduce((u,1-u,v,1-v))/.028)
        grime=.7*edge+.8*rain+(.24*np.exp(-v/.12))
        strength=6 if k in ('glass','shutter') else 3.1
        shift=grain*1.8+brush+strength*mottled-13*grime
        base=np.array(tone)[None,None,:]+shift[:,:,None]
        if k=='shutter':
            shadow=np.cos(v*math.tau*29)*1.8
            base+=shadow[:,:,None]
            # Feathery, local oxidation at the exposed lower slats.
            aging=np.clip((.19-v)/.19,0,1)*np.clip(.44+.4*np.sin(13*u)+.19*np.cos(43*u),0,1)
            base+=aging[:,:,None]*np.array([8,-7,-12])
        if k=='sign':
            # Unequal powder-coat fading along the sun-facing lip.
            base+=np.exp(-((v-.84)/.14)**2)[:,:,None]*np.array([5,7,6])
        # Broken hairline scratches on the threshold and anodized trims.
        scratch=np.zeros((h,w))
        if k in ('frame','threshold','brass','shutter'):
            for _ in range(75 if k=='shutter' else 40):
                start=rng.uniform(0,1); end=start+rng.uniform(.008,.085)
                tilt=rng.uniform(-.1,.1); sy=rng.uniform(.012,.98)
                scratch+=((u>start)&(u<end))*np.exp(-((v-sy-(u-start)*tilt)/.0014)**2)
            base+=scratch[:,:,None]*8
        color[y0:y1,x0:x1]=base
        bump[y0:y1,x0:x1]=grain*.052 + brush*.16 + rain*.29-scratch*.32
        rough[y0:y1,x0:x1]=np.clip(r+.025*mottled+.07*grime+.016*grain,.13,.97)
        metal[y0:y1,x0:x1]=m*(1-np.clip(grime*.11,0,.35))
        ao[y0:y1,x0:x1]=1-.04*np.minimum(grime,1)
    dy,dx=np.gradient(bump)
    norm=np.sqrt(1+dx*dx+dy*dy)
    normal=(np.stack((-dx/norm,dy/norm,1/norm),-1)+1)*127.5
    for n,data in [('Color',color),('Normal',normal),('ORM',np.stack((ao,rough,metal),-1)*255)]:
        write_png(OUT/('MallStorefront_'+n+'.png'),data)
atlas()

def build_material(name,glass=False):
    m=bpy.data.materials.new(name); m.use_nodes=True
    tree=m.node_tree; p=tree.nodes.get('Principled BSDF')
    p.location=(100,200)
    def source(label,y):
        path=OUT/('MallStorefront_'+label+'.png')
        img=bpy.data.images.get(path.name) or bpy.data.images.load(str(path))
        img.colorspace_settings.name='sRGB' if label=='Color' else 'Non-Color'
        img.pack(); img.filepath='//'+path.name
        node=tree.nodes.new('ShaderNodeTexImage'); node.image=img
        node.location=(-690,y); node.label=label
        return node.outputs[0]
    tree.links.new(source('Color',340),p.inputs['Base Color'])
    normal=tree.nodes.new('ShaderNodeNormalMap'); normal.location=(-320,90)
    tree.links.new(source('Normal',40),normal.inputs['Color'])
    tree.links.new(normal.outputs[0],p.inputs['Normal'])
    split=tree.nodes.new('ShaderNodeSeparateColor'); split.location=(-320,-200)
    tree.links.new(source('ORM',-250),split.inputs[0])
    tree.links.new(split.outputs['Green'],p.inputs['Roughness'])
    tree.links.new(split.outputs['Blue'],p.inputs['Metallic'])
    group=bpy.data.node_groups.get('glTF Material Output')
    if not group:
        group=bpy.data.node_groups.new('glTF Material Output','ShaderNodeTree')
        group.interface.new_socket(name='Occlusion',in_out='INPUT',socket_type='NodeSocketFloat')
    n=tree.nodes.new('ShaderNodeGroup'); n.node_tree=group; n.location=(60,-280)
    tree.links.new(split.outputs['Red'],n.inputs['Occlusion'])
    if glass:
        p.inputs['Alpha'].default_value=.34
        p.inputs['IOR'].default_value=1.49
        m.surface_render_method='BLENDED'
        m.use_backface_culling=True
    return m
opaque=build_material('Galleria / enamel, metal and painted sign')
glassmat=build_material('Galleria / smoke glass',True)
parts=[]; panes=[]

def active(o):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.context.view_layer.objects.active=o

def uv(o,slot):
    me=o.data
    layer=me.uv_layers.active or me.uv_layers.new(name='TrimSheet')
    layer.name='TrimSheet'
    rect=regions[slot]
    # Use the part's stable axes for physical trim pieces. On the shutter,
    # projecting the whole facade forwards prevents streaks repeating per slat.
    verts=np.array([tuple(v.co) for v in me.vertices])
    mi=verts.min(axis=0); ma=verts.max(axis=0); dim=np.maximum(ma-mi,1e-5)
    for poly in me.polygons:
        axis=max(range(3),key=lambda k:abs(poly.normal[k]))
        ab=((1,2),(0,2),(0,1))[axis]
        for li in poly.loop_indices:
            point=verts[me.loops[li].vertex_index]
            q=(point-mi)/dim
            su,sv=q[ab[0]],q[ab[1]]
            pad=3/N
            layer.data[li].uv=(rect[0]+pad+su*(rect[2]-rect[0]-2*pad),
                               rect[1]+pad+sv*(rect[3]-rect[1]-2*pad))

def finish(o,name,slot,bevel=.015):
    o.name=name
    o.data.materials.append(glassmat if slot=='glass' else opaque)
    if bevel:
        active(o); b=o.modifiers.new('Eased edge','BEVEL')
        b.width=bevel*S; b.segments=2 if bevel>=.03 else 1; b.harden_normals=True
        bpy.ops.object.modifier_apply(modifier=b.name)
        wn=o.modifiers.new('Face weighted normals','WEIGHTED_NORMAL')
        wn.keep_sharp=True; bpy.ops.object.modifier_apply(modifier=wn.name)
    uv(o,slot)
    (panes if slot=='glass' else parts).append(o)
    return o

def shape(name,vs,faces,slot,bev=.015):
    me=bpy.data.meshes.new(name)
    me.from_pydata([(x*S,-d*S,z*S) for x,d,z in vs],[],faces); me.update()
    o=bpy.data.objects.new(name,me); scene.collection.objects.link(o)
    # Converting front depth to -Y flips handedness.
    me.flip_normals(); me.update()
    return finish(o,name,slot,bev)

def block(name,x,d,z,w,depth,h,slot,bev=.015):
    if min(w,depth,h)<=0: raise ValueError(name)
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x*S,-d*S,z*S))
    o=bpy.context.object; o.dimensions=(w*S,depth*S,h*S)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,slot,bev)

def prof(name,xlo,xhi,profile,slot,bev=.015):
    n=len(profile); vs=[(x,d,z) for x in (xlo,xhi) for d,z in profile]
    faces=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
    for i in range(n):
        j=(i+1)%n; faces.append((i,j,j+n,i+n))
    return shape(name,vs,faces,slot,bev)

def typeface(name,txt,x,d,z,width,maxh,slot):
    bpy.ops.object.text_add(location=(x*S,-d*S,z*S),rotation=(math.pi/2,0,0))
    o=bpy.context.object; cu=o.data; cu.body=txt
    font=Path('C:/Windows/Fonts/bahnschrift.ttf')
    if font.exists(): cu.font=bpy.data.fonts.get('Bahnschrift') or bpy.data.fonts.load(str(font))
    cu.align_x='CENTER'; cu.align_y='CENTER'; cu.space_character=1.13
    cu.extrude=.0017; cu.bevel_depth=0; cu.bevel_resolution=0; cu.resolution_u=3
    bpy.context.view_layer.update()
    scale=min(width*S/max(o.dimensions.x,.001),maxh*S/max(o.dimensions.y,.001))
    o.scale=(scale,)*3
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    return finish(o,name,slot,0)

def gasket(name,x,z,w,h,d=.45):
    for sx in (-1,1):
        block(name+' stile',x+sx*(w/2-.022),d,z,.044,.082,h,'rubber',.008)
    for sz in (-1,1):
        block(name+' sill',x,d,z+sz*(h/2-.022),w-.088,.082,.044,'rubber',.007)

# Aged bulkhead and recessed sign. One wall-mounted bay; no through door.
block('Rear light trap',0,.035,5.22,11.76,.07,10.44,'rubber',.018)
block('Enamel sign carrier',0,.26,9.62,11.76,.47,1.54,'sign',.055)
prof('Stepped crown',-5.90,5.90,[(.01,10.30),(.58,10.30),(.64,10.36),(.64,10.46),(.60,10.5),(.01,10.5)],'frame',.018)
block('Sign lower brass rule',0,.516,8.95,11.66,.055,.045,'brass',.009)
block('Sign upper brass rule',0,.507,10.26,11.65,.043,.025,'brass',.007)
# Original type is ordinary shop signage; no plot text or branded assets.
typeface('Galleria enamel lettering','GALLERIA',0,.516,9.61,6.05,.92,'cream')
for i in range(3):
    for side in (-1,1):
        xx=side*(3.82+i*.30) - .13
        vs=[(xx-.085,.513,9.34+i*.025),(xx+.045,.513,9.34+i*.025),
            (xx+.31,.513,9.89+i*.025),(xx+.18,.513,9.89+i*.025)]
        # Profile is double-sided through its extruded depth, including narrow edges.
        vs += [(x,d+.022,z) for x,d,z in vs]
        shape('Diagonal brass sign inlay',vs,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'brass',.005)

for name,x,w in [('Limestone left pier',-5.68,.44),('Limestone right pier',5.68,.44)]:
    block(name,x,.28,4.43,w,.54,8.86,'cream',.038)
    block('Brushed pier toe',x,.315,.43,w,.58,.86,'frame',.019)
    block('Pier inlay',x,.559,4.85,.036,.023,7.88,'brass',.006)
# Roller hood with folded front face and toe lip.
prof('Shutter roller hood',-5.44,1.59,[(.075,8.14),(.41,8.14),(.55,8.24),(.6,8.50),(.6,8.79),(.55,8.86),(.075,8.86)],'frame',.026)
block('Rolled bottom of hood',-1.925,.49,8.19,7.01,.10,.068,'brass',.017)
for x in (-5.32,1.49):
    block('Shutter outer guide',x,.30,4.20,.235,.49,8.37,'frame',.025)
    block('Guide return',x,.537,4.20,.105,.075,8.34,'frame',.013)
    block('Guide brush',x+(0.075 if x<0 else -.075),.447,4.15,.04,.055,8.16,'rubber',.006)

def shutter():
    lo,hi=-5.25,1.42; n=29; z0,z1=.29,8.28
    # Each lath has a broad convex face, recessed interlock and rolled lip.
    profile=[(0,.287),(.085,.292),(.14,.339),(.24,.361),(.68,.354),(.87,.339),(.95,.294)]
    xs=np.linspace(lo,hi,5)
    rows=[]
    for j in range(n):
        for t,d in profile:
            z=z0+(j+t)*(z1-z0)/n
            row=[]
            for u,x in enumerate(xs):
                bow=.018*math.sin(math.pi*u/(len(xs)-1))
                dent=.031*math.exp(-((x+2.25)/.78)**2-((z-2.22)/.43)**2)
                row.append((x,d+bow-dent,z-.013*math.sin(math.pi*u/(len(xs)-1))))
            rows.append(row)
    rows.append([(x,.287,z1) for x in xs])
    vs=[p for row in rows for p in row]; faces=[]; w=len(xs)
    for j in range(len(rows)-1):
        for i in range(w-1):
            a=j*w+i
            faces.append((a,a+w,a+w+1,a+1))
    o=shape('Interlocking rolled steel laths',vs,faces,'shutter',0)
    for poly in o.data.polygons: poly.use_smooth=True
    return o
shutter()
block('Locking bottom rail',-1.915,.336,.262,6.70,.21,.27,'frame',.034)
block('Bottom weatherseal',-1.915,.34,.117,6.64,.16,.065,'rubber',.017)
block('Brass latch plate',-1.91,.454,.26,.42,.039,.155,'brass',.019)
block('Latch key slot',-1.91,.477,.26,.027,.012,.075,'rubber',.005)
for x in (-3.77,-.20):
    for dx in (-.19,.19): block('Pull saddle',x+dx,.405,1.07,.087,.14,.105,'frame',.018)
    block('Lift grip',x,.482,1.07,.456,.085,.085,'frame',.027)

# Slim paired display windows. Venetian blinds and the shop-closed card sit
# behind actual alpha-blended panes, and in front of the rear light trap.
block('Window plinth',3.55,.28,.59,3.80,.49,1.05,'sign',.031)
for x in (2.60,4.50):
    block('Inset plinth panel',x,.53,.59,1.65,.029,.65,'frame',.017)
    block('Inset enamel field',x,.548,.59,1.57,.018,.58,'sign',.014)
block('Window bottom rail',3.55,.335,1.16,3.82,.47,.19,'frame',.024)
block('Window head rail',3.55,.30,8.48,3.82,.46,.72,'frame',.025)
for x,w in ((1.70,.19),(3.56,.105),(5.42,.13)):
    block('Window mullion',x,.32,4.81,w,.40,7.58,'frame',.018)
block('Window transom',3.55,.32,6.93,3.77,.40,.114,'frame',.014)
for x,w in ((2.63,1.78),(4.50,1.78)):
    for z,h in ((4.075,5.60),(7.55,1.08)):
        gasket('Glazing bead',x,z,w,h)
        block('Smoked display glass',x,.425,z,w-.073,.024,h-.073,'glass',.006)
    # Vary blind height by one slat between the two display panes.
    for i in range(16 if x<3 else 18):
        z=8.10-i*.207
        prof('Tilted sunblind',x-w/2+.048,x+w/2-.048,
            [(.118,z-.082),(.177,z-.078),(.232,z+.042),(.222,z+.061),(.144,z+.013)],'blind',0)
    for offset in (-.46,.46):
        block('Blind cord',x+offset,.171,6.56,.014,.019,3.2,'rubber',.002)
# Small card with actual enamel lettering protected behind the right pane.
block('Closed card shadow',4.49,.285,4.12,1.36,.035,.54,'rubber',.018)
block('Closed card',4.49,.31,4.12,1.31,.024,.49,'cream',.018)
typeface('Shop card lettering','CLOSED',4.49,.33,4.12,1.14,.39,'sign')
for x in (3.98,5.0):block('Hanging card wire',x,.293,4.53,.012,.012,.37,'brass',.001)
prof('Sloped retail threshold',-5.89,5.89,[(.005,0),(.85,0),(.85,.036),(.70,.11),(.005,.11)],'threshold',.012)
for i in range(4):
    block('Threshold anti-slip groove',-1.92,.487+i*.055,.112,6.68,.019,.008,'rubber',.002)

def prune_collapsed_faces(path):
    """Blender's bevel tessellation can emit collapsed corner triangles.
    Retain the original vertex normals and UVs, and compact the index ranges."""
    import json
    data=path.read_bytes()
    json_length=struct.unpack_from('<I',data,12)[0]
    doc=json.loads(data[20:20+json_length])
    binary=bytearray(data[28+json_length:])
    def array(index, dimensions, dtype):
        a=doc['accessors'][index]
        view=doc['bufferViews'][a['bufferView']]
        size=np.dtype(dtype).itemsize
        start=view.get('byteOffset',0)+a.get('byteOffset',0)
        return np.ndarray((a['count'],dimensions),dtype=dtype,buffer=binary,offset=start,
                          strides=(view.get('byteStride',dimensions*size),size))
    for mesh in doc['meshes']:
        for prim in mesh['primitives']:
            verts=array(prim['attributes']['POSITION'],3,'<f4').astype(np.float64)
            index=prim['indices']
            acc=doc['accessors'][index]
            dtype={5121:'u1',5123:'<u2',5125:'<u4'}[acc['componentType']]
            values=array(index,1,dtype).ravel()
            faces=values.reshape((-1,3))
            va,vb,vc=verts[faces[:,0]],verts[faces[:,1]],verts[faces[:,2]]
            cross=np.cross(vb-va,vc-va)
            keep=np.sum(cross*cross,axis=1)>=1e-23
            result=faces[keep].ravel()
            if result.size==values.size:
                continue
            values[:len(result)]=result
            acc['count']=int(len(result))
            if 'min' in acc: acc['min']=[int(result.min())]
            if 'max' in acc: acc['max']=[int(result.max())]
            print('Removed collapsed triangles from',mesh['name'],int((~keep).sum()))
    meta=json.dumps(doc,separators=(',',':'),ensure_ascii=False).encode('utf-8')
    meta+=b' '*(-len(meta)%4)
    path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(meta)+len(binary))
        +struct.pack('<I4s',len(meta),b'JSON')+meta
        +struct.pack('<I4s',len(binary),b'BIN\x00')+binary)

# Keep separable parts in the Blender source. Join only the two delivery meshes.
from mathutils import Matrix
scene.render.engine='CYCLES'
scene.cycles.samples=18
scene.cycles.use_denoising=True
def export_copy(collection,name):
    duplicates=[]
    for o in collection:
        dup=o.copy(); dup.data=o.data.copy(); scene.collection.objects.link(dup); duplicates.append(dup)
    active(duplicates[0])
    for o in duplicates:o.select_set(True)
    bpy.ops.object.join()
    o=bpy.context.object; o.name=o.data.name=name
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    # Studio standard unit front: glTF -Z. Local origin stays on the floor/back.
    while len(o.data.uv_layers)>1:
        o.data.uv_layers.remove(o.data.uv_layers[-1])
    o.data.transform(Matrix.Rotation(math.pi,4,'Z'))
    o.data.update()
    tri=o.modifiers.new('Export triangulation','TRIANGULATE')
    bpy.ops.object.modifier_apply(modifier=tri.name)
    return o
frame=export_copy(parts,'MallStorefrontBay__Frame')
glass=export_copy(panes,'MallStorefrontBay__Glass')
active(frame);glass.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT/'MallStorefrontBay.glb'),export_format='GLB',
    use_selection=True,export_yup=True,export_tangents=True,export_animations=False)
prune_collapsed_faces(OUT/'MallStorefrontBay.glb')
for o in (frame,glass):
    o.data.calc_loop_triangles()
    print('MALL',o.name,len(o.data.loop_triangles))
    bpy.data.objects.remove(o,do_unlink=True)

def collection(name):
    c=bpy.data.collections.new(name);scene.collection.children.link(c)
    return c
def move(o,group):
    for col in list(o.users_collection):col.objects.unlink(o)
    group.objects.link(o)
geometry=collection('01  Storefront components')
glazing=collection('02  Display glazing')
studio=collection('03  Review lighting and floor')
for o in parts:move(o,geometry)
for o in panes:move(o,glazing)
def area(name,loc,aim,energy,size,color):
    bpy.ops.object.light_add(type='AREA',location=loc); o=bpy.context.object
    o.name=name;o.data.energy=energy;o.data.size=size;o.data.color=color
    o.rotation_euler=(Vector(aim)-o.location).to_track_quat('-Z','Y').to_euler();move(o,studio)
area('Overhead shop light',(-1.9,-2.6,4.8),(0,0,1.1),195,2.5,(1,.86,.68))
area('Atrium fill',(2.7,-3.1,2.7),(0,0,1.35),160,2.7,(.75,.87,1))
area('Sign edge',(.8,-.75,4.6),(0,0,2.1),85,1.7,(1,.87,.69))
scene.world=bpy.data.worlds.new('Concourse fill');scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.28,.31,.32,1)
scene.world.node_tree.nodes['Background'].inputs[1].default_value=.4
def stageblock(name,loc,scale,tone):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object;o.name=name;o.dimensions=scale
    mat=bpy.data.materials.new(name);mat.diffuse_color=(*tone,1);o.data.materials.append(mat);move(o,studio)
stageblock('Charcoal wall behind bay',(0,.14,1.25),(24,.25,8),(.067,.069,.063))
stageblock('Terrazzo review floor',(0,-1.2,-.035),(16,12,.07),(.124,.117,.094))
bpy.ops.object.camera_add(location=(1.1,-6.2,1.80)); cam=bpy.context.object;move(cam,studio)
cam.name='Storefront camera';scene.camera=cam
def position_eye(loc,aim,scale):
    cam.location=loc;cam.rotation_euler=(Vector(aim)-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO';cam.data.ortho_scale=scale
position_eye((1.2,-7,2.00),(0,-.07,1.46),4.35)
scene.render.resolution_x=1024;scene.render.resolution_y=820;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='JPEG';scene.render.image_settings.quality=91
scene.render.filepath=str(OUT/'MallStorefront-review.jpg')
bpy.ops.object.select_all(action='DESELECT')
for area_view in bpy.context.screen.areas:
    if area_view.type=='VIEW_3D':
        sp=area_view.spaces.active
        sp.region_3d.view_perspective='CAMERA';sp.overlay.show_overlays=False
        sp.shading.color_type='TEXTURE'
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'MallStorefrontBay.blend'),compress=True)
# Render the re-imported delivery file so material/UV export failures show up in proof.
for authored in (geometry,glazing):
    authored.hide_render=True
bpy.data.node_groups['glTF Material Output'].name='Retained authoring ORM settings'
old=set(scene.objects)
bpy.ops.import_scene.gltf(filepath=str(OUT/'MallStorefrontBay.glb'))
for o in set(scene.objects)-old:
    if o.parent is None:
        o.matrix_world=Matrix.Rotation(math.pi,4,'Z') @ o.matrix_world
bpy.ops.render.render(write_still=True)
