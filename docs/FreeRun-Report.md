# Free Run Unlimited: rebuild report (2026-12-04)

Place: **FreeRoam** (70651096295101). Source mirror: `FreeRunSrc/`. Every Studio script matches it by hash.
Blender kit scripts: `FreeRunBlender/` (`build_kit.py`, `batch2.py`, `batch3.py`, `combine.py`).
The earlier district-grid version is archived as `FreeRun-Report_v1-district.md`.

## 1. What changed
- **Layout (Phase 1):** a mostly-maze Backrooms world (`Maze.luau`).
  - Grid: 12-stud cells in 16×16 chunks of 192 studs.
  - Backrooms chunks are about 77% winding 1-cell hallways, 13% small rooms and 11% void.
  - Sectors appear suddenly: hub, storage, utilities, filtration, maintenance, residential, service and maze wings.
  - Chunk edges are seamed, and the whole area is reachable.
- **Blender kit (Phase 2):** troffer, wall cap, outlet, wall vent, water stains, ceiling hole, hanging tile, vending machine, TV and locker. All built headless and imported into `ServerStorage.FreeRunPropKit.Modules`.
- **Lighting (Phase 3):**
  - No sun. The fixtures are the light source, with a warm fill light.
  - Walls and ceilings block light.
  - Up to 64 lit fixtures per chunk, and some fixtures are dead.
  - Per-region color grading and haze on the client.
- **Blackout (Phase 3):** a Director event.
  - Fixtures within 90 studs die and up to 6 red emergency lamps come on.
  - After 10–16 seconds everything is restored exactly.
- **Performance (Phase 4):** a client light budget.
  - Lights farther than 150 studs are off.
  - Only lights within 64 studs cast shadows, and only fixtures built with shadows.
  - Lights that an event is using are skipped.

## 2. Performance (Studio Play, 25 chunks loaded, seed 1847)
| | Before culling | After culling |
|---|---|---|
| FPS (Studio, server runs in the same process) | 48.7 | 51.2 |
| Worst frame | 69 ms | 41 ms |
| SurfaceLights on / built | 1303 / 1303 | 88 / 1183 |
| Lights casting shadows | 296 | 6 |

- **Load:** about 2,080 instances per chunk; 36.9k MeshParts and 6.3k Parts with 25 chunks loaded.
- **Biggest mesh cost:** troffers, at 6 MeshParts per light slot (Housing, Louver, Lamp × 2), about 17k of the 37k.
- **Fix prepared:** `batch3.py` builds `L0TrofferPair`, 2 meshes per slot, saving about 11k MeshParts.
  - The Builder already uses `Modules.L0TrofferPair` automatically once it exists.
  - **Still to do:** import `FreeRunBlender/out/FreeRunKit_B3.glb`. Studio's Import 3D preview stayed blank and the log asked for a Studio restart, so it was not imported.
  - Fixup after import: scale 1/0.28, flip 180°, set `PrimaryPart.PivotOffset` to the top face, rename to `L0TrofferPair` with children `Body` and `Lamp`, and set CastShadow false.

## 3. Verification
- Tests in Edit mode:
  - determinism, seams, regions and connectivity: 0 problems;
  - build smoke: 16 chunks, 0 errors;
  - clipping: 200 chunks, 0 hits.
- In Play:
  - no errors from FreeRun scripts;
  - the blackout turned all lights off with red lamps and restored them fully (0 lamps left, 0 lights left off).
- Screenshots: seeds 1847, 1995204121 and 737824637 show a Level 0 hallway, a pillar hallway and a hub corridor.
- Console noise that is not ours:
  - VOLUMIKA `Main` RenderStepped error (comes with the package);
  - GUIEditor and WeatherScript plugin errors;
  - the Assistant plugin's "restart Studio" warning.

## 4. Gaps against the key art (honest list)
1. Teddy and shoe vignettes repeat in mirrored pairs along long hallways. Add per-slot variety and a minimum spacing.
2. Hot spots: wall caps and walls right under a fixture blow out. Try a slightly lower fixture brightness or exposure once Future is confirmed.
3. No sector with a cool grade (utilities, filtration) loaded near spawn on the test seeds. Their grade is set in code but has no screenshot yet.
4. Wall caps are flat and bright. A worn texture would help.

## 5. Engine limits and the substitute used
| Limit | Substitute |
|---|---|
| No true global illumination | Future lighting, a warm fill light and dense fixtures |
| No AgX tone mapping | ColorCorrection grade per region |
| 1024 texture cap | Tiled PBR MaterialVariants plus decal stains |
| SurfaceLight shadow cost | Client shadow budget (64 studs) and far lights off |
| `Lighting.Technology` cannot be read by script | The user sets **Future** by hand |

