# Free Roam repairs

**Place `70651096295101`, seed `1847`, December 4, 2026.** Both chairs now clear the rally table. The ward beds have a clear sleeping surface, and the teddy-and-shoe clue went from 221 placements to 32 across the same nine chunks. Studio’s final generator run found zero problems in the 200-chunk clipping test. This session covered the open Free Roam place, including its Level 0-style halls. The owner controls saving and publishing. [Original audit](FreeRoam.md) · [Studio test output](freeroam-fixes/tests.txt)

![Level 0 key art and the Free Roam core hallway](freeroam-fixes/comparisons/key-art-core-hall.jpg)

## What changed

| Place and paths | Change and evidence |
|---|---|
| `Workspace.FreeRunWorld.Chunks.0:0` and generated rally stations | Moved chairs clear of both the tabletop and adjacent walls. Placed office cartons, cabinets, phones and CRTs on their intended supports. [Table](freeroam-fixes/comparisons/table-detail.jpg) · [Desk](freeroam-fixes/comparisons/crt-detail.jpg) · [Builder](../FreeRoam/ServerScriptService/FreeRun/Builder.luau) |
| `Workspace.FreeRunWorld.Chunks.5:-5` and residential rooms | Rebuilt the bed in Blender, moved the frame below the mattress and gave the teddy a pillow attachment. Turned the footlockers and kept a crossing aisle in shallow wards. [Ward](freeroam-fixes/comparisons/residential.jpg) · [Bed detail](freeroam-fixes/comparisons/bed-inspect.jpg) · [Blender files and collision dimensions](../assets/FreeRoam/AsylumBed/) |
| `Workspace.FreeRunWorld.Chunks.7:3` and Maze Wing | Varied passage lengths and room heights. Matching wall scenes now leave space across room and chunk boundaries. The sampled Maze Wing dropped from 52 floor bears to five. [Original heading](freeroam-fixes/comparisons/maze.jpg) · [Revised turn](freeroam-fixes/comparisons/maze-turn.jpg) · [Maze](../FreeRoam/ReplicatedStorage/FreeRun/Maze.luau) · [Dressing](../FreeRoam/ServerScriptService/FreeRun/Dressing.luau) |
| `ServerStorage.FreeRunPropKit` and generated halls | Rebuilt ceiling sections with 0.60 m acoustic bays, perimeter cuts and T-rails. Reworked paired troffers with acrylic lenses and repainted the exposed wall-end guards. Softened the hub light and reduced the filtration basin’s colored spill. [Ceiling kit](../assets/FreeRoam/Ceiling/) · [Troffers](../assets/FreeRoam/Troffer/) · [Wall caps](../assets/FreeRoam/WallCap/) · [Filtration](freeroam-fixes/comparisons/filtration.jpg) |
| `ServerStorage.FreeRunPropKit.Modules.EntityWaiter` and `Workspace.FreeRunWorld.TheWaiter` | Remodeled the tall creature’s head, shoulders and hands. Its 9.64-stud silhouette now uses 16,940 triangles, down from 28,514. The Mimic is a separate crew-copy creature. [In Studio](freeroam-fixes/comparisons/waiter.jpg) · [Blender comparison](freeroam/images/waiter-blender-comparison.jpg) · [Model and source](../assets/FreeRoam/Waiter/) |
| `StarterPlayer.StarterPlayerScripts` | Point lights and overhead fixtures now switch off by distance. Touch-only clients allow two nearby shadow lights and six volumetric layers. Added left-stick sprint and input cleanup on release or disconnect. Free Roam already specified walk 12, sprint 24, ten seconds of stamina and nine seconds to refill. [Client](../FreeRoam/StarterPlayer/StarterPlayerScripts/FreeRunClient.client.luau) · [Volumetrics](../FreeRoam/StarterPlayer/StarterPlayerScripts/VolumetricRendererScript.client.luau) · [Movement config](../FreeRoam/ReplicatedStorage/FreeRun/Config.luau) |

The [Edit-only kit installer](../assets/FreeRoam/InstallKit.luau) reconstructs all five templates from their Roblox model IDs. In an isolated copy, its first run installed all five and its second installed zero. Part sizes, positions, collision flags and model pivots matched the installed kit. The six changed gameplay scripts were re-exported from Studio.

Studio loaded all five approved models under owner `441304703`. The Edit models contain `SurfaceAppearance` materials. Appearance in a published server and on a physical phone is **not verified**. The Studio changes are unsaved.

## Audit and performance

The final generator checked determinism, seams, regions and connectivity across 88,366 floor cells, averaging 21.2 loops per chunk. The 16-chunk build went from 0.84 to 1.24 seconds and from 1,845 to 1,913 instances per chunk. A separate mesh test caught hangers crossing fixture lenses in the first repair. Moving one service pipe half a stud reduced confirmed crossings from 134 to zero among 980 nearby mesh pairs. [Pipe clearance before and after in Edit and Play](freeroam-fixes/comparisons/pipe-lens.jpg) · [Generator results and limits](freeroam-fixes/generator.md) · [Tests](../FreeRoam/ServerScriptService/FreeRun/Tests.luau) · [Fixture audit](FixtureClearance.luau)

The final 25-chunk hub used 110 enabled lights instead of 460. Median frame time rose from 16.7 to 36.3 ms, and p95 rose from 36.8 to 39.4 ms. Phone performance remains a release check. Keyboard input in Studio changed walk speed from 12 to 24 and back to 12. Full stamina timing and physical gamepad input are **not verified**.

The spatial scan records candidate overlaps, supports and coplanar faces separately from confirmed defects. Per-area object counts, lighting costs and desktop frame times are in the session measurements. [Spatial results](freeroam-fixes/spatial.md) · [Performance before and after](freeroam-fixes/performance.md) · [All camera comparisons](freeroam-fixes/comparisons/)

## Where the art still falls short

The core hall has darker pools under the openings and visible rails around the panels. In the hub, wide orange floor areas still read flatter than the carpet in the key art. Filtration has less cyan spill, but the large pale floor and bright ceiling still hold nearly the same value at a distance. In the rally shot, the Waiter’s hands read in silhouette while its face loses detail against the lit station. [Core hall](freeroam-fixes/comparisons/key-art-core-hall.jpg) · [Hub](freeroam-fixes/comparisons/hub.jpg) · [Filtration](freeroam-fixes/comparisons/filtration.jpg) · [Waiter](freeroam-fixes/comparisons/waiter.jpg)

## Next three

1. Walk the hub and Filtration route on a physical phone with a second player. Check frame spikes during streaming, foot clearance and whether the floor and wall materials still read in motion.
2. Open the separate Level 0 place and audit it in Edit and Play. Verify the reported public Level 1 exit, the loss of `partyId` and `callsign`, and the missing return to Dispatch. Check that `lives` travels with the crew. Free Roam’s own return also clears its expedition record before teleport success. Exercise the failure path with a fake store.
3. Inspect the Lobby’s reported duplicate Level 1 description and test movement in Lobby, Level 0 and Level 1 against the Free Roam values. These other-place bugs and cross-place behavior are **not verified** in this session.
