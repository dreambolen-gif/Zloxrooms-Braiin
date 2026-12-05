# Free Roam map and priority fixes

**Seed 295699373.** The image below was drawn from the running generator's walkable cells and door states in a 4,032 × 3,648-stud window. Three highlighted routes start at the hub. Pale green leads to Medical, gold to Mall and blue to Research. The [route coordinates](reference-routes.json) also contain an alternate path to each destination after excluding one edge of the first path.

![Generated map and routes](reference-seed.png)

## What matches the board

The generator now places connected Medical, Mall and Research districts with distinct landmarks, seed-dependent orientation and abrupt entrances. Smaller rooms surround each landmark. The existing office, utilities, filtration, residential, storage and maze sectors remain in the world. The reference window contains 12 medical chunks, 21 mall chunks and 11 research chunks. Before this pass it contained zero of all three. Five rare rooms now spawn where the chosen chunk has an eligible room. [Original generator counts](seed-before.json) · [Current generator counts and rare-room positions](seed-after.json)

The exact poster floor plan, multiple floors, and its 1,247-room statistic are not reproduced. The actual world runs continuously and is much denser. The generator counts 44,591 walkable room partitions here, including small hallway segments. Of 90,191 walkable cells, 89,944 are reachable from the hub inside this window with shutters and seals closed. Playable routes to the three landmarks measured 159, 137 and 163 twelve-stud steps respectively. These are computed routes. A complete co-op playthrough of each route is not verified.

## Studio evidence

Press **M** to open or close the survey map. It shows the current seed and the rooms and doors explored so far. Opening and closing it in Research was verified in Play with seed 295699373. [In-game survey map](images/play-survey-map.jpg)

| Landmark | Before Edit | After Edit | Before Play | After Play |
|---|---|---|---|---|
| medical | [Edit](images/before-edit-medical.jpg) | [Edit](images/edit-medical.jpg) | [Play](images/before-play-medical.jpg) | [Play](images/play-medical.jpg) |
| mall | [Edit](images/before-edit-mall.jpg) | [Edit](images/edit-mall.jpg) | [Play](images/before-play-mall.jpg) | [Play](images/play-mall.jpg) |
| research | [Edit](images/before-edit-research.jpg) | [Edit](images/edit-research.jpg) | [Play](images/before-play-research.jpg) | [Play](images/play-research.jpg) |

The comparison uses the old generator and the revised generator at the [same seed, eye and aim](landmark-cameras.json). Medical uses examination couches, mobile vitals carts and privacy screens. Research has a reel recorder, chart printer, wired glass and oscilloscope. The mall has closed storefronts set apart across a single-floor concourse. A multistory atrium, escalators and a full tenant set remain open. Screenshots show modular rooms; they fall short of the staged reference art. Office now has its own neutral wall and carpet palette. Filtration uses darker concrete, and its centrally floating light has been removed. [Office Edit](images/edit-service.jpg) · [Office Play](images/play-service.jpg) · [Filtration Edit](images/edit-filtration.jpg) · [Filtration Play](images/play-filtration.jpg)

## Performance and verification

Before the pass, the same hub camera used 25 client chunks, 29,317 parts and a 16.64 ms median. After the streaming change, it used 8 chunks, 8,119 parts and a 16.62 ms median. P95 went from 18.30 to 18.64 ms. Reported client memory went from 2,219 to 3,249 MB across these sessions. The instance reduction is verified. A frame-time or memory improvement is not established. [Streaming methods and isolation tests](hub.md) · [Final hub measurement](profile-after.json)

The final generator tests cover determinism, seams, connectivity, three landmark entrances, prop placement and 200-chunk clipping. [Studio test output](tests.txt) · [Full wing audit, including per-instance bounds candidates and lights](wing-spatial.json.gz) · [Blender kit installer](../../assets/FreeRoam/InstallWings.luau)

## Story handoff

The separate story branch reserves one Level 1 destination for each crew and preserves its party ID, callsign and remaining lives across retries. Players can choose Dispatch when the run ends. The Lobby clears a Free Roam rejoin route only after a matching arrival. Simulated transfers and stale-arrival races passed. Story Level 0 and Lobby installation, live teleports, phone performance, physical controller input and multi-client behavior are **not verified**. No place was saved or published. [Story changes](https://github.com/dreambolen-gif/Zloxrooms-Braiin/commit/5a8ca9ef768041d52ec1cd9855e6fd9d28478f6a)

Next checks are the physical-phone streaming route, the reserved story transfer in the actual story place, and a two-player survey of the three district entrances.
