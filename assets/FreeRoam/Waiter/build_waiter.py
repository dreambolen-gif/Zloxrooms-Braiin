"""Blender 5.3. Run with --python build_waiter.py -- path/to/EntityWaiterHD.glb.
The source GLB supplies the striding legs, tapering abdomen and rib cage."""
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

OUT = Path(__file__).resolve().parent
SRC = Path(sys.argv[sys.argv.index('--') + 1]).resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.samples = 6
sc.cycles.device = 'CPU'
bpy.ops.import_scene.gltf(filepath=str(SRC))
body = next(o for o in sc.objects if '__Body__' in o.name)
for o in list(sc.objects):
    if o != body:
        bpy.data.objects.remove(o, do_unlink=True)


def activate(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def apply(o, modifier):
    activate([o])
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def ease(t):
    t = max(0., min(1., t))
    return t*t*(3.-2.*t)


def pose(p):
    """Open the camera-right elbow and roll the opposite shoulder inward."""
    x, y, z = p
    outer = ease((abs(x)-.15)/.08)
    arm = outer * ease((z-.48)/.10)
    if x > 0:
        x += arm * (.035 + .065*ease((2.18-z)/.47))
        y -= arm * .135*ease((1.94-z)/.72)
        z += arm * .14*ease((2.11-z)/.68)
    else:
        x -= arm * .024*ease((z-1.3)/.5)
        y += arm * .036*ease((2.13-z)/.60)
    return (x,y,z)


# Cut only the old digits and palms. The new palms overlap the wrist cuts.
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.000015)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x)>.23 and v.co.z<1.075], context='VERTS')
for v in bm.verts:
    v.co = pose(v.co)
bm.to_mesh(body.data)
bm.free()
dec = body.modifiers.new('Retain the rib and ankle outline', 'DECIMATE')
dec.ratio = .46
apply(body, dec)
body.name = 'EntityWaiter__Body__Waiter'
head_group, body_group = [], [body]


def finish(obj, kind, group):
    obj.data.materials.clear()
    obj.data.materials.append(mats[kind])
    for poly in obj.data.polygons:
        poly.material_index = 0
        poly.use_smooth = True
    group.append(obj)
    return obj


def pipe(name, path, kind, group, sides=12, level=1):
    """Elliptical ring loft. Each section is x,y,z, lateral radius, depth radius."""
    verts, faces = [], []
    centers = [Vector(s[:3]) for s in path]
    for i, section in enumerate(path):
        tangent = (centers[min(i+1, len(path)-1)] - centers[max(i-1, 0)]).normalized()
        ref = Vector((0.,1.,0.))
        if abs(ref.dot(tangent)) > .94:
            ref = Vector((0.,0.,1.))
        side = tangent.cross(ref).normalized()
        depth = tangent.cross(side).normalized()
        for j in range(sides):
            a = math.tau*j/sides
            p = centers[i] + side*(math.cos(a)*section[3]) + depth*(math.sin(a)*section[4])
            verts.append(tuple(p))
            if i:
                a0 = (i-1)*sides + j
                b0 = (i-1)*sides + (j+1)%sides
                faces.append((a0,b0,b0+sides,a0+sides))
    faces += [tuple(reversed(range(sides))), tuple(range(len(verts)-sides,len(verts)))]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    sc.collection.objects.link(o)
    finish(o, kind, group)
    if level:
        sub = o.modifiers.new('Rolled edges', 'SUBSURF')
        sub.levels = level
        apply(o, sub)
    return o


