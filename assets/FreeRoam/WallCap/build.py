"""Repaint the original Blender guard. Run blender -b --python build.py -- /path/to/L0WallCap.glb."""
from pathlib import Path
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Vector


OUT = Path(__file__).resolve().parent
SIZE = 1024


def save_map(kind, data):
    image = np.ascontiguousarray(np.uint8(np.clip(data, 0, 255)))
    def chunk(name, payload):
        return struct.pack(">I", len(payload)) + name + payload + struct.pack(">I", zlib.crc32(name + payload))
    pixels = b"".join(b"\0" + row.tobytes() for row in image)
    (OUT / f"WallCap_{kind}.png").write_bytes(b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">2I5B", SIZE, SIZE, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(pixels, 8)) + chunk(b"IEND", b""))


def make_maps():
    rng = np.random.default_rng(3104)
    yy, xx = np.mgrid[:SIZE, :SIZE]
    u, v = xx / SIZE, (SIZE - yy - 1) / SIZE
    grit = rng.normal(size=(SIZE, SIZE))

    def noise(count):
        grid = rng.normal(size=(count + 1, count + 1))
        x, y = u * count, v * count
        i, j = x.astype(int), y.astype(int)
        x, y = x - i, y - j
        x, y = x * x * (3 - 2 * x), y * y * (3 - 2 * y)
        return ((1 - y) * (grid[j,i] * (1 - x) + grid[j,i+1] * x)
                + y * (grid[j+1,i] * (1 - x) + grid[j+1,i+1] * x))

    age = noise(9) + .55 * noise(44)
    flecks = .8 * noise(179) + .3 * grit
    edge = np.minimum.reduce([abs(u - a) for a in [.012, .145, .162, .838, .855, .988]])
    lower = np.exp(-((v - .11) / .11) ** 2)
    rub = np.exp(-((v - .33) / .065) ** 2)
    edge_wear = np.exp(-(edge / (.003 + .003 * lower)) ** 2)
    through = np.clip((edge_wear * (1.4 + lower * .7) + flecks * .45 - 1.15) * 2, 0, 1)
    scuffs = np.zeros_like(age)
    # Short horizontal trolley rubs low on the guard; uneven, feathered and localized.
    for _ in range(23):
        cx, cy = rng.uniform(.14,.86), rng.uniform(.04,.30)
        span = rng.uniform(.018,.102)
        dx = (u - cx) / span
        line = cy + dx * rng.uniform(-.0025,.0025)
        ridge = np.maximum(0, 1 - np.abs(v - line) / rng.uniform(.0006,.002))
        scuffs = np.maximum(scuffs, ridge * np.maximum(0, 1 - dx * dx) * rng.uniform(.2,.85))
    grime = np.clip(lower * (.55 + .19 * age) + rub * .14, 0, 1)
    shade = age * 1.65 + grit * 1.05 - grime * 11 - scuffs * 27
    paint = np.stack([154 + shade, 145 + shade, 122 + shade], axis=-1)
    bare = np.stack([120 + flecks * 12, 118 + flecks * 11, 112 + flecks * 9], axis=-1)
    save_map("Color", paint * (1 - through[:,:,None]) + bare * through[:,:,None])
    rough = np.clip(.65 + age * .024 - rub * .10 - through * .19 + grime * .08, .37, .90)
    metal = .025 + .79 * through
    h = grit * .019 - scuffs * .30 - through * .34
    gy, gx = np.gradient(h)
    normals = np.stack([-gx, gy, np.ones_like(gx)], axis=-1)
    normals /= np.linalg.norm(normals, axis=-1, keepdims=True)
    save_map("Normal", (normals * .5 + .5) * 255)
    save_map("ORM", np.stack([1 - grime * .035, rough, metal], axis=-1) * 255)


def new_finish():
    mat = bpy.data.materials.new("Aged painted guard")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    def texture(kind):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(OUT / f"WallCap_{kind}.png"))
        if kind != "Color": node.image.colorspace_settings.name = "Non-Color"
        return node
    links.new(texture("Color").outputs[0], shader.inputs["Base Color"])
    n = nodes.new("ShaderNodeNormalMap")
    links.new(texture("Normal").outputs[0], n.inputs["Color"])
    links.new(n.outputs[0], shader.inputs["Normal"])
    separate = nodes.new("ShaderNodeSeparateColor")
    links.new(texture("ORM").outputs[0], separate.inputs[0])
    links.new(separate.outputs["Green"], shader.inputs["Roughness"])
    links.new(separate.outputs["Blue"], shader.inputs["Metallic"])
    a = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    a.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    output = nodes.new("ShaderNodeGroup")
    output.node_tree = a
    links.new(separate.outputs["Red"], output.inputs["Occlusion"])
    return mat


def unwrap(obj):
    mesh = obj.data
    layer = mesh.uv_layers.active or mesh.uv_layers.new()
    for face in mesh.polygons:
        n = face.normal
        for index in face.loop_indices:
            x, y, z = mesh.vertices[mesh.loops[index].vertex_index].co
            if abs(n.z) > max(abs(n.y), abs(n.x)):
                u = .162 + .676 * (x + .146) / .292
                v = (.005 if n.z < 0 else .980) + .014 * (y + .003) / .053
            elif abs(n.x) > abs(n.y):
                u = (.012 if n.x < 0 else .855) + .133 * (y + .003) / .053
                v = .025 + .95 * z
            else:
                u = .162 + .676 * (x + .146) / .292
                v = .025 + .95 * z
            layer.data[index].uv = (u, v)


def inspection_scene(obj):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 18
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 640, 760
    scene.render.resolution_percentage = 100
    world = bpy.data.worlds.new("Inspection fill")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.12,.14,.16,1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .46
    scene.world = world
    camdata = bpy.data.cameras.new("Lens")
    cam = bpy.data.objects.new("Inspection camera", camdata)
    scene.collection.objects.link(cam)
    cam.location = (.85,-1.52,.47)
    cam.rotation_euler = (Vector((0,.02,.62)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    camdata.lens = 43
    scene.camera = cam
    for pos,power,size,color in [((-1,-1.25,2.2),100,1.6,(1,.91,.78)), ((1.5,.2,1.3),64,2,(.77,.86,1))]:
        data = bpy.data.lights.new("Area", "AREA")
        data.energy, data.size, data.color = power, size, color
        lamp = bpy.data.objects.new("Inspection light", data)
        scene.collection.objects.link(lamp)
        lamp.location = pos
        lamp.rotation_euler = (Vector((0,0,.5)) - lamp.location).to_track_quat("-Z", "Y").to_euler()
    # Camera-only comparison at the height of a typical 12-stud door guard.
    obj.scale.z = 3.36
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 94
    return scene


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(Path(sys.argv[-1])))
    obj = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    obj.name = obj.data.name = "WallCap"
    make_maps()
    scene = inspection_scene(obj)
    scene.render.filepath = str(OUT / "before-blender.jpg")
    bpy.ops.render.render(write_still=True)
    unwrap(obj)
    obj.data.materials.clear()
    obj.data.materials.append(new_finish())
    scene.render.filepath = str(OUT / "after-blender.jpg")
    bpy.ops.render.render(write_still=True)
    obj.scale.z = 1
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.file.pack_all()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "L0WallCap.blend"))
    bpy.ops.export_scene.gltf(filepath=str(OUT / "L0WallCap.glb"), export_format="GLB",
                              use_selection=True, export_tangents=True)


if __name__ == "__main__":
    main()
