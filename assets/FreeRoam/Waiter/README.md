# The Waiter

The remodel retains the source figure’s striding lower body and exposed rib cage. A canted mineral shell and two cheek arches replace the twig crown and teeth. Layered shoulders connect the neck to the long arms. The hands have opposed thumbs, separated knuckles and curved nails.

[Blender before/after and detail views](../../../audit/freeroam/images/waiter-blender-comparison.jpg)

| GLB check | Original | Revised |
|---|---:|---:|
| Drawn triangles | 28,514 | 16,940 |
| Mesh primitives | 4, including pivot marker | 2 |
| Materials | 3 | 1 |
| Embedded textures | 4 | 3 |
| Height above foot plane | 9.64 studs | 9.64 studs |

## Studio kit

Import `EntityWaiter.glb` with the same unit conversion as the original kit (0.28 metres per stud). Use the authored origin between the feet and face the same direction as the old kit. Both exported meshes have identity node transforms with their origins on that foot plane. An importer that recentres individual meshes must preserve each mesh’s relative placement.

Under `ServerStorage.FreeRunPropKit.Modules.EntityWaiter`, name the two direct MeshParts `Body` and `Head`. The expected visual bounds are 3.312 studs wide, 9.640 high and 2.746 deep. Head height in Blender spans 2.307–2.699 metres. Use Box collision fidelity on both visual meshes. Director creates the movement root, offsets the cloned kit from its foot pivot, and welds every visual BasePart with collision disabled. The original and revised assets use rigid movement.

The GLB embeds one shared set of three 1024-square PNGs. `Waiter_Color` uses sRGB. `Waiter_Normal` is a tangent-space normal map. `Waiter_ORM` stores ambient occlusion in red, roughness in green and metalness in blue. For importers with individual grayscale slots, extract the green channel for roughness. Metalness is zero throughout.

## Source and checks

`EntityWaiter.blend` opens with both meshes and all three packed images. Rebuild with Blender 5.3 and the original project asset.

```text
blender -b --python build_waiter.py -- path/to/EntityWaiterHD.glb
```

Original project source: `FreeRunBlender/waiter_hifi.py` and `FreeRunBlender/out/EntityWaiterHD.glb`. Source GLB SHA-256 `DA2EE1412BB45E2C0FC8ED4F9030EC86C9511E2138998237A32872AB6C1A57C0`.

Blender re-imported the exported GLB with 11,954 body triangles and 4,986 head triangles, zero degenerate triangles and zero degenerate UV faces. Both meshes have normals, tangents and UVs within the unit square. The GLB inspection detected base color, tangent normal, roughness/metalness and occlusion textures. Movement, contact and in-game shading require a Studio Play check.