def hide_mat(name, dark, light, rough, axis):
    # Broad mineral staining sits beneath a finer, lengthwise grain.
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nodes, link = nt.nodes, nt.links.new
    shader = nodes.get('Principled BSDF')
    tex = nodes.new('ShaderNodeTexCoord')
    broad = nodes.new('ShaderNodeTexNoise')
    broad.inputs['Scale'].default_value = 21
    broad.inputs['Detail'].default_value = 3
    link(tex.outputs['Geometry'] if 'Geometry' in tex.outputs else tex.outputs['Object'], broad.inputs['Vector'])
    ramp = nodes.new('ShaderNodeValToRGB')
    for e, c in zip(ramp.color_ramp.elements,(dark,light)):
        e.color = (*c,1)
    link(broad.outputs['Fac'],ramp.inputs[0])
    link(ramp.outputs['Color'],shader.inputs['Base Color'])
    shader.inputs['Roughness'].default_value = rough
    scale = nodes.new('ShaderNodeVectorMath')
    scale.operation = 'MULTIPLY'
    link(tex.outputs['Object'],scale.inputs[0])
    scale.inputs[1].default_value = axis
    fine = nodes.new('ShaderNodeTexNoise')
    fine.inputs['Scale'].default_value = 120
    fine.inputs['Detail'].default_value = 2.2
    link(scale.outputs[0],fine.inputs['Vector'])
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = .30
    bump.inputs['Distance'].default_value = .0009
    link(fine.outputs['Fac'],bump.inputs['Height'])
    link(bump.outputs[0],shader.inputs['Normal'])
    return m


mats = {
    'hide': hide_mat('Soot hide', (.009,.010,.009),(.041,.038,.031),.78,(2.4,2.1,.43)),
    'plate': hide_mat('Smoked carapace', (.017,.016,.013),(.078,.065,.046),.61,(1.4,1.7,.5)),
    'ivory': hide_mat('Worn ochre edge', (.112,.084,.055),(.36,.28,.171),.57,(2.7,1.9,.65)),
    'mask': hide_mat('Waxed mineral mask', (.069,.061,.045),(.24,.212,.157),.58,(2,1.5,.55)),
    'recess': hide_mat('Deep face recess',(.005,.006,.006),(.024,.022,.017),.92,(2,2,.7)),
}
body.data.materials.clear()
body.data.materials.append(mats['hide'])
for p in body.data.polygons:
    p.material_index = 0
    p.use_smooth = True

# Neck meets the back of the head under a set of overlapping nuchal plates.
pipe('Nape',[(0,-.245,2.25,.062,.054),(0,-.28,2.34,.053,.047),
             (.013,-.31,2.46,.048,.045),(.02,-.315,2.53,.057,.045)],'hide',body_group)
for i in range(4):
    z = 2.22+i*.053
    y = -.205-i*.026
    pipe('Nuchal scute',[(0,y,z-.018,.022,.016),(0,y-.006,z,.048-i*.005,.032),
         (0,y-.01,z+.028,.032,.020)],'plate',body_group)

