# Free Roam • Level 0 hall audit

**Seed 1847. FreeRoam, place 70651096295101. Audit only.** Studio reproduced the hub chair backs through the tabletop, raised bars across the beds, and repeated teddy-and-shoe scenes. The main halls already have patterned wallpaper, carpet, trims and recessed fixtures worth keeping. Start with the furniture before replacing the hallway kit.

![Level 0 key art beside Edit and Play views of the same Free Roam hall](freeroam/images/key-art-comparison.jpg)

## Fix first

Paths below start at `Workspace.FreeRunWorld.Chunks` in Play. Coordinates are studs. Repeated names share an Explorer path, so use the coordinates to pick the right instance.

| Rank | What showed up | Where | Smallest fix to test |
|---|---|---|---|
| High 1 | Both chair backs rise through the outer ends of the hub tabletop. The seating looks fused from spawn. | `0:0.L0Table` at (64, 1.48, 48). The two `L0PlainChair` centers are at X 60.6 and 67.4, Z 48. [Edit](freeroam/images/edit-table-detail.jpg) · [Play](freeroam/images/play-table-detail.jpg) | Move chair anchors along X until the backs clear the tabletop. Keep the existing kit first. Check all four sides and walk the aisle. See [Builder.station](../FreeRoam/ServerScriptService/FreeRun/Builder.luau#L382). |
| High 2 | The residential beds show raised crossbars across the sleeping surface. This repeats through the ward. | `5:-5.AsylumBed` at (1010.80, 1.73, −892.60). [Edit](freeroam/images/edit-bed-inspect.jpg) · [Play](freeroam/images/play-bed-inspect.jpg) | Open the existing AsylumBed.glb in Blender. Identify the mattress, rails and frame, put the frame below the sleeping surface, then check the pillow and teddy placement. Retain the footprint and foot pivot. The exact source of the inverted-looking surface is not verified. |
| High 3 | The built-in clipping test skips any pair sharing a parent. The table and both chairs sit directly under the same chunk. These overlaps can survive a green test. | [Tests.clipping, line 214](../FreeRoam/ServerScriptService/FreeRun/Tests.luau#L214), `0:0` | Skip internal pieces only when they belong to the same prop assembly. Retest the two chair positions as regression cases. |
| Medium 4 | Six nearby pairs of matching teddy-and-shoe scenes face opposite directions across clear lines between their bear positions, in the nine sampled chunks. One maze chunk contains 52 teddy-and-shoe placements. | `7:3.L0Teddy` at (1374, 1.00, 613.70) and (1386, 1.00, 622.30), 14.76 studs apart. All six pairs are counted in the metadata. [Dressing](../FreeRoam/ServerScriptService/FreeRun/Dressing.luau#L147) | Reserve a short stretch of hall for each distinctive prop group. Check adjacent rooms and boundary cells using the seed. Leave some walls empty. Test the two coordinates in both build orders. |
| Medium 5 | Light and shadow costs change sharply near new chunks. Storage showed a 104.5 ms p95 immediately after arrival. The hub floor and warm walls merge in value. Filtration goes nearly solid cyan. | `0:6`, `0:0`, `12:8`. [Hub](freeroam/images/play-hub.jpg) · [Filtration](freeroam/images/play-filtration.jpg) | Start with one hub bay and one filtration bay. Keep the near-player shadow cutoff. Reduce simultaneous lights and saturated fill, and preserve one darker return wall in each view. Profile streaming and rendering separately on a phone. |
| Medium 6 | Nineteen prop supports need review. In the inspected ward case, the bear looks seated but a center ray hits the floor 1.90 studs below its base. For one CRT, the visual looks seated and its base at Y 3.10 lies 0.04 studs below the desk bounding top. | `5:-5.L0Teddy` at (1010.80, 2.90, −890.00) and `-1:0.CRT` at (−67, 4.22, 78). [CRT close-up](freeroam/images/play-crt-detail.jpg) | Inspect the actual support face and collision hull in Blender and Studio. Author a support socket on the finished bed and desk. Moving all 19 props by a fixed height would be premature. |

## Five gaps against the art

1. **Light falloff.** In the key art, a bright troffer, a readable wall and a dark opening share the frame. In the hub, the orange light reaches nearly every surface. Filtration has the same issue in cyan.
2. **Ceiling.** The core hall has a modeled grid. The paired fixtures show repeated bright slots and strong parallel rails. The art has a calmer tile field and broad diffusing lenses. Physical 0.6 m pitch, UV density and lens construction are not verified.
3. **Walls and trim.** The wallpaper pattern already reads in the core. Door-edge caps catch enough light to become bright stripes, especially when viewed down the maze. Compare jamb and baseboard roughness in the same lit bay.
4. **Floor.** Core carpet has visible fiber lines and dark patches. From a distance, dense stripes and large pools compete with the wallpaper. The hub runner has a sharp edge against a nearly uniform floor. Check weave scale and grazing light at phone resolution.
5. **Set dressing.** Repeated bears and shoes make a rare clue feel routine. Fused chairs and the bed crossbars draw attention to construction. Repair those silhouettes, then reduce repeat frequency before adding decorations.

## Screenshots

Each pair uses the same room-relative eye and aim. The original Edit workspace contains only Camera, Terrain and VOLUMIKA. Temporary seed previews used the live Builder. Six Edit views used the same chunk translated to the origin for a readable render. Their game coordinates remain in the metadata. Play shots use the real streamed chunks and HUD. The sealed route looks like an ordinary wall before reveal. Free Roam is endless and its return action is in the menu.

| Area | Edit | Play |
|---|---|---|
| Central Hub | [Edit](freeroam/images/edit-hub.jpg) | [Play](freeroam/images/play-hub.jpg) |
| Rally station | [Edit](freeroam/images/edit-station.jpg) | [Play](freeroam/images/play-station.jpg) |
| Level 0 core hall | [Edit](freeroam/images/edit-backrooms.jpg) | [Play](freeroam/images/play-backrooms.jpg) |
| Core west portal / chunk seam | [Edit](freeroam/images/edit-portal.jpg) | [Play](freeroam/images/play-portal.jpg) |
| Maintenance | [Edit](freeroam/images/edit-maintenance.jpg) | [Play](freeroam/images/play-maintenance.jpg) |
| Storage hall | [Edit](freeroam/images/edit-storage.jpg) | [Play](freeroam/images/play-storage.jpg) |
| Residential ward | [Edit](freeroam/images/edit-residential.jpg) | [Play](freeroam/images/play-residential.jpg) |
| Sealed doorway before reveal | [Edit](freeroam/images/edit-sealed-door.jpg) | [Play](freeroam/images/play-sealed-door.jpg) |
| Service / office | [Edit](freeroam/images/edit-service.jpg) | [Play](freeroam/images/play-service.jpg) |
| Utilities / relay hall | [Edit](freeroam/images/edit-utilities.jpg) | [Play](freeroam/images/play-utilities.jpg) |
| Filtration hall | [Edit](freeroam/images/edit-filtration.jpg) | [Play](freeroam/images/play-filtration.jpg) |
| Maze wing | [Edit](freeroam/images/edit-maze.jpg) | [Play](freeroam/images/play-maze.jpg) |
| Hub table and chairs | [Edit](freeroam/images/edit-table-detail.jpg) | [Play](freeroam/images/play-table-detail.jpg) |
| Desk / CRT | [Edit](freeroam/images/edit-crt-detail.jpg) | [Play](freeroam/images/play-crt-detail.jpg) |
| Ward bed / teddy | [Edit](freeroam/images/edit-bed-inspect.jpg) | [Play](freeroam/images/play-bed-inspect.jpg) |

[Original Edit workspace](freeroam/images/edit-empty.jpg) · [Player spawn](freeroam/images/play-spawn.jpg) · [The Waiter](freeroam/images/play-waiter.jpg) · [Mimic in darkness](freeroam/images/play-mimic.jpg)

The tall creature is `Workspace.FreeRunWorld.TheWaiter`. The measured Play model was 9.64 studs tall. Its long hands and narrow frame read in silhouette. At the hub, the green rally lamp competes with the head. The other rig is `Workspace.FreeRunWorld.Mimic`. Both spawned using the existing server debug hook. The Mimic capture is too dark to judge surface detail. The source kit contains `ServerStorage.FreeRunPropKit.Modules.EntityWaiter` and `EntityMimic`. A remodel belongs to the Waiter unless the owner picks the crew-copy creature.

## Counts and performance

Each Edit row is one whole generated chunk. The Play light counts are the enabled lights in that same chunk from the camera shown. Casters are visible BaseParts with CastShadow. Overlap is the largest number of *other* enabled light range spheres intersecting one light’s range inside the chunk. Walls, cone angles and nearby chunks can change actual illumination. The nine Edit samples contain zero scripts and zero ParticleEmitters inside their chunk models.

| Area | Chunk | Parts | MeshParts | Casters | Edit lights / shadow lights | Max light neighbours | Play lights / shadow lights | Play p50 / p95 ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Central Hub | `0:0` | 1,112 | 876 | 194 | 75 / 14 | 14 | 67 / 3 | 16.7 / 17.6 |
| Level 0 core hall | `-1:-1` | 1,422 | 1,131 | 225 | 70 / 15 | 12 | 55 / 3 | 16.5 / 19.6 |
| Maintenance | `-4:-2` | 1,559 | 1,292 | 227 | 52 / 8 | 9 | 52 / 3 | 17.2 / 28.7 |
| Storage hall | `0:6` | 967 | 780 | 312 | 41 / 9 | 8 | 35 / 3 | 16.9 / 104.5 |
| Residential ward | `5:-5` | 1,458 | 1,279 | 706 | 59 / 13 | 9 | 44 / 4 | 18.4 / 75.1 |
| Service / office | `-1:0` | 1,249 | 1,015 | 189 | 60 / 11 | 11 | 59 / 5 | 16.6 / 18.1 |
| Utilities / relay hall | `-2:2` | 1,400 | 1,169 | 217 | 39 / 6 | 8 | 39 / 2 | 16.8 / 18.1 |
| Filtration hall | `12:8` | 913 | 725 | 251 | 47 / 12 | 15 | 47 / 2 | 17.3 / 58.9 |
| Maze wing | `7:3` | 1,462 | 1,240 | 155 | 41 / 11 | 7 | 25 / 2 | 18.8 / 58.0 |

**Hub client baseline.** One Studio client, 25 loaded chunks, 34,240 parts, 27,490 MeshParts and 5,604 visible potential casters under FreeRunWorld. Of 1,544 light instances, 460 were enabled and three had shadows enabled. Studio reported 2,293 MB total client memory. Across 120 rendered frames, p50 was 16.7 ms and p95 was 36.8 ms. Each sector row above uses a shorter 40-frame sample shortly after debug travel, while streaming could still be running. These measurements do not isolate GPU cost. Phone performance and co-op performance are **not verified**.

**After measurements.** No repair was applied. There is no after baseline or before/after change image.

## Audit results

The reusable [SpatialAudit.luau](SpatialAudit.luau) ran in Edit. [Full issue paths, light positions and counts by area (compressed JSON)](freeroam/spatial-findings.json.gz) · [Camera positions, generator tests and frame samples](freeroam/baseline.json).

| Across the nine chunks | Result |
|---|---:|
| Parts / MeshParts | 11,542 / 9,507 |
| Lights / shadow-enabled lights / visible potential casters | 484 / 99 / 2,476 |
| Walkable cell centers with a collision sample | 1,978 |
| Missing support at those floor points / noncollidable named floors or walls | 0 / 0 |
| Fully invisible collidable parts / unanchored assemblies flagged | 0 / 0 |
| Prop support candidates within the 0.20-stud check | 19 |
| Interpenetration candidates / structural joint candidates | 2,116 / 2,001 |
| Coplanar bounding-face pairs | 9,089 |
| Collidable decor candidates / mesh-scale candidates / pivot candidates | 2,381 / 2,119 / 304 |

Bounds include empty space in chairs, frames and composite meshes. Pipe fittings, lamp bulbs, wall joints, stretched trim and inherited mesh origins explain some flags. Exact triangle penetration, visible z-fighting and walkable decor require inspection. The floor grid checks cell centers only. Lip, edge, doorway and player-capsule clearance remain **not verified** across the whole map.

The Edit debug scan found `Workspace.FreeRunDebugSeed = 1847` and `ServerScriptService.FreeRun.Tests`. The server created `ServerScriptService.FreeRun.FreeRunServer.FreeRunDebug` during Play. These were existing test aids. The Free Roam leave handler has a Studio early return ahead of its MemoryStore removal. No production store write, live teleport, save or publish was requested by the audit.

The existing suite returned:

```text
determinism: 0 problems
seams: 0 problems
connectivity (88371 cells, 21.6 loops per chunk): 0 problems
regions: 0 problems
build: built 16 chunks in 0.84s (1845 instances each), 0 errors
clipping (200 chunks): 0 problems
```

**Repeat the audit.** Open FreeRoam in Edit. For each chunk coordinate above, build seed 1847 with `ServerScriptService.FreeRun.Builder.buildChunk(1847, cx, cz, {relays={}, revealed={}})`. Parent that one temporary model to a disposable Workspace folder for collision queries. For each non-void cell in `ReplicatedStorage.FreeRun.Maze.chunk(1847, cx, cz)`, sample the center at floor height. Call `Audit.run(model, {floorPoints=centers, debugRoots={workspace}})`. Destroy only the temporary folder and restore the camera. Full paths in the JSON use `Workspace.ZloxAuditPreview1847.<chunk>`; in Play the matching prefix is `Workspace.FreeRunWorld.Chunks.<chunk>`.

## Session boundary

The temporary previews were removed. Studio returned to Edit. The project changes are the audit script, report, evidence and changelog. No gameplay script changed, so there was no changed game source to re-export. The standalone story Level 0, Lobby and Market were outside this Free Roam audit. Story teleports, Dispatch return, shared movement across places, full seed coverage, rare anomalies, mobile FPS, production rejoin and multiplayer are **not verified**. The project brain map data was read from its HTML source. Interactive browser rendering of that local file was **not verified**.

## Next three

1. Fix the hub chair anchors and the residential bed in one test bay. Verify in Edit, Play and collision view against the same camera positions.
2. Add the same-parent chair regression and deterministic spacing for the teddy-and-shoe scenes. Rerun both audits, including the 200-chunk clipping sweep.
3. Tune one core hall against the key art. Check lens, jamb, carpet and light falloff together. Use that bay for the Waiter silhouette and a phone frame-time test before rolling changes outward.