## 5b. Pass 2 (orientation, entities, lore, sectors)
- **Orientation:** players now spawn facing the longest open sightline (16 raycasts), not a wall.
  - The prop lineup check showed every kit prop facing correctly except `L0WetSign`, whose panels are invisible from every side. It was replaced by `L0WetSignB` (batch 4).
  - Vignettes now keep at least one cell apart. This fixed the corner clipping and the mirrored teddy/shoe pairs.
- **Entities (Site-0 canon):**
  - **Mimic:** only during blackouts.
    - It wears a crewmate's name tag and headlamp and calls that name once.
    - It freezes while anyone looks at it. Out of sight it walks at 12, and rushes at 26 when within 28 studs.
    - If it reaches you, you go back to the rally point. It is gone when the power returns.
  - **Observer:** a client-only figure far down a sightline. It leaves with a burst of static when you get within 30 studs. It is harmless.
  - The Waiter is unchanged.
  - Both entities use a Blender `Entity<Kind>` model when one is in the kit; until then they are built from simple parts.
- **Blackouts:**
  - They happen more often (22% of minor events, up from 12%).
  - About 25% are long: 24–36 s over a 150-stud radius.
  - The fill light now drops too, so an outage is actually dark, and it is restored afterwards.
- **Lore:**
  - 16 Site-0 terminal logs (`ReplicatedStorage/FreeRun/Lore.luau`): chats between Dana, Kei, Ash, Marcus, D. West, the Okafors, K. Lindh and A. Voss, plus memos, a CAM 04 log and the Wanderer's note.
  - None of them answers an open mystery.
  - About 30% of CRTs are left on: a green screen and a "Read" prompt open a typed-out log. That is about 5 per chunk.
- **Sectors:**
  - Residential rooms are now dorm blocks: beds in pairs along the walls, teddies on some pillows, lockers on the end walls.
  - Service rooms now have desk pods.
  - Filtration, utilities and maintenance get the batch 4 kit: tanks, pumps, pipe racks and valves, breaker panels, and ceiling pipes in the corridors. Until it is imported they keep their stand-ins.
- **Blender batch 4** (`FreeRunBlender/batch4.py` → `out/FreeRunKit_B4.glb`): FiltrationTank, PipeRun, Valve, PumpUnit, BreakerPanel, L0WetSignB, EntityMimic, EntityWaiter.
  - Fixup on import: scale 1/0.28, face -Z, pivot at the floor centre (PipeRun and Valve on the pipe axis).
- **Tests:**
  - determinism, seams, connectivity, regions: 0 problems;
  - build: 16 chunks, 0 errors;
  - clipping: 200 chunks, 0 problems;
  - Play: no FreeRun errors.
- **Screenshots:** `FreeRunShots/`.

## 5c. Kits imported (B3, B4)
- `L0TrofferPair` (B3) and the 8 batch 4 modules are in `FreeRunPropKit.Modules`. Instances per chunk went from about 2,080 to 1,845.
- Import 3D drops Blender Empty roots, so B4 is re-exported flat by `FreeRunBlender/export_b4b.py` → `out/FreeRunKit_B4b.glb`.
  - Every part is named `<Module>__<Part>__<Material>`, plus a `<Module>__PIVOT` marker cube.
  - The fixup groups parts by name, colours them from the palette, sets the pivot to the marker and scales by 1/0.28.
  - The imported meshes already face -Z, so no flip is needed.
- Builder fixes:
  - tanks and breaker panels now face into the room;
  - pumps turned 90° so they fit between tanks;
  - filtration halls are left out of dressing;
  - corridor pipes stop 1 stud short of end walls.
- Tests: clipping 200 chunks, 0 problems; build smoke 16 chunks, 0 errors.

- Play test (Blender bodies):
  - Mimic: froze while watched (0 studs in 2 s), rushed at 26 when unwatched, caught the player and sent them back to the rally point.
  - Waiter: 10 studs tall with its feet on the floor, chased the player and caught them.
  - No errors from FreeRun scripts.

## 5d. Suit character and HD entities
- **StarterCharacter:** the Level 0 suit (R6 with 49 gear MeshParts and SurfaceAppearances) rebuilt in `StarterPlayer.StarterCharacter` from the Level 0 place's mesh/texture IDs.
  - One pouch (`rbxassetid://8211433480`) is archived on Roblox and won't load, so it was left out.
- **Mimic:** `Modules.EntityMimic` is now a copy of that suit (no root, pivot at the feet), so it looks like any crewmate.
  - Director: kit parts are placed flat in the figure so Shirt/Pants render; R6 HipHeight subtracts the 2-stud legs; `RequiresNeck` off.
  - Play: feet on the floor (root 3.00, like the player), name tag shown.
- **Waiter:** `FreeRunBlender/waiter_hifi.py` → `out/EntityWaiterHD.glb`, about 30k triangles, baked 1024 colour and normal maps (Import 3D carried them as SurfaceAppearances).
  - The design is an emaciated, very tall figure with a visible ribcage, long clawed fingers and an open-jawed skull with twigs.
  - It is 9.6 studs tall with its feet at the pivot, and replaces `Modules.EntityWaiter`.