# Angular shoulder mantles lap onto the torso; a sliver of background survives at the armpit.
for s in (-1,1):
    def shoulder(p):
        x,y,z,a,b=p
        return (*pose((s*x,y,z)),a,b)
    pipe('Scapular mantle',[shoulder(p) for p in [
        (.024,-.125,2.22,.036,.04),(.085,-.13,2.225,.072,.059),(.153,-.14,2.247,.071,.060),
        (.197,-.139,2.231,.070,.052),(.233,-.126,2.18,.049,.040),(.25,-.12,2.103,.029,.026),
        (.248,-.105,2.041,.006,.008)]], 'plate',body_group,14)
    for i in range(2):
        pipe('Mantle rolled edge',[shoulder(p) for p in [
          (.031,-.181+i*.02,2.19+i*.038,.010,.008),(.100,-.203+i*.016,2.20+i*.035,.013,.010),
          (.176,-.207+i*.024,2.222+i*.036,.015,.010),(.22,-.18+i*.01,2.17+i*.038,.007,.006)]],
          'plate' if i==0 else 'hide',body_group,8)
    # Hands attach to the cut wrist. Forefinger and thumb oppose one another.
    wrist = Vector(pose((s*.363,-.175,1.10)))
    reach = s>0
    def hand(u,v,z,ra,rb):
        return (*(wrist+Vector((s*u,v,z))),ra,rb)
    pipe('Metacarpus',[hand(0,0,.035,.022,.025),hand(.004,-.006,-.008,.028,.029),
         hand(.013,-.017,-.055,.049,.029),hand(.025,-.030,-.12,.066,.024),
         hand(.032,-.032,-.150,.054,.021)],'hide',body_group,12)
    for i,(offset,length) in enumerate([(-.035,.264),(-.009,.335),(.018,.308),(.045,.24)]):
        spread = (i-1.5)*(.025 if reach else .016)
        curl = (.13 if reach else .09) + .013*math.sin(i)
        x0=.026+offset
        pth=[hand(x0*.75,-.043,-.061,.010,.009),hand(x0,-.055,-.115,.016,.013),
             hand(x0+spread*.14,-.045,-.158,.014,.012),hand(x0+spread*.65,-.056,-.132-length*.37,.0105,.011),
             hand(x0+spread,-.04-curl*.31,-.13-length*.51,.013,.012),
             hand(x0+spread*1.27,-.03-curl*.83,-.13-length*.82,.009,.010),
             hand(x0+spread*1.25,-.03-curl,-.13-length*.87,.011,.009)]
        pipe('Finger %d'%i,pth,'plate',body_group,8)
        nail_base=tuple((a*.25+b*.75) if n<3 else b*1.13 for n,(a,b) in enumerate(zip(pth[-2],pth[-1])))
        pipe('Nail %d'%i,[nail_base,hand(x0+spread*1.20,-.03-curl*1.20,-.13-length*.97,.007,.006),
             hand(x0+spread*1.06,-.03-curl*1.42,-.13-length,.001,.001)],'ivory',body_group,8)
    thumb=[hand(-.018,-.011,-.057,.020,.017),hand(-.066,-.026,-.095,.016,.018),
           hand(-.092,-.057,-.127,.019,.017),hand(-.106,-.091,-.18,.012,.012)]
    pipe('Opposing thumb',thumb,'plate',body_group,10)
    thumb_base=tuple((a*.22+b*.78) if n<3 else b*1.12 for n,(a,b) in enumerate(zip(thumb[-2],thumb[-1])))
    pipe('Thumb tip',[thumb_base,hand(-.100,-.121,-.208,.008,.008),
        hand(-.082,-.149,-.227,.001,.001)],'ivory',body_group,8)

# Elongated, canted, eyeless face. The brow overhangs a continuous dark recess.
# Two long cheek bows meet under the chin with an open window on each side.
def face(x,y,z,a,b):
    tilt=.14
    return (.012+x*math.cos(tilt)-(z-2.42)*math.sin(tilt),y,
            2.42+x*math.sin(tilt)+(z-2.42)*math.cos(tilt),a,b)
def facial(name,pts,kind,sides=14):
    return pipe(name,[face(*p) for p in pts],kind,head_group,sides)

facial('Deep face housing',[(0,-.335,2.325,.024,.025),(0,-.347,2.388,.059,.046),
       (0,-.350,2.47,.075,.069),(0,-.327,2.554,.080,.073),(0,-.30,2.61,.045,.04)],'recess',18)
crown=facial('Crown shell',[(0,-.358,2.492,.063,.062),(0,-.357,2.504,.105,.083),
       (0,-.341,2.535,.124,.099),(0,-.316,2.597,.128,.103),(0,-.276,2.654,.096,.087),
       (0,-.253,2.687,.052,.046),(0,-.249,2.696,.013,.013)],'mask',22)
for s in (-1,1):
    def mirror(p):
        x,y,z,a,b=p
        return (s*x,y,z,a,b)
    facial('Rolled supraorbital lip',[mirror(p) for p in [(0,-.438,2.522,.018,.015),
       (.045,-.439,2.52,.024,.018),(.092,-.407,2.528,.026,.023),(.108,-.358,2.553,.015,.016),
       (.105,-.306,2.58,.005,.007)]],'mask',12)
    facial('Malar arch',[mirror(p) for p in [(.094,-.338,2.548,.030,.030),(.107,-.35,2.505,.027,.026),
       (.093,-.37,2.451,.020,.019),(.067,-.398,2.396,.016,.016),(.042,-.425,2.357,.013,.013),
       (.012,-.444,2.33,.016,.014),(0,-.444,2.334,.009,.009)]],'mask',12)
    facial('Temple flange',[mirror(p) for p in [(.076,-.28,2.555,.019,.019),(.089,-.30,2.502,.018,.014),
       (.081,-.318,2.46,.015,.014),(.069,-.318,2.422,.006,.005)]],'plate',10)
    facial('Temple seam',[mirror(p) for p in [(.042,-.247,2.675,.005,.005),(.077,-.269,2.655,.009,.008),
       (.111,-.305,2.615,.008,.007),(.117,-.334,2.58,.007,.006)]],'plate',8)
