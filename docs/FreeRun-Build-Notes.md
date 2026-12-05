# Free Run Unlimited — build notes

Place: **FreeRoam** (70651096295101), universe 5501944696 (same as the Lobby, so party teleports work).
Source mirror: `FreeRunSrc/` (the Studio scripts are byte-identical copies, checked by hash).

## Scripts
| Studio path | Role |
|---|---|
| `ReplicatedStorage.FreeRun.Config` | Tuning: movement (walk 12 / sprint 24 / 10 s stamina, same as Level 0), scale (2 studs per design metre), streaming budget, pacing, asset ids |
| `ReplicatedStorage.FreeRun.Hash` | Bit-exact port of the JS hash / value noise / cellular edge |
| `ReplicatedStorage.FreeRun.Layout` | Port of `free-run-layout.js`: 10 patterns, spine, branches, loops, relay, specialty slots |
| `ReplicatedStorage.FreeRun.Registry` | Room registry: 69 entries (34 ready, 30 planned, 5 reference) + aliases + image map |
| `ReplicatedStorage.FreeRun.World` | Sector placement (district slots, reciprocal doors, connectors, seams) and per-district plans (stations, relay, annex, landmarks, macros, hall features) |
| `ReplicatedStorage.FreeRun.Symbols` | Trace the Relay symbols (shape glyph + word) |
| `ServerScriptService.FreeRun.Builder` | Graybox builders for 23 templates, halls, perimeter doors and signs, connectors, seam doors |
| `ServerScriptService.FreeRun.FreeRunServer` | Run state, chunk streaming, stations, relay task, discoveries, pings, votes, regroup, sector transfer, join data |
| `ServerScriptService.FreeRun.Director` | Pacing (quiet → unease → threat → recovery), 3 events, the Waiter |
| `ServerScriptService.FreeRun.Tests` | Registry, 100 fixed seeds × 10 patterns, build smoke, travel time |
| `StarterPlayerScripts.FreeRunClient` | HUD, sprint, pings, log, station panel, regroup, markers, settings, audio, footsteps, event visuals |

## Scale (verified numbers)
- 1 design metre = 2 studs. Endless Office Floor long side = 5,664 studs.
- Stamina-limited sprint averages 18.3 studs/s → **309 s (5 min 9 s)** straight crossing. Walking: 472 s. Pure sprint: 236 s.
- Office Campus 2,300 × 1,720 studs; Directory Mall 3,800 × 3,000; School 2,200 × 1,800; Relay Concourse ≈ 624 × 224.
- Blocks are 200 studs (24-stud hall lattice + 176-stud room). Server keeps blocks within 2 of each player, capped at 140.

## Lobby hook (not done: Lobby place not open)
1. Open the Lobby place (15911671174).
2. Add a destination to `ReplicatedStorage.Lobby.Config.Destinations` for **Free Run** with placeId `70651096295101`, available = true.
3. On launch, the room server already reserves a server of the destination and teleports the crew together. Free Run reads optional TeleportData `{ seed: integer 0..2^32-1, partyId: string ≤ 64, callsign: "KESTREL-07" }`. Every field is validated, and a direct join with no data still works.
4. Free Run's END SESSION teleports a player back to the Lobby (15911671174).
5. Set FreeRoam max players to 8 in Game Settings (it is 60 now).

## Audio cue sheet
Every sound is an ID already used in ZloxRooms (Lobby kit or Level 0). Beds are local to each client. Shared gameplay cues come from the server and play at one world position for everyone.

| Cue | Sound (id) | Can vary | Repeat rule | Heard where | Role |
|---|---|---|---|---|---|
| Level 0 bed | AirHum 9125446564 + Buzz 8865081402 + Hum 126716121470722 | Layer volumes drift (37/53/71 s periods); random start offset | Never restarts; 3 s crossfade between zones; 8 s silence dip every 90–180 s | Local, 2D | Identity of the yellow office |
| Specialty bed (reservoir / mall) | MachineRoom 9112825488 @0.7 + AirHum @1.3 | Same as above | Same | Local, 2D | Contrast: tiled / utility |
| Carpet footsteps | rbxasset action_footsteps_plastic, EQ high −18 dB, speed ×0.8 | Pitch 0.85–1.1, volume .30–.45, 4-sound round robin | Every 0.5 s walk / 0.32 s sprint | Spatial, 80 studs | Material + friends' positions |
| Tile footsteps | same clip, speed ×1.15 | same | same | same | Material contrast |
| Annex hum | AirHum @0.55 + Hum @0.6 | Start offset per seed | Looped while the annex is loaded | Spatial, 420 studs, server (shared) | Leads to the optional rare annex |
| Rare ambient anomaly | Knock @0.8 / Whisper 2643071410 | Direction, distance 70–120 | One per 120–300 s, local random stream | Local | Unease without a threat |
| Ping HERE / DANGER / REGROUP | Beep / Static / Chime | none | 0.8 s ping cooldown | Spatial at the ping | Co-op callouts (shape + word on screen) |
| Relay engaged | Chime + Boom (low) | none | Once per relay | Spatial at the panel | Objective result |
| Relay rejected | Buzz | none | Per wrong attempt | Spatial | Feedback |
| Discovery | Chime | none | Once per discovery | Spatial | Field-log entry |
| Waiter warning | Knock ×2 @1.7 speed ("two dry taps") | **Never** (fixed signature) | On spawn and every 7–11 s while active | Spatial, 160 studs, shared | Learnable entity warning, with caption and on-screen arrow |
| Maintenance shutter | PowerDown 9119856673 | none | Per event | Spatial, shared | Event 3 |
| Mirrored footsteps | footstep clip | moves along a path | Per event | Spatial, shared | Event 2 |