- Old box/Blender-B4 entity models are detached (parent nil), not in the kit.
- Screenshots: `play_mimic_suit.jpg`, `entity_lineup_hd.jpg`, `waiter_hd_render.png`.
- Not yet captured: the Waiter in Play from the front. It despawned before the shot, but it spawns with no errors and its feet are on the floor.

## 5e. Yellow washout fix
- Cause: dense fixtures at Brightness 1.5 and Range 32 overlap, so every wall got the same flat light. A high yellow ambient (108,100,74), +0.2 exposure and a thick yellow haze made it worse.
  - Test: with ambient lowered and the lights unchanged, the scene barely changed; with the lights dimmed, it did.
- Changes:
  - Fixtures: Brightness 1.25, Range 24, Angle 130 (`Builder.luau`).
  - Lighting: Ambient (56,52,44), exposure 0, haze 0.35, neutral atmosphere colour, bloom 0.28.
  - Region grades: less warm tint, saturation about -0.14, haze density about 0.6× (`FreeRunClient`).
- Result: pools of light and falloff between fixtures, and the wallpaper pattern reads. Shots: `exposure_before.jpg`, `exposure_after.jpg`, `exposure_after_hall.jpg`. No FreeRun errors.
- Still warm or amber overall. If a cooler Level 0 look is wanted, the next lever is the fixture colour.

## 5f. Lobby hook (Lobby place 15911671174)
- **`ReplicatedStorage.Lobby.Config`:**
  - New `Config.FreeRoam` destination: key `freerun`, place 70651096295101, "FREE ROAM // UNLIMITED", with a description of the mode.
  - It is not in `Config.Destinations`, so it stays out of the level pickers and dossiers.
  - `Config.destination()` also returns it, so the server, party screens and boards all accept a Free Roam party.
- **`ReplicatedStorage.Lobby.Terminals`:**
  - New `> FREE ROAM` menu section. Menu row height now fits 6 items, with or without the rejoin banner.
  - The `freeroam` page reuses the create form, but shows the description instead of level cards. It has crew limit, access, and "FORM FREE ROAM CREW & DEPLOY".
  - The level card and destination-overlay layouts now size from the number of destinations, so they look the same with 3.
- **Launch:** unchanged. The room server reserves a FreeRoam server and teleports the crew with `{fromLobby, partyId, callsign}`, which FreeRoam already validates. Crew size is capped at 8 by the Lobby.
- **Studio test:** the terminal menu shows FREE ROAM; the page renders and the description fits (152/180 px). Deploy formed party IVORY-11 with destination FREE ROAM, shown on the dispatch boards. No Lobby errors.
- **Not tested:** the live teleport (Studio skips it).
- **To do by hand:** set FreeRoam's server size to 8 in Game Settings, since a script can't set it. Reserved servers only hold the crew anyway.

## 5g. Rejoin after a disconnect
- **Launch (Lobby room server):** for destinations with `rejoinable = true` (Free Roam only), the crew gets a random `seed` in TeleportData.
  - Each traveller gets a MemoryStore hash-map record in `Site0Expeditions_v1`, keyed by userId: `{placeId, code, callsign, dest, seed, partyId}`.
  - The record lasts 2 h (`Config.ExpeditionRejoinSeconds`).
- **Lobby hall:** the listings push includes `expedition = {callsign, dest}` while the record exists. It is read once per visit.
  - The terminal menu shows "SIGNAL LOST: EXPEDITION X / Your route to FREE ROAM is still open" with a REJOIN button.
  - The `rejoinExpedition` handler teleports the player to the same reserved server with `{fromLobby, rejoin, partyId, callsign, seed}`.
  - If the crew's server has closed, the same code opens a fresh instance of it, and the seed rebuilds the same world.
- **FreeRoam:** END SESSION removes the player's record, so leaving on purpose closes the route. A crash or disconnect keeps it.
- **Studio test:**
  - A fake record (`LobbyDebugExpedition`, Studio only) reached the client as `KESTREL-07 / FREE ROAM`.
  - REJOIN reached the teleport step ("STUDIO TEST: … skipped"), with no Lobby errors.
  - No real MemoryStore record was written.
- **Not verified:**
  - The banner on screen: the terminal wouldn't open in that Play session.
  - The live teleport and the real MemoryStore round trip need a published test with 2 accounts.

## 6. Next steps
1. (done, 5e) Exposure.
2. (done, 5f, 5g) Lobby hook and rejoin. Live check: launch a Free Roam crew, have one player leave the game, rejoin from a terminal.
3. Multi-client test (2 and 4 clients) plus a mobile FPS check with the device emulator.
4. Vignette variety and spacing (gap 1).