facial('Chin keel',[(0,-.425,2.378,.021,.020),(0,-.441,2.346,.024,.023),
        (0,-.441,2.322,.017,.014),(0,-.432,2.314,.006,.005)],'plate',12)


# Trace narrow mineral fracture lines on the actual curved shell, then let a
# neighboring worn edge catch grazing light. The off-centre fork stays subtle.
from mathutils.bvhtree import BVHTree
tree=BVHTree.FromPolygons([v.co for v in crown.data.vertices],
                         [p.vertices[:] for p in crown.data.polygons])
fractures=[
    [(.030,2.52),(.035,2.544),(.023,2.558),(.031,2.582),(.021,2.595),(.033,2.622),(.024,2.648),(.026,2.665)],
    [(.030,2.582),(.050,2.59),(.056,2.608),(.074,2.621)],
    [(-.092,2.547),(-.076,2.562),(-.075,2.578),(-.066,2.592)],
]
for j,fracture in enumerate(fractures):
    line=[]
    for i,(x,z) in enumerate(fracture):
        q=face(x,0,z,0,0)
        hit,normal,_,_=tree.ray_cast(Vector((q[0],-.75,q[2])),Vector((0,1,0)))
        if hit is None:
            continue
        r=.0012 if i in (0,len(fracture)-1) else (.0030 if j==0 else .0022)
        line.append((hit.x,hit.y-.0004,hit.z,r,r*.66))
    if len(line)>2:
        pipe('Patina inside crown seam',line,'plate',head_group,6)
        lip=[(x-.002,y-.0008,z,r*.60,r*.50) for x,y,z,r,_ in line]
        pipe('Worn lip along seam',lip,'ivory',head_group,6)
for i in range(4):
    z=2.391+i*.023
    width=.035+i*.007
    facial('Transverse throat fold',[(-width,-.389,z+.008,.002,.003),
         (-width*.5,-.403-i*.003,z+.002,.005,.005),(0,-.406-i*.002,z,.006,.005),
         (width*.65,-.401-i*.002,z+.002,.004,.004),(width,-.393,z+.005,.002,.002)],
         'recess',8)
def join(group,name):
    activate(group)
    bpy.ops.object.join()
    o=bpy.context.object
    o.name=o.data.name=name
    return o
head=join(head_group,'EntityWaiter__Head__Waiter')
body=join(body_group,'EntityWaiter__Body__Waiter')
actors=[body,head]
for piece, ratio in [(body,.69),(head,.64)]:
    skin_lod=piece.modifiers.new('Mobile silhouette mesh','DECIMATE')
    skin_lod.ratio=ratio
    apply(piece,skin_lod)
# Distinct meshes share one material and non-overlapping atlas.
points=[v.co for o in actors for v in o.data.vertices]
z0=min(p.z for p in points)
height=max(p.z for p in points)-z0
for o in actors:
    for v in o.data.vertices:
        # Keep the original maximum hand reach inside the kit footprint. Draw the
        # raised arm back at the shoulder while preserving its separated fingertips.
        x,y,z = v.co
        v.co.x = x - .12615*ease((x-.17)/.31) + .00947*ease((-x-.20)/.23)
        v.co.y = y + .0913*ease((-y-.22)/.24)*ease((1.9-z)/.38)
        v.co.z=(z-z0)*2.6992/height
activate(actors)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(angle_limit=math.radians(63),island_margin=.0015)
bpy.ops.uv.pack_islands(rotate=True,margin=.0026,margin_method='FRACTION',shape_method='CONVEX')
bpy.ops.object.mode_set(mode='OBJECT')
for o in actors:
    tri=o.modifiers.new('Tangent-stable triangles','TRIANGULATE')
    apply(o,tri)