Volume controls: Ambience and Effects sliders, plus a reduced-flicker option, on the station panel.

## Level 0 kit (high-fidelity pass)
Copied from the Level 0 place (15911693431, same universe, so the uploads work here). Blender source: `ZloxRooms/Exports/Level0`.
- Meshes in `ServerStorage.FreeRunPropKit`, made with `AssetService:CreateMeshPartAsync`:
  - `L0CeilingGrid` 132655336529381: 6×6 T-grid, stretched over each block.
  - `L0Fixture` 107991316077610: troffer housing on every light panel.
  - `L0Baseboard` 124679205688366: on both faces of every wallpaper wall.
- MaterialVariants in `MaterialService`:
  - `L0Wallpaper`: colour 86110061344961, normal 139272460350743, roughness 137876310022541; 12.5 studs per tile.
  - `L0Carpet`: colour 96352655243871, normal 73286234740650, roughness 73820164029202; 8 studs per tile.
  - Used by the office and seam palettes.
- Ceiling tile: 70606478284930.
- Lighting copied from Level 0:
  - Brightness 3.89 with GlobalShadows on; ambient 59/57/47; exposure −0.52.
  - ColorCorrection contrast 0.2; Atmosphere 0.19 / 0.92; Bloom 0.27 / 21 / 1.15.
- Fixture density matches Level 0: twice the fixtures per axis, but only 1 in 4 carries a SurfaceLight (range 34), so the light count stays the same.
- Not done:
  - Shift / anomaly walls have no baseboards.
  - The Level 0 place is 26 studs tall; Free Run keeps 13, so wallpaper repeats about once per wall height.
  - Real FPS with about 4× more meshes per block is not measured.

## Gameplay playtest, 2026-12-03 (Studio, 1 player, seed 1847)
| System | Result |
|---|---|
| Trace the Relay | Pass: the wrong code is rejected; code 4,4,4 makes the slots read OK, the shutter lifts and stops colliding, the lamp turns green, the display reads RELAY ENGAGED, and a log entry is added |
| Events | Pass: flicker, amber, steps, taps and shutter each reach the client as an event message |
| Waiter | Pass: taps warning on spawn, chase at about 13 st/s, catch sends `caught` plus a log entry and returns the player to the rally; despawns when line of sight breaks and the player stays still; no spawn inside a seam corridor |
| Station votes | Pass: a vote away from a station is refused; "same" restarts on seed 1847 with relays cleared; "fresh" gives a new seed and pattern |
| Regroup | **Was broken; fixed.** `local st, si = if pos then nearStation(...) else nil, nil` drops the second return value, so every request was refused. Now: "Regroup request sent" |
| Transfer + slot recycling | Pass: 0→1→2→3; sector 2 reuses slot 0 once sector 0 is empty; the `FreeRunSector` attribute follows |
| Rally after transfer | **Fixed:** the rally now always moves to the new sector's arrival point. Before, a caught player could be sent back behind the one-way door |
| Relay slot prompts | **Fixed:** range 7 → 4.5. Slots are 4 studs apart, so E used to cycle the nearest slot, not always the one you faced |
| Sounds | Pass: all 15 cue IDs and the 9 beds load (PreloadAsync Success, no permission errors) |
| Console | No errors from Free Run scripts; the only errors come from third-party plugins (GUIEditor, WeatherScript, Animate) |

Not covered: 2+ real players, mobile, frame rate, live Lobby teleport, a 15-minute listening test. Whisper (95 s clip) is cut off at 15 s by the one-shot cleanup.

## Known limits / shortcuts
- shortcut: a sector is a 13×9 district grid placed in one coordinate window (up to about ±37k studs). Float precision is fine there. Upgrade to per-district origins if jitter shows at the far edges.
- shortcut: graybox geometry from parts plus the L0 prop kit. The Exports .glb kits (Site-0, Asylum, Xmas) are not uploaded as meshes yet.
- The Waiter does not yet show its silhouette under door gaps.
- Run state lives in memory only. A crashed server loses the run.


## Kostco kit (2026-12-03)
Imported with Studio Import 3D from `Downloads/Kostco_Fidelity_Upgrade_Complete/.../exports/market/assets`, scaled ×3.5714 (manifest: FBX in meters), colours/materials from `market_manifest.json`. Pivot = bottom centre; only the Brushed_stainless part collides.
| Kit model | Mesh parts (id) | Size (studs) | Used in |
|---|---|---|---|
| StorageRack | stainless 93506445959495, enamel 102408350922232, cardboard 112252593679739 | 5.36 × 7.83 × 2.29 | unclaimed_parcel_hall shelf runs (5 per run) |
| SecurityWorkstation | stainless 88156517971244, walnut 121535589986255, enamel 81721653673887, glass 104881085893409, black 98842527424958, rubber 115068770735440 | 6.43 × 5.21 × 2.79 | relay_room observation row; monitors face +Z |
`prop()` now accepts kit Models (PivotTo, returns PrimaryPart).
