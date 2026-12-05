# Free Roam generator repairs

Studio’s final `Tests.all()` run passed every section, including placement and the 200-chunk clipping scan. The old scan skipped pairs under the same chunk, which let two chair backs pass straight through the rally table. [Studio test output](tests.txt) · [Original audit](../FreeRoam.md)

## What changed

| Area | Repair |
|---|---|
| Rally station | `Builder.station` places both chairs 4.25 studs from the table center, facing inward. That leaves about 0.42 studs between the chair and table bounds. The whole group stays inside the room, including the narrow waypoint in seed `221781380`, chunk `-1:1`. The hub cabinet also clears the nearby furniture. [Hub table comparison](comparisons/table-detail.jpg) |
| Office and storage | The CRT rests on the desk’s measured upper face. Desk-side cartons and cabinets sit forward of the wall so they clear radiators and perpendicular walls. Stacked boxes use their actual height. The phone, bottles and bucket have separate footprints. [Desk comparison](comparisons/crt-detail.jpg) |
| Residential ward | Footlockers align with the beds. Shallow rooms use one row to leave a crossing aisle. A bear on the rebuilt bed sits on its `TeddySupport` attachment. Older bed assets use their original support position. [Ward comparison](comparisons/bed-inspect.jpg) |
| Maze Wing | `Maze.partition` can now produce one-cell-wide runs up to 60 studs long and small rooms up to four cells. Some longer runs drop to 10 studs high and some four-cell rooms open to 14 studs. [Maze comparison](comparisons/maze.jpg) |
| Ceilings and pipes | `Builder` fits the 16 metric ceiling modules to same-height rectangles in whole 12-stud cells. Older kits use a two-stud grid pitch. Pipe runs clear the end walls. Moving one pipe 0.50 studs sideways in lit north/south service corridors keeps its hangers clear of the acrylic lenses. [Core hall comparison](comparisons/key-art-core-hall.jpg) · [Pipe before](before-edit-pipe-lens.jpg) · [Pipe after](edit-pipe-lens.jpg) |
| Repeated scenes | `Dressing` reserves 54 studs between anchors for the floor teddy and shoe, and 22 studs for matching groups of other wall props. Both sides of a chunk boundary derive their setbacks from the same seed and boundary coordinate. Loading order cannot move the reserved strip. |

## Repeat check

The floor teddy-and-shoe scene dropped from **221 to 32 placements** across the same nine seed-1847 chunks, an 86% reduction. The original scan matched each floor bear with its shoe. The repaired Studio Edit build counted `L0Teddy` instances with center Y below two studs in each chunk. That leaves out bears placed on beds. [Baseline positions](../freeroam/spatial-findings.json.gz)

| Seed 1847 area | Chunk | Original scenes | Repaired scenes in Studio |
|---|---|---:|---:|
| Hub | `0:0` | 26 | 4 |
| Core | `-1:-1` | 21 | 5 |
| Maintenance | `-4:-2` | 8 | 3 |
| Storage | `0:6` | 23 | 2 |
| Residential | `5:-5` | 33 | 4 |
| Service | `-1:0` | 36 | 4 |
| Utilities | `-2:2` | 17 | 4 |
| Filtration | `12:8` | 5 | 1 |
| Maze Wing | `7:3` | 52 | 5 |

## What Studio checked

| Same test suite | Original | Repaired |
|---|---:|---:|
| Connected floor cells tested | 88,371 | 88,366 |
| Mean loops per chunk | 21.6 | 21.2 |
| Time to build 16 chunks | 0.84 s | 1.24 s |
| Mean instances per built chunk | 1,845 | 1,913 |
| Build errors | 0 | 0 |

`Tests.placement` rebuilt 13 seed-1847 chunks, including both pipe orientations, all nine audit coordinates and adjacent chunks around the hub and Maze Wing. It found both rally chairs with the required clearance, confirmed that floor bears still spawn, and found zero bear pairs closer than 51.5 studs, including pairs checked across chunk boundaries. It also checked ceiling panel size, alignment and clearance between fixture strips and pipe hangers. The earlier repair built 16 chunks in 0.86 s. The final 1.24 s is a single Studio run. [Placement and clipping tests](../../FreeRoam/ServerScriptService/FreeRun/Tests.luau)

A separate Studio test compared actual mesh edges and triangles across 980 nearby pipe-fitting/body-or-lens pairs in the same nine chunks (88 distinct relative transforms). Moving the second pipe in lit north/south corridors reduced verified crossing pairs from **134 to 0**. [Reusable check](../FixtureClearance.luau) · [Spatial findings](spatial.md)

`Tests.clipping` built 25 chunks for each of eight seeds. It now checks separate props under the same chunk and uses Roblox collision geometry to confirm top-level overlap candidates. The scan shrinks the initial search box to 85% to allow contact. It excludes intended assembly joints, floors and named fixture contacts. Tiny visual intersections, other seeds, multiplayer traversal and phone frame time are **not verified** by this test.
