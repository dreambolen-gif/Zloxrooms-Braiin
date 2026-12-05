"""Blender 5.3. Run blender -b --python build.py to rebuild the Free Roam ceiling kit."""

from pathlib import Path
import struct
import zlib

import bpy
import numpy as np
from mathutils import Vector


OUT = Path(__file__).resolve().parent
CELL = 12 * .28
PITCH = .60
HALF_TEE = .012
SHOULDER = .002
ATLAS = 1024


def png(path, data):
    data = np.ascontiguousarray(np.uint8(np.clip(data, 0, 255)))
    height, width, _ = data.shape

    def chunk(name, payload):
        return (struct.pack(">I", len(payload)) + name + payload
                + struct.pack(">I", zlib.crc32(name + payload) & 0xffffffff))

    scanlines = b"".join(b"\0" + row.tobytes() for row in data)
    path.write_bytes(b"\x89PNG\r\n\x1a\n"
                     + chunk(b"IHDR", struct.pack(">2I5B", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(scanlines, level=8))
                     + chunk(b"IEND", b""))


def make_maps():
    rng = np.random.default_rng(1847)
    y, x = np.mgrid[:ATLAS, :ATLAS]

    def cloud(count):
        lattice = rng.normal(size=(count + 1, count + 1))
        u, v = x * count / ATLAS, y * count / ATLAS
        ix, iy = u.astype(int), v.astype(int)
        u, v = u - ix, v - iy
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        return ((1 - v) * ((1 - u) * lattice[iy, ix] + u * lattice[iy, ix + 1])
                + v * ((1 - u) * lattice[iy + 1, ix] + u * lattice[iy + 1, ix + 1]))

    fibre = rng.normal(size=x.shape)
    mottling = cloud(10) * 1.9 + cloud(43) * 1.3
    pores = np.zeros(x.shape)
    # Fissures follow short irregular paths characteristic of pressed mineral-fibre panels.
    cx = rng.integers(0, ATLAS, 22000)
    cy = rng.integers(0, ATLAS, cx.size)
    ux, uy = rng.normal(size=(2, cx.size))
    strength = rng.uniform(.3, 1, cx.size)
    length = rng.integers(1, 8, cx.size)
    for step in range(7):
        take = length > step
        px = (cx + np.rint(step * ux + rng.normal(0, .45, cx.size)).astype(int)) % ATLAS
        py = (cy + np.rint(step * uy + rng.normal(0, .45, cy.size)).astype(int)) % ATLAS
        np.maximum.at(pores, (py[take], px[take]), strength[take])
    relief = fibre * .12 - pores
    shade = mottling + fibre * 3 - pores * 33
    colour = np.stack([198 + shade, 194 + shade, 180 + shade], axis=-1)
    rough = np.clip(.86 + fibre * .014 + pores * .06, 0, 1)
    metal = np.zeros_like(rough)
    # Reserve an atlas strip for the slightly worn, warm grey powder-coated T flanges.
    steel = x >= 866
    wear = np.maximum(0, cloud(68) - 1.2)
    rail = fibre * 1.3 + mottling * .5 - wear * 6
    for channel, base in enumerate((149, 149, 139)):
        colour[:, :, channel][steel] = (base + rail)[steel]
    relief[steel] = (fibre * .028 + wear * .07)[steel]
    rough[steel] = np.clip((.58 + mottling * .005 + wear * .08)[steel], .45, .85)
    metal[steel] = .07
    ny, nx = np.gradient(relief)
    normal = np.stack([-nx * .37, ny * .37, np.ones_like(ny)], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    ao = 1 - np.where(steel, 0, pores * .14)
    png(OUT / "Ceiling_Color.png", colour)
    png(OUT / "Ceiling_Normal.png", (normal * .5 + .5) * 255)
    png(OUT / "Ceiling_ORM.png", np.stack([ao, rough, metal], axis=-1) * 255)


def material():
    mat = bpy.data.materials.new("Acoustic tile and enamel T rail")
    mat.use_nodes = True
    nodes, link = mat.node_tree.nodes, mat.node_tree.links.new
    shader = nodes.get("Principled BSDF")

    def tex(kind, linear=False):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(OUT / f"Ceiling_{kind}.png"))
        if linear:
            node.image.colorspace_settings.name = "Non-Color"
        return node

    link(tex("Color").outputs["Color"], shader.inputs["Base Color"])
    normals = nodes.new("ShaderNodeNormalMap")
    link(tex("Normal", True).outputs["Color"], normals.inputs["Color"])
    link(normals.outputs["Normal"], shader.inputs["Normal"])
    orm = tex("ORM", True)
    separate = nodes.new("ShaderNodeSeparateColor")
    link(orm.outputs["Color"], separate.inputs["Color"])
    link(separate.outputs["Green"], shader.inputs["Roughness"])
    link(separate.outputs["Blue"], shader.inputs["Metallic"])
    # Recognized by the glTF exporter for the occlusion channel.
    group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    group.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    output = nodes.new("ShaderNodeGroup")
    output.node_tree = group
    link(separate.outputs["Red"], output.inputs["Occlusion"])
    return mat


def rail_lines(cells):
    return [CELL * i + j * PITCH for i in range(cells) for j in range(6)] + [cells * CELL]


def make_module(width, depth, mat):
    xs, ys = rail_lines(width), rail_lines(depth)
    verts, faces, uv = [], [], []
    vertex_cache = {}

    def face(coords, texcoords):
        indices = []
        for x, y, z in coords:
            point = (round(x - width * CELL / 2, 7), round(y - depth * CELL / 2, 7), z)
            if point not in vertex_cache:
                vertex_cache[point] = len(verts)
                verts.append(point)
            indices.append(vertex_cache[point])
        faces.append(tuple(reversed(indices)))  # visible ceiling face points down
        uv.extend(reversed(texcoords))

    # A single face carries two adjacent tiles' worth of fibre. The cross flange covers their joint.
    for row in range(0, len(ys) - 1, 2):
        y0, y1 = ys[row], ys[row + 2]
        for col, (x0, x1) in enumerate(zip(xs, xs[1:])):
            tile = (row // 2 + col) % 2
            u, v = .012 + tile * .413, .018
            du, dv = .394 * (x1 - x0) / PITCH, .468 * (y1 - y0) / PITCH
            face([(x0, y0, -.003), (x1, y0, -.003), (x1, y1, -.003), (x0, y1, -.003)],
                 [(u, v), (u + du, v), (u + du, v + dv), (u, v + dv)])

    def tee(center, limit, span, along_y):
        start, end = 0, span
        # The cross-tee flange tucks 2 mm behind the main runner at each joint.
        front = -.023 if along_y else -.021
        profile = [(-HALF_TEE, -.004), (-HALF_TEE + SHOULDER, front),
                   (HALF_TEE - SHOULDER, front), (HALF_TEE, -.004)]
        for (d0, h0), (d1, h1) in zip(profile, profile[1:]):
            a, b = max(0, center + d0), min(limit, center + d1)
            if b <= a:
                continue
            if along_y:
                coords = [(a, start, h0), (b, start, h1), (b, end, h1), (a, end, h0)]
            else:
                coords = [(start, a, h0), (end, a, h0), (end, b, h1), (start, b, h1)]
            face(coords, [(.864, .02), (.981, .02), (.981, .96), (.864, .96)])

    # Each direction uses continuous strips. Outer rails are half-width,
    # so adjacent kit sections share a single 24 mm flange without overlapping faces.
    for x in xs:
        tee(x, xs[-1], ys[-1], True)
    for y in ys:
        tee(y, ys[-1], xs[-1], False)
    name = f"L0Acoustic{width}x{depth}"
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    layer = mesh.uv_layers.new(name="CeilingAtlas")
    layer.data.foreach_set("uv", np.array(uv, dtype="f").ravel())
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    # Contact-sheet placement is only for the source scene. The mesh origin stays centered.
    obj.location = (width * 16, depth * 16, 0)
    triangles = sum(len(p.vertices) - 2 for p in mesh.polygons)
    assert triangles <= 1344  # triangle count of one legacy stretched grid
    return obj


def render_sample():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 900, 530
    scene.render.resolution_percentage = 100
    world = bpy.data.worlds.new("Ceiling inspection")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = .22
    scene.world = world
    obj = bpy.data.objects["L0Acoustic2x3"]
    origin = obj.location.copy()
    camera_data = bpy.data.cameras.new("Inspection lens")
    camera = bpy.data.objects.new("Inspection camera", camera_data)
    scene.collection.objects.link(camera)
    camera.location = origin + Vector((.9, -2.3, -1.85))
    camera.rotation_euler = (origin + Vector((-.2, .4, 0)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera_data.lens = 42
    scene.camera = camera
    for name, position, energy, size, color in [
        ("Raking light", (-2.3, 0, -1.2), 95, 1.3, (1, .88, .70)),
        ("Reflected fill", (1.6, -2.3, -2), 62, 3.4, (.82, .9, 1)),
    ]:
        lamp = bpy.data.lights.new(name, "AREA")
        lamp.energy, lamp.shape, lamp.size, lamp.color = energy, "DISK", size, color
        light = bpy.data.objects.new(name, lamp)
        scene.collection.objects.link(light)
        light.location = origin + Vector(position)
        light.rotation_euler = (origin - light.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 94
    scene.render.filepath = str(OUT / "after-blender.jpg")
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_maps()
    mat = material()
    for width in range(1, 5):
        for depth in range(1, 5):
            make_module(width, depth, mat)
    bpy.ops.file.pack_all()
    bpy.ops.export_scene.gltf(filepath=str(OUT / "L0AcousticCeilingKit.glb"),
                              export_format="GLB", export_yup=True, export_tangents=True)
    render_sample()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "L0AcousticCeilingKit.blend"))


if __name__ == "__main__":
    main()