activate(actors)
sc.render.bake.margin=8
sc.render.bake.use_selected_to_active=False
sc.render.bake.use_clear=True
def bake(label,kind):
    img=bpy.data.images.new(label,1024,1024,alpha=False)
    if kind!='DIFFUSE':
        img.colorspace_settings.name='Non-Color'
    for m in mats.values():
        target=m.node_tree.nodes.new('ShaderNodeTexImage')
        target.image=img
        m.node_tree.nodes.active=target
    bpy.ops.object.bake(type=kind,pass_filter={'COLOR'} if kind=='DIFFUSE' else set())
    return img
def save(img):
    img.filepath_raw=str(OUT/(img.name+'.png'))
    img.file_format='PNG'
    img.save()
def pixels(img):
    p=np.empty(1024*1024*4,dtype=np.float32)
    img.pixels.foreach_get(p)
    return p.reshape(-1,4)
color=bake('Waiter_Color','DIFFUSE')
normal=bake('Waiter_Normal','NORMAL')
rough=bake('Roughness bake','ROUGHNESS')
ao=bake('Local occlusion','AO')
orm=bpy.data.images.new('Waiter_ORM',1024,1024,alpha=False)
orm.colorspace_settings.name='Non-Color'
packed=np.ones((1024*1024,4),dtype=np.float32)
packed[:,0]=pixels(ao)[:,0]
packed[:,1]=pixels(rough)[:,0]
packed[:,2]=0
orm.pixels.foreach_set(packed.ravel())
for img in (color,normal,orm):
    save(img)

m=bpy.data.materials.new('Waiter')
m.use_nodes=True
nt=m.node_tree
shader=nt.nodes.get('Principled BSDF')
def tex(image):
    n=nt.nodes.new('ShaderNodeTexImage')
    n.image=image
    return n.outputs['Color']
nt.links.new(tex(color),shader.inputs['Base Color'])
normal_map=nt.nodes.new('ShaderNodeNormalMap')
nt.links.new(tex(normal),normal_map.inputs['Color'])
nt.links.new(normal_map.outputs[0],shader.inputs['Normal'])
split=nt.nodes.new('ShaderNodeSeparateColor')
nt.links.new(tex(orm),split.inputs[0])
nt.links.new(split.outputs['Green'],shader.inputs['Roughness'])
nt.links.new(split.outputs['Blue'],shader.inputs['Metallic'])
group=bpy.data.node_groups.new('glTF Material Output','ShaderNodeTree')
group.interface.new_socket(name='Occlusion',in_out='INPUT',socket_type='NodeSocketFloat')
out=nt.nodes.new('ShaderNodeGroup')
out.node_tree=group
nt.links.new(split.outputs['Red'],out.inputs['Occlusion'])
for o in actors:
    o.data.materials.clear()
    o.data.materials.append(m)
    for poly in o.data.polygons:
        poly.material_index=0
    print('FINISHED',o.name,len(o.data.polygons))
activate(actors)
bpy.ops.export_scene.gltf(filepath=str(OUT/'EntityWaiter.glb'),export_format='GLB',use_selection=True,
    export_yup=True,export_tangents=True,export_animations=False)


# Authoring file opens on the completed figure; the same graph drives both pieces.
for node in nt.nodes:
    if node.type=='TEX_IMAGE':
        node.location=(-650,{'Waiter_Color':320,'Waiter_Normal':0,'Waiter_ORM':-300}[node.image.name])
    elif node.type=='NORMAL_MAP':
        node.location=(-320,0)
    elif node.type=='SEPARATE_COLOR':
        node.location=(-320,-290)
    elif node.type=='GROUP':
        node.location=(20,-410)
    elif node.type=='BSDF_PRINCIPLED':
        node.location=(0,300)
    elif node.type=='OUTPUT_MATERIAL':
        node.location=(330,300)
for img in (normal,color,orm):
    img.pack()
    img.filepath='//'+img.name+'.png'
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        space=area.spaces.active
        space.region_3d.view_rotation=Vector((-.28,1,-.06)).to_track_quat('-Z','Y')
        space.region_3d.view_distance=4.7
        space.region_3d.view_location=(0,-.09,1.35)
        space.shading.color_type='TEXTURE'
        space.overlay.show_overlays=False
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'EntityWaiter.blend'),compress=True)



